import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pharmadex/models/batch_model.dart';
import 'package:pharmadex/models/global_config_model.dart';
import 'package:pharmadex/models/item_model.dart';
import 'package:pharmadex/models/supplier_model.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/screens/manager_page.dart';
import 'package:pharmadex/services/batch_service.dart';
import 'package:pharmadex/services/config_service.dart';
import 'package:pharmadex/services/item_service.dart';
import 'package:pharmadex/services/stock_service.dart';
import 'package:pharmadex/services/supplier_service.dart';
import 'package:pharmadex/theme/app_colors.dart';
import 'package:pharmadex/utils/expiry_helper.dart';
import 'package:pharmadex/utils/form_validators.dart';
import 'package:pharmadex/widgets/design_components.dart';
import 'package:pharmadex/widgets/sort_bar.dart';

enum _BatchSortBy { expiry, arrived, count, name }

/// Detail Obat – terinspirasi langsung dari frame "Pharmadex Detail Obat" di Best Design.
/// Realtime item, batch (FEFO + categorized sort), inline quick stock update, dan full koreksi manajer.
class DetailPage extends StatefulWidget {
  const DetailPage({
    super.key,
    required this.item,
    required this.currentUser,
    this.isBlindCountActive = false,
  });

  final ItemModel item;
  final UserModel currentUser;
  final bool isBlindCountActive;

  static String formatDate(DateTime d) => DateFormat('dd MMM yyyy').format(d);

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  final _itemService = ItemService();
  final _batchService = BatchService();
  final _supplierService = SupplierService();
  final _configService = ConfigService();
  final _stockService = StockService();

  late final Stream<ItemModel?> _itemStream = _itemService.watchItem(
    widget.item.id,
  );
  late final Stream<GlobalConfigModel> _configStream = _configService
      .watchConfig();
  late final Stream<List<SupplierModel>> _suppliersStream = _supplierService
      .watchSuppliers();
  late final Stream<List<BatchModel>> _batchesStream = _batchService
      .watchBatches(widget.item.id);

