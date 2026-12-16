import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:pharmadex/models/batch_model.dart';
import 'package:pharmadex/models/item_model.dart';
import 'package:pharmadex/models/supplier_model.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/services/bpom_service.dart';
import 'package:pharmadex/services/item_service.dart';
import 'package:pharmadex/services/stock_service.dart';
import 'package:pharmadex/services/supplier_service.dart';
import 'package:pharmadex/theme/app_colors.dart';
import 'package:pharmadex/utils/form_validators.dart';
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
    this.bpomService,
    this.enableCamera = true,
    this.initialScannedCode,
  });

  final UserModel currentUser;
  final ItemService? itemService;
  final SupplierService? supplierService;
  final StockService? stockService;
  final BpomService? bpomService;

  /// Nonaktifkan kamera hanya untuk widget test / environment tanpa kamera.
  final bool enableCamera;

  /// Kode awal opsional untuk mensimulasikan hasil pindai (berguna untuk pengujian).
  final String? initialScannedCode;

  @override
  State<BarcodeScannerPage> createState() => _BarcodeScannerPageState();
}

class _BarcodeScannerPageState extends State<BarcodeScannerPage>
    with SingleTickerProviderStateMixin {
  late final ItemService _itemService = widget.itemService ?? ItemService();
  late final SupplierService _supplierService =
      widget.supplierService ?? SupplierService();
  late final StockService _stockService = widget.stockService ?? StockService();
  late final BpomService _bpomService = widget.bpomService ?? BpomService();

  MobileScannerController? _scannerController;
  late final AnimationController _laserController;

  StreamSubscription<List<ItemModel>>? _itemsSub;
  StreamSubscription<List<SupplierModel>>? _suppliersSub;
  List<ItemModel> _items = const [];
  List<SupplierModel> _suppliers = const [];

  final _formKey = GlobalKey<FormState>();
  bool _submitted = false;

  final _productNameCtrl = TextEditingController();
  final _packageCtrl = TextEditingController();
  final _unitCtrl = TextEditingController(text: 'strip');
  final _batchCtrl = TextEditingController();
  final _countCtrl = TextEditingController();
  final _priceCtrl = TextEditingController(text: '0');

  String _scannedCode = '';
  BpomParsedBarcode? _parsedBpom;
  BpomProductInfo? _bpomInfo;
  bool _lookingUpBpom = false;
  String? _bpomError;
  int _bpomLookupSeq = 0;
  bool _userEditedName = false;
  ItemModel? _matchedItem;
  bool _isAutoMatched = false;
  bool _torchOn = false;
  DateTime _dateArrived = DateTime.now();
  DateTime? _expiryDate;
  String? _supplierId;
  bool _saving = false;

  String get _canonicalBarcode =>
      _parsedBpom?.canonicalBarcode ?? _scannedCode.trim();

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

    if (widget.initialScannedCode != null &&
        widget.initialScannedCode!.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _applyDetectedCode(
            widget.initialScannedCode!.trim(),
            updateText: true,
          );
        }
      });
    }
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

  /// Cocokkan kode barcode/QR (termasuk barcode 2D BPOM RI) dengan Firestore,
  /// lalu jika berupa NIE BPOM RI ambil nama & kemasan resmi dari CekBPOM RI.
  void _applyDetectedCode(String raw, {required bool updateText}) {
    final parsed = BpomBarcodeParser.parse(raw);
    final normalizedRaw = raw.toLowerCase();
    final canonical = parsed.canonicalBarcode;
    final normalizedCanonical = canonical.toLowerCase();
    ItemModel? found;

    // 1. Cocok tepat pada barcode (raw maupun NIE kanonik) atau ID dokumen
    for (final item in _items) {
      final itemBarcode = item.barcode.trim().toLowerCase();
      if ((itemBarcode.isNotEmpty &&
              (itemBarcode == normalizedRaw ||
                  itemBarcode == normalizedCanonical)) ||
          item.id.toLowerCase() == normalizedRaw) {
        found = item;
        break;
      }
    }

    // 2. Cocok berdasarkan nama obat (untuk QR berisi nama produk atau prefiks sebelum AI (90))
    if (found == null) {
      final nameCandidate = parsed.isBpom
          ? parsed.prefixName?.trim().toLowerCase()
          : normalizedRaw;
      if (nameCandidate != null && nameCandidate.isNotEmpty) {
        for (final item in _items) {
          final name = item.name.trim().toLowerCase();
          if (name.isNotEmpty &&
              (name == nameCandidate ||
                  nameCandidate.contains(name) ||
                  name.contains(nameCandidate))) {
            found = item;
            break;
          }
        }
      }
    }

    final shouldLookupBpom =
        parsed.isBpom &&
        (_bpomInfo == null ||
            _bpomInfo!.nie.toUpperCase() != parsed.nie!.toUpperCase());

    setState(() {
      _scannedCode = raw;
      _parsedBpom = parsed;
      if (updateText) _userEditedName = false;
      _matchedItem = found;
      _isAutoMatched = found != null;
      if (shouldLookupBpom) {
        _bpomInfo = null;
        _bpomError = null;
      }

      // Isi batch & expiry otomatis jika barcode GS1 memuat AI (10) / AI (17)
      if (parsed.batchNumber != null &&
          parsed.batchNumber!.isNotEmpty &&
          _batchCtrl.text.trim().isEmpty) {
        _batchCtrl.text = parsed.batchNumber!;
      }
      if (parsed.batchExpiryDate != null && _expiryDate == null) {
        _expiryDate = parsed.batchExpiryDate;
      }

      if (found != null) {
        if (updateText) _productNameCtrl.text = found.name;
        _packageCtrl.text = found.package;
        _unitCtrl.text = found.unit.isEmpty ? 'unit' : found.unit;
      } else if (parsed.isBpom) {
        // Jangan pernah masukkan string mentah `(90)...(91)...` ke kolom Nama Obat.
        if (updateText) {
          _productNameCtrl.text = parsed.prefixName ?? '';
        }
      } else if (updateText && _productNameCtrl.text.trim().isEmpty) {
        // Jika kode bukan angka murni (misal QR berisi nama), isikan sebagai saran nama
        final isPureNumeric = RegExp(r'^\d+$').hasMatch(raw);
        if (!isPureNumeric) {
          _productNameCtrl.text = raw;
        }
      }
    });

    if (shouldLookupBpom) {
      _lookupBpomProduct(parsed.nie!);
    }
  }

  Future<void> _lookupBpomProduct(String nie) async {
    final seq = ++_bpomLookupSeq;
    setState(() {
      _lookingUpBpom = true;
      _bpomError = null;
    });

    final info = await _bpomService.lookupByNie(nie);
    if (!mounted || seq != _bpomLookupSeq) return;

    if (info == null) {
      setState(() {
        _lookingUpBpom = false;
        _bpomError =
            'NIE $nie terdeteksi, namun gagal mengambil nama dari BPOM RI. Silakan ketik nama obat.';
      });
      return;
    }

    // Cek apakah nama produk dari BPOM sudah terdaftar di Firestore
    ItemModel? matchedByName = _matchedItem;
    if (matchedByName == null) {
      final bpomLower = info.productName.trim().toLowerCase();
      for (final item in _items) {
        final itemLower = item.name.trim().toLowerCase();
        if (itemLower == bpomLower) {
          matchedByName = item;
          break;
        }
      }
    }

    setState(() {
      _lookingUpBpom = false;
      _bpomInfo = info;
      _bpomError = null;

      if (matchedByName != null) {
        _matchedItem = matchedByName;
        _isAutoMatched = true;
        if (!_userEditedName) {
          _productNameCtrl.text = matchedByName.name;
        }
        _packageCtrl.text = matchedByName.package;
        _unitCtrl.text = matchedByName.unit.isEmpty
            ? 'unit'
            : matchedByName.unit;
      } else if (!_userEditedName) {
        _productNameCtrl.text = info.productName;
        if (info.productForm.isNotEmpty) {
          _packageCtrl.text = info.productForm;
        }
        if (info.inferredUnit.isNotEmpty) {
          _unitCtrl.text = info.inferredUnit;
        }
      }
    });
  }

  /// Dipanggil saat pengguna mengetik/mengoreksi nama obat secara manual.
  void _onProductNameChanged(String value) {
    // Jika pengguna menempel / memindai langsung string BPOM `(90)...` ke kolom nama,
    // otomatis urai NIE dan cari nama resminya di CekBPOM RI.
    if (value.contains('(90)')) {
      final parsed = BpomBarcodeParser.parse(value);
      if (parsed.isBpom) {
        _applyDetectedCode(value.trim(), updateText: true);
        return;
      }
    }
    _userEditedName = true;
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
    setState(() => _submitted = true);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final messenger = ScaffoldMessenger.of(context);
    final productName = _productNameCtrl.text.trim();
    final count = int.parse(_countCtrl.text.trim());
    final price = _priceCtrl.text.trim().isEmpty
        ? 0
        : int.parse(_priceCtrl.text.trim());
    if (_expiryDate == null) return;

    setState(() => _saving = true);
    try {
      final canonicalCode = _canonicalBarcode;
      String targetItemId;
      if (_matchedItem != null) {
        targetItemId = _matchedItem!.id;
        // Simpan barcode/NIE ke obat yang sudah ada bila manajer & barcode belum tercatat
        if (canonicalCode.isNotEmpty &&
            _matchedItem!.barcode.isEmpty &&
            widget.currentUser.isManager) {
          await _itemService.updateItem(targetItemId, {
            'barcode': canonicalCode,
          });
        }
      } else {
        final unitText = _unitCtrl.text.trim();
        final bpomDesc = _bpomInfo == null
            ? ''
            : [
                'BPOM RI: ${_bpomInfo!.nie}',
                if (_bpomInfo!.productPackage.isNotEmpty)
                  _bpomInfo!.productPackage,
                if (_bpomInfo!.registrar.isNotEmpty) _bpomInfo!.registrar,
              ].join(' • ');
        targetItemId = await _itemService.createItem(
          ItemModel(
            id: '',
            name: productName,
            desc: bpomDesc,
            package: _packageCtrl.text.trim(),
            unit: unitText.isEmpty ? 'unit' : unitText,
            barcode: canonicalCode,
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
        description: canonicalCode.isEmpty
            ? 'Input cepat batch baru'
            : (_parsedBpom?.isBpom ?? false)
            ? 'Scan BPOM RI ($canonicalCode)'
            : 'Scan barcode ($canonicalCode)',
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
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFF0F172A,
                            ).withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  _scannedCode.isEmpty
                                      ? 'Arahkan kamera ke barcode/QR kemasan'
                                      : (_parsedBpom?.isBpom ?? false)
                                      ? 'BPOM RI: ${_parsedBpom!.nie}'
                                      : 'Kode: $_scannedCode',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              if (_scannedCode.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: () => setState(() {
                                    _bpomLookupSeq++;
                                    _scannedCode = '';
                                    _parsedBpom = null;
                                    _bpomInfo = null;
                                    _bpomError = null;
                                    _lookingUpBpom = false;
                                    _isAutoMatched = false;
                                    _userEditedName = false;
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
                child: Form(
                  key: _formKey,
                  autovalidateMode: _submitted
                      ? AutovalidateMode.onUserInteraction
                      : AutovalidateMode.disabled,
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
                              icon: const Icon(
                                Icons.list_alt_rounded,
                                size: 16,
                              ),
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
                        'Nama Obat *',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: colorScheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _productNameCtrl,
                        onChanged: _onProductNameChanged,
                        validator: (v) => FormValidators.requiredText(
                          v,
                          fieldName: 'Nama obat',
                          minLength: 2,
                          maxLength: 100,
                        ),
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
                                else if (_productNameCtrl.text
                                    .trim()
                                    .isNotEmpty)
                                  StatusBadge(
                                    label: _bpomInfo != null
                                        ? 'BPOM RI'
                                        : 'Obat Baru',
                                    icon: _bpomInfo != null
                                        ? Icons.verified_rounded
                                        : null,
                                    foregroundColor: _bpomInfo != null
                                        ? AppColors.safeFg(context)
                                        : AppColors.warningFg(context),
                                    backgroundColor: _bpomInfo != null
                                        ? AppColors.safeBg(context)
                                        : AppColors.warningBg(context),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // Info / Status Pencarian BPOM RI
                      if (_lookingUpBpom ||
                          _bpomInfo != null ||
                          _bpomError != null) ...[
                        const SizedBox(height: 8),
                        _buildBpomStatusBanner(context, fmt),
                      ],

                      // Jika obat baru, tampilkan input singkat Kemasan & Satuan
                      if (_matchedItem == null &&
                          _productNameCtrl.text.trim().isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _packageCtrl,
                                validator: (v) => FormValidators.optionalText(
                                  v,
                                  fieldName: 'Kemasan',
                                  maxLength: 50,
                                ),
                                decoration: const InputDecoration(
                                  labelText: 'Kemasan (mis. Tablet)',
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextFormField(
                                controller: _unitCtrl,
                                onChanged: (_) => setState(() {}),
                                validator: (v) => FormValidators.requiredText(
                                  v,
                                  fieldName: 'Satuan',
                                  minLength: 1,
                                  maxLength: 30,
                                ),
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
                        crossAxisAlignment: CrossAxisAlignment.start,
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
                                TextFormField(
                                  controller: _batchCtrl,
                                  validator: (v) => FormValidators.optionalText(
                                    v,
                                    fieldName: 'Nama batch',
                                    maxLength: 60,
                                  ),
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
                                  'Expiry *',
                                  style: Theme.of(context).textTheme.labelMedium
                                      ?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                ),
                                const SizedBox(height: 6),
                                DatePickerFormField(
                                  value: _expiryDate,
                                  displayText: _expiryDate == null
                                      ? 'DD / MM / YYYY'
                                      : fmt.format(_expiryDate!),
                                  isPlaceholder: _expiryDate == null,
                                  validator: (_) => FormValidators.expiryDate(
                                    _expiryDate,
                                    dateArrived: _dateArrived,
                                  ),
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
                                      if (_submitted) {
                                        _formKey.currentState?.validate();
                                      }
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 12),

                      // Jumlah & Harga Total
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _countCtrl,
                              keyboardType: TextInputType.number,
                              validator: (v) => FormValidators.positiveInt(
                                v,
                                fieldName: 'Jumlah',
                              ),
                              decoration: InputDecoration(
                                labelText: 'Jumlah *',
                                hintText: '0',
                                suffixText: unitHint,
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _priceCtrl,
                              keyboardType: TextInputType.number,
                              validator: (v) => FormValidators.nonNegativeInt(
                                v,
                                fieldName: 'Harga total',
                                allowEmptyAsZero: true,
                              ),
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
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: DatePickerFormField(
                              value: _dateArrived,
                              labelText: 'Tanggal Masuk',
                              displayText: fmt.format(_dateArrived),
                              icon: Icons.login_rounded,
                              validator: (_) => FormValidators.dateNotInFuture(
                                _dateArrived,
                                fieldName: 'Tanggal masuk',
                              ),
                              onTap: () async {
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
                                  if (_submitted) {
                                    _formKey.currentState?.validate();
                                  }
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue:
                                  _suppliers.any((s) => s.id == _supplierId)
                                  ? _supplierId
                                  : null,
                              isExpanded: true,
                              hint: Text(
                                _suppliers.isEmpty
                                    ? 'Belum ada pemasok'
                                    : 'Pilih pemasok',
                                overflow: TextOverflow.ellipsis,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Pemasok *',
                                isDense: true,
                              ),
                              validator: (v) => FormValidators.requiredSupplier(
                                v,
                                hasSuppliers: _suppliers.isNotEmpty,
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
                              onChanged: _suppliers.isEmpty
                                  ? null
                                  : (v) => setState(() => _supplierId = v),
                            ),
                          ),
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
          ),
        ],
      ),
    );
  }

  Widget _buildBpomStatusBanner(BuildContext context, DateFormat fmt) {
    final colorScheme = Theme.of(context).colorScheme;

    if (_lookingUpBpom) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.softBlueBg(context),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Mengambil data produk dari BPOM RI (${_parsedBpom?.nie ?? ''})...',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: colorScheme.primary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (_bpomInfo != null) {
      final info = _bpomInfo!;
      final nieExp = _parsedBpom?.nieExpiryDate ?? info.permitExpiryDate;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.safeBg(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppColors.safe.withValues(alpha: 0.35),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.verified_outlined,
                  size: 15,
                  color: AppColors.safeFg(context),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'BPOM RI • ${info.nie}${info.status.isNotEmpty ? ' (${info.status})' : ''}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.safeFg(context),
                    ),
                  ),
                ),
              ],
            ),
            if (info.productPackage.isNotEmpty || info.registrar.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                [
                  if (info.productPackage.isNotEmpty) info.productPackage,
                  if (info.registrar.isNotEmpty) info.registrar,
                ].join(' • '),
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.safeFg(context).withValues(alpha: 0.9),
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            if (nieExp != null) ...[
              const SizedBox(height: 2),
              Text(
                'Masa berlaku NIE: ${fmt.format(nieExp)} (isi tanggal ED kemasan pada kolom Expiry)',
                style: TextStyle(
                  fontSize: 10.5,
                  color: AppColors.safeFg(context).withValues(alpha: 0.78),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.warningBg(context),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: AppColors.warningFg(context),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _bpomError ?? '',
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.warningFg(context),
              ),
            ),
          ),
          if (_parsedBpom?.nie != null)
            TextButton(
              onPressed: () => _lookupBpomProduct(_parsedBpom!.nie!),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: const Text('Coba Lagi', style: TextStyle(fontSize: 11.5)),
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
