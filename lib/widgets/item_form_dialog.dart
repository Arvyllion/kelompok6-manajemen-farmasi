import 'package:flutter/material.dart';
import 'package:pharmadex/models/item_model.dart';
import 'package:pharmadex/utils/form_validators.dart';

class ItemFormResult {
  const ItemFormResult({
    required this.name,
    required this.package,
    required this.unit,
    required this.desc,
    required this.barcode,
  });

  final String name;
  final String package;
  final String unit;
  final String desc;
  final String barcode;
}

/// Dialog tambah / ubah obat yang aman dari error lifecycle controller.
/// Dapat digunakan oleh karyawan (tambah obat) maupun manajer (tambah & ubah).
Future<ItemFormResult?> showItemFormDialog(
  BuildContext context, {
  ItemModel? existing,
  String initialBarcode = '',
}) {
  return showDialog<ItemFormResult>(
    context: context,
    builder: (_) =>
        _ItemFormDialog(existing: existing, initialBarcode: initialBarcode),
  );
}

class _ItemFormDialog extends StatefulWidget {
  const _ItemFormDialog({this.existing, this.initialBarcode = ''});

  final ItemModel? existing;
  final String initialBarcode;

  @override
  State<_ItemFormDialog> createState() => _ItemFormDialogState();
}

class _ItemFormDialogState extends State<_ItemFormDialog> {
  final _formKey = GlobalKey<FormState>();
  bool _submitted = false;

  late final TextEditingController _nameCtrl = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late final TextEditingController _packageCtrl = TextEditingController(
    text: widget.existing?.package ?? '',
  );
  late final TextEditingController _unitCtrl = TextEditingController(
    text: widget.existing?.unit ?? '',
  );
  late final TextEditingController _barcodeCtrl = TextEditingController(
    text: widget.existing?.barcode.isNotEmpty == true
        ? widget.existing!.barcode
        : widget.initialBarcode,
  );
  late final TextEditingController _descCtrl = TextEditingController(
    text: widget.existing?.desc ?? '',
  );

  @override
  void dispose() {
    _nameCtrl.dispose();
    _packageCtrl.dispose();
    _unitCtrl.dispose();
    _barcodeCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() => _submitted = true);
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop(
      context,
      ItemFormResult(
        name: _nameCtrl.text.trim(),
        package: _packageCtrl.text.trim(),
        unit: _unitCtrl.text.trim(),
        desc: _descCtrl.text.trim(),
        barcode: _barcodeCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Tambah Obat Baru' : 'Ubah Data Obat',
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          autovalidateMode: _submitted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama Obat *',
                  hintText: 'Contoh: Paracetamol 500 mg',
                ),
                validator: (v) => FormValidators.requiredText(
                  v,
                  fieldName: 'Nama obat',
                  minLength: 2,
                  maxLength: 100,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _packageCtrl,
                decoration: const InputDecoration(
                  labelText: 'Kemasan / Bentuk (mis. Tablet, Sirup)',
                ),
                validator: (v) => FormValidators.optionalText(
                  v,
                  fieldName: 'Kemasan / bentuk',
                  maxLength: 50,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _unitCtrl,
                decoration: const InputDecoration(
                  labelText: 'Satuan (mis. strip, botol, pcs)',
                ),
                validator: (v) => FormValidators.optionalText(
                  v,
                  fieldName: 'Satuan',
                  maxLength: 30,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _barcodeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Kode Barcode / QR (opsional)',
                  prefixIcon: Icon(Icons.qr_code, size: 18),
                ),
                validator: (v) => FormValidators.optionalText(
                  v,
                  fieldName: 'Kode barcode',
                  maxLength: 80,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Deskripsi'),
                validator: (v) => FormValidators.optionalText(
                  v,
                  fieldName: 'Deskripsi',
                  maxLength: 300,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Simpan')),
      ],
    );
  }
}
