import 'dart:io';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pharmadex/models/batch_model.dart';
import 'package:pharmadex/models/history_model.dart';
import 'package:pharmadex/models/item_flow_model.dart';
import 'package:pharmadex/models/item_model.dart';
import 'package:pharmadex/models/supplier_model.dart';
import 'package:pharmadex/utils/expiry_helper.dart';
import 'package:pharmadex/widgets/design_components.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_xlsio/xlsio.dart' as xlsio;

/// Jenis laporan pada halaman Laporan (stacked index).
enum ReportSection {
  mutation('Mutasi Stok', 'Laporan Mutasi Stok'),
  quality('Kualitas Obat', 'Laporan Kualitas Obat & Pemasok'),
  profitLoss('Rugi Expired', 'Laporan Laba / Rugi Kedaluwarsa');

  const ReportSection(this.shortLabel, this.fullTitle);
  final String shortLabel;
  final String fullTitle;
}

/// Baris agregat Laporan Mutasi Stok per obat dalam periode tertentu.
class StockMutationRow {
  const StockMutationRow({
    required this.itemId,
    required this.itemName,
    required this.unit,
    required this.incomingCount,
    required this.outgoingCount,
    required this.expiryCount,
    required this.modificationCount,
    required this.transactionCount,
    required this.sourcesSummary,
  });

  final String itemId;
  final String itemName;
  final String unit;
  final int incomingCount;
  final int outgoingCount;
  final int expiryCount;
  final int modificationCount;
  final int transactionCount;
  final String sourcesSummary;

  int get netChange => incomingCount - outgoingCount - expiryCount;
}

/// Baris agregat kualitas batch per pemasok dibandingkan rata-rata seluruh pemasok.
class SupplierQualityRow {
  const SupplierQualityRow({
    required this.supplierId,
    required this.supplierName,
    required this.batchCount,
    required this.avgShelfLifeDays,
    required this.deltaVsOverallDays,
    required this.safeBatches,
    required this.nearExpiryBatches,
    required this.expiredBatches,
  });

  final String supplierId;
  final String supplierName;
  final int batchCount;
  final double avgShelfLifeDays;
  final double deltaVsOverallDays;
  final int safeBatches;
  final int nearExpiryBatches;
  final int expiredBatches;

  String get ratingLabel {
    if (deltaVsOverallDays >= 30) return 'Sangat Baik';
    if (deltaVsOverallDays >= -15) return 'Baik';
    return 'Perlu Evaluasi';
  }
}

/// Baris agregat kualitas stok per obat (batas hampir expired = 3 bulan).
class ItemQualityRow {
  const ItemQualityRow({
    required this.itemId,
    required this.itemName,
    required this.unit,
    required this.activeBatchCount,
    required this.safeUnits,
    required this.nearExpiryUnits,
    required this.expiredUnits,
    required this.avgShelfLifeDays,
    required this.status,
  });

  final String itemId;
  final String itemName;
  final String unit;
  final int activeBatchCount;
  final int safeUnits;
  final int nearExpiryUnits;
  final int expiredUnits;
  final double avgShelfLifeDays;
  final ExpiryStatus status;

  int get totalUnits => safeUnits + nearExpiryUnits + expiredUnits;
}

/// Baris agregat Laba / Rugi Kedaluwarsa per obat.
class ExpiryProfitLossRow {
  const ExpiryProfitLossRow({
    required this.itemId,
    required this.itemName,
    required this.unit,
    required this.totalPurchaseValue,
    required this.safeValue,
    required this.atRiskValue,
    required this.expiredLossValue,
    required this.expiredUnits,
    required this.atRiskUnits,
  });

  final String itemId;
  final String itemName;
  final String unit;
  final int totalPurchaseValue;
  final int safeValue;
  final int atRiskValue;
  final int expiredLossValue;
  final int expiredUnits;
  final int atRiskUnits;

  int get protectedValue =>
      (totalPurchaseValue - expiredLossValue).clamp(0, totalPurchaseValue);

