import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pharmadex/models/batch_model.dart';
import 'package:pharmadex/models/item_model.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/services/batch_service.dart';
import 'package:pharmadex/services/stock_service.dart';
import 'package:pharmadex/services/supplier_service.dart';

/// Detail Stok – bottom-left of rough_sketches.png
/// Layout: back + three-dots AppBar, item header card, batch list (FEFO),
/// manager-only FAB to add batch / correct stock
class DetailPage extends StatelessWidget {
  DetailPage({
    super.key,
    required this.item,
    required this.currentUser,
    this.isBlindCountActive = false,
  });

  final ItemModel item;
  final UserModel currentUser;
  final bool isBlindCountActive;

  final _batchService = BatchService();
  final _supplierService = SupplierService();

  static String _fmt(DateTime d) => DateFormat('dd/MM/yyyy').format(d);

  @override
  Widget build(BuildContext context) {
    final hideCounts = isBlindCountActive && !currentUser.isManager;
    final unitLabel = item.unit.isEmpty ? 'unit' : item.unit;
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(item.name),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            itemBuilder: (_) => [
              const PopupMenuItem(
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
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ── Item header card ───────────────────────────────────────────
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.medication,
                      color: colorScheme.primary,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        if (item.package.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            '${item.package}  •  Satuan: $unitLabel',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                        if (item.desc.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            item.desc,
                            style: Theme.of(context).textTheme.bodySmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        const SizedBox(height: 8),
                        StreamBuilder<List<BatchModel>>(
                          stream: _batchService.watchBatches(item.id),
                          builder: (context, snap) {
                            final batches = snap.data ?? [];
                            final total =
                                batches.fold<int>(0, (s, b) => s + b.count);
                            return Wrap(
                              spacing: 8,
                              children: [
                                Chip(
                                  avatar: Icon(
                                    Icons.inventory_2_outlined,
                                    size: 14,
                                    color: colorScheme.primary,
                                  ),
                                  label: Text(
                                    hideCounts
                                        ? '••• $unitLabel'
                                        : '$total $unitLabel',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                                Chip(
                                  avatar: Icon(
                                    Icons.layers_outlined,
                                    size: 14,
                                    color: colorScheme.secondary,
                                  ),
                                  label: Text(
                                    '${batches.length} batch aktif',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // ── Batch list section ─────────────────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Daftar Batch  •  Urutan FEFO',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              Icon(
                Icons.sort,
                size: 18,
                color: colorScheme.onSurfaceVariant,
              ),
            ],
          ),
          const SizedBox(height: 8),

          StreamBuilder<List<BatchModel>>(
            stream: _batchService.watchBatches(item.id),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              if (snap.hasError) {
                return Text('Gagal memuat batch: ${snap.error}');
              }

              final batches = snap.data ?? [];
              if (batches.isEmpty) {
                return Card(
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
                        const Text('Belum ada batch aktif (stok > 0).'),
                      ],
                    ),
                  ),
                );
              }

              return Column(
                children: batches.map((batch) {
                  return _BatchCard(
                    batch: batch,
                    unitLabel: unitLabel,
                    hideCounts: hideCounts,
                    currentUser: currentUser,
                    item: item,
                    supplierService: _supplierService,
                  );
                }).toList(),
              );
            },
          ),

          // Extra space for FAB
          const SizedBox(height: 72),
        ],
      ),

      // ── FAB (employees add batches, managers can also correct) ─────────
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Tambah Batch'),
        onPressed: () => _showAddBatchSheet(context),
      ),
    );
  }

  void _showAddBatchSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _AddBatchSheet(
        item: item,
        currentUser: currentUser,
        batchService: _batchService,
        stockService: StockService(),
        supplierService: _supplierService,
      ),
    );
  }
}

// ─────────────────────── Batch Card ─────────────────────────────────────────

class _BatchCard extends StatelessWidget {
  const _BatchCard({
    required this.batch,
    required this.unitLabel,
    required this.hideCounts,
    required this.currentUser,
    required this.item,
    required this.supplierService,
  });

  final BatchModel batch;
  final String unitLabel;
  final bool hideCounts;
  final UserModel currentUser;
  final ItemModel item;
  final SupplierService supplierService;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isExpired = batch.expiryDate.isBefore(now);
    final isNear = !isExpired &&
        batch.expiryDate.isBefore(now.add(const Duration(days: 30)));
    final colorScheme = Theme.of(context).colorScheme;

    Color statusColor = colorScheme.onSurfaceVariant;
    IconData statusIcon = Icons.inventory_2_outlined;
    if (isExpired) {
      statusColor = Colors.red;
      statusIcon = Icons.dangerous_outlined;
    } else if (isNear) {
      statusColor = Colors.orange;
      statusIcon = Icons.warning_amber_rounded;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(statusIcon, color: statusColor, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    batch.name.isEmpty
                        ? 'Batch ${batch.id.substring(0, 6)}'
                        : batch.name,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Exp: ${DetailPage._fmt(batch.expiryDate)}  •  '
                    'Masuk: ${DetailPage._fmt(batch.dateArrived)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: isExpired
                              ? Colors.red
                              : isNear
                                  ? Colors.orange
                                  : null,
                        ),
                  ),
                  const SizedBox(height: 4),
                  FutureBuilder<String>(
                    future: supplierService
                        .getSupplier(batch.supplierId)
                        .then((s) => s?.name ?? batch.supplierId),
                    builder: (_, snap) => Text(
                      snap.data ?? batch.supplierId,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colorScheme.primary,
                          ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              hideCounts ? '•••\n$unitLabel' : '${batch.count}\n$unitLabel',
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.primary,
                  ),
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
    required this.batchService,
    required this.stockService,
    required this.supplierService,
  });

  final ItemModel item;
  final UserModel currentUser;
  final BatchService batchService;
  final StockService stockService;
  final SupplierService supplierService;

  @override
  State<_AddBatchSheet> createState() => _AddBatchSheetState();
}

class _AddBatchSheetState extends State<_AddBatchSheet> {
  final _nameCtrl = TextEditingController();
  final _countCtrl = TextEditingController(text: '0');
  final _priceCtrl = TextEditingController(text: '0');
  DateTime? _expiryDate;
  String _supplierId = '';
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _countCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final count = int.tryParse(_countCtrl.text) ?? 0;
    if (_expiryDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih tanggal kedaluwarsa terlebih dahulu.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final batch = BatchModel(
        id: '',
        name: _nameCtrl.text.trim(),
        expiryDate: _expiryDate!,
        dateArrived: DateTime.now(),
        count: count,
        supplierId: _supplierId,
        totalPurchasePrice: int.tryParse(_priceCtrl.text) ?? 0,
      );
      await widget.stockService.createBatchWithStock(
        itemId: widget.item.id,
        batch: batch,
        actorUid: widget.currentUser.uid,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menyimpan batch: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tambah Batch – ${widget.item.name}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Nama Batch (opsional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _countCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Jumlah',
                      suffixText: widget.item.unit,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _priceCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Harga Total (Rp)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.calendar_month_outlined),
              label: Text(
                _expiryDate == null
                    ? 'Pilih Tanggal Kedaluwarsa'
                    : 'Exp: ${DateFormat('dd/MM/yyyy').format(_expiryDate!)}',
              ),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: DateTime.now().add(const Duration(days: 365)),
                  firstDate: DateTime.now(),
                  lastDate: DateTime(2100),
                );
                if (picked != null) setState(() => _expiryDate = picked);
              },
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
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Simpan Batch'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
