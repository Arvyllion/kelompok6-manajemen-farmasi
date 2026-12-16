import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pharmadex/models/batch_model.dart';
import 'package:pharmadex/models/item_model.dart';
import 'package:pharmadex/models/supplier_model.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/screens/supplier_detail_page.dart';
import 'package:pharmadex/services/batch_service.dart';
import 'package:pharmadex/services/item_service.dart';
import 'package:pharmadex/services/report_export_service.dart';
import 'package:pharmadex/services/supplier_service.dart';
import 'package:pharmadex/theme/app_colors.dart';
import 'package:pharmadex/utils/expiry_helper.dart';
import 'package:pharmadex/widgets/design_components.dart';
import 'package:pharmadex/widgets/sort_bar.dart';

enum _SupplierSortBy { name, totalPurchase, lastOrder, location }

/// Daftar Pemasok – terinspirasi langsung dari frame "Daftar Supplier (PBF)" di Figma terbaru.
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
  bool _hideTotalAmount = false;
  bool _exporting = false;
  late _SupplierSortBy _sortBy = widget.currentUser.isManager
      ? _SupplierSortBy.totalPurchase
      : _SupplierSortBy.name;
  late bool _ascending = !widget.currentUser.isManager;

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

  @override
  void didUpdateWidget(covariant SupplierPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.currentUser.isManager &&
        _sortBy == _SupplierSortBy.totalPurchase) {
      _sortBy = _SupplierSortBy.name;
      _ascending = true;
    }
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

  void _openSupplierDetail(SupplierModel s) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SupplierDetailPage(
          supplier: s,
          itemService: _itemService,
          batchService: _batchService,
          showFinancials: widget.currentUser.isManager,
        ),
      ),
    );
  }

  Future<void> _exportSuppliers(
    String format,
    List<SupplierModel> suppliers,
    Map<String, _SupplierStats> statsMap,
  ) async {
    if (_exporting) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _exporting = true);
    try {
      final exportRows = suppliers.map((s) {
        final stats = statsMap[s.id] ?? const _SupplierStats();
        return SupplierExportRow(
          name: s.name.isEmpty ? '(Tanpa Nama)' : s.name,
          type: s.type,
          location: s.location,
          batchCount: stats.batchCount,
          totalPurchaseValue: stats.totalPurchase,
          avgShelfLifeDays: stats.avgShelfLifeDays,
          lastOrderDate: stats.lastOrder,
        );
      }).toList();
      final spec = ReportExportService.buildSupplierTableSpec(exportRows);
      await ReportExportService.exportAndShare(
        tables: [spec],
        format: format,
        fileBaseName: 'laporan_pemasok_pharmadex',
      );
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Gagal mengekspor laporan ($format): $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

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
          totalShelfLifeDays:
              prev.totalShelfLifeDays + ExpiryHelper.shelfLifeDays(b),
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

    final effectiveSortBy =
        (!widget.currentUser.isManager &&
            _sortBy == _SupplierSortBy.totalPurchase)
        ? _SupplierSortBy.name
        : _sortBy;

    filtered.sort((a, b) {
      final sa = statsMap[a.id] ?? const _SupplierStats();
      final sb = statsMap[b.id] ?? const _SupplierStats();
      int cmp;
      switch (effectiveSortBy) {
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

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        // ── Search bar ──────────────────────────────────────────────────
        SearchInputBar(
          hintText: 'Cari nama, jenis, atau lokasi pemasok...',
          onChanged: (v) => setState(() => _query = v.trim()),
        ),
        const SizedBox(height: 12),

        // ── Export Laporan Pemasok (Khusus Manajer) ─────────────────────
        if (widget.currentUser.isManager) ...[
          ExportReportCard(
            isExporting: _exporting,
            buttonLabelPrefix: 'Ekspor Pemasok',
            onExportPressed: (format) =>
                _exportSuppliers(format, filtered, statsMap),
          ),
          const SizedBox(height: 12),
        ],

        // ── Summary KPI Cards ───────────────────────────────────────────
        if (widget.currentUser.isManager)
          Row(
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
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => setState(
                                () => _hideTotalAmount = !_hideTotalAmount,
                              ),
                              child: Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: AppColors.softBlueBg(context),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  _hideTotalAmount
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  size: 15,
                                  color: colorScheme.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _hideTotalAmount
                              ? 'Rp ••••••••'
                              : formatRupiah(grandPurchase),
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
          )
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  TintedIconBox(
                    icon: Icons.local_shipping_outlined,
                    color: AppColors.safe,
                    backgroundColor: AppColors.safeBg(context),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PEMASOK TERDAFTAR',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_suppliers.length} Pemasok Aktif',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

        // ── 2-Selector Categorized Sort Bar ─────────────────────────────
        CategorizedSortBar<_SupplierSortBy>(
          padding: const EdgeInsets.only(top: 12, bottom: 10),
          options: [
            if (widget.currentUser.isManager)
              const SortOption(
                value: _SupplierSortBy.totalPurchase,
                label: 'Total Pembelian',
              ),
            const SortOption(
              value: _SupplierSortBy.name,
              label: 'Nama Pemasok',
            ),
            const SortOption(
              value: _SupplierSortBy.lastOrder,
              label: 'Terakhir Pesan',
            ),
            const SortOption(value: _SupplierSortBy.location, label: 'Lokasi'),
          ],
          selectedCategory: effectiveSortBy,
          ascending: _ascending,
          onCategoryChanged: (v) => setState(() => _sortBy = v),
          onDirectionChanged: (asc) => setState(() => _ascending = asc),
        ),

        // ── Supplier Cards List ─────────────────────────────────────────
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error != null)
          Center(child: Text('Gagal memuat data pemasok: $_error'))
        else if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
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
        else
          ...filtered.asMap().entries.map((entry) {
            final index = entry.key;
            final s = entry.value;
            final stats = statsMap[s.id] ?? const _SupplierStats();
            final (fg, bg) = accents[index % accents.length];

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AccentCard(
                onTap: () => _openSupplierDetail(s),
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
                            crossAxisAlignment: CrossAxisAlignment.start,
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
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'TERAKHIR PESAN',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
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
                                widget.currentUser.isManager
                                    ? 'TOTAL PEMBELIAN'
                                    : 'BATCH DIPASOK',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontSize: 10,
                                    ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                widget.currentUser.isManager
                                    ? (_hideTotalAmount
                                          ? 'Rp ••••••••'
                                          : formatRupiah(stats.totalPurchase))
                                    : '${stats.batchCount} Batch',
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
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _SupplierStats {
  const _SupplierStats({
    this.totalPurchase = 0,
    this.batchCount = 0,
    this.totalShelfLifeDays = 0,
    this.lastOrder,
  });

  final int totalPurchase;
  final int batchCount;
  final int totalShelfLifeDays;
  final DateTime? lastOrder;

  double get avgShelfLifeDays =>
      batchCount == 0 ? 0 : totalShelfLifeDays / batchCount;
}
