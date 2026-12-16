import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pharmadex/models/batch_model.dart';
import 'package:pharmadex/models/global_config_model.dart';
import 'package:pharmadex/models/item_model.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/screens/detail_page.dart';
import 'package:pharmadex/services/batch_service.dart';
import 'package:pharmadex/services/config_service.dart';
import 'package:pharmadex/services/item_service.dart';
import 'package:pharmadex/theme/app_colors.dart';
import 'package:pharmadex/widgets/design_components.dart';
import 'package:pharmadex/widgets/item_form_dialog.dart';
import 'package:pharmadex/widgets/sort_bar.dart';

enum _StockFilter {
  all('Semua', null),
  safe('Aman', AppColors.safe),
  nearExpiry('Hampir Expired', AppColors.warning),
  expired('Expired', AppColors.danger),
  lowStock('Stok Kritis', AppColors.danger);

  const _StockFilter(this.label, this.dotColor);
  final String label;
  final Color? dotColor;
}

enum _StockSortBy { expiry, name, stock, batchCount }

/// Daftar Obat – terinspirasi langsung dari frame "Pharmadex Daftar Obat" di Best Design.
/// Karyawan biasa maupun manajer dapat menambah obat baru dan memindai barcode.
class StockManagementPage extends StatefulWidget {
  const StockManagementPage({
    super.key,
    required this.currentUser,
    this.onOpenScanner,
    this.itemService,
    this.batchService,
    this.configService,
  });

  final UserModel currentUser;
  final VoidCallback? onOpenScanner;
  final ItemService? itemService;
  final BatchService? batchService;
  final ConfigService? configService;

  @override
  State<StockManagementPage> createState() => _StockManagementPageState();
}

class _StockManagementPageState extends State<StockManagementPage> {
  late final ItemService _itemService = widget.itemService ?? ItemService();
  late final BatchService _batchService = widget.batchService ?? BatchService();
  late final ConfigService _configService =
      widget.configService ?? ConfigService();

  StreamSubscription<List<ItemModel>>? _itemsSub;
  final Map<String, StreamSubscription<List<BatchModel>>> _batchSubs = {};
  final Map<String, List<BatchModel>> _batchesByItem = {};

  List<ItemModel> _items = const [];
  bool _loading = true;
  Object? _error;

  String _query = '';
  _StockFilter _filter = _StockFilter.all;
  _StockSortBy _sortBy = _StockSortBy.expiry;
  bool _ascending = true;