  _BatchSortBy _sortBy = _BatchSortBy.expiry;
  bool _ascending = true;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<ItemModel?>(
      stream: _itemStream,
      initialData: widget.item,
      builder: (context, itemSnap) {
        final liveItem = itemSnap.data ?? widget.item;
        final unitLabel = liveItem.unit.isEmpty ? 'unit' : liveItem.unit;
        final colorScheme = Theme.of(context).colorScheme;

        return StreamBuilder<GlobalConfigModel>(
          stream: _configStream,
          builder: (context, configSnap) {
            final blindCount =
                configSnap.data?.isBlindCountActive ??
                widget.isBlindCountActive;
            final hideCounts = blindCount && !widget.currentUser.isManager;

            return StreamBuilder<List<SupplierModel>>(
              stream: _suppliersStream,
              builder: (context, supSnap) {
                final suppliers = supSnap.data ?? const [];
                final supplierMap = {for (final s in suppliers) s.id: s.name};

                return Scaffold(
                  appBar: AppBar(
                    title: const Text('Detail Obat'),
                    actions: [
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert),
                        onSelected: (value) {
                          if (value == 'info') {
                            _showItemInfo(context, liveItem, unitLabel);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'info',
                            child: Row(
                              children: [
                                Icon(Icons.info_outline, size: 20),
                                SizedBox(width: 10),
                                Text('Info Obat'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  floatingActionButton: FloatingActionButton.extended(
                    icon: const Icon(Icons.add),
                    label: const Text('Tambah Batch'),
                    onPressed: () =>
                        _showAddBatchSheet(context, liveItem, suppliers),
                  ),
                  body: StreamBuilder<List<BatchModel>>(
                    stream: _batchesStream,
                    builder: (context, batchSnap) {
                      final rawBatches = batchSnap.data ?? const [];
                      final total = rawBatches.fold<int>(
                        0,
                        (s, b) => s + b.count,
                      );
                      final totalValue = rawBatches.fold<int>(
                        0,
                        (s, b) => s + b.totalPurchasePrice,
                      );
                      final now = DateTime.now();

                      final nearestBatch = rawBatches.isNotEmpty
                          ? rawBatches.first
                          : null;
                      final hasExpired = rawBatches.any(
                        (b) => ExpiryHelper.isExpired(b.expiryDate, now: now),
                      );
                      final hasNear = rawBatches.any(
                        (b) =>
                            ExpiryHelper.isNearExpiry(b.expiryDate, now: now),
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
                        statusLabel = 'Stok Aman';
                      }

                      // Sort batches according to CategorizedSortBar
                      final sortedBatches = List<BatchModel>.of(rawBatches);
                      sortedBatches.sort((a, b) {
                        int cmp;
                        switch (_sortBy) {
                          case _BatchSortBy.expiry:
                            cmp = a.expiryDate.compareTo(b.expiryDate);
                          case _BatchSortBy.arrived:
                            cmp = a.dateArrived.compareTo(b.dateArrived);
                          case _BatchSortBy.count:
                            cmp = a.count.compareTo(b.count);
                          case _BatchSortBy.name:
                            cmp = a.name.toLowerCase().compareTo(
                              b.name.toLowerCase(),
                            );
                        }
                        return _ascending ? cmp : -cmp;
                      });

                      final progressRatio = (total / 50).clamp(0.0, 1.0);
                      final nearestSupplier = nearestBatch != null
                          ? (supplierMap[nearestBatch.supplierId] ??
                                nearestBatch.supplierId)
                          : '';

                      return ListView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                        children: [
                          // ── Item Header AccentCard (Best Design) ───────
                          AccentCard(
                            accentColor: accent,
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    TintedIconBox(
                                      icon: Icons.medication_rounded,
                                      color: accent,
                                      backgroundColor: badgeBg,
                                      size: 48,
                                      iconSize: 24,
                                      radius: 14,
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            liveItem.name,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            [
                                              if (liveItem.package.isNotEmpty)
                                                liveItem.package,
                                              if (liveItem.desc.isNotEmpty)
                                                liveItem.desc,
                                            ].join(' • '),
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 8),
                                          StatusBadge(
                                            label: statusLabel,
                                            foregroundColor: badgeFg,
                                            backgroundColor: badgeBg,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                if (nearestSupplier.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  const Divider(height: 1),
                                  const SizedBox(height: 10),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.local_shipping_outlined,
                                            size: 15,
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            'Pemasok',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ),
                                      Flexible(
                                        child: Text(
                                          nearestSupplier,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),

                          const SizedBox(height: 12),

                          // ── Stok Saat Ini Card (Best Design) ───────────
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Stok Saat Ini',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.baseline,
                                        textBaseline: TextBaseline.alphabetic,
                                        children: [
                                          Text(
                                            hideCounts
                                                ? '•••'
                                                : formatNumber(total),
                                            style: Theme.of(context)
                                                .textTheme
                                                .headlineMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            unitLabel,
                                            style: TextStyle(
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                              fontSize: 14,
                                            ),
                                          ),
                                        ],
                                      ),
                                      StatusBadge(
                                        label: isLow
                                            ? 'Stok Kritis'
                                            : 'Stok Aman',
                                        foregroundColor: isLow
                                            ? AppColors.dangerFg(context)
                                            : AppColors.safeFg(context),
                                        backgroundColor: isLow
                                            ? AppColors.dangerBg(context)
                                            : AppColors.safeBg(context),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(999),
                                    child: LinearProgressIndicator(
                                      value: hideCounts ? 0.5 : progressRatio,
                                      minHeight: 7,
                                      backgroundColor:
                                          colorScheme.surfaceContainerHighest,
                                      valueColor: AlwaysStoppedAnimation(
                                        isLow
                                            ? AppColors.danger
                                            : AppColors.safe,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '${rawBatches.length} batch aktif',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                            ),
                                      ),
                                      Text(
                                        hideCounts
                                            ? 'Mode Hitung Buta'
                                            : formatRupiah(totalValue),
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: colorScheme.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const SizedBox(height: 12),

                          // ── 2x2 Info Grid ──────────────────────────────
                          Row(
                            children: [
                              Expanded(
                                child: _InfoMiniTile(
                                  icon: Icons.qr_code_2_rounded,
                                  label: 'Batch Terdekat',
                                  value: nearestBatch == null
                                      ? '-'
                                      : (nearestBatch.name.isEmpty
                                            ? nearestBatch.id.substring(
                                                0,
                                                nearestBatch.id.length < 8
                                                    ? nearestBatch.id.length
                                                    : 8,
                                              )
                                            : nearestBatch.name),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _InfoMiniTile(
                                  icon: Icons.calendar_today_outlined,
                                  label: 'Tanggal Expired',
                                  value: nearestBatch == null
                                      ? '-'
                                      : DetailPage.formatDate(
                                          nearestBatch.expiryDate,
                                        ),
                                  subtext: nearestBatch == null
                                      ? null
                                      : _expirySubtext(
                                          nearestBatch.expiryDate,
                                          now,
                                        ),
                                  subtextColor: hasExpired
                                      ? AppColors.danger
                                      : hasNear
                                      ? AppColors.warning
                                      : AppColors.safe,
                                ),
                              ),
                            ],
                          ),

                          // ── Inline Quick "Update Stok" Card ────────────
                          if (rawBatches.isNotEmpty) ...[
                            const SizedBox(height: 18),
                            Text(
                              'Update Stok Cepat',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            _QuickStockUpdateCard(
                              item: liveItem,
                              batches: rawBatches,
                              unitLabel: unitLabel,
                              hideCounts: hideCounts,
                              currentUser: widget.currentUser,
                              stockService: _stockService,
                            ),
                          ],

                          const SizedBox(height: 20),

                          // ── Batch list header + CategorizedSortBar ─────
                          Text(
                            'Daftar Batch Aktif',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          CategorizedSortBar<_BatchSortBy>(
                            padding: EdgeInsets.zero,
                            options: const [
                              SortOption(
                                value: _BatchSortBy.expiry,
                                label: 'Tanggal Expired',
                              ),
                              SortOption(
                                value: _BatchSortBy.arrived,
                                label: 'Tanggal Masuk',
                              ),
                              SortOption(
                                value: _BatchSortBy.count,
                                label: 'Jumlah Stok',
                              ),
                              SortOption(
                                value: _BatchSortBy.name,
                                label: 'Nama Batch',
                              ),
                            ],
                            selectedCategory: _sortBy,
                            ascending: _ascending,
                            onCategoryChanged: (v) =>
                                setState(() => _sortBy = v),
                            onDirectionChanged: (asc) =>
                                setState(() => _ascending = asc),
                          ),
                          const SizedBox(height: 8),

                          if (batchSnap.connectionState ==
                                  ConnectionState.waiting &&
                              !batchSnap.hasData)
                            const Center(
                              child: Padding(
                                padding: EdgeInsets.all(24),
                                child: CircularProgressIndicator(),
                              ),
                            )
                          else if (batchSnap.hasError)
                            Text('Gagal memuat batch: ${batchSnap.error}')
                          else if (sortedBatches.isEmpty)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: Column(
                                  children: [
                                    Icon(
                                      Icons.inventory_2_outlined,
                                      size: 40,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(height: 8),
                                    const Text(
                                      'Belum ada batch aktif (stok > 0).',
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else
                            ...sortedBatches.map((batch) {
                              final supName =
                                  supplierMap[batch.supplierId] ??
                                  batch.supplierId;
                              return _BatchCard(
                                batch: batch,
                                unitLabel: unitLabel,
                                hideCounts: hideCounts,
                                supplierName: supName,
                                isManager: widget.currentUser.isManager,
                                onAction: (action) => _handleBatchAction(
                                  context,
                                  action: action,
                                  item: liveItem,
                                  batch: batch,
                                  unitLabel: unitLabel,
                                  hideCounts: hideCounts,
                                ),
                              );
                            }),
                        ],
                      );
                    },
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  String _expirySubtext(DateTime exp, DateTime now) {
    final days = exp.difference(now).inDays;
    if (days < 0) return 'Lewat ${days.abs()} hari';
    if (days == 0) return 'Kedaluwarsa hari ini';
    return 'tersisa $days hari';
  }

  void _showItemInfo(BuildContext context, ItemModel liveItem, String unit) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(liveItem.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Kemasan: ${liveItem.package.isEmpty ? '-' : liveItem.package}',
            ),
            const SizedBox(height: 6),
            Text('Satuan: $unit'),
            const SizedBox(height: 6),
            Text(
              'Barcode: ${liveItem.barcode.isEmpty ? '-' : liveItem.barcode}',
            ),
            const SizedBox(height: 6),
            Text('Deskripsi: ${liveItem.desc.isEmpty ? '-' : liveItem.desc}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  void _showAddBatchSheet(
    BuildContext context,
    ItemModel liveItem,
    List<SupplierModel> suppliers,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _AddBatchSheet(
        item: liveItem,
        currentUser: widget.currentUser,
        stockService: _stockService,
        suppliers: suppliers,
      ),
    );
  }

  Future<void> _handleBatchAction(
    BuildContext context, {
    required _BatchAction action,
    required ItemModel item,
    required BatchModel batch,
    required String unitLabel,
    required bool hideCounts,
  }) async {
    if (action == _BatchAction.correct) {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (_) => BatchCorrectionSheet(
          itemService: _itemService,
          batchService: _batchService,
          supplierService: _supplierService,
          stockService: _stockService,
          managerUid: widget.currentUser.uid,
          initialItemId: item.id,
          initialBatch: batch,
        ),
      );
      return;
    }

    final result = await showDialog<_BatchActionResult>(
      context: context,
      builder: (_) => _BatchActionDialog(
        action: action,
        batch: batch,
        unitLabel: unitLabel,
        hideCounts: hideCounts,
      ),
    );

    if (result == null || !context.mounted) return;

    if (result.quantity <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Jumlah harus lebih dari 0.')),
      );
      return;
    }

    try {
      switch (action) {
        case _BatchAction.receive:
          await _stockService.receiveStock(
            itemId: item.id,
            batchId: batch.id,
            quantity: result.quantity,
            supplierId: batch.supplierId,
            actorUid: widget.currentUser.uid,
            description: result.note.isEmpty ? 'Stok masuk' : result.note,
            dateInitiated: result.dateInitiated,
          );
        case _BatchAction.issue:
          await _stockService.issueStock(
            itemId: item.id,
            batchId: batch.id,
            quantity: result.quantity,
            actorUid: widget.currentUser.uid,
            description: result.note.isEmpty ? 'Stok keluar' : result.note,
            dateInitiated: result.dateInitiated,
          );
        case _BatchAction.expiry:
          await _stockService.recordExpiry(
            itemId: item.id,
            batchId: batch.id,
            quantity: result.quantity,
            actorUid: widget.currentUser.uid,
            description: result.note.isEmpty ? 'Stok kedaluwarsa' : result.note,
            dateInitiated: result.dateInitiated,
          );
        case _BatchAction.correct:
          break;
      }

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Stok batch berhasil diperbarui.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memperbarui stok: $e')),
        );
      }
    }
  }
}

// ─────────────────────── Info Mini Tile ─────────────────────────────────────

class _InfoMiniTile extends StatelessWidget {
  const _InfoMiniTile({
    required this.icon,
    required this.label,
    required this.value,
    this.subtext,
    this.subtextColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? subtext;
  final Color? subtextColor;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 14, color: colorScheme.onSurfaceVariant),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              overflow: TextOverflow.ellipsis,
            ),
            if (subtext != null) ...[
              const SizedBox(height: 2),
              Text(
                subtext!,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: subtextColor ?? colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────── Inline Quick Stock Update Card ─────────────────────

enum _QuickFlowMode { incoming, outgoing, expiry }

class _QuickStockUpdateCard extends StatefulWidget {
  const _QuickStockUpdateCard({
    required this.item,
    required this.batches,
    required this.unitLabel,
    required this.hideCounts,
    required this.currentUser,
    required this.stockService,
  });

  final ItemModel item;
  final List<BatchModel> batches;
  final String unitLabel;
  final bool hideCounts;
  final UserModel currentUser;
  final StockService stockService;

  @override
  State<_QuickStockUpdateCard> createState() => _QuickStockUpdateCardState();
}

class _QuickStockUpdateCardState extends State<_QuickStockUpdateCard> {
  final _formKey = GlobalKey<FormState>();
  bool _submitted = false;
  _QuickFlowMode _mode = _QuickFlowMode.incoming;
  String? _selectedBatchId;
  final _qtyCtrl = TextEditingController(text: '1');
  final _noteCtrl = TextEditingController();
  DateTime _txDate = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  BatchModel get _activeBatch {
    for (final b in widget.batches) {
      if (b.id == _selectedBatchId) return b;
    }
    return widget.batches.first;
  }

  void _step(int delta) {
    final current = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
    final next = (current + delta).clamp(1, FormValidators.maxStockQty);
    setState(() => _qtyCtrl.text = '$next');
    if (_submitted) _formKey.currentState?.validate();
  }

  Future<void> _submit() async {
    setState(() => _submitted = true);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final messenger = ScaffoldMessenger.of(context);
    final qty = int.parse(_qtyCtrl.text.trim());

    final batch = _activeBatch;
    final note = _noteCtrl.text.trim();
    setState(() => _saving = true);
    try {
      switch (_mode) {
        case _QuickFlowMode.incoming:
          await widget.stockService.receiveStock(
            itemId: widget.item.id,
            batchId: batch.id,
            quantity: qty,
            supplierId: batch.supplierId,
            actorUid: widget.currentUser.uid,
            description: note.isEmpty ? 'Stok masuk' : note,
            dateInitiated: _txDate,
          );
        case _QuickFlowMode.outgoing:
          await widget.stockService.issueStock(
            itemId: widget.item.id,
            batchId: batch.id,
            quantity: qty,
            actorUid: widget.currentUser.uid,
            description: note.isEmpty ? 'Stok keluar' : note,
            dateInitiated: _txDate,
          );
        case _QuickFlowMode.expiry:
          await widget.stockService.recordExpiry(
            itemId: widget.item.id,
            batchId: batch.id,
            quantity: qty,
            actorUid: widget.currentUser.uid,
            description: note.isEmpty ? 'Stok kedaluwarsa' : note,
            dateInitiated: _txDate,
          );
      }
      if (mounted) {
        _noteCtrl.clear();
        setState(() => _submitted = false);
        messenger.showSnackBar(
          const SnackBar(content: Text('Perubahan stok berhasil disimpan.')),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Gagal memperbarui stok: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final batch = _activeBatch;
    final qty = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
    final projected = _mode == _QuickFlowMode.incoming
        ? batch.count + qty
        : batch.count - qty;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          autovalidateMode: _submitted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Segmented 3-tab selector (Best Design Update Stok)
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    _modeTab('Stok Masuk', _QuickFlowMode.incoming),
                    _modeTab('Stok Keluar', _QuickFlowMode.outgoing),
                    _modeTab('Kedaluwarsa', _QuickFlowMode.expiry),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Pilih Batch
              DropdownButtonFormField<String>(
                key: ValueKey('quick_batch_${batch.id}'),
                initialValue: batch.id,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Batch Target',
                  isDense: true,
                ),
                items: widget.batches.map((b) {
                  final label = b.name.isEmpty ? b.id : b.name;
                  final exp = DateFormat('dd/MM/yy').format(b.expiryDate);
                  return DropdownMenuItem(
                    value: b.id,
                    child: Text(
                      widget.hideCounts
                          ? '$label • Exp: $exp'
                          : '$label (${b.count} ${widget.unitLabel} • Exp: $exp)',
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: (v) {
                  setState(() => _selectedBatchId = v);
                  if (_submitted) _formKey.currentState?.validate();
                },
              ),
              const SizedBox(height: 12),

              // Stepper Row (- [ 20 ] +) matching 3_detail_obat.png
              Text(
                'Jumlah (${widget.unitLabel}) *',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OutlinedButton(
                    onPressed: () => _step(-1),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      padding: EdgeInsets.zero,
                    ),
                    child: const Icon(Icons.remove),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _qtyCtrl,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                      onChanged: (_) => setState(() {}),
                      validator: (v) => _mode == _QuickFlowMode.incoming
                          ? FormValidators.positiveInt(v, fieldName: 'Jumlah')
                          : FormValidators.stockOutInt(
                              v,
                              available: batch.count,
                              hideCounts: widget.hideCounts,
                            ),
                      decoration: const InputDecoration(isDense: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: () => _step(1),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      padding: EdgeInsets.zero,
                    ),
                    child: const Icon(Icons.add),
                  ),
                ],
              ),
              if (!widget.hideCounts) ...[
                const SizedBox(height: 6),
                Text(
                  'Stok batch setelah update: ${projected < 0 ? 0 : projected} ${widget.unitLabel}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: projected < 0
                        ? AppColors.danger
                        : AppColors.safeFg(context),
                  ),
                ),
              ],
              const SizedBox(height: 12),

              // Tanggal Transaksi
              DatePickerFormField(
                value: _txDate,
                labelText: 'Tanggal Transaksi',
                displayText: DateFormat('dd/MM/yyyy').format(_txDate),
                icon: Icons.calendar_month_outlined,
                validator: (_) => FormValidators.dateNotInFuture(
                  _txDate,
                  fieldName: 'Tanggal transaksi',
                ),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _txDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null && mounted) {
                    setState(() {
                      _txDate = DateTime(
                        picked.year,
                        picked.month,
                        picked.day,
                        _txDate.hour,
                        _txDate.minute,
                      );
                    });
                    if (_submitted) _formKey.currentState?.validate();
                  }
                },
              ),
              const SizedBox(height: 10),

              // Catatan opsional
              TextFormField(
                controller: _noteCtrl,
                validator: (v) => FormValidators.optionalText(
                  v,
                  fieldName: 'Catatan',
                  maxLength: 200,
                ),
                decoration: const InputDecoration(
                  hintText: 'Tulis catatan perubahan stok (opsional)',
                  prefixIcon: Icon(Icons.edit_note_rounded, size: 20),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 14),

              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _submit,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Simpan Perubahan'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _modeTab(String label, _QuickFlowMode mode) {
    final selected = _mode == mode;
    final colorScheme = Theme.of(context).colorScheme;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () {
          setState(() => _mode = mode);
          if (_submitted) _formKey.currentState?.validate();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: selected ? colorScheme.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : colorScheme.onSurfaceVariant,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────── Batch Action Dialog ────────────────────────────────

enum _BatchAction { receive, issue, expiry, correct }

class _BatchActionResult {
  const _BatchActionResult({
    required this.quantity,
    required this.note,
    required this.dateInitiated,
  });

  final int quantity;
  final String note;
  final DateTime dateInitiated;
}

class _BatchActionDialog extends StatefulWidget {
  const _BatchActionDialog({
    required this.action,
    required this.batch,
    required this.unitLabel,
    required this.hideCounts,
  });

  final _BatchAction action;
  final BatchModel batch;
  final String unitLabel;
  final bool hideCounts;

  @override
  State<_BatchActionDialog> createState() => _BatchActionDialogState();
}

class _BatchActionDialogState extends State<_BatchActionDialog> {
  final _formKey = GlobalKey<FormState>();
  bool _submitted = false;
  final _qtyCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  DateTime _dateInitiated = DateTime.now();

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateInitiated,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() {
        _dateInitiated = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _dateInitiated.hour,
          _dateInitiated.minute,
        );
      });
      if (_submitted) _formKey.currentState?.validate();
    }
  }

  void _submit() {
    setState(() => _submitted = true);
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop(
      context,
      _BatchActionResult(
        quantity: int.parse(_qtyCtrl.text.trim()),
        note: _descCtrl.text.trim(),
        dateInitiated: _dateInitiated,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.action) {
      _BatchAction.receive => 'Tambah Stok Batch',
      _BatchAction.issue => 'Keluarkan Stok Batch',
      _BatchAction.expiry => 'Catat Stok Kedaluwarsa',
      _BatchAction.correct => 'Koreksi Stok (Manajer)',
    };
    final isCorrection = widget.action == _BatchAction.correct;

    return AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          autovalidateMode: _submitted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Batch: ${widget.batch.name.isEmpty ? widget.batch.id : widget.batch.name}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (!widget.hideCounts) ...[
                const SizedBox(height: 4),
                Text(
                  'Stok saat ini: ${widget.batch.count} ${widget.unitLabel}',
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _qtyCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Jumlah (${widget.unitLabel}) *',
                ),
                validator: (v) => switch (widget.action) {
                  _BatchAction.receive => FormValidators.positiveInt(
                    v,
                    fieldName: 'Jumlah',
                  ),
                  _BatchAction.issue || _BatchAction.expiry =>
                    FormValidators.stockOutInt(
                      v,
                      available: widget.batch.count,
                      hideCounts: widget.hideCounts,
                    ),
                  _BatchAction.correct => FormValidators.nonNegativeInt(
                    v,
                    fieldName: 'Jumlah stok',
                    max: FormValidators.maxStockQty,
                  ),
                },
              ),
              const SizedBox(height: 12),
              DatePickerFormField(
                value: _dateInitiated,
                labelText: 'Tanggal Transaksi',
                displayText: DateFormat('dd/MM/yyyy').format(_dateInitiated),
                icon: Icons.calendar_month_outlined,
                validator: isCorrection
                    ? null
                    : (_) => FormValidators.dateNotInFuture(
                        _dateInitiated,
                        fieldName: 'Tanggal transaksi',
                      ),
                onTap: _pickDate,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: isCorrection
                      ? 'Alasan Koreksi (wajib)'
                      : 'Catatan (opsional)',
                ),
                validator: isCorrection
                    ? (v) => FormValidators.requiredText(
                        v,
                        fieldName: 'Alasan koreksi',
                        minLength: 3,
                        maxLength: 200,
                      )
                    : (v) => FormValidators.optionalText(
                        v,
                        fieldName: 'Catatan',
                        maxLength: 200,
                      ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Simpan')),
      ],
    );
  }
}

// ─────────────────────── Batch Card ─────────────────────────────────────────

class _BatchCard extends StatelessWidget {
  const _BatchCard({
    required this.batch,
    required this.unitLabel,
    required this.hideCounts,
    required this.supplierName,
    required this.isManager,
    required this.onAction,
  });

  final BatchModel batch;
  final String unitLabel;
  final bool hideCounts;
  final String supplierName;
  final bool isManager;
  final ValueChanged<_BatchAction> onAction;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isExpired = ExpiryHelper.isExpired(batch.expiryDate, now: now);
    final isNear = ExpiryHelper.isNearExpiry(batch.expiryDate, now: now);
    final colorScheme = Theme.of(context).colorScheme;

    final Color accent;
    final Color bg;
    if (isExpired) {
      accent = AppColors.danger;
      bg = AppColors.dangerBg(context);
    } else if (isNear) {
      accent = AppColors.warning;
      bg = AppColors.warningBg(context);
    } else {
      accent = AppColors.safe;
      bg = AppColors.safeBg(context);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AccentCard(
        accentColor: accent,
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        child: Row(
          children: [
            TintedIconBox(
              icon: isExpired
                  ? Icons.dangerous_outlined
                  : isNear
                  ? Icons.warning_amber_rounded
                  : Icons.inventory_2_outlined,
              color: accent,
              backgroundColor: bg,
              size: 38,
              iconSize: 19,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    batch.name.isEmpty
                        ? 'Batch ${batch.id.substring(0, batch.id.length < 6 ? batch.id.length : 6)}'
                        : batch.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Exp: ${DetailPage.formatDate(batch.expiryDate)}  •  Masuk: ${DetailPage.formatDate(batch.dateArrived)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      color: isExpired
                          ? AppColors.danger
                          : isNear
                          ? AppColors.warning
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (supplierName.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      supplierName,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: colorScheme.primary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  hideCounts ? '•••' : formatNumber(batch.count),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: colorScheme.primary,
                  ),
                ),
                Text(
                  unitLabel,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            PopupMenuButton<_BatchAction>(
              icon: const Icon(Icons.more_vert, size: 20),
              tooltip: 'Aksi Batch',
              onSelected: onAction,
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: _BatchAction.receive,
                  child: Row(
                    children: [
                      Icon(Icons.add_circle_outline, size: 18),
                      SizedBox(width: 10),
                      Text('Tambah Stok'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: _BatchAction.issue,
                  child: Row(
                    children: [
                      Icon(Icons.remove_circle_outline, size: 18),
                      SizedBox(width: 10),
                      Text('Stok Keluar'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: _BatchAction.expiry,
                  child: Row(
                    children: [
                      Icon(Icons.dangerous_outlined, size: 18),
                      SizedBox(width: 10),
                      Text('Catat Kedaluwarsa'),
                    ],
                  ),
                ),
                if (isManager)
                  const PopupMenuItem(
                    value: _BatchAction.correct,
                    child: Row(
                      children: [
                        Icon(Icons.tune, size: 18),
                        SizedBox(width: 10),
                        Text('Koreksi Batch (Manajer)'),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────── Add-Batch Bottom Sheet ──────────────────────────────

class _AddBatchSheet extends StatefulWidget {
  const _AddBatchSheet({
    required this.item,
    required this.currentUser,
    required this.stockService,
    required this.suppliers,
  });

  final ItemModel item;
  final UserModel currentUser;
  final StockService stockService;
  final List<SupplierModel> suppliers;

  @override
  State<_AddBatchSheet> createState() => _AddBatchSheetState();
}

class _AddBatchSheetState extends State<_AddBatchSheet> {
  final _formKey = GlobalKey<FormState>();
  bool _submitted = false;
  final _nameCtrl = TextEditingController();
  final _countCtrl = TextEditingController();
  final _priceCtrl = TextEditingController(text: '0');
  DateTime _dateArrived = DateTime.now();
  DateTime? _expiryDate;
  String? _supplierId;
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _countCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _submitted = true);
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_expiryDate == null) return;

    final messenger = ScaffoldMessenger.of(context);
    final count = int.parse(_countCtrl.text.trim());
    final price = _priceCtrl.text.trim().isEmpty
        ? 0
        : int.parse(_priceCtrl.text.trim());

    setState(() => _saving = true);
    try {
      final batch = BatchModel(
        id: '',
        name: _nameCtrl.text.trim(),
        expiryDate: _expiryDate!,
        dateArrived: _dateArrived,
        count: count,
        supplierId: _supplierId ?? '',
        totalPurchasePrice: price,
      );
      await widget.stockService.createBatchWithStock(
        itemId: widget.item.id,
        batch: batch,
        actorUid: widget.currentUser.uid,
        dateInitiated: _dateArrived,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Gagal menyimpan batch: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM/yyyy');

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          autovalidateMode: _submitted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tambah Batch – ${widget.item.name}',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama Batch (opsional)',
                ),
                validator: (v) => FormValidators.optionalText(
                  v,
                  fieldName: 'Nama batch',
                  maxLength: 60,
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: widget.suppliers.any((s) => s.id == _supplierId)
                    ? _supplierId
                    : null,
                isExpanded: true,
                hint: Text(
                  widget.suppliers.isEmpty
                      ? 'Belum ada pemasok terdaftar'
                      : 'Pilih pemasok',
                  overflow: TextOverflow.ellipsis,
                ),
                decoration: const InputDecoration(labelText: 'Pemasok *'),
                validator: (v) => FormValidators.requiredSupplier(
                  v,
                  hasSuppliers: widget.suppliers.isNotEmpty,
                ),
                items: widget.suppliers
                    .map(
                      (s) => DropdownMenuItem(
                        value: s.id,
                        child: Text(
                          s.name.isEmpty ? s.id : s.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: widget.suppliers.isEmpty
                    ? null
                    : (v) => setState(() => _supplierId = v),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _countCtrl,
                      keyboardType: TextInputType.number,
                      validator: (v) =>
                          FormValidators.positiveInt(v, fieldName: 'Jumlah'),
                      decoration: InputDecoration(
                        labelText: 'Jumlah *',
                        hintText: '0',
                        suffixText: widget.item.unit,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _priceCtrl,
                      keyboardType: TextInputType.number,
                      validator: (v) => FormValidators.nonNegativeInt(
                        v,
                        fieldName: 'Harga total',
                        allowEmptyAsZero: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Harga Total (Rp)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: DatePickerFormField(
                      value: _dateArrived,
                      labelText: 'Tanggal Masuk',
                      displayText: fmt.format(_dateArrived),
                      icon: Icons.login,
                      validator: (_) => FormValidators.dateNotInFuture(
                        _dateArrived,
                        fieldName: 'Tanggal masuk',
                      ),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _dateArrived,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null && mounted) {
                          setState(() {
                            _dateArrived = DateTime(
                              picked.year,
                              picked.month,
                              picked.day,
                              _dateArrived.hour,
                              _dateArrived.minute,
                            );
                          });
                          if (_submitted) _formKey.currentState?.validate();
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DatePickerFormField(
                      value: _expiryDate,
                      labelText: 'Kedaluwarsa *',
                      displayText: _expiryDate == null
                          ? 'Pilih tanggal'
                          : fmt.format(_expiryDate!),
                      isPlaceholder: _expiryDate == null,
                      icon: Icons.calendar_month_outlined,
                      validator: (_) => FormValidators.expiryDate(
                        _expiryDate,
                        dateArrived: _dateArrived,
                      ),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate:
                              _expiryDate ??
                              DateTime.now().add(const Duration(days: 365)),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null && mounted) {
                          setState(() => _expiryDate = picked);
                          if (_submitted) _formKey.currentState?.validate();
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Simpan Batch'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
