import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pharmadex/models/batch_model.dart';
import 'package:pharmadex/models/history_model.dart';
import 'package:pharmadex/models/item_flow_model.dart';
import 'package:pharmadex/models/item_model.dart';
import 'package:pharmadex/models/supplier_model.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/services/batch_service.dart';
import 'package:pharmadex/services/history_service.dart';
import 'package:pharmadex/services/item_service.dart';
import 'package:pharmadex/services/supplier_service.dart';
import 'package:pharmadex/theme/app_colors.dart';
import 'package:pharmadex/widgets/design_components.dart';
import 'package:pharmadex/widgets/sort_bar.dart';

enum _PeriodPreset { week, month, quarter, custom }

enum _FlowSortBy { date, count, type }

/// Laporan – terinspirasi langsung dari frame "Pharmadex Laporan" di Best Design.
/// Menampilkan tren aliran stok, nilai persediaan, donut status stok, peringkat pemasok,
/// dan riwayat transaksi realtime dengan 2-selektor sorting.
class ReportPage extends StatefulWidget {
  const ReportPage({super.key, required this.currentUser});

  final UserModel currentUser;

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  final _historyService = HistoryService();
  final _supplierService = SupplierService();
  final _itemService = ItemService();
  final _batchService = BatchService();

  _PeriodPreset _preset = _PeriodPreset.month;
  DateTime _from = DateTime.now().subtract(const Duration(days: 30));
  DateTime _to = DateTime.now();

  _FlowSortBy _sortBy = _FlowSortBy.date;
  bool _ascending = false;

  final Map<String, StreamSubscription<List<HistoryModel>>> _flowSubs = {};
  final Map<String, List<HistoryModel>> _flowsBySet = {};
  StreamSubscription<List<ItemModel>>? _itemSub;
  final Map<String, StreamSubscription<List<BatchModel>>> _batchSubs = {};
  final Map<String, List<BatchModel>> _batchesByItem = {};
  List<ItemModel> _items = const [];