  @override
  void initState() {
    super.initState();
    _itemsSub = _itemService.watchItems().listen(
      _onItemsChanged,
      onError: (Object e) {
        if (!mounted) return;
        setState(() {
          _error = e;
          _loading = false;
        });
      },
    );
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
        _loading = false;
        _error = null;
      });
    }
  }

  @override
  void dispose() {
    _itemsSub?.cancel();
    for (final sub in _batchSubs.values) {
      sub.cancel();
    }
    super.dispose();
  }

  Future<void> _addNewItem() async {
    final result = await showItemFormDialog(context);
    if (result == null || !mounted) return;

    if (result.name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama obat tidak boleh kosong.')),
      );
      return;
    }

    try {
      await _itemService.createItem(
        ItemModel(
          id: '',
          name: result.name,
          desc: result.desc,
          package: result.package,
          unit: result.unit.isEmpty ? 'unit' : result.unit,
          barcode: result.barcode,
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Obat "${result.name}" berhasil ditambahkan.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menambahkan obat: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final soon = now.add(const Duration(days: 30));

    return StreamBuilder<GlobalConfigModel>(
      stream: _configService.watchConfig(),
      builder: (context, configSnap) {
        final isBlindCount = configSnap.data?.isBlindCountActive ?? false;
        final hideCounts = isBlindCount && !widget.currentUser.isManager;

        // Filter items by query & status filter
        final keyword = _query.toLowerCase();
        final filtered = _items.where((item) {
          final batches = _batchesByItem[item.id] ?? const [];
          if (keyword.isNotEmpty) {
            final matchesItem =
                item.name.toLowerCase().contains(keyword) ||
                item.package.toLowerCase().contains(keyword) ||
                item.barcode.toLowerCase().contains(keyword);
            final matchesBatch = batches.any(
              (b) => b.name.toLowerCase().contains(keyword),
            );
            if (!matchesItem && !matchesBatch) return false;
          }

          final total = batches.fold<int>(0, (s, b) => s + b.count);
          final hasExpired = batches.any((b) => b.expiryDate.isBefore(now));
          final hasNear = batches.any(
            (b) => !b.expiryDate.isBefore(now) && b.expiryDate.isBefore(soon),
          );
          final isLow = total < 10;

          return switch (_filter) {
            _StockFilter.all => true,
            _StockFilter.safe => !hasExpired && !hasNear && !isLow,
            _StockFilter.nearExpiry => hasNear,
            _StockFilter.expired => hasExpired,
            _StockFilter.lowStock => isLow,
          };
        }).toList();

        // Sort items by selected category + direction
        filtered.sort((a, b) {
          final batchesA = _batchesByItem[a.id] ?? const [];
          final batchesB = _batchesByItem[b.id] ?? const [];
          int cmp;
          switch (_sortBy) {
            case _StockSortBy.name:
              cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
            case _StockSortBy.stock:
              final ta = batchesA.fold<int>(0, (s, x) => s + x.count);
              final tb = batchesB.fold<int>(0, (s, x) => s + x.count);
              cmp = ta.compareTo(tb);
            case _StockSortBy.batchCount:
              cmp = batchesA.length.compareTo(batchesB.length);
            case _StockSortBy.expiry:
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

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (widget.onOpenScanner != null) ...[
                FloatingActionButton.small(
                  heroTag: 'stock_scan_fab',
                  tooltip: 'Scan Barcode',
                  onPressed: widget.onOpenScanner,
                  child: const Icon(Icons.qr_code_scanner_rounded),
                ),
                const SizedBox(height: 10),
              ],
              FloatingActionButton.extended(
                heroTag: 'stock_add_item_fab',
                icon: const Icon(Icons.add),
                label: const Text('Tambah Obat'),
                onPressed: _addNewItem,
              ),
            ],
          ),
          body: Column(
            children: [
              if (isBlindCount)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.softBlueBg(context),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.visibility_off_outlined,
                          size: 16,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            widget.currentUser.isManager
                                ? 'Mode hitung buta aktif untuk karyawan.'
                                : 'Mode hitung buta: jumlah stok disembunyikan.',
                            style: TextStyle(
                              fontSize: 12,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // ── Search bar ────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: SearchInputBar(
                  hintText: 'Cari nama obat, batch, atau barcode...',
                  onChanged: (v) => setState(() => _query = v.trim()),
                ),
              ),

              // ── Colored-dot status filter pills ───────────────────────
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: Row(
                  children: _StockFilter.values.map((f) {
                    final selected = _filter == f;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        selected: selected,
                        showCheckmark: false,
                        selectedColor: colorScheme.primary,
                        labelStyle: TextStyle(
                          color: selected
                              ? Colors.white
                              : colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                        label: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (f.dotColor != null) ...[
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: selected ? Colors.white : f.dotColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            Text(f.label),
                          ],
                        ),
                        onSelected: (_) => setState(() => _filter = f),
                      ),
                    );
                  }).toList(),
                ),
              ),

              // ── 2-Selector Categorized Sort Bar ───────────────────────
              CategorizedSortBar<_StockSortBy>(
                summaryText:
                    'Menampilkan ${filtered.length} dari ${_items.length} obat',
                options: const [
                  SortOption(
                    value: _StockSortBy.expiry,
                    label: 'Expiry Terdekat',
                  ),
                  SortOption(value: _StockSortBy.name, label: 'Nama Obat'),
                  SortOption(value: _StockSortBy.stock, label: 'Total Stok'),
                  SortOption(
                    value: _StockSortBy.batchCount,
                    label: 'Jumlah Batch',
                  ),
                ],
                selectedCategory: _sortBy,
                ascending: _ascending,
                onCategoryChanged: (v) => setState(() => _sortBy = v),
                onDirectionChanged: (asc) => setState(() => _ascending = asc),
              ),

              // ── Item list ─────────────────────────────────────────────
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                    ? Center(child: Text('Terjadi kesalahan: $_error'))
                    : filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.medication_outlined,
                              size: 48,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Tidak ada obat yang sesuai.',
                              style: TextStyle(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          final batches = _batchesByItem[item.id] ?? const [];
                          return _StockItemCard(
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
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StockItemCard extends StatelessWidget {
  const _StockItemCard({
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
    final soon = now.add(const Duration(days: 30));
    final total = batches.fold<int>(0, (s, b) => s + b.count);
    final unit = item.unit.isEmpty ? 'unit' : item.unit;

    final hasExpired = batches.any((b) => b.expiryDate.isBefore(now));
    final hasNear = batches.any(
      (b) => !b.expiryDate.isBefore(now) && b.expiryDate.isBefore(soon),
    );
    final isLow = total < 10;

    final Color accent;
    final Color badgeBg;
    final Color badgeFg;
    final String statusLabel;

    if (hasExpired) {
      accent = AppColors.danger;
      badgeBg = AppColors.dangerBg(context);
      badgeFg = AppColors.dangerFg(context);
      statusLabel = 'Expired';
    } else if (hasNear) {
      accent = AppColors.warning;
      badgeBg = AppColors.warningBg(context);
      badgeFg = AppColors.warningFg(context);
      statusLabel = 'Hampir Expired';
    } else if (isLow) {
      accent = AppColors.danger;
      badgeBg = AppColors.dangerBg(context);
      badgeFg = AppColors.dangerFg(context);
      statusLabel = 'Stok Kritis';
    } else {
      accent = AppColors.safe;
      badgeBg = AppColors.safeBg(context);
      badgeFg = AppColors.safeFg(context);
      statusLabel = 'Aman';
    }

    final nearest = batches.isNotEmpty ? batches.first : null;

    return AccentCard(
      accentColor: accent,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TintedIconBox(
            icon: Icons.medication_rounded,
            color: accent,
            backgroundColor: badgeBg,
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
                          fontSize: 15,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    StatusBadge(
                      label: statusLabel,
                      foregroundColor: badgeFg,
                      backgroundColor: badgeBg,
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
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.layers_outlined,
                                size: 13,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  nearest == null
                                      ? 'Belum ada batch aktif'
                                      : 'Batch ${nearest.name.isEmpty ? '-' : nearest.name} (${batches.length})',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        fontSize: 11,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          if (nearest != null) ...[
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Icon(
                                  Icons.calendar_today_outlined,
                                  size: 12,
                                  color: hasExpired
                                      ? AppColors.danger
                                      : hasNear
                                      ? AppColors.warning
                                      : colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Exp ${DateFormat('dd MMM yyyy').format(nearest.expiryDate)}',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        fontSize: 11,
                                        color: hasExpired
                                            ? AppColors.danger
                                            : hasNear
                                            ? AppColors.warning
                                            : colorScheme.onSurfaceVariant,
                                        fontWeight: (hasExpired || hasNear)
                                            ? FontWeight.w600
                                            : null,
                                      ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          hideCounts ? '•••' : formatNumber(total),
                          style: TextStyle(
                            fontSize: 20,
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
