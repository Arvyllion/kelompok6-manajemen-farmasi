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
import 'package:pharmadex/services/report_export_service.dart';
import 'package:pharmadex/services/supplier_service.dart';
import 'package:pharmadex/theme/app_colors.dart';
import 'package:pharmadex/utils/expiry_helper.dart';
import 'package:pharmadex/widgets/design_components.dart';
import 'package:pharmadex/widgets/sort_bar.dart';

enum _PeriodPreset { week, month, quarter, custom }

enum _MutationSortBy { itemName, incoming, outgoing, expiry, net }

enum _SupplierQualitySortBy { avgShelfLife, name, batchCount, expired }

enum _ItemQualitySortBy { status, name, avgShelfLife, expiredUnits }

enum _ProfitLossSortBy { expiredLoss, atRisk, totalModal, name, lossRatio }

enum _FlowSortBy { date, count, type }

/// Halaman Laporan dengan IndexedStack 3 sub-laporan:
/// 0. Laporan Mutasi Stok (agregat + grafik aliran + riwayat)
/// 1. Laporan Kualitas Obat & Pemasok (perbandingan masa simpan vs rata-rata, batas hampir expired 3 bulan)
/// 2. Laporan Laba / Rugi Kedaluwarsa (modal, nilai aman, risiko <=3 bulan, estimasi rugi expired)
/// Seluruh laporan dapat diekspor ke PDF maupun Excel (.xlsx) dalam bentuk tabel agregat.
class ReportPage extends StatefulWidget {
  const ReportPage({
    super.key,
    required this.currentUser,
    this.historyService,
    this.supplierService,
    this.itemService,
    this.batchService,
  });

  final UserModel currentUser;
  final HistoryService? historyService;
  final SupplierService? supplierService;
  final ItemService? itemService;
  final BatchService? batchService;

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  late final HistoryService _historyService =
      widget.historyService ?? HistoryService();
  late final SupplierService _supplierService =
      widget.supplierService ?? SupplierService();
  late final ItemService _itemService = widget.itemService ?? ItemService();
  late final BatchService _batchService = widget.batchService ?? BatchService();

  int _activeIndex = 0;
  _PeriodPreset _preset = _PeriodPreset.month;
  DateTime _from = DateTime.now().subtract(const Duration(days: 30));
  DateTime _to = DateTime.now();

  bool _exportAllSections = false;
  bool _exporting = false;

  // Sort states per sub-halaman
  _MutationSortBy _mutSort = _MutationSortBy.incoming;
  bool _mutAsc = false;
  _FlowSortBy _flowSort = _FlowSortBy.date;
  bool _flowAsc = false;

  _SupplierQualitySortBy _supQualSort = _SupplierQualitySortBy.avgShelfLife;
  bool _supQualAsc = false;
  _ItemQualitySortBy _itemQualSort = _ItemQualitySortBy.status;
  bool _itemQualAsc = false;

  _ProfitLossSortBy _plSort = _ProfitLossSortBy.expiredLoss;
  bool _plAsc = false;

  final Map<String, StreamSubscription<List<HistoryModel>>> _flowSubs = {};
  final Map<String, List<HistoryModel>> _flowsBySet = {};
  StreamSubscription<List<ItemModel>>? _itemSub;
  StreamSubscription<List<SupplierModel>>? _supSub;
  final Map<String, StreamSubscription<List<BatchModel>>> _batchSubs = {};
  final Map<String, List<BatchModel>> _batchesByItem = {};