  double get lossRatioPercent =>
      totalPurchaseValue <= 0 ? 0 : (expiredLossValue / totalPurchaseValue) * 100;
}

/// Baris agregat ringkasan pemasok untuk ekspor dari halaman Pemasok.
class SupplierExportRow {
  const SupplierExportRow({
    required this.name,
    required this.type,
    required this.location,
    required this.batchCount,
    required this.totalPurchaseValue,
    required this.avgShelfLifeDays,
    required this.lastOrderDate,
  });

  final String name;
  final String type;
  final String location;
  final int batchCount;
  final int totalPurchaseValue;
  final double avgShelfLifeDays;
  final DateTime? lastOrderDate;
}

/// Kumpulan seluruh data agregat laporan dalam satu periode.
class AggregatedReportData {
  const AggregatedReportData({
    required this.from,
    required this.to,
    required this.mutations,
    required this.supplierQualities,
    required this.itemQualities,
    required this.profitLossRows,
    required this.overallAvgShelfLifeDays,
  });

  final DateTime from;
  final DateTime to;
  final List<StockMutationRow> mutations;
  final List<SupplierQualityRow> supplierQualities;
  final List<ItemQualityRow> itemQualities;
  final List<ExpiryProfitLossRow> profitLossRows;
  final double overallAvgShelfLifeDays;

  int get totalIncoming => mutations.fold(0, (s, r) => s + r.incomingCount);
  int get totalOutgoing => mutations.fold(0, (s, r) => s + r.outgoingCount);
  int get totalExpiryOut => mutations.fold(0, (s, r) => s + r.expiryCount);
  int get totalModifications =>
      mutations.fold(0, (s, r) => s + r.modificationCount);

  int get totalInvestment =>
      profitLossRows.fold(0, (s, r) => s + r.totalPurchaseValue);
  int get totalSafeValue => profitLossRows.fold(0, (s, r) => s + r.safeValue);
  int get totalAtRiskValue =>
      profitLossRows.fold(0, (s, r) => s + r.atRiskValue);
  int get totalExpiredLoss =>
      profitLossRows.fold(0, (s, r) => s + r.expiredLossValue);
  double get overallLossRatioPercent =>
      totalInvestment <= 0 ? 0 : (totalExpiredLoss / totalInvestment) * 100;
}

/// Representasi generik satu tabel agregat untuk ekspor PDF & Excel.
class ReportTableSpec {
  const ReportTableSpec({
    required this.sheetName,
    required this.title,
    required this.subtitle,
    required this.headers,
    required this.rows,
    this.summaryRow,
    this.kpis = const [],
  });

  final String sheetName;
  final String title;
  final String subtitle;
  final List<String> headers;
  final List<List<String>> rows;
  final List<String>? summaryRow;
  final List<(String, String)> kpis;
}

class ReportExportService {
  const ReportExportService._();

