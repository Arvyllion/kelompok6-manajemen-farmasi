import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pharmadex/models/batch_model.dart';
import 'package:pharmadex/models/global_config_model.dart';
import 'package:pharmadex/models/history_model.dart';
import 'package:pharmadex/models/item_flow_model.dart';
import 'package:pharmadex/models/item_model.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/screens/detail_page.dart';
import 'package:pharmadex/services/batch_service.dart';
import 'package:pharmadex/services/config_service.dart';
import 'package:pharmadex/services/history_service.dart';
import 'package:pharmadex/services/item_service.dart';
import 'package:pharmadex/theme/app_colors.dart';
import 'package:pharmadex/utils/expiry_helper.dart';
import 'package:pharmadex/widgets/design_components.dart';
import 'package:pharmadex/widgets/sort_bar.dart';

enum _HomeSortBy { expiry, name, stock }

/// Beranda – terinspirasi langsung dari frame "Pharmadex Dashboard" di Best Design.
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.currentUser,
    this.onNavigateToStock,
    this.onOpenScanner,
  });

  final UserModel currentUser;
  final VoidCallback? onNavigateToStock;
  final VoidCallback? onOpenScanner;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _itemService = ItemService();
  final _batchService = BatchService();
  final _configService = ConfigService();
  final _historyService = HistoryService();

  StreamSubscription<List<ItemModel>>? _itemsSub;
  StreamSubscription<List<HistoryModel>>? _todayFlowSub;
  final Map<String, StreamSubscription<List<BatchModel>>> _batchSubs = {};
  final Map<String, List<BatchModel>> _batchesByItem = {};

  List<ItemModel> _items = const [];
  List<HistoryModel> _monthFlows = const [];
  bool _loadingItems = true;
  Object? _itemsError;

  String _query = '';
  _HomeSortBy _sortBy = _HomeSortBy.expiry;
  bool _ascending = true;

  @override
  void initState() {
    super.initState();
    _itemsSub = _itemService.watchItems().listen(
      _onItemsChanged,
      onError: (Object e) {
        if (!mounted) return;
        setState(() {
          _itemsError = e;
          _loadingItems = false;
        });
      },
    );

    final currentSetId = HistoryModel.monthlySetId(DateTime.now());
    _todayFlowSub = _historyService.watchFlows(currentSetId).listen((flows) {
      if (!mounted) return;
      setState(() => _monthFlows = flows);
    });
  }

  void _onItemsChanged(List<ItemModel> items) {
    final activeIds = items.map((i) => i.id).toSet();
    final removedIds = _batchSubs.keys
        .where((id) => !activeIds.contains(id))
        .toList();
    for (final id in removedIds) {
      _batchSubs.remove(id)?.cancel();
      _batchesByItem.remove(id);
    }

    for (final item in items) {
      if (_batchSubs.containsKey(item.id)) continue;
      _batchSubs[item.id] = _batchService.watchBatches(item.id).listen((
        batches,
      ) {
        if (!mounted) return;
        setState(() => _batchesByItem[item.id] = batches);
      });
    }

    if (mounted) {
      setState(() {
        _items = items;
        _loadingItems = false;
        _itemsError = null;
      });
    }
  }

  @override
  void dispose() {
    _itemsSub?.cancel();
    _todayFlowSub?.cancel();
    for (final sub in _batchSubs.values) {
      sub.cancel();
    }
    super.dispose();
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 11) return 'Selamat pagi';
    if (h < 15) return 'Selamat siang';
    if (h < 18) return 'Selamat sore';
    return 'Selamat malam';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final soon = ExpiryHelper.nearExpiryCutoff(now);
    final todayStart = DateTime(now.year, now.month, now.day);

    return StreamBuilder<GlobalConfigModel>(
      stream: _configService.watchConfig(),
      builder: (context, configSnap) {
        final isBlindCount = configSnap.data?.isBlindCountActive ?? false;
        final hideCounts = isBlindCount && !widget.currentUser.isManager;

        // Hitung metrik realtime dari seluruh item & batch
        int totalUnits = 0;
        int nearExpiryBatches = 0;
        int expiredBatches = 0;
        int lowStockItems = 0;
        final actionItems = <_ActionItem>[];

        for (final item in _items) {
          final batches = _batchesByItem[item.id] ?? const [];
          final itemTotal = batches.fold<int>(0, (s, b) => s + b.count);
          totalUnits += itemTotal;

          if (itemTotal < 10) lowStockItems++;

          bool addedToAction = false;
          for (final b in batches) {
            if (b.expiryDate.isBefore(now)) {
              expiredBatches++;
              if (!addedToAction) {
                actionItems.add(
                  _ActionItem(
                    item: item,
                    batch: b,
                    total: itemTotal,
                    severity: _ActionSeverity.expired,
                  ),
                );
                addedToAction = true;
              }
            } else if (!b.expiryDate.isAfter(soon)) {
              nearExpiryBatches++;
              if (!addedToAction) {
                actionItems.add(
                  _ActionItem(
                    item: item,
                    batch: b,
                    total: itemTotal,
                    severity: _ActionSeverity.nearExpiry,
                  ),
                );
                addedToAction = true;
              }
            }
          }
          if (!addedToAction && itemTotal < 10) {
            actionItems.add(
              _ActionItem(
                item: item,
                batch: batches.isNotEmpty ? batches.first : null,
                total: itemTotal,
                severity: _ActionSeverity.lowStock,
              ),
            );
          }
        }

        // Urutkan Perlu Tindakan: Expired -> Near Expiry -> Low Stock
        actionItems.sort((a, b) => a.severity.index.compareTo(b.severity.index));

        // Stok masuk hari ini
        final itemNames = {for (final i in _items) i.id: i};
        final todayIncoming = _monthFlows
            .where(
              (h) =>
                  h.flow.flowType == FlowType.incoming &&
                  !h.flow.dateInitiated.isBefore(todayStart),
            )
            .toList()
          ..sort(
            (a, b) => b.flow.dateInitiated.compareTo(a.flow.dateInitiated),
          );

        // Filter & sort daftar obat
        final kw = _query.toLowerCase();
        final filtered = _items.where((item) {
          if (kw.isEmpty) return true;
          return item.name.toLowerCase().contains(kw) ||
              item.package.toLowerCase().contains(kw) ||
              item.barcode.toLowerCase().contains(kw);
        }).toList();

        filtered.sort((a, b) {
          final batchesA = _batchesByItem[a.id] ?? const [];
          final batchesB = _batchesByItem[b.id] ?? const [];
          int cmp;
          switch (_sortBy) {
            case _HomeSortBy.name:
              cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
            case _HomeSortBy.stock:
              final ta = batchesA.fold<int>(0, (s, x) => s + x.count);
              final tb = batchesB.fold<int>(0, (s, x) => s + x.count);
              cmp = ta.compareTo(tb);
            case _HomeSortBy.expiry:
              final ea = batchesA.isNotEmpty
                  ? batchesA.first.expiryDate
                  : DateTime(2999);
              final eb = batchesB.isNotEmpty
                  ? batchesB.first.expiryDate
                  : DateTime(2999);
              cmp = ea.compareTo(eb);
          }
          return _ascending ? cmp : -cmp;
        });

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            // ── Greeting Header ────────────────────────────────────────
            Text(
              '${_greeting()}, ${widget.currentUser.name.isEmpty ? 'Pengguna' : widget.currentUser.name}',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              '${widget.currentUser.roleLabel}  •  Pharmadex Apotek',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),

            // ── Blind-count notice ─────────────────────────────────────
            if (isBlindCount) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.softBlueBg(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colorScheme.primary.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.visibility_off_outlined,
                      size: 18,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.currentUser.isManager
                            ? 'Mode hitung buta (Opname) aktif untuk karyawan.'
                            : 'Mode hitung buta aktif: jumlah stok sistem disembunyikan.',
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // ── Search bar ─────────────────────────────────────────────
            SearchInputBar(
              hintText: 'Cari obat, kemasan, atau barcode...',
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
            const SizedBox(height: 14),

            // ── Blue Gradient Hero Card ────────────────────────────────
            HeroBlueCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Total Stok Obat',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  hideCounts ? '•••' : formatNumber(totalUnits),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 32,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'unit',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.inventory_2_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Divider(
                    color: Colors.white.withValues(alpha: 0.2),
                    height: 1,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${_items.length} SKU aktif',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (widget.onOpenScanner != null)
                        InkWell(
                          onTap: widget.onOpenScanner,
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.qr_code_scanner_rounded,
                                  color: Colors.white,
                                  size: 14,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Scan Barcode',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // ── 3 Stat Cards Row ───────────────────────────────────────
            Row(
              children: [
                Expanded(
                  child: _MiniStatCard(
                    icon: Icons.schedule_rounded,
                    iconColor: AppColors.warning,
                    iconBg: AppColors.warningBg(context),
                    value: hideCounts ? '•••' : '$nearExpiryBatches',
                    label: 'Hampir\nExpired',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MiniStatCard(
                    icon: Icons.warning_amber_rounded,
                    iconColor: AppColors.danger,
                    iconBg: AppColors.dangerBg(context),
                    value: hideCounts ? '•••' : '$expiredBatches',
                    label: 'Sudah\nExpired',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MiniStatCard(
                    icon: Icons.trending_down_rounded,
                    iconColor: AppColors.danger,
                    iconBg: AppColors.dangerBg(context),
                    value: hideCounts ? '•••' : '$lowStockItems',
                    label: 'Stok\nKritis',
                  ),
                ),
              ],
            ),

            // ── Perlu Tindakan Section ─────────────────────────────────
            if (actionItems.isNotEmpty) ...[
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Perlu Tindakan',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (widget.onNavigateToStock != null)
                    TextButton(
                      onPressed: widget.onNavigateToStock,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text('Lihat Semua ›'),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Card(
                child: Column(
                  children: [
                    for (
                      int i = 0;
                      i < actionItems.length && i < 4;
                      i++
                    ) ...[
                      if (i > 0) const Divider(height: 1),
                      _buildActionTile(
                        context,
                        actionItems[i],
                        hideCounts: hideCounts,
                        isBlindCount: isBlindCount,
                      ),
                    ],
                  ],
                ),
              ),
            ],

            // ── Stok Masuk Hari Ini Section ────────────────────────────
            if (todayIncoming.isNotEmpty) ...[
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Stok Masuk Hari Ini',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${todayIncoming.length} transaksi',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Card(
                child: Column(
                  children: [
                    for (
                      int i = 0;
                      i < todayIncoming.length && i < 4;
                      i++
                    ) ...[
                      if (i > 0) const Divider(height: 1),
                      _buildIncomingTile(
                        context,
                        todayIncoming[i],
                        itemNames[todayIncoming[i].flow.itemId],
                      ),
                    ],
                  ],
                ),
              ),
            ],

            // ── Daftar Obat Ringkas dengan Categorized Sort ────────────
            const SizedBox(height: 20),
            Text(
              'Daftar Obat',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            CategorizedSortBar<_HomeSortBy>(
              padding: EdgeInsets.zero,
              options: const [
                SortOption(value: _HomeSortBy.expiry, label: 'Expiry Terdekat'),
                SortOption(value: _HomeSortBy.name, label: 'Nama Obat'),
                SortOption(value: _HomeSortBy.stock, label: 'Total Stok'),
              ],
              selectedCategory: _sortBy,
              ascending: _ascending,
              onCategoryChanged: (v) => setState(() => _sortBy = v),
              onDirectionChanged: (asc) => setState(() => _ascending = asc),
            ),
            const SizedBox(height: 10),

            if (_loadingItems)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_itemsError != null)
              Center(child: Text('Gagal memuat: $_itemsError'))
            else if (filtered.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('Belum ada data obat di apotek.')),
                ),
              )
            else
              ...filtered.map((item) {
                final batches = _batchesByItem[item.id] ?? const [];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _DashboardItemCard(
                    item: item,
                    batches: batches,
                    hideCounts: hideCounts,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => DetailPage(
                          item: item,
                          currentUser: widget.currentUser,
                          isBlindCountActive: isBlindCount,
                        ),
                      ),
                    ),
                  ),
                );
              }),
          ],
        );
      },
    );
  }

  Widget _buildActionTile(
    BuildContext context,
    _ActionItem entry, {
    required bool hideCounts,
    required bool isBlindCount,
  }) {
    final now = DateTime.now();
    final Color iconColor;
    final Color iconBg;
    final String badgeText;
    final Color badgeFg;
    final Color badgeBg;
    final IconData icon;

    switch (entry.severity) {
      case _ActionSeverity.expired:
        icon = Icons.medication_rounded;
        iconColor = AppColors.danger;
        iconBg = AppColors.dangerBg(context);
        badgeText = 'Expired';
        badgeFg = AppColors.dangerFg(context);
        badgeBg = AppColors.dangerBg(context);
      case _ActionSeverity.nearExpiry:
        icon = Icons.medication_liquid_rounded;
        iconColor = AppColors.warning;
        iconBg = AppColors.warningBg(context);
        final daysLeft = entry.batch!.expiryDate.difference(now).inDays;
        badgeText = '${daysLeft < 1 ? 1 : daysLeft} hari';
        badgeFg = AppColors.warningFg(context);
        badgeBg = AppColors.warningBg(context);
      case _ActionSeverity.lowStock:
        icon = Icons.inventory_2_outlined;
        iconColor = AppColors.danger;
        iconBg = AppColors.dangerBg(context);
        badgeText = 'Stok Kritis';
        badgeFg = AppColors.dangerFg(context);
        badgeBg = AppColors.dangerBg(context);
    }

    final unit = entry.item.unit.isEmpty ? 'unit' : entry.item.unit;
    final subtitle = entry.severity == _ActionSeverity.lowStock
        ? (hideCounts ? 'Stok menipis' : 'Sisa ${entry.total} $unit')
        : 'Batch ${entry.batch!.name.isEmpty ? '-' : entry.batch!.name} • Exp ${DateFormat('dd MMM yyyy').format(entry.batch!.expiryDate)}';

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: TintedIconBox(
        icon: icon,
        color: iconColor,
        backgroundColor: iconBg,
      ),
      title: Text(
        entry.item.name.isEmpty ? '(Tanpa Nama)' : entry.item.name,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
      trailing: StatusBadge(
        label: badgeText,
        foregroundColor: badgeFg,
        backgroundColor: badgeBg,
      ),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DetailPage(
            item: entry.item,
            currentUser: widget.currentUser,
            isBlindCountActive: isBlindCount,
          ),
        ),
      ),
    );
  }

  Widget _buildIncomingTile(
    BuildContext context,
    HistoryModel entry,
    ItemModel? item,
  ) {
    final unit = (item?.unit.isNotEmpty ?? false) ? item!.unit : 'unit';
    final name = (item?.name.isNotEmpty ?? false)
        ? item!.name
        : (entry.flow.desc.isNotEmpty ? entry.flow.desc : 'Obat');

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: TintedIconBox(
        icon: Icons.south_west_rounded,
        color: AppColors.safe,
        backgroundColor: AppColors.safeBg(context),
      ),
      title: Text(
        name,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
      subtitle: Text(
        'Diterima ${DateFormat('HH:mm').format(entry.flow.dateInitiated)}',
        style: const TextStyle(fontSize: 12),
      ),
      trailing: StatusBadge(
        label: '+${entry.flow.count} $unit',
        foregroundColor: AppColors.safeFg(context),
        backgroundColor: AppColors.safeBg(context),
      ),
    );
  }
}