  List<ItemModel> _items = const [];
  List<SupplierModel> _suppliers = const [];
  bool _loadingFlows = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    if (!widget.currentUser.isManager) {
      _loadingFlows = false;
      return;
    }
    _resubscribeHistory();
    _itemSub = _itemService.watchItems().listen(_onItemsChanged);
    _supSub = _supplierService.watchSuppliers().listen((list) {
      if (!mounted) return;
      setState(() => _suppliers = list);
    });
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
    if (mounted) setState(() => _items = items);
  }

  @override
  void dispose() {
    for (final sub in _flowSubs.values) {
      sub.cancel();
    }
    _itemSub?.cancel();
    _supSub?.cancel();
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
        _loadingFlows = false;
        _error = null;
      });
      return;
    }

    setState(() {
      _loadingFlows = true;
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
              _loadingFlows = false;
            }
          });
        },
        onError: (Object err) {
          if (!mounted) return;
          setState(() {
            _error = err;
            _loadingFlows = false;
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

  List<HistoryModel> _filteredFlows() {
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
    return all;
  }

  ReportSection get _activeSection => ReportSection.values[_activeIndex];

  Future<void> _handleExport(
    String format,
    AggregatedReportData aggregated,
  ) async {
    if (_exporting) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _exporting = true);
    try {
      final onlySection = _exportAllSections ? null : _activeSection;
      final tables = ReportExportService.buildTableSpecs(
        aggregated,
        onlySection: onlySection,
      );
      final baseName = _exportAllSections
          ? 'laporan_lengkap_pharmadex'
          : 'laporan_${_activeSection.name}_pharmadex';

      await ReportExportService.exportAndShare(
        tables: tables,
        format: format,
        fileBaseName: baseName,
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
    if (!widget.currentUser.isManager) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 48,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              Text(
                'Akses Terbatas',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Halaman Laporan hanya tersedia untuk Manajer.',
                textAlign: TextAlign.center,
                style: TextStyle(color: colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      );
    }

    final flows = _filteredFlows();
    final aggregated = ReportExportService.aggregate(
      from: _from,
      to: _to,
      items: _items,
      batchesByItem: _batchesByItem,
      flows: flows,
      suppliers: _suppliers,
    );

    return Column(
      children: [
        // ── Stacked-Index Navigation Bar (3 Sub-Laporan) ────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: colorScheme.outline.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              children: [
                _sectionTab(0, Icons.swap_vert_rounded, 'Mutasi Stok'),
                _sectionTab(1, Icons.verified_outlined, 'Kualitas'),
                _sectionTab(2, Icons.trending_down_rounded, 'Rugi Exp.'),
              ],
            ),
          ),
        ),

        // ── Period Preset Bar + Quick Export Button ─────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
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
                message: 'Ekspor cepat PDF',
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _exporting
                      ? null
                      : () => _handleExport('PDF', aggregated),
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: colorScheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: colorScheme.outline.withValues(alpha: 0.45),
                      ),
                    ),
                    child: _exporting
                        ? const Padding(
                            padding: EdgeInsets.all(11),
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            Icons.file_download_outlined,
                            size: 20,
                            color: colorScheme.primary,
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // ── IndexedStack untuk 3 Sub-Halaman Laporan ────────────────────
        Expanded(
          child: _loadingFlows && flows.isEmpty && _items.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(child: Text('Gagal memuat laporan: $_error'))
              : IndexedStack(
                  key: const ValueKey('report_indexed_stack'),
                  index: _activeIndex,
                  children: [
                    _buildStockMutationView(context, aggregated, flows),
                    _buildItemQualityView(context, aggregated),
                    _buildProfitLossView(context, aggregated),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _sectionTab(int index, IconData icon, String label) {
    final selected = _activeIndex == index;
    final colorScheme = Theme.of(context).colorScheme;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _activeIndex = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? colorScheme.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? Colors.white : colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? Colors.white
                        : colorScheme.onSurfaceVariant,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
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
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: selected ? colorScheme.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExportCard(AggregatedReportData aggregated) {
    final colorScheme = Theme.of(context).colorScheme;
    return ExportReportCard(
      isExporting: _exporting,
      buttonLabelPrefix: _exportAllSections
          ? 'Ekspor Semua 3 Laporan'
          : 'Ekspor ${_activeSection.shortLabel}',
      onExportPressed: (format) => _handleExport(format, aggregated),
      trailingToggle: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => setState(() => _exportAllSections = !_exportAllSections),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: _exportAllSections
                ? colorScheme.primary.withValues(alpha: 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: colorScheme.primary.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _exportAllSections
                    ? Icons.check_box_rounded
                    : Icons.check_box_outline_blank_rounded,
                size: 14,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 4),
              Text(
                'Semua',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // SUB-HALAMAN 0: LAPORAN MUTASI STOK
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildStockMutationView(
    BuildContext context,
    AggregatedReportData data,
    List<HistoryModel> rawFlows,
  ) {
    final colorScheme = Theme.of(context).colorScheme;

    final sortedMutations = List<StockMutationRow>.of(data.mutations);
    sortedMutations.sort((a, b) {
      final cmp = switch (_mutSort) {
        _MutationSortBy.itemName => a.itemName.toLowerCase().compareTo(
          b.itemName.toLowerCase(),
        ),
        _MutationSortBy.incoming => a.incomingCount.compareTo(b.incomingCount),
        _MutationSortBy.outgoing => a.outgoingCount.compareTo(b.outgoingCount),
        _MutationSortBy.expiry => a.expiryCount.compareTo(b.expiryCount),
        _MutationSortBy.net => a.netChange.compareTo(b.netChange),
      };
      return _mutAsc ? cmp : -cmp;
    });

    final sortedFlows = List<HistoryModel>.of(rawFlows);
    sortedFlows.sort((a, b) {
      final cmp = switch (_flowSort) {
        _FlowSortBy.date => a.flow.dateInitiated.compareTo(
          b.flow.dateInitiated,
        ),
        _FlowSortBy.count => a.flow.count.compareTo(b.flow.count),
        _FlowSortBy.type => a.flow.flowType.value.compareTo(
          b.flow.flowType.value,
        ),
      };
      return _flowAsc ? cmp : -cmp;
    });

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _buildExportCard(data),
        const SizedBox(height: 12),

        // 4 Ringkasan Mutasi KPI
        Row(
          children: [
            Expanded(
              child: _CompactKpiTile(
                label: 'Masuk',
                value: '+${formatNumber(data.totalIncoming)}',
                color: AppColors.safeFg(context),
                bg: AppColors.safeBg(context),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CompactKpiTile(
                label: 'Keluar',
                value: '-${formatNumber(data.totalOutgoing)}',
                color: AppColors.dangerFg(context),
                bg: AppColors.dangerBg(context),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CompactKpiTile(
                label: 'Rusak/Exp',
                value: '-${formatNumber(data.totalExpiryOut)}',
                color: AppColors.warningFg(context),
                bg: AppColors.warningBg(context),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CompactKpiTile(
                label: 'Koreksi',
                value: formatNumber(data.totalModifications),
                color: colorScheme.primary,
                bg: AppColors.softBlueBg(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Grafik Aliran Stok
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
                      'Tren Aliran Stok',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${DateFormat('dd MMM').format(_from)} – ${DateFormat('dd MMM').format(_to)}',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colorScheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _StockFlowChart(flows: rawFlows),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // Tabel Agregat Mutasi per Obat
        Text(
          'Tabel Agregat Mutasi per Obat',
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        CategorizedSortBar<_MutationSortBy>(
          padding: EdgeInsets.zero,
          options: const [
            SortOption(value: _MutationSortBy.incoming, label: 'Stok Masuk'),
            SortOption(value: _MutationSortBy.outgoing, label: 'Stok Keluar'),
            SortOption(value: _MutationSortBy.expiry, label: 'Rusak / Exp'),
            SortOption(value: _MutationSortBy.net, label: 'Selisih Bersih'),
            SortOption(value: _MutationSortBy.itemName, label: 'Nama Obat'),
          ],
          selectedCategory: _mutSort,
          ascending: _mutAsc,
          onCategoryChanged: (v) => setState(() => _mutSort = v),
          onDirectionChanged: (asc) => setState(() => _mutAsc = asc),
        ),
        const SizedBox(height: 8),

        if (sortedMutations.isEmpty)
          const _EmptyReportCard(
            icon: Icons.swap_vert_rounded,
            message: 'Belum ada mutasi stok pada periode ini.',
          )
        else
          Card(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 42,
                dataRowMinHeight: 42,
                dataRowMaxHeight: 54,
                columnSpacing: 16,
                columns: const [
                  DataColumn(label: Text('Obat')),
                  DataColumn(label: Text('Masuk'), numeric: true),
                  DataColumn(label: Text('Keluar'), numeric: true),
                  DataColumn(label: Text('Exp'), numeric: true),
                  DataColumn(label: Text('Modif'), numeric: true),
                  DataColumn(label: Text('Selisih'), numeric: true),
                  DataColumn(label: Text('Sumber / Pihak Terkait')),
                ],
                rows: sortedMutations.map((r) {
                  return DataRow(
                    cells: [
                      DataCell(
                        Text(
                          '${r.itemName} (${r.unit})',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      DataCell(
                        Text(
                          '+${r.incomingCount}',
                          style: TextStyle(
                            color: AppColors.safeFg(context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          '-${r.outgoingCount}',
                          style: TextStyle(color: AppColors.dangerFg(context)),
                        ),
                      ),
                      DataCell(
                        Text(
                          '-${r.expiryCount}',
                          style: TextStyle(color: AppColors.warningFg(context)),
                        ),
                      ),
                      DataCell(Text('${r.modificationCount}')),
                      DataCell(
                        Text(
                          '${r.netChange >= 0 ? '+' : ''}${r.netChange}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      DataCell(
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 180),
                          child: Text(
                            r.sourcesSummary,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),

        const SizedBox(height: 20),

        // Riwayat Transaksi Rinci
        Text(
          'Riwayat Transaksi (${sortedFlows.length})',
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        CategorizedSortBar<_FlowSortBy>(
          padding: EdgeInsets.zero,
          options: const [
            SortOption(value: _FlowSortBy.date, label: 'Tanggal'),
            SortOption(value: _FlowSortBy.count, label: 'Jumlah'),
            SortOption(value: _FlowSortBy.type, label: 'Tipe Aliran'),
          ],
          selectedCategory: _flowSort,
          ascending: _flowAsc,
          onCategoryChanged: (v) => setState(() => _flowSort = v),
          onDirectionChanged: (asc) => setState(() => _flowAsc = asc),
        ),
        const SizedBox(height: 8),
        if (sortedFlows.isEmpty)
          const _EmptyReportCard(
            icon: Icons.history,
            message: 'Belum ada transaksi pada periode ini.',
          )
        else
          ...sortedFlows.take(30).map((h) => _FlowTile(flow: h.flow)),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // SUB-HALAMAN 1: LAPORAN KUALITAS OBAT & PEMASOK
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildItemQualityView(
    BuildContext context,
    AggregatedReportData data,
  ) {
    final now = DateTime.now();
    int safeSku = 0, nearSku = 0, expSku = 0, lowSku = 0;
    for (final item in _items) {
      final active = (_batchesByItem[item.id] ?? const [])
          .where((b) => b.count > 0)
          .toList();
      final total = active.fold<int>(0, (s, b) => s + b.count);
      final hasExp = active.any(
        (b) => ExpiryHelper.isExpired(b.expiryDate, now: now),
      );
      final hasNear = active.any(
        (b) => ExpiryHelper.isNearExpiry(b.expiryDate, now: now),
      );
      if (hasExp) {
        expSku++;
      } else if (hasNear) {
        nearSku++;
      } else if (total < 10) {
        lowSku++;
      } else {
        safeSku++;
      }
    }

    final sortedSup = List<SupplierQualityRow>.of(data.supplierQualities);
    sortedSup.sort((a, b) {
      final cmp = switch (_supQualSort) {
        _SupplierQualitySortBy.avgShelfLife => a.avgShelfLifeDays.compareTo(
          b.avgShelfLifeDays,
        ),
        _SupplierQualitySortBy.name => a.supplierName.toLowerCase().compareTo(
          b.supplierName.toLowerCase(),
        ),
        _SupplierQualitySortBy.batchCount => a.batchCount.compareTo(
          b.batchCount,
        ),
        _SupplierQualitySortBy.expired => a.expiredBatches.compareTo(
          b.expiredBatches,
        ),
      };
      return _supQualAsc ? cmp : -cmp;
    });

    final sortedItems = List<ItemQualityRow>.of(data.itemQualities);
    sortedItems.sort((a, b) {
      final cmp = switch (_itemQualSort) {
        _ItemQualitySortBy.status => a.status.index.compareTo(b.status.index),
        _ItemQualitySortBy.name => a.itemName.toLowerCase().compareTo(
          b.itemName.toLowerCase(),
        ),
        _ItemQualitySortBy.avgShelfLife => a.avgShelfLifeDays.compareTo(
          b.avgShelfLifeDays,
        ),
        _ItemQualitySortBy.expiredUnits => a.expiredUnits.compareTo(
          b.expiredUnits,
        ),
      };
      return _itemQualAsc ? cmp : -cmp;
    });

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _buildExportCard(data),
        const SizedBox(height: 12),

        // Benchmark Rata-rata Masa Simpan Pemasok (sesuai catatan Jevin)
        HeroBlueCard(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Rata-rata Masa Simpan Semua Pemasok',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${data.overallAvgShelfLifeDays.round()} hari',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Batas Hampir Expired: ${ExpiryHelper.nearExpiryMonths} bulan sebelum kedaluwarsa',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.verified_rounded,
                  color: Colors.white,
                  size: 26,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Status Stok Donut
        _StockStatusDonutCard(
          totalSku: _items.length,
          safe: safeSku,
          nearExpiry: nearSku,
          expired: expSku,
          lowStock: lowSku,
        ),
        const SizedBox(height: 18),

        // Tabel Kualitas Batch Pemasok vs Rata-rata Umum
        Text(
          'Kualitas Batch per Pemasok (vs Rata-rata Umum)',
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        CategorizedSortBar<_SupplierQualitySortBy>(
          padding: EdgeInsets.zero,
          options: const [
            SortOption(
              value: _SupplierQualitySortBy.avgShelfLife,
              label: 'Rata2 Masa Simpan',
            ),
            SortOption(
              value: _SupplierQualitySortBy.name,
              label: 'Nama Pemasok',
            ),
            SortOption(
              value: _SupplierQualitySortBy.batchCount,
              label: 'Jumlah Batch',
            ),
            SortOption(
              value: _SupplierQualitySortBy.expired,
              label: 'Batch Expired',
            ),
          ],
          selectedCategory: _supQualSort,
          ascending: _supQualAsc,
          onCategoryChanged: (v) => setState(() => _supQualSort = v),
          onDirectionChanged: (asc) => setState(() => _supQualAsc = asc),
        ),
        const SizedBox(height: 8),

        if (sortedSup.isEmpty)
          const _EmptyReportCard(
            icon: Icons.local_shipping_outlined,
            message: 'Belum ada data batch pemasok untuk dibandingkan.',
          )
        else
          Card(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 42,
                dataRowMinHeight: 42,
                dataRowMaxHeight: 54,
                columnSpacing: 16,
                columns: const [
                  DataColumn(label: Text('Pemasok')),
                  DataColumn(label: Text('Batch'), numeric: true),
                  DataColumn(label: Text('Rata2 Simpan'), numeric: true),
                  DataColumn(label: Text('Vs Rata2'), numeric: true),
                  DataColumn(label: Text('Aman/Hmp/Exp')),
                  DataColumn(label: Text('Penilaian')),
                ],
                rows: sortedSup.map((r) {
                  final delta = r.deltaVsOverallDays.round();
                  final isGood = delta >= 0;
                  final badgeFg = r.ratingLabel == 'Sangat Baik'
                      ? AppColors.safeFg(context)
                      : r.ratingLabel == 'Baik'
                      ? Theme.of(context).colorScheme.primary
                      : AppColors.dangerFg(context);
                  final badgeBg = r.ratingLabel == 'Sangat Baik'
                      ? AppColors.safeBg(context)
                      : r.ratingLabel == 'Baik'
                      ? AppColors.softBlueBg(context)
                      : AppColors.dangerBg(context);

                  return DataRow(
                    cells: [
                      DataCell(
                        Text(
                          r.supplierName,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      DataCell(Text('${r.batchCount}')),
                      DataCell(Text('${r.avgShelfLifeDays.round()} hr')),
                      DataCell(
                        Text(
                          '${delta >= 0 ? '+' : ''}$delta hr',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: isGood
                                ? AppColors.safeFg(context)
                                : AppColors.dangerFg(context),
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          '${r.safeBatches} / ${r.nearExpiryBatches} / ${r.expiredBatches}',
                        ),
                      ),
                      DataCell(
                        StatusBadge(
                          label: r.ratingLabel,
                          foregroundColor: badgeFg,
                          backgroundColor: badgeBg,
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),

        const SizedBox(height: 18),

        // Tabel Kualitas Stok per Obat
        Text(
          'Tabel Kualitas Stok per Obat',
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        CategorizedSortBar<_ItemQualitySortBy>(
          padding: EdgeInsets.zero,
          options: const [
            SortOption(
              value: _ItemQualitySortBy.status,
              label: 'Status Kualitas',
            ),
            SortOption(value: _ItemQualitySortBy.name, label: 'Nama Obat'),
            SortOption(
              value: _ItemQualitySortBy.avgShelfLife,
              label: 'Masa Simpan',
            ),
            SortOption(
              value: _ItemQualitySortBy.expiredUnits,
              label: 'Unit Expired',
            ),
          ],
          selectedCategory: _itemQualSort,
          ascending: _itemQualAsc,
          onCategoryChanged: (v) => setState(() => _itemQualSort = v),
          onDirectionChanged: (asc) => setState(() => _itemQualAsc = asc),
        ),
        const SizedBox(height: 8),

        if (sortedItems.isEmpty)
          const _EmptyReportCard(
            icon: Icons.medication_outlined,
            message: 'Belum ada data obat.',
          )
        else
          Card(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 42,
                dataRowMinHeight: 42,
                dataRowMaxHeight: 54,
                columnSpacing: 16,
                columns: const [
                  DataColumn(label: Text('Obat')),
                  DataColumn(label: Text('Aman'), numeric: true),
                  DataColumn(label: Text('<=3 Bln'), numeric: true),
                  DataColumn(label: Text('Expired'), numeric: true),
                  DataColumn(label: Text('Masa Simpan'), numeric: true),
                  DataColumn(label: Text('Status')),
                ],
                rows: sortedItems.map((r) {
                  final (label, fg, bg) = switch (r.status) {
                    ExpiryStatus.safe => (
                      'Aman',
                      AppColors.safeFg(context),
                      AppColors.safeBg(context),
                    ),
                    ExpiryStatus.nearExpiry => (
                      'Hampir Exp',
                      AppColors.warningFg(context),
                      AppColors.warningBg(context),
                    ),
                    ExpiryStatus.expired => (
                      'Expired',
                      AppColors.dangerFg(context),
                      AppColors.dangerBg(context),
                    ),
                  };

                  return DataRow(
                    cells: [
                      DataCell(
                        Text(
                          r.itemName,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      DataCell(Text('${r.safeUnits} ${r.unit}')),
                      DataCell(
                        Text(
                          '${r.nearExpiryUnits}',
                          style: TextStyle(
                            color: r.nearExpiryUnits > 0
                                ? AppColors.warningFg(context)
                                : null,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          '${r.expiredUnits}',
                          style: TextStyle(
                            color: r.expiredUnits > 0
                                ? AppColors.dangerFg(context)
                                : null,
                            fontWeight: r.expiredUnits > 0
                                ? FontWeight.w700
                                : null,
                          ),
                        ),
                      ),
                      DataCell(Text('${r.avgShelfLifeDays.round()} hr')),
                      DataCell(
                        StatusBadge(
                          label: label,
                          foregroundColor: fg,
                          backgroundColor: bg,
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // SUB-HALAMAN 2: LAPORAN LABA / RUGI KEDALUWARSA
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildProfitLossView(
    BuildContext context,
    AggregatedReportData data,
  ) {
    final sorted = List<ExpiryProfitLossRow>.of(data.profitLossRows);
    sorted.sort((a, b) {
      final cmp = switch (_plSort) {
        _ProfitLossSortBy.expiredLoss => a.expiredLossValue.compareTo(
          b.expiredLossValue,
        ),
        _ProfitLossSortBy.atRisk => a.atRiskValue.compareTo(b.atRiskValue),
        _ProfitLossSortBy.totalModal => a.totalPurchaseValue.compareTo(
          b.totalPurchaseValue,
        ),
        _ProfitLossSortBy.name => a.itemName.toLowerCase().compareTo(
          b.itemName.toLowerCase(),
        ),
        _ProfitLossSortBy.lossRatio => a.lossRatioPercent.compareTo(
          b.lossRatioPercent,
        ),
      };
      return _plAsc ? cmp : -cmp;
    });

    final safePct = data.totalInvestment <= 0
        ? 0.0
        : (data.totalSafeValue / data.totalInvestment) * 100;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _buildExportCard(data),
        const SizedBox(height: 12),

        // Hero Card: Total Modal Persediaan Aktif
        HeroBlueCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Total Modal Persediaan Aktif',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                formatRupiah(data.totalInvestment),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Divider(color: Colors.white.withValues(alpha: 0.2), height: 1),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Nilai Terjaga (Aman): ${formatRupiah(data.totalSafeValue)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    '${safePct.toStringAsFixed(1)}%',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 2 Kartu Risiko & Kerugian Expired
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.dangerBg(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.danger.withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Kerugian Expired',
                      style: TextStyle(
                        color: AppColors.dangerFg(context),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatRupiah(data.totalExpiredLoss),
                      style: TextStyle(
                        color: AppColors.dangerFg(context),
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${data.overallLossRatioPercent.toStringAsFixed(1)}% dari modal',
                      style: TextStyle(
                        color: AppColors.dangerFg(
                          context,
                        ).withValues(alpha: 0.85),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.warningBg(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.warning.withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Risiko <= 3 Bulan',
                      style: TextStyle(
                        color: AppColors.warningFg(context),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatRupiah(data.totalAtRiskValue),
                      style: TextStyle(
                        color: AppColors.warningFg(context),
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Perlu prioritas FEFO',
                      style: TextStyle(
                        color: AppColors.warningFg(
                          context,
                        ).withValues(alpha: 0.85),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 18),

        // Tabel Agregat Laba/Rugi Kedaluwarsa per Obat
        Text(
          'Tabel Laba / Rugi Kedaluwarsa per Obat',
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        CategorizedSortBar<_ProfitLossSortBy>(
          padding: EdgeInsets.zero,
          options: const [
            SortOption(
              value: _ProfitLossSortBy.expiredLoss,
              label: 'Kerugian Expired',
            ),
            SortOption(
              value: _ProfitLossSortBy.atRisk,
              label: 'Risiko <=3 Bulan',
            ),
            SortOption(
              value: _ProfitLossSortBy.totalModal,
              label: 'Total Modal',
            ),
            SortOption(
              value: _ProfitLossSortBy.lossRatio,
              label: 'Persentase Rugi',
            ),
            SortOption(value: _ProfitLossSortBy.name, label: 'Nama Obat'),
          ],
          selectedCategory: _plSort,
          ascending: _plAsc,
          onCategoryChanged: (v) => setState(() => _plSort = v),
          onDirectionChanged: (asc) => setState(() => _plAsc = asc),
        ),
        const SizedBox(height: 8),

        if (sorted.isEmpty)
          const _EmptyReportCard(
            icon: Icons.account_balance_wallet_outlined,
            message: 'Belum ada data nilai persediaan obat.',
          )
        else
          Card(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 42,
                dataRowMinHeight: 42,
                dataRowMaxHeight: 54,
                columnSpacing: 16,
                columns: const [
                  DataColumn(label: Text('Obat')),
                  DataColumn(label: Text('Modal'), numeric: true),
                  DataColumn(label: Text('Aman'), numeric: true),
                  DataColumn(label: Text('Risiko <=3 Bln'), numeric: true),
                  DataColumn(label: Text('Rugi Exp'), numeric: true),
                  DataColumn(label: Text('% Rugi'), numeric: true),
                ],
                rows: sorted.map((r) {
                  return DataRow(
                    cells: [
                      DataCell(
                        Text(
                          r.itemName,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      DataCell(Text(formatRupiah(r.totalPurchaseValue))),
                      DataCell(
                        Text(
                          formatRupiah(r.safeValue),
                          style: TextStyle(color: AppColors.safeFg(context)),
                        ),
                      ),
                      DataCell(
                        Text(
                          formatRupiah(r.atRiskValue),
                          style: TextStyle(
                            color: r.atRiskValue > 0
                                ? AppColors.warningFg(context)
                                : null,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          formatRupiah(r.expiredLossValue),
                          style: TextStyle(
                            color: r.expiredLossValue > 0
                                ? AppColors.dangerFg(context)
                                : null,
                            fontWeight: r.expiredLossValue > 0
                                ? FontWeight.w700
                                : null,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          '${r.lossRatioPercent.toStringAsFixed(1)}%',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: r.lossRatioPercent > 0
                                ? AppColors.dangerFg(context)
                                : AppColors.safeFg(context),
                          ),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
      ],
    );
  }
}

// ─────────────────────── Helper Widgets ──────────────────────────────────────

class _CompactKpiTile extends StatelessWidget {
  const _CompactKpiTile({
    required this.label,
    required this.value,
    required this.color,
    required this.bg,
  });

  final String label;
  final String value;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              color: color.withValues(alpha: 0.85),
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _EmptyReportCard extends StatelessWidget {
  const _EmptyReportCard({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(icon, size: 38, color: colorScheme.onSurfaceVariant),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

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
                  'Status Kualitas Stok',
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
                  width: 116,
                  height: 116,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      PieChart(
                        PieChartData(
                          sections: sections,
                          centerSpaceRadius: 38,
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
                        'Hampir Exp (<=3 bln)',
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
        height: 140,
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
          height: 160,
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
