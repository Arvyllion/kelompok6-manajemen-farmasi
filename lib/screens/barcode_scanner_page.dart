import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:pharmadex/models/batch_model.dart';
import 'package:pharmadex/models/item_model.dart';
import 'package:pharmadex/models/supplier_model.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/services/item_service.dart';
import 'package:pharmadex/services/stock_service.dart';
import 'package:pharmadex/services/supplier_service.dart';
import 'package:pharmadex/theme/app_colors.dart';
import 'package:pharmadex/widgets/design_components.dart';

/// Halaman Scan Barcode & QR – terinspirasi langsung dari frame "9. SCAN BARCODE"
/// di Best Design Figma.
/// Mendeteksi produk otomatis dari barcode/QR, dan pengguna selalu dapat
/// mengubah/memilih nama obat bila deteksi kurang tepat atau obat belum terdaftar.
class BarcodeScannerPage extends StatefulWidget {
  const BarcodeScannerPage({
    super.key,
    required this.currentUser,
    this.itemService,
    this.supplierService,
    this.stockService,
    this.enableCamera = true,
  });

  final UserModel currentUser;
  final ItemService? itemService;
  final SupplierService? supplierService;
  final StockService? stockService;

  /// Nonaktifkan kamera hanya untuk widget test / environment tanpa kamera.
  final bool enableCamera;

  @override
  State<BarcodeScannerPage> createState() => _BarcodeScannerPageState();
}