enum _ActionSeverity { expired, nearExpiry, lowStock }

class _ActionItem {
  const _ActionItem({
    required this.item,
    required this.batch,
    required this.total,
    required this.severity,
  });

  final ItemModel item;
  final BatchModel? batch;
  final int total;
  final _ActionSeverity severity;
}

class _MiniStatCard extends StatelessWidget {
  const _MiniStatCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TintedIconBox(
              icon: icon,
              color: iconColor,
              backgroundColor: iconBg,
              size: 36,
              iconSize: 18,
              radius: 10,
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashboardItemCard extends StatelessWidget {
  const _DashboardItemCard({
    required this.item,
    required this.batches,
    required this.hideCounts,
    required this.onTap,
  });

  final ItemModel item;
  final List<BatchModel> batches;
  final bool hideCounts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final total = batches.fold<int>(0, (s, b) => s + b.count);
    final unit = item.unit.isEmpty ? 'unit' : item.unit;
    final nearest = batches.isNotEmpty ? batches.first : null;

    final isExpired =
        nearest != null && ExpiryHelper.isExpired(nearest.expiryDate, now: now);
    final isNear =
        nearest != null &&
        ExpiryHelper.isNearExpiry(nearest.expiryDate, now: now);
    final isLow = total < 10;

    final Color accent;
    final Color iconBg;
    final String statusLabel;
    final Color statusFg;
    if (isExpired) {
      accent = AppColors.danger;
      iconBg = AppColors.dangerBg(context);
      statusLabel = 'Expired';
      statusFg = AppColors.dangerFg(context);
    } else if (isNear) {
      accent = AppColors.warning;
      iconBg = AppColors.warningBg(context);
      statusLabel = 'Hampir Expired';
      statusFg = AppColors.warningFg(context);
    } else if (isLow) {
      accent = AppColors.danger;
      iconBg = AppColors.dangerBg(context);
      statusLabel = 'Stok Kritis';
      statusFg = AppColors.dangerFg(context);
    } else {
      accent = AppColors.safe;
      iconBg = AppColors.safeBg(context);
      statusLabel = 'Aman';
      statusFg = AppColors.safeFg(context);
    }

    return AccentCard(
      accentColor: accent,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TintedIconBox(
            icon: Icons.medication_rounded,
            color: accent,
            backgroundColor: iconBg,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.name.isEmpty ? '(Tanpa Nama)' : item.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    StatusBadge(
                      label: statusLabel,
                      foregroundColor: statusFg,
                      backgroundColor: iconBg,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  item.package.isEmpty ? unit : item.package,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${batches.length} batch aktif',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  fontSize: 11,
                                ),
                          ),
                          if (nearest != null)
                            Text(
                              'Exp ${DateFormat('dd MMM yyyy').format(nearest.expiryDate)}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    fontSize: 11,
                                    color: isExpired
                                        ? AppColors.danger
                                        : isNear
                                        ? AppColors.warning
                                        : colorScheme.onSurfaceVariant,
                                    fontWeight: (isExpired || isNear)
                                        ? FontWeight.w600
                                        : null,
                                  ),
                            ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          hideCounts ? '•••' : formatNumber(total),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: isLow
                                ? AppColors.danger
                                : colorScheme.onSurface,
                          ),
                        ),
                        Text(
                          unit,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