  /// Menghitung seluruh tabel agregat laporan secara deterministik & murni (unit-testable).
  static AggregatedReportData aggregate({
    required DateTime from,
    required DateTime to,
    required List<ItemModel> items,
    required Map<String, List<BatchModel>> batchesByItem,
    required List<HistoryModel> flows,
    required List<SupplierModel> suppliers,
    DateTime? now,
  }) {
    final refNow = now ?? DateTime.now();
    final itemMap = {for (final i in items) i.id: i};
    final supplierMap = {for (final s in suppliers) s.id: s.name};

    // ── 1. Agregat Mutasi Stok per Item ──────────────────────────────────
    final Map<String, _MutationAcc> mutAcc = {};
    for (final h in flows) {
      final f = h.flow;
      final acc = mutAcc.putIfAbsent(f.itemId, _MutationAcc.new);
      acc.txCount++;
      switch (f.flowType) {
        case FlowType.incoming:
          acc.incoming += f.count;
          if (f.referenceId.isNotEmpty) {
            final name = supplierMap[f.referenceId] ?? f.referenceId;
            acc.sources.add(name);
          }
        case FlowType.outgoing:
          acc.outgoing += f.count;
          acc.sources.add('Pengeluaran/Staf');
        case FlowType.expiry:
          acc.expiry += f.count;
          acc.sources.add('Kedaluwarsa');
        case FlowType.modification:
          acc.modification += f.count;
          acc.sources.add('Koreksi Manajer');
      }
    }

    final mutations = mutAcc.entries.map((e) {
      final item = itemMap[e.key];
      final sources = e.value.sources.toList()..sort();
      return StockMutationRow(
        itemId: e.key,
        itemName: (item?.name.isNotEmpty ?? false) ? item!.name : e.key,
        unit: (item?.unit.isNotEmpty ?? false) ? item!.unit : 'unit',
        incomingCount: e.value.incoming,
        outgoingCount: e.value.outgoing,
        expiryCount: e.value.expiry,
        modificationCount: e.value.modification,
        transactionCount: e.value.txCount,
        sourcesSummary: sources.isEmpty ? '-' : sources.join(', '),
      );
    }).toList()
      ..sort((a, b) => b.transactionCount.compareTo(a.transactionCount));

    // ── 2. Agregat Kualitas Batch Pemasok (Shelf Life vs Rata-rata Semua) ─
    final Map<String, List<BatchModel>> batchesBySupplier = {};
    int totalShelfDays = 0;
    int totalBatchesForAvg = 0;

    for (final batches in batchesByItem.values) {
      for (final b in batches) {
        final days = ExpiryHelper.shelfLifeDays(b);
        totalShelfDays += days;
        totalBatchesForAvg++;
        final supKey = b.supplierId.isEmpty ? '_none' : b.supplierId;
        batchesBySupplier.putIfAbsent(supKey, () => []).add(b);
      }
    }

    final overallAvgDays =
        totalBatchesForAvg == 0 ? 0.0 : totalShelfDays / totalBatchesForAvg;

    final supplierQualities = <SupplierQualityRow>[];
    for (final entry in batchesBySupplier.entries) {
      final list = entry.value;
      final sumDays = list.fold<int>(
        0,
        (s, b) => s + ExpiryHelper.shelfLifeDays(b),
      );
      final avgDays = list.isEmpty ? 0.0 : sumDays / list.length;
      int safe = 0, near = 0, exp = 0;
      for (final b in list) {
        switch (ExpiryHelper.statusForDate(b.expiryDate, now: refNow)) {
          case ExpiryStatus.safe:
            safe++;
          case ExpiryStatus.nearExpiry:
            near++;
          case ExpiryStatus.expired:
            exp++;
        }
      }
      final supName = entry.key == '_none'
          ? 'Tanpa Pemasok'
          : (supplierMap[entry.key] ?? entry.key);
      supplierQualities.add(
        SupplierQualityRow(
          supplierId: entry.key,
          supplierName: supName,
          batchCount: list.length,
          avgShelfLifeDays: avgDays,
          deltaVsOverallDays: avgDays - overallAvgDays,
          safeBatches: safe,
          nearExpiryBatches: near,
          expiredBatches: exp,
        ),
      );
    }
    supplierQualities.sort(
      (a, b) => b.avgShelfLifeDays.compareTo(a.avgShelfLifeDays),
    );

    // ── 3. Agregat Kualitas & Laba/Rugi Kedaluwarsa per Item ─────────────
    final itemQualities = <ItemQualityRow>[];
    final profitLossRows = <ExpiryProfitLossRow>[];

    for (final item in items) {
      final allBatches = batchesByItem[item.id] ?? const [];
      final activeBatches = allBatches.where((b) => b.count > 0).toList();
      final unit = item.unit.isEmpty ? 'unit' : item.unit;

      int safeUnits = 0, nearUnits = 0, expUnits = 0;
      int totalPurchase = 0, safeVal = 0, riskVal = 0, expLossVal = 0;
      int shelfSum = 0;

      for (final b in allBatches) {
        shelfSum += ExpiryHelper.shelfLifeDays(b);
      }

      for (final b in activeBatches) {
        totalPurchase += b.totalPurchasePrice;
        switch (ExpiryHelper.statusForDate(b.expiryDate, now: refNow)) {
          case ExpiryStatus.safe:
            safeUnits += b.count;
            safeVal += b.totalPurchasePrice;
          case ExpiryStatus.nearExpiry:
            nearUnits += b.count;
            riskVal += b.totalPurchasePrice;
          case ExpiryStatus.expired:
            expUnits += b.count;
            expLossVal += b.totalPurchasePrice;
        }
      }

      final avgShelf =
          allBatches.isEmpty ? 0.0 : shelfSum / allBatches.length;
      final itemStatus = expUnits > 0
          ? ExpiryStatus.expired
          : nearUnits > 0
          ? ExpiryStatus.nearExpiry
          : ExpiryStatus.safe;

      itemQualities.add(
        ItemQualityRow(
          itemId: item.id,
          itemName: item.name.isEmpty ? '(Tanpa Nama)' : item.name,
          unit: unit,
          activeBatchCount: activeBatches.length,
          safeUnits: safeUnits,
          nearExpiryUnits: nearUnits,
          expiredUnits: expUnits,
          avgShelfLifeDays: avgShelf,
          status: itemStatus,
        ),
      );

      profitLossRows.add(
        ExpiryProfitLossRow(
          itemId: item.id,
          itemName: item.name.isEmpty ? '(Tanpa Nama)' : item.name,
          unit: unit,
          totalPurchaseValue: totalPurchase,
          safeValue: safeVal,
          atRiskValue: riskVal,
          expiredLossValue: expLossVal,
          expiredUnits: expUnits,
          atRiskUnits: nearUnits,
        ),
      );
    }

    profitLossRows.sort(
      (a, b) => b.expiredLossValue.compareTo(a.expiredLossValue),
    );

    return AggregatedReportData(
      from: from,
      to: to,
      mutations: mutations,
      supplierQualities: supplierQualities,
      itemQualities: itemQualities,
      profitLossRows: profitLossRows,
      overallAvgShelfLifeDays: overallAvgDays,
    );
  }