  late final Stream<List<SupplierModel>> _suppliersStream = _supplierService
      .watchSuppliers();

  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _resubscribeHistory();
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
      _batchSubs[item.id] = _batchService.watchBatches(item.id).listen((
        batches,
      ) {
        if (!mounted) return;
        setState(() => _batchesByItem[item.id] = batches);
      });
    }
    if (mounted) setState(() => _items = items);
  }

  @override
  void dispose() {
    for (final sub in _flowSubs.values) {
      sub.cancel();
    }
    _itemSub?.cancel();
    for (final sub in _batchSubs.values) {
      sub.cancel();
    }
    super.dispose();
  }

  List<String> _buildSetIds(DateTime from, DateTime to) {
    final sets = <String>{};
    var cursor = DateTime(from.year, from.month, 1);
    final end = DateTime(to.year, to.month, 1);
    while (!cursor.isAfter(end)) {
      sets.add(HistoryModel.monthlySetId(cursor));
      cursor = DateTime(cursor.year, cursor.month + 1, 1);
    }
    return sets.toList();
  }

  void _resubscribeHistory() {
    for (final sub in _flowSubs.values) {
      sub.cancel();
    }
    _flowSubs.clear();
    _flowsBySet.clear();

    final setIds = _buildSetIds(_from, _to);
    if (setIds.isEmpty) {
      setState(() {
        _loading = false;
        _error = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    final received = <String>{};
    for (final setId in setIds) {
      _flowSubs[setId] = _historyService.watchFlows(setId).listen(
        (flows) {
          if (!mounted) return;
          received.add(setId);
          setState(() {
            _flowsBySet[setId] = flows;
            if (received.length >= setIds.length) {
              _loading = false;
            }
          });
        },
        onError: (Object err) {
          if (!mounted) return;
          setState(() {
            _error = err;
            _loading = false;
          });
        },
      );
    }
  }

  Future<void> _selectPreset(_PeriodPreset preset) async {
    final now = DateTime.now();
    if (preset == _PeriodPreset.custom) {
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: now,
        initialDateRange: DateTimeRange(start: _from, end: _to),
      );
      if (range == null || !mounted) return;
      _preset = _PeriodPreset.custom;
      _from = range.start;
      _to = range.end;
      _resubscribeHistory();
      return;
    }

    _preset = preset;
    _to = now;
    _from = switch (preset) {
      _PeriodPreset.week => now.subtract(const Duration(days: 7)),
      _PeriodPreset.month => now.subtract(const Duration(days: 30)),
      _PeriodPreset.quarter => now.subtract(const Duration(days: 90)),
      _PeriodPreset.custom => _from,
    };
    _resubscribeHistory();
  }

  List<HistoryModel> _filteredSortedFlows() {
    final fromStart = DateTime(_from.year, _from.month, _from.day);
    final toEnd = DateTime(_to.year, _to.month, _to.day, 23, 59, 59, 999);

    final all = <HistoryModel>[];
    for (final list in _flowsBySet.values) {
      for (final h in list) {
        final d = h.flow.dateInitiated;
        if (!d.isBefore(fromStart) && !d.isAfter(toEnd)) {
          all.add(h);
        }
      }
    }

    all.sort((a, b) {
      int cmp;
      switch (_sortBy) {
        case _FlowSortBy.date:
          cmp = a.flow.dateInitiated.compareTo(b.flow.dateInitiated);
        case _FlowSortBy.count:
          cmp = a.flow.count.compareTo(b.flow.count);
        case _FlowSortBy.type:
          cmp = a.flow.flowType.value.compareTo(b.flow.flowType.value);
      }
      return _ascending ? cmp : -cmp;
    });
    return all;
  }

  void _onExportPlaceholder(String format) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Fitur ekspor laporan ($format) akan segera hadir.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final flows = _filteredSortedFlows();

    // Hitung status stok & nilai persediaan live
    final now = DateTime.now();
    final soon = now.add(const Duration(days: 30));
    int safeSku = 0;
    int nearSku = 0;
    int expiredSku = 0;
    int lowSku = 0;
    int inventoryValue = 0;
    int periodPurchaseValue = 0;
    final fromStart = DateTime(_from.year, _from.month, _from.day);
    final toEnd = DateTime(_to.year, _to.month, _to.day, 23, 59, 59, 999);

    for (final item in _items) {
      final batches = _batchesByItem[item.id] ?? const [];
      final total = batches.fold<int>(0, (s, b) => s + b.count);
      for (final b in batches) {
        inventoryValue += b.totalPurchasePrice;
        if (!b.dateArrived.isBefore(fromStart) &&
            !b.dateArrived.isAfter(toEnd)) {
          periodPurchaseValue += b.totalPurchasePrice;
        }
      }
      final hasExp = batches.any((b) => b.expiryDate.isBefore(now));
      final hasNear = batches.any(
        (b) => !b.expiryDate.isBefore(now) && b.expiryDate.isBefore(soon),
      );
      if (hasExp) {
        expiredSku++;
      } else if (hasNear) {
        nearSku++;
      } else if (total < 10) {
        lowSku++;
      } else {
        safeSku++;
      }
    }

    return Column(
      children: [
        // ── Period Preset Bar + Quick Export Icon (matching 04_laporan.png) ─
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: colorScheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: colorScheme.outline.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    children: [
                      _periodButton('7 Hari', _PeriodPreset.week),
                      _periodButton('30 Hari', _PeriodPreset.month),
                      _periodButton('3 Bulan', _PeriodPreset.quarter),
                      _periodButton('Kustom', _PeriodPreset.custom),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: 'Ekspor Laporan',
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _onExportPlaceholder('PDF/Excel'),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: colorScheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: colorScheme.outline.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Icon(
                      Icons.file_download_outlined,
                      size: 20,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        Expanded(
          child: _loading && flows.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(child: Text('Gagal memuat laporan: $_error'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    // ── Export Laporan (PDF / Excel) placeholder card ───
                    ExportReportCard(onExportPressed: _onExportPlaceholder),
                    const SizedBox(height: 12),

                    // ── Hero Flow + Cash Flow Chart Card ────────────────
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Pembelian & Aliran Stok',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                ),
                                Text(
                                  '${DateFormat('dd MMM').format(_from)} – ${DateFormat('dd MMM').format(_to)}',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(color: colorScheme.primary),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              formatRupiah(periodPurchaseValue),
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 14),
                            _StockFlowChart(flows: flows),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // ── 2 KPI Metric Cards (matching 4_laporan.png) ─────
                    Row(
                      children: [
                        Expanded(
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TintedIconBox(
                                    icon: Icons.inventory_2_rounded,
                                    color: colorScheme.primary,
                                    backgroundColor: AppColors.softBlueBg(
                                      context,
                                    ),
                                    size: 36,
                                    iconSize: 18,
                                    radius: 10,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'Nilai Persediaan',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    formatRupiah(inventoryValue),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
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
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TintedIconBox(
                                    icon: Icons.sync_rounded,
                                    color: colorScheme.primary,
                                    backgroundColor: AppColors.softBlueBg(
                                      context,
                                    ),
                                    size: 36,
                                    iconSize: 18,
                                    radius: 10,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'Total Transaksi',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${flows.length}×',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // ── Status Stok Donut Card (matching 4_laporan.png) ─
                    _StockStatusDonutCard(
                      totalSku: _items.length,
                      safe: safeSku,
                      nearExpiry: nearSku,
                      expired: expiredSku,
                      lowStock: lowSku,
                    ),

                    const SizedBox(height: 12),

                    // ── Peringkat Pemasok Card (realtime) ───────────────
                    StreamBuilder<List<SupplierModel>>(
                      stream: _suppliersStream,
                      builder: (ctx, supSnap) {
                        return _SupplierPieChart(
                          flows: flows,
                          suppliers: supSnap.data ?? const [],
                        );
                      },
                    ),

                    const SizedBox(height: 20),

                    // ── Riwayat Transaksi + CategorizedSortBar ──────────
                    Text(
                      'Riwayat Transaksi',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    CategorizedSortBar<_FlowSortBy>(
                      padding: EdgeInsets.zero,
                      options: const [
                        SortOption(value: _FlowSortBy.date, label: 'Tanggal'),
                        SortOption(value: _FlowSortBy.count, label: 'Jumlah'),
                        SortOption(
                          value: _FlowSortBy.type,
                          label: 'Tipe Aliran',
                        ),
                      ],
                      selectedCategory: _sortBy,
                      ascending: _ascending,
                      onCategoryChanged: (v) => setState(() => _sortBy = v),
                      onDirectionChanged: (asc) =>
                          setState(() => _ascending = asc),
                    ),
                    const SizedBox(height: 8),

                    if (flows.isEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            children: [
                              Icon(
                                Icons.history,
                                size: 40,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(height: 8),
                              const Text('Belum ada data riwayat.'),
                            ],
                          ),
                        ),
                      )
                    else
                      ...flows.take(50).map((h) => _FlowTile(flow: h.flow)),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _periodButton(String label, _PeriodPreset preset) {
    final selected = _preset == preset;
    final colorScheme = Theme.of(context).colorScheme;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _selectPreset(preset),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? colorScheme.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────── Stock Status Donut Card ────────────────────────────

class _StockStatusDonutCard extends StatelessWidget {
  const _StockStatusDonutCard({
    required this.totalSku,
    required this.safe,
    required this.nearExpiry,
    required this.expired,
    required this.lowStock,
  });

  final int totalSku;
  final int safe;
  final int nearExpiry;
  final int expired;
  final int lowStock;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final safePct = totalSku == 0 ? 0 : ((safe / totalSku) * 100).round();

    final sections = <PieChartSectionData>[
      if (safe > 0)
        PieChartSectionData(
          value: safe.toDouble(),
          color: AppColors.safe,
          radius: 16,
          showTitle: false,
        ),
      if (nearExpiry > 0)
        PieChartSectionData(
          value: nearExpiry.toDouble(),
          color: AppColors.warning,
          radius: 16,
          showTitle: false,
        ),
      if (expired > 0)
        PieChartSectionData(
          value: expired.toDouble(),
          color: AppColors.danger,
          radius: 16,
          showTitle: false,
        ),
      if (lowStock > 0)
        PieChartSectionData(
          value: lowStock.toDouble(),
          color: const Color(0xFFF97316),
          radius: 16,
          showTitle: false,
        ),
      if (totalSku == 0)
        PieChartSectionData(
          value: 1,
          color: colorScheme.outline.withValues(alpha: 0.4),
          radius: 16,
          showTitle: false,
        ),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Status Stok',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  '$totalSku SKU',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                SizedBox(
                  width: 120,
                  height: 120,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      PieChart(
                        PieChartData(
                          sections: sections,
                          centerSpaceRadius: 40,
                          sectionsSpace: 2,
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$safePct%',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                            ),
                          ),
                          Text(
                            'Aman',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    children: [
                      _statusRow(context, AppColors.safe, 'Aman', safe),
                      const SizedBox(height: 8),
                      _statusRow(
                        context,
                        AppColors.warning,
                        'Hampir Expired',
                        nearExpiry,
                      ),
                      const SizedBox(height: 8),
                      _statusRow(context, AppColors.danger, 'Expired', expired),
                      const SizedBox(height: 8),
                      _statusRow(
                        context,
                        const Color(0xFFF97316),
                        'Stok Kritis',
                        lowStock,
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
  }

  Widget _statusRow(BuildContext context, Color dot, String label, int count) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text(
          '$count',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ],
    );
  }
}

// ─────────────────────── Stock Flow Line Chart ───────────────────────────────

class _StockFlowChart extends StatelessWidget {
  const _StockFlowChart({required this.flows});
  final List<HistoryModel> flows;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final Map<DateTime, int> incoming = {};
    final Map<DateTime, int> outgoing = {};

    for (final h in flows) {
      final d = DateTime(
        h.flow.dateInitiated.year,
        h.flow.dateInitiated.month,
        h.flow.dateInitiated.day,
      );
      if (h.flow.flowType == FlowType.incoming) {
        incoming[d] = (incoming[d] ?? 0) + h.flow.count;
      } else if (h.flow.flowType == FlowType.outgoing ||
          h.flow.flowType == FlowType.expiry) {
        outgoing[d] = (outgoing[d] ?? 0) + h.flow.count;
      }
    }

    final allDays = {...incoming.keys, ...outgoing.keys}.toList()..sort();

    if (allDays.isEmpty) {
      return SizedBox(
        height: 150,
        child: Center(
          child: Text(
            'Belum ada data aliran stok pada periode ini.',
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }

    final inSpots = <FlSpot>[];
    final outSpots = <FlSpot>[];
    for (int i = 0; i < allDays.length; i++) {
      final d = allDays[i];
      inSpots.add(FlSpot(i.toDouble(), (incoming[d] ?? 0).toDouble()));
      outSpots.add(FlSpot(i.toDouble(), (outgoing[d] ?? 0).toDouble()));
    }

    return Column(
      children: [
        SizedBox(
          height: 170,
          child: LineChart(
            LineChartData(
              gridData: FlGridData(
                drawHorizontalLine: true,
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: colorScheme.outline.withValues(alpha: 0.35),
                  strokeWidth: 1,
                ),
              ),
              titlesData: FlTitlesData(
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 22,
                    interval: allDays.length <= 7
                        ? 1
                        : (allDays.length / 5).ceilToDouble(),
                    getTitlesWidget: (val, meta) {
                      final idx = val.toInt();
                      if (idx < 0 || idx >= allDays.length) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          DateFormat('dd/MM').format(allDays[idx]),
                          style: const TextStyle(fontSize: 9),
                        ),
                      );
                    },
                  ),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 30,
                    getTitlesWidget: (val, _) => Text(
                      '${val.toInt()}',
                      style: const TextStyle(fontSize: 9),
                    ),
                  ),
                ),
              ),
              borderData: FlBorderData(show: false),
              lineBarsData: [
                LineChartBarData(
                  spots: inSpots,
                  isCurved: true,
                  color: colorScheme.primary,
                  barWidth: 2.5,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(
                    show: true,
                    color: colorScheme.primary.withValues(alpha: 0.12),
                  ),
                ),
                LineChartBarData(
                  spots: outSpots,
                  isCurved: true,
                  color: AppColors.danger,
                  barWidth: 2.5,
                  dotData: const FlDotData(show: false),
                  dashArray: [4, 4],
                  belowBarData: BarAreaData(
                    show: true,
                    color: AppColors.danger.withValues(alpha: 0.08),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _Legend(color: colorScheme.primary, label: 'Stok Masuk'),
            const SizedBox(width: 20),
            const _Legend(color: AppColors.danger, label: 'Keluar / Exp.'),
          ],
        ),
      ],
    );
  }
}

// ─────────────────────── Supplier Pie Chart ──────────────────────────────────

class _SupplierPieChart extends StatefulWidget {
  const _SupplierPieChart({required this.flows, required this.suppliers});
  final List<HistoryModel> flows;
  final List<SupplierModel> suppliers;

  @override
  State<_SupplierPieChart> createState() => _SupplierPieChartState();
}

class _SupplierPieChartState extends State<_SupplierPieChart> {
  int _touchedIndex = -1;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final Map<String, int> totals = {};
    for (final h in widget.flows) {
      if (h.flow.flowType != FlowType.incoming) continue;
      final id = h.flow.referenceId;
      if (id.isEmpty) continue;
      totals[id] = (totals[id] ?? 0) + h.flow.count;
    }

    if (totals.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Peringkat Pemasok',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 24),
              Center(
                child: Text(
                  'Belum ada data pemasok pada periode ini.',
                  style: TextStyle(color: colorScheme.onSurfaceVariant),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      );
    }

    final palette = [
      colorScheme.primary,
      AppColors.safe,
      AppColors.warning,
      Colors.purple,
      Colors.teal,
      AppColors.danger,
    ];

    final entries = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final grandTotal = entries.fold<int>(0, (s, e) => s + e.value);

    String supplierName(String id) {
      for (final s in widget.suppliers) {
        if (s.id == id) return s.name;
      }
      return id.length > 8 ? '${id.substring(0, 8)}…' : id;
    }

    final sections = entries.asMap().entries.map((entry) {
      final i = entry.key;
      final e = entry.value;
      final isTouched = i == _touchedIndex;
      return PieChartSectionData(
        value: e.value.toDouble(),
        color: palette[i % palette.length],
        radius: isTouched ? 64 : 52,
        title: '${((e.value / grandTotal) * 100).toStringAsFixed(0)}%',
        titleStyle: TextStyle(
          fontSize: isTouched ? 12 : 10,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      );
    }).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Peringkat Pemasok',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 165,
              child: PieChart(
                PieChartData(
                  sections: sections,
                  centerSpaceRadius: 34,
                  sectionsSpace: 2,
                  pieTouchData: PieTouchData(
                    touchCallback: (evt, response) {
                      setState(() {
                        _touchedIndex =
                            response?.touchedSection?.touchedSectionIndex ?? -1;
                      });
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: entries.asMap().entries.map((entry) {
                final i = entry.key;
                final e = entry.value;
                return _Legend(
                  color: palette[i % palette.length],
                  label: '${supplierName(e.key)} (${formatNumber(e.value)})',
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 5),
      Text(label, style: const TextStyle(fontSize: 11)),
    ],
  );
}

// ─────────────────────── Flow Tile ───────────────────────────────────────────

class _FlowTile extends StatelessWidget {
  const _FlowTile({required this.flow});
  final ItemFlowModel flow;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final (IconData icon, Color fg, Color bg) = switch (flow.flowType) {
      FlowType.incoming => (
        Icons.arrow_downward_rounded,
        AppColors.safeFg(context),
        AppColors.safeBg(context),
      ),
      FlowType.outgoing => (
        Icons.arrow_upward_rounded,
        AppColors.dangerFg(context),
        AppColors.dangerBg(context),
      ),
      FlowType.expiry => (
        Icons.dangerous_outlined,
        AppColors.warningFg(context),
        AppColors.warningBg(context),
      ),
      FlowType.modification => (
        Icons.tune_rounded,
        colorScheme.primary,
        AppColors.softBlueBg(context),
      ),
    };

    final isDeduction =
        flow.flowType == FlowType.outgoing || flow.flowType == FlowType.expiry;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: TintedIconBox(
          icon: icon,
          color: fg,
          backgroundColor: bg,
          size: 38,
          iconSize: 18,
        ),
        title: Text(
          flow.desc.isEmpty ? flow.flowType.label : flow.desc,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${flow.flowType.label}  •  ${DateFormat('dd MMM yyyy, HH:mm').format(flow.dateInitiated)}',
          style: const TextStyle(fontSize: 11),
        ),
        trailing: Text(
          '${isDeduction ? '-' : '+'}${formatNumber(flow.count)}',
          style: TextStyle(
            color: fg,
            fontWeight: FontWeight.w800,
            fontSize: 14,
          ),
        ),
      ),
    );
  }
}
