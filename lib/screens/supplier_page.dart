import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pharmadex/models/batch_model.dart';
import 'package:pharmadex/models/item_model.dart';
import 'package:pharmadex/models/supplier_model.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/services/batch_service.dart';
import 'package:pharmadex/services/item_service.dart';
import 'package:pharmadex/services/supplier_service.dart';
import 'package:pharmadex/theme/app_colors.dart';
import 'package:pharmadex/widgets/design_components.dart';
import 'package:pharmadex/widgets/sort_bar.dart';

enum _SupplierSortBy { name, totalPurchase, lastOrder, location }

/// Daftar Pemasok – terinspirasi langsung dari frame "Daftar Supplier (PBF)" di Best Design.
class SupplierPage extends StatefulWidget {
  const SupplierPage({super.key, required this.currentUser});

  final UserModel currentUser;

  @override
  State<SupplierPage> createState() => _SupplierPageState();
}

class _SupplierPageState extends State<SupplierPage> {
  final _supplierService = SupplierService();
  final _itemService = ItemService();
  final _batchService = BatchService();

  StreamSubscription<List<SupplierModel>>? _supSub;
  StreamSubscription<List<ItemModel>>? _itemSub;
  final Map<String, StreamSubscription<List<BatchModel>>> _batchSubs = {};
  final Map<String, List<BatchModel>> _batchesByItem = {};

  List<SupplierModel> _suppliers = const [];
  bool _loading = true;
  Object? _error;

  String _query = '';
  _SupplierSortBy _sortBy = _SupplierSortBy.totalPurchase;
  bool _ascending = false;