  /// Membangun spesifikasi tabel agregat untuk satu atau semua bagian laporan.
  static List<ReportTableSpec> buildTableSpecs(
    AggregatedReportData data, {
    ReportSection? onlySection,
  }) {
    final fmt = DateFormat('dd MMM yyyy');
    final period = '${fmt.format(data.from)} - ${fmt.format(data.to)}';
    final specs = <ReportTableSpec>[];

    if (onlySection == null || onlySection == ReportSection.mutation) {
      specs.add(
        ReportTableSpec(
          sheetName: 'Mutasi Stok',
          title: 'Laporan Mutasi Stok (Agregat)',
          subtitle: 'Periode: $period',
          kpis: [
            ('Total Masuk', '+${formatNumber(data.totalIncoming)}'),
            ('Total Keluar', '-${formatNumber(data.totalOutgoing)}'),
            ('Total Kedaluwarsa', '-${formatNumber(data.totalExpiryOut)}'),
            ('Koreksi Manajer', formatNumber(data.totalModifications)),
          ],
          headers: const [
            'No',
            'Nama Obat',
            'Satuan',
            'Masuk',
            'Keluar',
            'Rusak/Exp',
            'Modifikasi',
            'Selisih',
            'Sumber / Pihak Terkait',
          ],
          rows: data.mutations.asMap().entries.map((e) {
            final r = e.value;
            return [
              '${e.key + 1}',
              r.itemName,
              r.unit,
              '+${r.incomingCount}',
              '-${r.outgoingCount}',
              '-${r.expiryCount}',
              '${r.modificationCount}',
              '${r.netChange >= 0 ? '+' : ''}${r.netChange}',
              r.sourcesSummary,
            ];
          }).toList(),
          summaryRow: [
            '',
            'TOTAL (${data.mutations.length} Obat)',
            '-',
            '+${data.totalIncoming}',
            '-${data.totalOutgoing}',
            '-${data.totalExpiryOut}',
            '${data.totalModifications}',
            '${data.totalIncoming - data.totalOutgoing - data.totalExpiryOut}',
            '-',
          ],
        ),
      );
    }

    if (onlySection == null || onlySection == ReportSection.quality) {
      specs.add(
        ReportTableSpec(
          sheetName: 'Kualitas Pemasok',
          title: 'Laporan Kualitas Batch Pemasok',
          subtitle:
              'Rata-rata masa simpan semua pemasok: ${data.overallAvgShelfLifeDays.round()} hari (batas Hampir Expired: 3 bulan)',
          kpis: [
            ('Rata-rata Umum', '${data.overallAvgShelfLifeDays.round()} hari'),
            ('Jumlah Pemasok', '${data.supplierQualities.length}'),
            ('Total SKU', '${data.itemQualities.length}'),
          ],
          headers: const [
            'No',
            'Nama Pemasok',
            'Jml Batch',
            'Rata2 Masa Simpan',
            'Vs Rata2 Umum',
            'Aman',
            'Hampir Exp (<=3 bln)',
            'Expired',
            'Penilaian',
          ],
          rows: data.supplierQualities.asMap().entries.map((e) {
            final r = e.value;
            final delta = r.deltaVsOverallDays.round();
            return [
              '${e.key + 1}',
              r.supplierName,
              '${r.batchCount}',
              '${r.avgShelfLifeDays.round()} hari',
              '${delta >= 0 ? '+' : ''}$delta hari',
              '${r.safeBatches}',
              '${r.nearExpiryBatches}',
              '${r.expiredBatches}',
              r.ratingLabel,
            ];
          }).toList(),
        ),
      );

      specs.add(
        ReportTableSpec(
          sheetName: 'Kualitas Obat',
          title: 'Laporan Kualitas Stok per Obat',
          subtitle: 'Batas Hampir Expired: 3 bulan sebelum tanggal kedaluwarsa',
          headers: const [
            'No',
            'Nama Obat',
            'Batch Aktif',
            'Aman',
            'Hampir Exp (<=3 bln)',
            'Expired',
            'Total Stok',
            'Rata2 Masa Simpan',
            'Status',
          ],
          rows: data.itemQualities.asMap().entries.map((e) {
            final r = e.value;
            final status = switch (r.status) {
              ExpiryStatus.safe => 'Aman',
              ExpiryStatus.nearExpiry => 'Hampir Expired',
              ExpiryStatus.expired => 'Expired',
            };
            return [
              '${e.key + 1}',
              r.itemName,
              '${r.activeBatchCount}',
              '${r.safeUnits} ${r.unit}',
              '${r.nearExpiryUnits} ${r.unit}',
              '${r.expiredUnits} ${r.unit}',
              '${r.totalUnits} ${r.unit}',
              '${r.avgShelfLifeDays.round()} hari',
              status,
            ];
          }).toList(),
        ),
      );
    }

    if (onlySection == null || onlySection == ReportSection.profitLoss) {
      specs.add(
        ReportTableSpec(
          sheetName: 'Rugi Kedaluwarsa',
          title: 'Laporan Laba / Rugi Kedaluwarsa',
          subtitle:
              'Periode: $period (batas risiko Hampir Expired: 3 bulan sebelum kedaluwarsa)',
          kpis: [
            ('Total Modal Stok', formatRupiah(data.totalInvestment)),
            ('Nilai Aman', formatRupiah(data.totalSafeValue)),
            ('Risiko <=3 Bln', formatRupiah(data.totalAtRiskValue)),
            (
              'Kerugian Expired',
              '${formatRupiah(data.totalExpiredLoss)} (${data.overallLossRatioPercent.toStringAsFixed(1)}%)',
            ),
          ],
          headers: const [
            'No',
            'Nama Obat',
            'Total Modal (Rp)',
            'Nilai Aman (Rp)',
            'Risiko <=3 Bln (Rp)',
            'Kerugian Exp (Rp)',
            'Unit Exp',
            '% Rugi',
          ],
          rows: data.profitLossRows.asMap().entries.map((e) {
            final r = e.value;
            return [
              '${e.key + 1}',
              r.itemName,
              formatRupiah(r.totalPurchaseValue),
              formatRupiah(r.safeValue),
              formatRupiah(r.atRiskValue),
              formatRupiah(r.expiredLossValue),
              '${r.expiredUnits} ${r.unit}',
              '${r.lossRatioPercent.toStringAsFixed(1)}%',
            ];
          }).toList(),
          summaryRow: [
            '',
            'TOTAL',
            formatRupiah(data.totalInvestment),
            formatRupiah(data.totalSafeValue),
            formatRupiah(data.totalAtRiskValue),
            formatRupiah(data.totalExpiredLoss),
            '${data.profitLossRows.fold<int>(0, (s, r) => s + r.expiredUnits)}',
            '${data.overallLossRatioPercent.toStringAsFixed(1)}%',
          ],
        ),
      );
    }

    return specs;
  }

