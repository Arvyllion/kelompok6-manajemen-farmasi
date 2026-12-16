import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pharmadex/models/batch_model.dart';
import 'package:pharmadex/models/item_model.dart';
import 'package:pharmadex/models/supplier_model.dart';
import 'package:pharmadex/services/batch_service.dart';
import 'package:pharmadex/services/item_service.dart';
import 'package:pharmadex/theme/app_colors.dart';
import 'package:pharmadex/widgets/design_components.dart';

/// Detail Pemasok – terinspirasi langsung dari frame "Detail Supplier" di Figma.
/// Menampilkan informasi pemasok dari Firestore dan riwayat pembelian batch secara realtime.
class SupplierDetailPage extends StatefulWidget {
  const SupplierDetailPage({
    super.key,
    required this.supplier,
    this.itemService,
    this.batchService,
    this.showFinancials = true,
  });

  final SupplierModel supplier;
  final ItemService? itemService;
  final BatchService? batchService;
  final bool showFinancials;

  @override
  State<SupplierDetailPage> createState() => _SupplierDetailPageState();
}

class _SupplierDetailPageState extends State<SupplierDetailPage> {
  late final ItemService _itemService = widget.itemService ?? ItemService();
  late final BatchService _batchService = widget.batchService ?? BatchService();

  StreamSubscription<List<ItemModel>>? _itemSub;
  final Map<String, StreamSubscription<List<BatchModel>>> _batchSubs = {};
  final Map<String, ItemModel> _itemsById = {};
  final Map<String, List<BatchModel>> _batchesByItem = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _itemSub = _itemService.watchItems().listen(_onItemsChanged);
  }

  void _onItemsChanged(List<ItemModel> items) {
    final activeIds = items.map((i) => i.id).toSet();
    final removed = _batchSubs.keys
        .where((id) => !activeIds.contains(id))
        .toList();
    for (final id in removed) {
      _batchSubs.remove(id)?.cancel();
      _batchesByItem.remove(id);
      _itemsById.remove(id);
    }

    for (final item in items) {
      _itemsById[item.id] = item;
      if (_batchSubs.containsKey(item.id)) continue;
      _batchSubs[item.id] = _batchService
          .watchBatches(item.id, includeZeroCount: true)
          .listen((batches) {
            if (!mounted) return;
            setState(() {
              _batchesByItem[item.id] = batches;
              _loading = false;
            });
          });
    }

    if (mounted) {
      setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _itemSub?.cancel();
    for (final sub in _batchSubs.values) {
      sub.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final s = widget.supplier;

    final purchases = <_SupplierPurchase>[];
    int totalSpent = 0;
    for (final entry in _batchesByItem.entries) {
      final item = _itemsById[entry.key];
      for (final b in entry.value) {
        if (b.supplierId != s.id) continue;
        totalSpent += b.totalPurchasePrice;
        purchases.add(_SupplierPurchase(item: item, batch: b));
      }
    }
    purchases.sort(
      (a, b) => b.batch.dateArrived.compareTo(a.batch.dateArrived),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Detail Pemasok')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          // ── Hero Supplier Profile Card (matching 06_detail_sup.png) ──
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                children: [
                  TintedIconBox(
                    icon: Icons.local_shipping_rounded,
                    color: colorScheme.primary,
                    backgroundColor: AppColors.softBlueBg(context),
                    size: 64,
                    iconSize: 32,
                    radius: 18,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    s.name.isEmpty ? '(Tanpa Nama)' : s.name,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (s.type.isNotEmpty || s.location.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (s.type.isNotEmpty) s.type,
                        if (s.location.isNotEmpty) s.location,
                      ].join(' • '),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      if (widget.showFinancials) ...[
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.softBlueBg(context),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  'Total Pembelian',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  formatRupiah(totalSpent),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                    color: colorScheme.primary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.safeBg(context),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            children: [
                              Text(
                                'Batch Dipasok',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${purchases.length} Batch',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                  color: AppColors.safeFg(context),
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
          ),

          const SizedBox(height: 14),

          // ── Informasi Pemasok Card (matching 06_detail_sup.png) ──────
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Informasi Pemasok',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _infoRow(
                    context,
                    icon: Icons.business_outlined,
                    label: 'Jenis',
                    value: s.type.isEmpty ? '-' : s.type,
                  ),
                  const SizedBox(height: 12),
                  _infoRow(
                    context,
                    icon: Icons.location_on_outlined,
                    label: 'Lokasi / Alamat',
                    value: s.location.isEmpty ? '-' : s.location,
                  ),
                  const SizedBox(height: 12),
                  _infoRow(
                    context,
                    icon: Icons.notes_rounded,
                    label: 'Deskripsi',
                    value: s.desc.isEmpty ? '-' : s.desc,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // ── Riwayat Pembelian Terakhir (matching 06_detail_sup.png) ──
          Text(
            'Riwayat Pembelian Terakhir',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),

          if (_loading && purchases.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (purchases.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: Text(
                    'Belum ada riwayat pembelian dari pemasok ini.',
                    style: TextStyle(color: colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
            )
          else
            ...purchases.take(25).map((p) {
              final itemName = (p.item?.name.isNotEmpty ?? false)
                  ? p.item!.name
                  : 'Obat';
              final batchName = p.batch.name.isEmpty
                  ? ''
                  : ' • Batch ${p.batch.name}';
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    leading: TintedIconBox(
                      icon: Icons.receipt_long_rounded,
                      color: colorScheme.primary,
                      backgroundColor: AppColors.softBlueBg(context),
                      size: 40,
                      iconSize: 20,
                    ),
                    title: Text(
                      widget.showFinancials
                          ? formatRupiah(p.batch.totalPurchasePrice)
                          : '$itemName$batchName',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    subtitle: Text(
                      widget.showFinancials
                          ? '${DateFormat('dd MMM yyyy').format(p.batch.dateArrived)} • $itemName$batchName'
                          : 'Diterima ${DateFormat('dd MMM yyyy').format(p.batch.dateArrived)}',
                      style: const TextStyle(fontSize: 12),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: StatusBadge(
                      label: 'Selesai',
                      foregroundColor: AppColors.safeFg(context),
                      backgroundColor: AppColors.safeBg(context),
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _infoRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TintedIconBox(
          icon: icon,
          color: colorScheme.primary,
          backgroundColor: AppColors.softBlueBg(context),
          size: 36,
          iconSize: 18,
          radius: 10,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SupplierPurchase {
  const _SupplierPurchase({required this.item, required this.batch});

  final ItemModel? item;
  final BatchModel batch;
}