  @override
  void initState() {
    super.initState();
    _supSub = _supplierService.watchSuppliers().listen(
      (list) {
        if (!mounted) return;
        setState(() {
          _suppliers = list;
          _loading = false;
          _error = null;
        });
      },
      onError: (Object e) {
        if (!mounted) return;
        setState(() {
          _error = e;
          _loading = false;
        });
      },
    );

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
    }
    for (final item in items) {
      if (_batchSubs.containsKey(item.id)) continue;
      _batchSubs[item.id] = _batchService
          .watchBatches(item.id, includeZeroCount: true)
          .listen((batches) {
            if (!mounted) return;
            setState(() => _batchesByItem[item.id] = batches);
          });
    }
  }

  @override
  void dispose() {
    _supSub?.cancel();
    _itemSub?.cancel();
    for (final sub in _batchSubs.values) {
      sub.cancel();
    }
    super.dispose();
  }

  void _showSupplierDetail(
    BuildContext context,
    SupplierModel s,
    _SupplierStats stats,
  ) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.name.isEmpty ? '(Tanpa Nama)' : s.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Jenis: ${s.type.isEmpty ? '-' : s.type}'),
            const SizedBox(height: 6),
            Text('Lokasi: ${s.location.isEmpty ? '-' : s.location}'),
            const SizedBox(height: 6),
            Text('Deskripsi: ${s.desc.isEmpty ? '-' : s.desc}'),
            const SizedBox(height: 10),
            const Divider(),
            const SizedBox(height: 6),
            Text('Total Batch Dipasok: ${stats.batchCount}'),
            const SizedBox(height: 4),
            Text('Total Pembelian: ${formatRupiah(stats.totalPurchase)}'),
            const SizedBox(height: 4),
            Text(
              'Terakhir Pesan: ${stats.lastOrder == null ? '-' : DateFormat('dd MMM yyyy').format(stats.lastOrder!)}',
            ),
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

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    // Agregasi metrik per supplier dari semua batch
    final Map<String, _SupplierStats> statsMap = {};
    int grandPurchase = 0;
    for (final batches in _batchesByItem.values) {
      for (final b in batches) {
        grandPurchase += b.totalPurchasePrice;
        if (b.supplierId.isEmpty) continue;
        final prev = statsMap[b.supplierId] ?? const _SupplierStats();
        final latest =
            prev.lastOrder == null || b.dateArrived.isAfter(prev.lastOrder!)
            ? b.dateArrived
            : prev.lastOrder;
        statsMap[b.supplierId] = _SupplierStats(
          totalPurchase: prev.totalPurchase + b.totalPurchasePrice,
          batchCount: prev.batchCount + 1,
          lastOrder: latest,
        );
      }
    }

    final kw = _query.toLowerCase();
    final filtered = _suppliers.where((s) {
      if (kw.isEmpty) return true;
      return s.name.toLowerCase().contains(kw) ||
          s.type.toLowerCase().contains(kw) ||
          s.location.toLowerCase().contains(kw);
    }).toList();

    filtered.sort((a, b) {
      final sa = statsMap[a.id] ?? const _SupplierStats();
      final sb = statsMap[b.id] ?? const _SupplierStats();
      int cmp;
      switch (_sortBy) {
        case _SupplierSortBy.name:
          cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case _SupplierSortBy.totalPurchase:
          cmp = sa.totalPurchase.compareTo(sb.totalPurchase);
        case _SupplierSortBy.lastOrder:
          final da = sa.lastOrder ?? DateTime(1970);
          final db = sb.lastOrder ?? DateTime(1970);
          cmp = da.compareTo(db);
        case _SupplierSortBy.location:
          cmp = a.location.toLowerCase().compareTo(b.location.toLowerCase());
      }
      return _ascending ? cmp : -cmp;
    });

    final accents = [
      (AppColors.warning, AppColors.warningBg(context)),
      (AppColors.danger, AppColors.dangerBg(context)),
      (AppColors.safe, AppColors.safeBg(context)),
      (AppColors.primary, AppColors.softBlueBg(context)),
    ];

    return Column(
      children: [
        // ── Search bar ──────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: SearchInputBar(
            hintText: 'Cari nama, jenis, atau lokasi pemasok...',
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
        ),

        // ── 2 Summary KPI Cards (matching 6_supplier.png) ───────────────
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'TOTAL PEMBELIAN',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                            Icon(
                              Icons.account_balance_wallet_outlined,
                              size: 16,
                              color: colorScheme.primary,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          formatRupiah(grandPurchase),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'TOTAL',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                            const Icon(
                              Icons.local_shipping_outlined,
                              size: 16,
                              color: AppColors.safe,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${_suppliers.length} Pemasok',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // ── 2-Selector Categorized Sort Bar ─────────────────────────────
        CategorizedSortBar<_SupplierSortBy>(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          options: const [
            SortOption(
              value: _SupplierSortBy.totalPurchase,
              label: 'Total Pembelian',
            ),
            SortOption(value: _SupplierSortBy.name, label: 'Nama Pemasok'),
            SortOption(
              value: _SupplierSortBy.lastOrder,
              label: 'Terakhir Pesan',
            ),
            SortOption(value: _SupplierSortBy.location, label: 'Lokasi'),
          ],
          selectedCategory: _sortBy,
          ascending: _ascending,
          onCategoryChanged: (v) => setState(() => _sortBy = v),
          onDirectionChanged: (asc) => setState(() => _ascending = asc),
        ),

        // ── Supplier Cards List ─────────────────────────────────────────
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(child: Text('Gagal memuat data pemasok: $_error'))
              : filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.local_shipping_outlined,
                        size: 56,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Belum ada data pemasok terdaftar.',
                        style: TextStyle(color: colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final s = filtered[index];
                    final stats = statsMap[s.id] ?? const _SupplierStats();
                    final (fg, bg) = accents[index % accents.length];

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                TintedIconBox(
                                  icon: Icons.local_shipping_rounded,
                                  color: fg,
                                  backgroundColor: bg,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        s.name.isEmpty ? '(Tanpa Nama)' : s.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 15,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        [
                                          if (s.type.isNotEmpty) s.type,
                                          if (s.location.isNotEmpty) s.location,
                                        ].join(' • '),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'TERAKHIR PESAN',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                              fontSize: 10,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        stats.lastOrder == null
                                            ? 'Belum ada'
                                            : DateFormat(
                                                'dd MMM yyyy',
                                              ).format(stats.lastOrder!),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        'TOTAL PEMBELIAN',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                              fontSize: 10,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        formatRupiah(stats.totalPurchase),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.tonalIcon(
                                onPressed: () =>
                                    _showSupplierDetail(context, s, stats),
                                icon: const Icon(
                                  Icons.info_outline_rounded,
                                  size: 16,
                                ),
                                label: const Text('Lihat Detail Pemasok'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _SupplierStats {
  const _SupplierStats({
    this.totalPurchase = 0,
    this.batchCount = 0,
    this.lastOrder,
  });

  final int totalPurchase;
  final int batchCount;
  final DateTime? lastOrder;
}