  /// Membangun spesifikasi tabel agregat Pemasok (untuk ekspor dari halaman Pemasok).
  static ReportTableSpec buildSupplierTableSpec(List<SupplierExportRow> rows) {
    final totalPurchase = rows.fold<int>(0, (s, r) => s + r.totalPurchaseValue);
    final totalBatches = rows.fold<int>(0, (s, r) => s + r.batchCount);
    final fmt = DateFormat('dd MMM yyyy');

    return ReportTableSpec(
      sheetName: 'Ringkasan Pemasok',
      title: 'Laporan Agregat Pemasok (PBF)',
      subtitle: 'Dicetak pada ${DateFormat('dd MMM yyyy HH:mm').format(DateTime.now())}',
      kpis: [
        ('Total Pemasok', '${rows.length}'),
        ('Total Batch Dipasok', '$totalBatches'),
        ('Total Pembelian', formatRupiah(totalPurchase)),
      ],
      headers: const [
        'No',
        'Nama Pemasok',
        'Jenis',
        'Lokasi',
        'Jml Batch',
        'Rata2 Masa Simpan',
        'Terakhir Pesan',
        'Total Pembelian',
      ],
      rows: rows.asMap().entries.map((e) {
        final r = e.value;
        return [
          '${e.key + 1}',
          r.name,
          r.type.isEmpty ? '-' : r.type,
          r.location.isEmpty ? '-' : r.location,
          '${r.batchCount}',
          '${r.avgShelfLifeDays.round()} hari',
          r.lastOrderDate == null ? '-' : fmt.format(r.lastOrderDate!),
          formatRupiah(r.totalPurchaseValue),
        ];
      }).toList(),
      summaryRow: [
        '',
        'TOTAL (${rows.length} Pemasok)',
        '-',
        '-',
        '$totalBatches',
        '-',
        '-',
        formatRupiah(totalPurchase),
      ],
    );
  }

