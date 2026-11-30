import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pharmadex/models/batch_model.dart';
import 'package:pharmadex/models/global_config_model.dart';
import 'package:pharmadex/models/item_model.dart';
import 'package:pharmadex/models/supplier_model.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/services/batch_service.dart';
import 'package:pharmadex/services/config_service.dart';
import 'package:pharmadex/services/item_service.dart';
import 'package:pharmadex/services/stock_service.dart';
import 'package:pharmadex/services/supplier_service.dart';

/// Detail Stok – bottom-left of rough_sketches.png
/// Realtime streams for item, batches (FEFO), blind-count config, and suppliers.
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

  final _itemService = ItemService();
  final _batchService = BatchService();
  final _supplierService = SupplierService();
  final _configService = ConfigService();
  final _stockService = StockService();

  static String _fmt(DateTime d) => DateFormat('dd/MM/yyyy').format(d);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<ItemModel?>(
      stream: _itemService.watchItem(item.id),
      initialData: item,
      builder: (context, itemSnap) {
        final liveItem = itemSnap.data ?? item;
        final unitLabel = liveItem.unit.isEmpty ? 'unit' : liveItem.unit;
        final colorScheme = Theme.of(context).colorScheme;

        return StreamBuilder<GlobalConfigModel>(
          stream: _configService.watchConfig(),
          builder: (context, configSnap) {
            final blindCount =
                configSnap.data?.isBlindCountActive ?? isBlindCountActive;
            final hideCounts = blindCount && !currentUser.isManager;

            return StreamBuilder<List<SupplierModel>>(
              stream: _supplierService.watchSuppliers(),
              builder: (context, supSnap) {
                final suppliers = supSnap.data ?? [];
                final supplierMap = {
                  for (final s in suppliers) s.id: s.name,
                };

                return Scaffold(
                  appBar: AppBar(
                    title: Text(liveItem.name),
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
                  body: StreamBuilder<List<BatchModel>>(
                    stream: _batchService.watchBatches(liveItem.id),
                    builder: (context, batchSnap) {
                      final batches = batchSnap.data ?? [];
                      final total = batches.fold<int>(
                        0,
                        (s, b) => s + b.count,
                      );

                      return ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          // ── Item header card ─────────────────────────────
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          liveItem.name,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                        if (liveItem.package.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            '${liveItem.package}  •  Satuan: $unitLabel',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                        ],
                                        if (liveItem.desc.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            liveItem.desc,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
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
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                ),
                                              ),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                            Chip(
                                              avatar: Icon(
                                                Icons.layers_outlined,
                                                size: 14,
                                                color: colorScheme.secondary,
                                              ),
                                              label: Text(
                                                '${batches.length} batch aktif',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                ),
                                              ),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const SizedBox(height: 16),

                          // ── Batch list header ────────────────────────────
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Daftar Batch  •  Urutan FEFO',
                                style: Theme.of(context).textTheme.titleSmall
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
                          else if (batches.isEmpty)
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
                            ...batches.map((batch) {
                              final supName =
                                  supplierMap[batch.supplierId] ??
                                  batch.supplierId;
                              return _BatchCard(
                                batch: batch,
                                unitLabel: unitLabel,
                                hideCounts: hideCounts,
                                supplierName: supName,
                                isManager: currentUser.isManager,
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

                          const SizedBox(height: 72),
                        ],
                      );
                    },
                  ),
                  floatingActionButton: FloatingActionButton.extended(
                    icon: const Icon(Icons.add),
                    label: const Text('Tambah Batch'),
                    onPressed: () => _showAddBatchSheet(
                      context,
                      liveItem,
                      suppliers,
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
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
            Text('Kemasan: ${liveItem.package.isEmpty ? '-' : liveItem.package}'),
            const SizedBox(height: 6),
            Text('Satuan: $unit'),
            const SizedBox(height: 6),
            Text(
              'Deskripsi: ${liveItem.desc.isEmpty ? '-' : liveItem.desc}',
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

  void _showAddBatchSheet(
    BuildContext context,
    ItemModel liveItem,
    List<SupplierModel> suppliers,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _AddBatchSheet(
        item: liveItem,
        currentUser: currentUser,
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
    final qtyCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    bool isAddition = true;

    final title = switch (action) {
      _BatchAction.receive => 'Tambah Stok Batch',
      _BatchAction.issue => 'Keluarkan Stok Batch',
      _BatchAction.expiry => 'Catat Stok Kedaluwarsa',
      _BatchAction.correct => 'Koreksi Stok (Manajer)',
    };

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Batch: ${batch.name.isEmpty ? batch.id : batch.name}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (!hideCounts) ...[
                  const SizedBox(height: 4),
                  Text('Stok saat ini: ${batch.count} $unitLabel'),
                ],
                const SizedBox(height: 12),
                if (action == _BatchAction.correct) ...[
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: true,
                        label: Text('Tambah (+)'),
                        icon: Icon(Icons.add),
                      ),
                      ButtonSegment(
                        value: false,
                        label: Text('Kurangi (-)'),
                        icon: Icon(Icons.remove),
                      ),
                    ],
                    selected: {isAddition},
                    onSelectionChanged: (sel) {
                      setDialogState(() => isAddition = sel.first);
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: qtyCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Jumlah ($unitLabel)',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  decoration: InputDecoration(
                    labelText: action == _BatchAction.correct
                        ? 'Alasan koreksi (wajib)'
                        : 'Catatan (opsional)',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !context.mounted) {
      qtyCtrl.dispose();
      descCtrl.dispose();
      return;
    }

    final qty = int.tryParse(qtyCtrl.text.trim()) ?? 0;
    final note = descCtrl.text.trim();
    qtyCtrl.dispose();
    descCtrl.dispose();

    if (qty <= 0) {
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
            quantity: qty,
            supplierId: batch.supplierId,
            actorUid: currentUser.uid,
            description: note.isEmpty ? 'Stok masuk' : note,
          );
        case _BatchAction.issue:
          await _stockService.issueStock(
            itemId: item.id,
            batchId: batch.id,
            quantity: qty,
            actorUid: currentUser.uid,
            description: note.isEmpty ? 'Stok keluar' : note,
          );
        case _BatchAction.expiry:
          await _stockService.recordExpiry(
            itemId: item.id,
            batchId: batch.id,
            quantity: qty,
            actorUid: currentUser.uid,
            description: note.isEmpty ? 'Stok kedaluwarsa' : note,
          );
        case _BatchAction.correct:
          if (note.isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Alasan koreksi wajib diisi.')),
            );
            return;
          }
          await _stockService.correctStock(
            itemId: item.id,
            batchId: batch.id,
            delta: isAddition ? qty : -qty,
            managerUid: currentUser.uid,
            reason: note,
          );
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

enum _BatchAction { receive, issue, expiry, correct }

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
    final isExpired = batch.expiryDate.isBefore(now);
    final isNear =
        !isExpired &&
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
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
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
                        ? 'Batch ${batch.id.substring(0, batch.id.length < 6 ? batch.id.length : 6)}'
                        : batch.name,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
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
                  if (supplierName.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      supplierName,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.primary,
                      ),
                    ),
                  ],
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
                        Text('Koreksi Stok (Manajer)'),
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
  final _nameCtrl = TextEditingController();
  final _countCtrl = TextEditingController(text: '0');
  final _priceCtrl = TextEditingController(text: '0');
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
    final count = int.tryParse(_countCtrl.text) ?? 0;
    if (_expiryDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih tanggal kedaluwarsa terlebih dahulu.'),
        ),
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
        supplierId: _supplierId ?? '',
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
            if (widget.suppliers.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                initialValue: _supplierId,
                decoration: const InputDecoration(
                  labelText: 'Pemasok (opsional)',
                  border: OutlineInputBorder(),
                ),
                items: widget.suppliers
                    .map(
                      (s) => DropdownMenuItem(
                        value: s.id,
                        child: Text(s.name.isEmpty ? s.id : s.name),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _supplierId = v),
              ),
              const SizedBox(height: 12),
            ],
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