class _BarcodeScannerPageState extends State<BarcodeScannerPage>
    with SingleTickerProviderStateMixin {
  late final ItemService _itemService = widget.itemService ?? ItemService();
  late final SupplierService _supplierService =
      widget.supplierService ?? SupplierService();
  late final StockService _stockService = widget.stockService ?? StockService();

  MobileScannerController? _scannerController;
  late final AnimationController _laserController;

  StreamSubscription<List<ItemModel>>? _itemsSub;
  StreamSubscription<List<SupplierModel>>? _suppliersSub;
  List<ItemModel> _items = const [];
  List<SupplierModel> _suppliers = const [];

  final _productNameCtrl = TextEditingController();
  final _packageCtrl = TextEditingController();
  final _unitCtrl = TextEditingController(text: 'strip');
  final _batchCtrl = TextEditingController();
  final _countCtrl = TextEditingController();
  final _priceCtrl = TextEditingController(text: '0');

  String _scannedCode = '';
  ItemModel? _matchedItem;
  bool _isAutoMatched = false;
  bool _torchOn = false;
  DateTime _dateArrived = DateTime.now();
  DateTime? _expiryDate;
  String? _supplierId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _laserController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    if (widget.enableCamera) {
      _scannerController = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
      );
    }

    _itemsSub = _itemService.watchItems().listen((items) {
      if (!mounted) return;
      setState(() {
        _items = items;
        if (_scannedCode.isNotEmpty && _matchedItem == null) {
          _applyDetectedCode(_scannedCode, updateText: false);
        }
      });
    });

    _suppliersSub = _supplierService.watchSuppliers().listen((suppliers) {
      if (!mounted) return;
      setState(() => _suppliers = suppliers);
    });
  }

  @override
  void dispose() {
    _itemsSub?.cancel();
    _suppliersSub?.cancel();
    _laserController.dispose();
    _scannerController?.dispose();
    _productNameCtrl.dispose();
    _packageCtrl.dispose();
    _unitCtrl.dispose();
    _batchCtrl.dispose();
    _countCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  void _onBarcodeDetected(BarcodeCapture capture) {
    if (capture.barcodes.isEmpty) return;
    final raw = capture.barcodes.first.rawValue?.trim();
    if (raw == null || raw.isEmpty || raw == _scannedCode) return;
    _applyDetectedCode(raw, updateText: true);
  }

  /// Cocokkan kode barcode/QR dengan daftar obat yang sudah ada di Firestore.
  void _applyDetectedCode(String raw, {required bool updateText}) {
    final normalized = raw.toLowerCase();
    ItemModel? found;

    // 1. Cocok tepat pada barcode atau ID dokumen
    for (final item in _items) {
      if ((item.barcode.isNotEmpty &&
              item.barcode.toLowerCase() == normalized) ||
          item.id.toLowerCase() == normalized) {
        found = item;
        break;
      }
    }

    // 2. Cocok berdasarkan nama obat (untuk QR berisi nama produk)
    if (found == null) {
      for (final item in _items) {
        final name = item.name.trim().toLowerCase();
        if (name.isNotEmpty &&
            (name == normalized ||
                normalized.contains(name) ||
                name.contains(normalized))) {
          found = item;
          break;
        }
      }
    }

    setState(() {
      _scannedCode = raw;
      _matchedItem = found;
      _isAutoMatched = found != null;
      if (found != null) {
        if (updateText) _productNameCtrl.text = found.name;
        _packageCtrl.text = found.package;
        _unitCtrl.text = found.unit.isEmpty ? 'unit' : found.unit;
      } else if (updateText && _productNameCtrl.text.trim().isEmpty) {
        // Jika kode bukan angka murni (misal QR berisi nama), isikan sebagai saran nama
        final isPureNumeric = RegExp(r'^\d+$').hasMatch(raw);
        if (!isPureNumeric) {
          _productNameCtrl.text = raw;
        }
      }
    });
  }

  /// Dipanggil saat pengguna mengetik/mengoreksi nama obat secara manual.
  void _onProductNameChanged(String value) {
    final q = value.trim().toLowerCase();
    ItemModel? exact;
    if (q.isNotEmpty) {
      for (final item in _items) {
        if (item.name.trim().toLowerCase() == q) {
          exact = item;
          break;
        }
      }
    }
    setState(() {
      _matchedItem = exact;
      _isAutoMatched = false;
      if (exact != null) {
        _packageCtrl.text = exact.package;
        _unitCtrl.text = exact.unit.isEmpty ? 'unit' : exact.unit;
      }
    });
  }

  Future<void> _selectExistingItem() async {
    if (_items.isEmpty) return;
    final selected = await showModalBottomSheet<ItemModel>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Pilih Obat Terdaftar',
                style: Theme.of(
                  ctx,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                itemCount: _items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (_, i) {
                  final item = _items[i];
                  return Card(
                    child: ListTile(
                      leading: TintedIconBox(
                        icon: Icons.medication_rounded,
                        color: AppColors.primary,
                        backgroundColor: AppColors.softBlueBg(ctx),
                        size: 38,
                      ),
                      title: Text(
                        item.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        [
                          if (item.package.isNotEmpty) item.package,
                          if (item.unit.isNotEmpty) item.unit,
                        ].join(' • '),
                      ),
                      onTap: () => Navigator.pop(ctx, item),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );

    if (selected != null && mounted) {
      setState(() {
        _matchedItem = selected;
        _isAutoMatched = false;
        _productNameCtrl.text = selected.name;
        _packageCtrl.text = selected.package;
        _unitCtrl.text = selected.unit.isEmpty ? 'unit' : selected.unit;
      });
    }
  }

  Future<void> _toggleTorch() async {
    if (_scannerController == null) return;
    try {
      await _scannerController!.toggleTorch();
      if (mounted) setState(() => _torchOn = !_torchOn);
    } catch (_) {
      // Abaikan jika perangkat tidak memiliki flash
    }
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final productName = _productNameCtrl.text.trim();
    final count = int.tryParse(_countCtrl.text.trim()) ?? 0;
    final price = int.tryParse(_priceCtrl.text.trim()) ?? 0;

    if (productName.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Isi atau pilih nama obat terlebih dahulu.'),
        ),
      );
      return;
    }
    if (_expiryDate == null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Pilih tanggal kedaluwarsa terlebih dahulu.'),
        ),
      );
      return;
    }
    if (count <= 0) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Jumlah stok harus lebih dari 0.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      String targetItemId;
      if (_matchedItem != null) {
        targetItemId = _matchedItem!.id;
        // Simpan barcode ke obat yang sudah ada bila manajer & barcode belum tercatat
        if (_scannedCode.isNotEmpty &&
            _matchedItem!.barcode.isEmpty &&
            widget.currentUser.isManager) {
          await _itemService.updateItem(targetItemId, {
            'barcode': _scannedCode,
          });
        }
      } else {
        final unitText = _unitCtrl.text.trim();
        targetItemId = await _itemService.createItem(
          ItemModel(
            id: '',
            name: productName,
            desc: '',
            package: _packageCtrl.text.trim(),
            unit: unitText.isEmpty ? 'unit' : unitText,
            barcode: _scannedCode,
          ),
        );
      }

      final batch = BatchModel(
        id: '',
        name: _batchCtrl.text.trim(),
        expiryDate: _expiryDate!,
        dateArrived: _dateArrived,
        count: count,
        supplierId: _supplierId ?? '',
        totalPurchasePrice: price < 0 ? 0 : price,
      );

      await _stockService.createBatchWithStock(
        itemId: targetItemId,
        batch: batch,
        actorUid: widget.currentUser.uid,
        description: _scannedCode.isEmpty
            ? 'Input cepat batch baru'
            : 'Scan barcode ($_scannedCode)',
        dateInitiated: _dateArrived,
      );

      if (mounted) {
        Navigator.pop(context, true);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Batch "$productName" ($count ${_unitCtrl.text.trim().isEmpty ? 'unit' : _unitCtrl.text.trim()}) berhasil disimpan.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Gagal menyimpan data: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final fmt = DateFormat('dd/MM/yyyy');
    final unitHint = _unitCtrl.text.trim().isEmpty
        ? 'unit'
        : _unitCtrl.text.trim();

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Column(
        children: [
          // ── Top Camera Viewfinder Section ─────────────────────────────
          Expanded(
            flex: 5,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (widget.enableCamera && _scannerController != null)
                  MobileScanner(
                    controller: _scannerController!,
                    onDetect: _onBarcodeDetected,
                    errorBuilder: (ctx, err) => Container(
                      color: const Color(0xFF1E293B),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.videocam_off_outlined,
                            color: Colors.white70,
                            size: 40,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Kamera tidak tersedia.\nAnda tetap dapat mengisi data obat di bawah.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
                      ),
                    ),
                  ),

                // Subtle dark overlay
                IgnorePointer(
                  child: Container(
                    color: Colors.black.withValues(alpha: 0.28),
                  ),
                ),

                // Top bar (Back, Title, Torch)
                SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _CircleGlassButton(
                            icon: Icons.arrow_back_rounded,
                            tooltip: 'Kembali',
                            onTap: () => Navigator.pop(context),
                          ),
                          const Text(
                            'Scan Barcode',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          _CircleGlassButton(
                            icon: _torchOn
                                ? Icons.flash_on_rounded
                                : Icons.flash_off_rounded,
                            tooltip: 'Lampu Flash',
                            onTap: _toggleTorch,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Center Blue Corner Reticle + Animated Laser Line
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 28),
                      SizedBox(
                        width: 210,
                        height: 150,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _ScanFramePainter(
                                  color: AppColors.primaryDark,
                                ),
                              ),
                            ),
                            AnimatedBuilder(
                              animation: _laserController,
                              builder: (_, _) {
                                final top =
                                    16 + (_laserController.value * (150 - 34));
                                return Positioned(
                                  left: 16,
                                  right: 16,
                                  top: top,
                                  child: Container(
                                    height: 3,
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryDark,
                                      borderRadius: BorderRadius.circular(2),
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppColors.primaryDark
                                              .withValues(alpha: 0.75),
                                          blurRadius: 10,
                                          spreadRadius: 1,
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A).withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _scannedCode.isEmpty
                                  ? 'Arahkan kamera ke barcode/QR kemasan'
                                  : 'Kode: $_scannedCode',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            if (_scannedCode.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () => setState(() {
                                  _scannedCode = '';
                                  _isAutoMatched = false;
                                }),
                                child: const Icon(
                                  Icons.refresh_rounded,
                                  color: Colors.white70,
                                  size: 16,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── Bottom Rounded Form Sheet ("Input Obat") ──────────────────
          Expanded(
            flex: 6,
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: colorScheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 20,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  12,
                  20,
                  MediaQuery.of(context).viewInsets.bottom + 20,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colorScheme.outline,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Input Obat',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        if (_items.isNotEmpty)
                          TextButton.icon(
                            onPressed: _selectExistingItem,
                            icon: const Icon(Icons.list_alt_rounded, size: 16),
                            label: const Text('Pilih Obat'),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Nama Obat (bisa diedit jika deteksi salah / obat baru)
                    Text(
                      'Nama Obat',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _productNameCtrl,
                      onChanged: _onProductNameChanged,
                      decoration: InputDecoration(
                        hintText: 'Scan atau ketik nama obat...',
                        isDense: true,
                        suffixIcon: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_isAutoMatched)
                                StatusBadge(
                                  label: 'Auto',
                                  icon: Icons.check_rounded,
                                  foregroundColor: AppColors.safeFg(context),
                                  backgroundColor: AppColors.safeBg(context),
                                )
                              else if (_matchedItem != null)
                                StatusBadge(
                                  label: 'Terdaftar',
                                  foregroundColor: colorScheme.primary,
                                  backgroundColor: AppColors.softBlueBg(
                                    context,
                                  ),
                                )
                              else if (_productNameCtrl.text.trim().isNotEmpty)
                                StatusBadge(
                                  label: 'Obat Baru',
                                  foregroundColor: AppColors.warningFg(context),
                                  backgroundColor: AppColors.warningBg(context),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Jika obat baru, tampilkan input singkat Kemasan & Satuan
                    if (_matchedItem == null &&
                        _productNameCtrl.text.trim().isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _packageCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Kemasan (mis. Tablet)',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _unitCtrl,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                labelText: 'Satuan (mis. strip)',
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],

                    const SizedBox(height: 12),

                    // Batch & Expiry row (matching 7_scan_barcode.png)
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Batch',
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: _batchCtrl,
                                decoration: const InputDecoration(
                                  hintText: 'Contoh: A123',
                                  isDense: true,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Expiry',
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                              ),
                              const SizedBox(height: 6),
                              InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate:
                                        _expiryDate ??
                                        DateTime.now().add(
                                          const Duration(days: 365),
                                        ),
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime(2100),
                                  );
                                  if (picked != null && mounted) {
                                    setState(() => _expiryDate = picked);
                                  }
                                },
                                child: InputDecorator(
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    suffixIcon: Icon(
                                      Icons.calendar_today_outlined,
                                      size: 16,
                                    ),
                                  ),
                                  child: Text(
                                    _expiryDate == null
                                        ? 'DD / MM / YYYY'
                                        : fmt.format(_expiryDate!),
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: _expiryDate == null
                                          ? colorScheme.onSurfaceVariant
                                          : colorScheme.onSurface,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Jumlah & Harga Total
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _countCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Jumlah',
                              hintText: '0',
                              suffixText: unitHint,
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _priceCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Harga Total (Rp)',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Tanggal Masuk & Pemasok
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.login_rounded, size: 16),
                            label: Text(
                              'Masuk: ${fmt.format(_dateArrived)}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            onPressed: () async {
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
                              }
                            },
                          ),
                        ),
                        if (_suppliers.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _supplierId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Pemasok',
                                isDense: true,
                              ),
                              items: _suppliers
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
                              onChanged: (v) => setState(() => _supplierId = v),
                            ),
                          ),
                        ],
                      ],
                    ),

                    const SizedBox(height: 18),

                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton(
                        onPressed: _saving ? null : _save,
                        style: FilledButton.styleFrom(
                          shape: const StadiumBorder(),
                        ),
                        child: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('Simpan Data'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleGlassButton extends StatelessWidget {
  const _CircleGlassButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.16),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
          ),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

class _ScanFramePainter extends CustomPainter {
  const _ScanFramePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const corner = 26.0;
    const r = 12.0;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(0, corner)
        ..lineTo(0, r)
        ..quadraticBezierTo(0, 0, r, 0)
        ..lineTo(corner, 0),
      paint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - corner, 0)
        ..lineTo(size.width - r, 0)
        ..quadraticBezierTo(size.width, 0, size.width, r)
        ..lineTo(size.width, corner),
      paint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height - corner)
        ..lineTo(0, size.height - r)
        ..quadraticBezierTo(0, size.height, r, size.height)
        ..lineTo(corner, size.height),
      paint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - corner, size.height)
        ..lineTo(size.width - r, size.height)
        ..quadraticBezierTo(
          size.width,
          size.height,
          size.width,
          size.height - r,
        )
        ..lineTo(size.width, size.height - corner),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _ScanFramePainter oldDelegate) =>
      oldDelegate.color != color;
}
