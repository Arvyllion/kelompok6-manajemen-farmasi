import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pharmadex/models/history_model.dart';
import 'package:pharmadex/models/item_flow_model.dart';
import 'package:pharmadex/models/supplier_model.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/services/history_service.dart';
import 'package:pharmadex/services/supplier_service.dart';

/// Laporan – bottom-left col 2 of rough_sketches.png
/// Realtime streams for stock flow history (per month in range) and suppliers.
class ReportPage extends StatefulWidget {
  const ReportPage({super.key, required this.currentUser});

  final UserModel currentUser;

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  final _historyService = HistoryService();
  final _supplierService = SupplierService();

  DateTime _from = DateTime.now().subtract(const Duration(days: 90));
  DateTime _to = DateTime.now();
  _SortOrder _sortOrder = _SortOrder.descending;

  final Map<String, StreamSubscription<List<HistoryModel>>> _flowSubs = {};
  final Map<String, List<HistoryModel>> _flowsBySet = {};
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _resubscribeHistory();
  }

  @override
  void dispose() {
    for (final sub in _flowSubs.values) {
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

    all.sort(
      (a, b) => _sortOrder == _SortOrder.descending
          ? b.flow.dateInitiated.compareTo(a.flow.dateInitiated)
          : a.flow.dateInitiated.compareTo(b.flow.dateInitiated),
    );
    return all;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final flows = _filteredSortedFlows();

    return Column(
      children: [
        // ── Filter & sort bar ──────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.date_range, size: 16),
                  label: Text(
                    '${DateFormat('dd MMM yy').format(_from)} – '
                    '${DateFormat('dd MMM yy').format(_to)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  onPressed: () async {
                    final range = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                      initialDateRange: DateTimeRange(start: _from, end: _to),
                    );
                    if (range != null) {
                      _from = range.start;
                      _to = range.end;
                      _resubscribeHistory();
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                icon: Icon(
                  _sortOrder == _SortOrder.descending
                      ? Icons.arrow_downward
                      : Icons.arrow_upward,
                  size: 18,
                ),
                tooltip: 'Urutan',
                onPressed: () => setState(() {
                  _sortOrder = _sortOrder == _SortOrder.descending
                      ? _SortOrder.ascending
                      : _SortOrder.descending;
                }),
              ),
            ],
          ),
        ),

        // ── Charts & data (realtime) ───────────────────────────────────
        Expanded(
          child: _loading && flows.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(child: Text('Gagal memuat laporan: $_error'))
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    // ── Line chart: Stock flow over time ─────────────────
                    const _SectionHeader(title: 'Aliran Stok'),
                    const SizedBox(height: 8),
                    _StockFlowChart(flows: flows),

                    const SizedBox(height: 20),

                    // ── Pie chart: Supplier ranking (realtime) ───────────
                    const _SectionHeader(title: 'Peringkat Pemasok'),
                    const SizedBox(height: 8),
                    StreamBuilder<List<SupplierModel>>(
                      stream: _supplierService.watchSuppliers(),
                      builder: (ctx, supSnap) {
                        return _SupplierPieChart(
                          flows: flows,
                          suppliers: supSnap.data ?? [],
                        );
                      },
                    ),

                    const SizedBox(height: 20),

                    // ── Recent flow list ──────────────────────────────────
                    const _SectionHeader(title: 'Riwayat Transaksi'),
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
}

enum _SortOrder { ascending, descending }

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => Text(
    title,
    style: Theme.of(
      context,
    ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
  );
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
      return Card(
        child: SizedBox(
          height: 180,
          child: Center(
            child: Text(
              'Belum ada data aliran stok.',
              style: TextStyle(color: colorScheme.onSurfaceVariant),
            ),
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

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 16, 12),
        child: Column(
          children: [
            SizedBox(
              height: 180,
              child: LineChart(
                LineChartData(
                  gridData: FlGridData(
                    drawHorizontalLine: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: colorScheme.outline.withValues(alpha: 0.3),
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
                        reservedSize: 24,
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
                        reservedSize: 32,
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
                        color: colorScheme.primary.withValues(alpha: 0.1),
                      ),
                    ),
                    LineChartBarData(
                      spots: outSpots,
                      isCurved: true,
                      color: Colors.red,
                      barWidth: 2.5,
                      dotData: const FlDotData(show: false),
                      dashArray: [4, 4],
                      belowBarData: BarAreaData(
                        show: true,
                        color: Colors.red.withValues(alpha: 0.08),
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
                _Legend(color: colorScheme.primary, label: 'Masuk'),
                const SizedBox(width: 20),
                const _Legend(color: Colors.red, label: 'Keluar/Exp.'),
              ],
            ),
          ],
        ),
      ),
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
        child: SizedBox(
          height: 160,
          child: Center(
            child: Text(
              'Belum ada data pemasok.',
              style: TextStyle(color: colorScheme.onSurfaceVariant),
            ),
          ),
        ),
      );
    }

    final palette = [
      colorScheme.primary,
      Colors.orange,
      Colors.teal,
      Colors.purple,
      Colors.green,
      Colors.pink,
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
        radius: isTouched ? 68 : 56,
        title: '${((e.value / grandTotal) * 100).toStringAsFixed(1)}%',
        titleStyle: TextStyle(
          fontSize: isTouched ? 13 : 11,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      );
    }).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            SizedBox(
              height: 180,
              child: PieChart(
                PieChartData(
                  sections: sections,
                  centerSpaceRadius: 36,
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
                  label: '${supplierName(e.key)} (${e.value})',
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
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 4),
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

    final (IconData icon, Color color) = switch (flow.flowType) {
      FlowType.incoming => (Icons.add_circle_outline, Colors.green),
      FlowType.outgoing => (Icons.remove_circle_outline, Colors.red),
      FlowType.expiry => (Icons.dangerous_outlined, Colors.orange),
      FlowType.modification => (Icons.edit_outlined, colorScheme.primary),
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        dense: true,
        leading: Icon(icon, color: color, size: 20),
        title: Text(
          flow.desc.isEmpty ? flow.flowType.label : flow.desc,
          style: const TextStyle(fontSize: 13),
        ),
        subtitle: Text(
          DateFormat('dd/MM/yyyy HH:mm').format(flow.dateInitiated),
          style: const TextStyle(fontSize: 11),
        ),
        trailing: Text(
          '${flow.flowType == FlowType.outgoing || flow.flowType == FlowType.expiry ? '-' : '+'}${flow.count}',
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}