  /// Menghasilkan bytes dokumen PDF (A4 Landscape, tabel agregat rapi).
  static Future<Uint8List> buildPdfBytes(List<ReportTableSpec> tables) async {
    final doc = pw.Document(title: 'Laporan Pharmadex', author: 'Pharmadex');
    final generatedAt = DateFormat('dd MMM yyyy, HH:mm').format(DateTime.now());
    const brandBlue = PdfColor.fromInt(0xFF2563EB);
    const softBlue = PdfColor.fromInt(0xFFEFF6FF);
    const zebra = PdfColor.fromInt(0xFFF8FAFC);
    const borderGray = PdfColor.fromInt(0xFFCBD5E1);
    const darkSlate = PdfColor.fromInt(0xFF0F172A);
    const mutedSlate = PdfColor.fromInt(0xFF64748B);

    for (final spec in tables) {
      final tableRows = <List<String>>[
        ...spec.rows,
        if (spec.summaryRow != null) spec.summaryRow!,
      ];

      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.all(24),
          header: (ctx) => pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 10),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: brandBlue, width: 1.5),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'PHARMADEX',
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                        color: brandBlue,
                      ),
                    ),
                    pw.Text(
                      spec.title,
                      style: pw.TextStyle(
                        fontSize: 16,
                        fontWeight: pw.FontWeight.bold,
                        color: darkSlate,
                      ),
                    ),
                    pw.Text(
                      spec.subtitle,
                      style: const pw.TextStyle(
                        fontSize: 9,
                        color: mutedSlate,
                      ),
                    ),
                  ],
                ),
                pw.Text(
                  'Dicetak: $generatedAt',
                  style: const pw.TextStyle(fontSize: 8.5, color: mutedSlate),
                ),
              ],
            ),
          ),
          footer: (ctx) => pw.Container(
            alignment: pw.Alignment.centerRight,
            margin: const pw.EdgeInsets.only(top: 8),
            child: pw.Text(
              'Halaman ${ctx.pageNumber} dari ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 8.5, color: mutedSlate),
            ),
          ),
          build: (ctx) => [
            if (spec.kpis.isNotEmpty) ...[
              pw.SizedBox(height: 12),
              pw.Row(
                children: spec.kpis.map((kpi) {
                  return pw.Expanded(
                    child: pw.Container(
                      margin: const pw.EdgeInsets.only(right: 8),
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: pw.BoxDecoration(
                        color: softBlue,
                        borderRadius: pw.BorderRadius.circular(6),
                        border: pw.Border.all(color: borderGray, width: 0.6),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            kpi.$1,
                            style: const pw.TextStyle(
                              fontSize: 8,
                              color: mutedSlate,
                            ),
                          ),
                          pw.SizedBox(height: 2),
                          pw.Text(
                            kpi.$2,
                            style: pw.TextStyle(
                              fontSize: 11,
                              fontWeight: pw.FontWeight.bold,
                              color: darkSlate,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
            pw.SizedBox(height: 12),
            if (tableRows.isEmpty)
              pw.Container(
                padding: const pw.EdgeInsets.all(20),
                alignment: pw.Alignment.center,
                child: pw.Text(
                  'Belum ada data untuk ditampilkan pada periode ini.',
                  style: const pw.TextStyle(fontSize: 10, color: mutedSlate),
                ),
              )
            else
              pw.TableHelper.fromTextArray(
                headers: spec.headers,
                data: tableRows,
                border: pw.TableBorder.all(color: borderGray, width: 0.5),
                headerStyle: pw.TextStyle(
                  fontSize: 9,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                ),
                headerDecoration: const pw.BoxDecoration(color: brandBlue),
                cellStyle: const pw.TextStyle(fontSize: 8.5, color: darkSlate),
                oddRowDecoration: const pw.BoxDecoration(color: zebra),
                cellPadding: const pw.EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 5,
                ),
              ),
          ],
        ),
      );
    }

    return doc.save();
  }

  /// Menghasilkan bytes workbook Excel (.xlsx) dengan 1 sheet per [ReportTableSpec].
  static Uint8List buildExcelBytes(List<ReportTableSpec> tables) {
    final workbook = xlsio.Workbook();
    final usedNames = <String>{};

    for (int tIdx = 0; tIdx < tables.length; tIdx++) {
      final spec = tables[tIdx];
      final sheet = tIdx == 0
          ? workbook.worksheets[0]
          : workbook.worksheets.add();

      // Nama sheet Excel maksimal 31 karakter & unik
      var safeName = spec.sheetName
          .replaceAll(RegExp(r'[:\\/?*\[\]]'), ' ')
          .trim();
      if (safeName.length > 31) safeName = safeName.substring(0, 31);
      if (usedNames.contains(safeName)) {
        safeName = '${safeName.substring(0, safeName.length.clamp(0, 28))}_$tIdx';
      }
      usedNames.add(safeName);
      sheet.name = safeName;

      // Judul & Subjudul
      final titleCell = sheet.getRangeByIndex(1, 1);
      titleCell.setText('PHARMADEX - ${spec.title}');
      titleCell.cellStyle.bold = true;
      titleCell.cellStyle.fontSize = 14;
      titleCell.cellStyle.fontColor = '#1E3A8A';

      final subCell = sheet.getRangeByIndex(2, 1);
      subCell.setText(spec.subtitle);
      subCell.cellStyle.fontSize = 10;
      subCell.cellStyle.fontColor = '#64748B';

      int currentRow = 4;

      // KPI ringkas (jika ada)
      if (spec.kpis.isNotEmpty) {
        for (int k = 0; k < spec.kpis.length; k++) {
          final labelCell = sheet.getRangeByIndex(currentRow, k * 2 + 1);
          labelCell.setText(spec.kpis[k].$1);
          labelCell.cellStyle.bold = true;
          labelCell.cellStyle.backColor = '#EFF6FF';

          final valCell = sheet.getRangeByIndex(currentRow, k * 2 + 2);
          valCell.setText(spec.kpis[k].$2);
          valCell.cellStyle.backColor = '#EFF6FF';
        }
        currentRow += 2;
      }

      // Header tabel
      for (int c = 0; c < spec.headers.length; c++) {
        final cell = sheet.getRangeByIndex(currentRow, c + 1);
        cell.setText(spec.headers[c]);
        cell.cellStyle.bold = true;
        cell.cellStyle.backColor = '#2563EB';
        cell.cellStyle.fontColor = '#FFFFFF';
        cell.cellStyle.hAlign = xlsio.HAlignType.center;
      }
      currentRow++;

      // Baris data
      for (int r = 0; r < spec.rows.length; r++) {
        final row = spec.rows[r];
        for (int c = 0; c < row.length; c++) {
          final cell = sheet.getRangeByIndex(currentRow, c + 1);
          cell.setText(row[c]);
          if (r.isOdd) {
            cell.cellStyle.backColor = '#F8FAFC';
          }
        }
        currentRow++;
      }

      // Baris total/summary
      if (spec.summaryRow != null) {
        for (int c = 0; c < spec.summaryRow!.length; c++) {
          final cell = sheet.getRangeByIndex(currentRow, c + 1);
          cell.setText(spec.summaryRow![c]);
          cell.cellStyle.bold = true;
          cell.cellStyle.backColor = '#DBEAFE';
        }
      }

      for (int c = 1; c <= spec.headers.length; c++) {
        sheet.autoFitColumn(c);
      }
    }

    final bytes = Uint8List.fromList(workbook.saveAsStream());
    workbook.dispose();
    return bytes;
  }

  /// Menulis file PDF atau Excel (.xlsx) ke direktori sementara dan membuka sheet berbagi/simpan.
  static Future<File> exportAndShare({
    required List<ReportTableSpec> tables,
    required String format, // 'PDF' atau 'Excel'
    required String fileBaseName,
  }) async {
    final isExcel = format.toLowerCase() == 'excel';
    final bytes = isExcel ? buildExcelBytes(tables) : await buildPdfBytes(tables);
    final ext = isExcel ? 'xlsx' : 'pdf';
    final mime = isExcel
        ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
        : 'application/pdf';

    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final cleanBase = fileBaseName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    final fileName = '${cleanBase}_$stamp.$ext';

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mime, name: fileName)],
        subject: 'Laporan Pharmadex ($format)',
        text: 'Berikut terlampir $fileName dari aplikasi Pharmadex.',
      ),
    );
    return file;
  }
}

class _MutationAcc {
  int incoming = 0;
  int outgoing = 0;
  int expiry = 0;
  int modification = 0;
  int txCount = 0;
  final Set<String> sources = {};
}
