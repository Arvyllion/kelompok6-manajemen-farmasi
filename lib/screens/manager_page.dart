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
import 'package:pharmadex/services/user_service.dart';

/// Panel Manajer – row 2 col 3 of rough_sketches.png
/// Realtime management for items, suppliers, stock corrections, users, and blind count.
class ManagerPage extends StatelessWidget {
  ManagerPage({
    super.key,
    required this.currentUser,
    ConfigService? configService,
    UserService? userService,
    ItemService? itemService,
    SupplierService? supplierService,
    BatchService? batchService,
    StockService? stockService,
  }) : _configService = configService ?? ConfigService(),
       _userService = userService ?? UserService(),
       _itemService = itemService ?? ItemService(),
       _supplierService = supplierService ?? SupplierService(),
       _batchService = batchService ?? BatchService(),
       _stockService = stockService ?? StockService();

  final UserModel currentUser;
  final ConfigService _configService;
  final UserService _userService;
  final ItemService _itemService;
  final SupplierService _supplierService;
  final BatchService _batchService;
  final StockService _stockService;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // ── Manager profile card ───────────────────────────────────
        Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: colorScheme.primaryContainer,
              child: Icon(Icons.shield, color: colorScheme.primary),
            ),
            title: Text(
              currentUser.name.isEmpty ? 'Manajer' : currentUser.name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              currentUser.contact.isEmpty
                  ? currentUser.roleLabel
                  : '${currentUser.roleLabel}  •  ${currentUser.contact}',
            ),
          ),
        ),

        const SizedBox(height: 16),

        // ── Management actions ─────────────────────────────────────
        Card(
          child: Column(
            children: [
              ListTile(
                leading: Icon(Icons.medication, color: colorScheme.primary),
                title: const Text('Kelola Data Obat'),
                subtitle: const Text('Tambah, ubah, atau hapus item obat'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openManageItems(context),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  Icons.local_shipping_outlined,
                  color: colorScheme.primary,
                ),
                title: const Text('Kelola Data Pemasok'),
                subtitle: const Text('Tambah, ubah, atau hapus pemasok'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openManageSuppliers(context),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.tune, color: colorScheme.primary),
                title: const Text('Koreksi Stok Batch'),
                subtitle: const Text(
                  'Perbaiki kesalahan pencatatan stok karyawan',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showStockCorrectionSheet(context),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.people, color: colorScheme.primary),
                title: const Text('Kelola Pengguna'),
                subtitle: const Text(
                  'Promosikan tamu ke karyawan atau cabut akses karyawan',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showUsersSheet(context),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // ── Blind count toggle (realtime) ──────────────────────────
        _BlindCountCard(configService: _configService),
      ],
    );
  }

  void _openManageItems(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _ManageItemsPage(itemService: _itemService),
      ),
    );
  }

  void _openManageSuppliers(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _ManageSuppliersPage(supplierService: _supplierService),
      ),
    );
  }

  void _showStockCorrectionSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _StockCorrectionSheet(
        itemService: _itemService,
        batchService: _batchService,
        stockService: _stockService,
        managerUid: currentUser.uid,
      ),
    );
  }

  void _showUsersSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        builder: (ctx, controller) => _UsersSheet(
          userService: _userService,
          scrollController: controller,
          currentManagerUid: currentUser.uid,
        ),
      ),
    );
  }
}

// ─────────────────────── Blind Count Card (Optimistic + Realtime) ───────────

class _BlindCountCard extends StatefulWidget {
  const _BlindCountCard({required this.configService});

  final ConfigService configService;

  @override
  State<_BlindCountCard> createState() => _BlindCountCardState();
}

class _BlindCountCardState extends State<_BlindCountCard> {
  bool? _optimisticValue;

  Future<void> _toggle(bool next) async {
    setState(() => _optimisticValue = next);
    try {
      await widget.configService.setBlindCount(next);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengubah mode hitung buta: $e')),
      );
    } finally {
      if (mounted) setState(() => _optimisticValue = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return StreamBuilder<GlobalConfigModel>(
      stream: widget.configService.watchConfig(),
      builder: (context, snap) {
        final isBlindCount =
            _optimisticValue ?? (snap.data?.isBlindCountActive ?? false);
        return Card(
          child: SwitchListTile(
            secondary: Icon(
              Icons.visibility_off_outlined,
              color: isBlindCount ? colorScheme.primary : null,
            ),
            title: const Text('Mode Hitung Buta (Opname)'),
            subtitle: Text(
              isBlindCount
                  ? 'Aktif – jumlah stok disembunyikan dari karyawan'
                  : 'Nonaktif – karyawan dapat melihat jumlah stok',
              style: TextStyle(
                color: isBlindCount ? colorScheme.primary : null,
              ),
            ),
            value: isBlindCount,
            onChanged: _toggle,
          ),
        );
      },
    );
  }
}

// ─────────────────────── Manage Items Page ──────────────────────────────────

class _ManageItemsPage extends StatefulWidget {
  const _ManageItemsPage({required this.itemService});

  final ItemService itemService;

  @override
  State<_ManageItemsPage> createState() => _ManageItemsPageState();
}

class _ManageItemsPageState extends State<_ManageItemsPage> {
  String _query = '';

  Future<void> _showItemForm({ItemModel? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final packageCtrl = TextEditingController(text: existing?.package ?? '');
    final unitCtrl = TextEditingController(text: existing?.unit ?? '');
    final descCtrl = TextEditingController(text: existing?.desc ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Tambah Obat Baru' : 'Ubah Data Obat'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama Obat *',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: packageCtrl,
                decoration: const InputDecoration(
                  labelText: 'Kemasan / Bentuk (mis. Tablet, Sirup)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: unitCtrl,
                decoration: const InputDecoration(
                  labelText: 'Satuan (mis. strip, botol, pcs)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Deskripsi',
                  border: OutlineInputBorder(),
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
    );

    if (saved != true || !mounted) {
      nameCtrl.dispose();
      packageCtrl.dispose();
      unitCtrl.dispose();
      descCtrl.dispose();
      return;
    }

    final name = nameCtrl.text.trim();
    final pkg = packageCtrl.text.trim();
    final unit = unitCtrl.text.trim();
    final desc = descCtrl.text.trim();
    nameCtrl.dispose();
    packageCtrl.dispose();
    unitCtrl.dispose();
    descCtrl.dispose();

    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama obat tidak boleh kosong.')),
      );
      return;
    }

    try {
      if (existing == null) {
        await widget.itemService.createItem(
          ItemModel(
            id: '',
            name: name,
            desc: desc,
            package: pkg,
            unit: unit.isEmpty ? 'unit' : unit,
          ),
        );
      } else {
        await widget.itemService.updateItem(existing.id, {
          'name': name,
          'desc': desc,
          'package': pkg,
          'unit': unit.isEmpty ? 'unit' : unit,
        });
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              existing == null
                  ? 'Obat "$name" berhasil ditambahkan.'
                  : 'Data obat "$name" berhasil diperbarui.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menyimpan obat: $e')),
        );
      }
    }
  }

  Future<void> _confirmDelete(ItemModel item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Obat'),
        content: Text(
          'Hapus "${item.name}" dari daftar obat? Tindakan ini tidak dapat dibatalkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await widget.itemService.deleteItem(item.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Obat "${item.name}" berhasil dihapus.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menghapus obat: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Kelola Data Obat')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Tambah Obat'),
        onPressed: () => _showItemForm(),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Cari nama atau kemasan obat...',
                prefixIcon: Icon(Icons.search, size: 20),
                isDense: true,
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<ItemModel>>(
              stream: widget.itemService.watchItems(),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting &&
                    !snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return Center(
                    child: Text('Gagal memuat data obat: ${snap.error}'),
                  );
                }

                final items = (snap.data ?? []).where((item) {
                  if (_query.isEmpty) return true;
                  return item.name.toLowerCase().contains(_query) ||
                      item.package.toLowerCase().contains(_query);
                }).toList();

                if (items.isEmpty) {
                  return const Center(child: Text('Belum ada data obat.'));
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 80),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: colorScheme.primaryContainer,
                          child: Icon(
                            Icons.medication,
                            color: colorScheme.primary,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          item.name.isEmpty ? '(Tanpa Nama)' : item.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          [
                            if (item.package.isNotEmpty) item.package,
                            if (item.unit.isNotEmpty) 'Satuan: ${item.unit}',
                          ].join('  •  '),
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) {
                            if (v == 'edit') _showItemForm(existing: item);
                            if (v == 'delete') _confirmDelete(item);
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'edit',
                              child: Row(
                                children: [
                                  Icon(Icons.edit_outlined, size: 18),
                                  SizedBox(width: 10),
                                  Text('Ubah'),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                    color: Colors.red,
                                  ),
                                  SizedBox(width: 10),
                                  Text(
                                    'Hapus',
                                    style: TextStyle(color: Colors.red),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────── Manage Suppliers Page ──────────────────────────────

class _ManageSuppliersPage extends StatefulWidget {
  const _ManageSuppliersPage({required this.supplierService});

  final SupplierService supplierService;

  @override
  State<_ManageSuppliersPage> createState() => _ManageSuppliersPageState();
}

class _ManageSuppliersPageState extends State<_ManageSuppliersPage> {
  String _query = '';

  Future<void> _showSupplierForm({SupplierModel? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final typeCtrl = TextEditingController(text: existing?.type ?? '');
    final locCtrl = TextEditingController(text: existing?.location ?? '');
    final descCtrl = TextEditingController(text: existing?.desc ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          existing == null ? 'Tambah Pemasok Baru' : 'Ubah Data Pemasok',
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama Pemasok *',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: typeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Jenis (mis. Distributor, PBF)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: locCtrl,
                decoration: const InputDecoration(
                  labelText: 'Lokasi / Alamat',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Deskripsi',
                  border: OutlineInputBorder(),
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
    );

    if (saved != true || !mounted) {
      nameCtrl.dispose();
      typeCtrl.dispose();
      locCtrl.dispose();
      descCtrl.dispose();
      return;
    }

    final name = nameCtrl.text.trim();
    final type = typeCtrl.text.trim();
    final loc = locCtrl.text.trim();
    final desc = descCtrl.text.trim();
    nameCtrl.dispose();
    typeCtrl.dispose();
    locCtrl.dispose();
    descCtrl.dispose();

    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama pemasok tidak boleh kosong.')),
      );
      return;
    }

    try {
      if (existing == null) {
        await widget.supplierService.createSupplier(
          SupplierModel(
            id: '',
            name: name,
            desc: desc,
            type: type,
            location: loc,
          ),
        );
      } else {
        await widget.supplierService.updateSupplier(existing.id, {
          'name': name,
          'desc': desc,
          'type': type,
          'location': loc,
        });
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              existing == null
                  ? 'Pemasok "$name" berhasil ditambahkan.'
                  : 'Data pemasok "$name" berhasil diperbarui.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menyimpan pemasok: $e')),
        );
      }
    }
  }

  Future<void> _confirmDelete(SupplierModel supplier) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Pemasok'),
        content: Text('Hapus "${supplier.name}" dari daftar pemasok?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await widget.supplierService.deleteSupplier(supplier.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Pemasok "${supplier.name}" berhasil dihapus.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menghapus pemasok: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Kelola Data Pemasok')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Tambah Pemasok'),
        onPressed: () => _showSupplierForm(),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Cari nama atau lokasi pemasok...',
                prefixIcon: Icon(Icons.search, size: 20),
                isDense: true,
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<SupplierModel>>(
              stream: widget.supplierService.watchSuppliers(),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting &&
                    !snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return Center(
                    child: Text('Gagal memuat pemasok: ${snap.error}'),
                  );
                }

                final suppliers = (snap.data ?? []).where((s) {
                  if (_query.isEmpty) return true;
                  return s.name.toLowerCase().contains(_query) ||
                      s.location.toLowerCase().contains(_query) ||
                      s.type.toLowerCase().contains(_query);
                }).toList();

                if (suppliers.isEmpty) {
                  return const Center(child: Text('Belum ada data pemasok.'));
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 80),
                  itemCount: suppliers.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final s = suppliers[index];
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: colorScheme.primaryContainer,
                          child: Icon(
                            Icons.local_shipping_outlined,
                            color: colorScheme.primary,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          s.name.isEmpty ? '(Tanpa Nama)' : s.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          [
                            if (s.type.isNotEmpty) s.type,
                            if (s.location.isNotEmpty) s.location,
                          ].join('  •  '),
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) {
                            if (v == 'edit') _showSupplierForm(existing: s);
                            if (v == 'delete') _confirmDelete(s);
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'edit',
                              child: Row(
                                children: [
                                  Icon(Icons.edit_outlined, size: 18),
                                  SizedBox(width: 10),
                                  Text('Ubah'),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                    color: Colors.red,
                                  ),
                                  SizedBox(width: 10),
                                  Text(
                                    'Hapus',
                                    style: TextStyle(color: Colors.red),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────── Stock Correction Sheet ─────────────────────────────

class _StockCorrectionSheet extends StatefulWidget {
  const _StockCorrectionSheet({
    required this.itemService,
    required this.batchService,
    required this.stockService,
    required this.managerUid,
  });

  final ItemService itemService;
  final BatchService batchService;
  final StockService stockService;
  final String managerUid;

  @override
  State<_StockCorrectionSheet> createState() => _StockCorrectionSheetState();
}

class _StockCorrectionSheetState extends State<_StockCorrectionSheet> {
  String? _selectedItemId;
  String? _selectedBatchId;
  bool _isAddition = true;
  final _qtyCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final itemId = _selectedItemId;
    final batchId = _selectedBatchId;
    final qty = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
    final reason = _reasonCtrl.text.trim();

    if (itemId == null || batchId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih obat dan batch terlebih dahulu.')),
      );
      return;
    }
    if (qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Jumlah perubahan harus lebih dari 0.')),
      );
      return;
    }
    if (reason.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Alasan koreksi wajib diisi.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await widget.stockService.correctStock(
        itemId: itemId,
        batchId: batchId,
        delta: _isAddition ? qty : -qty,
        managerUid: widget.managerUid,
        reason: reason,
      );
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Koreksi stok berhasil dicatat.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal melakukan koreksi: $e')),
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
              'Koreksi Stok Batch',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            StreamBuilder<List<ItemModel>>(
              stream: widget.itemService.watchItems(),
              builder: (context, itemSnap) {
                final items = itemSnap.data ?? [];
                final validItemId =
                    items.any((i) => i.id == _selectedItemId)
                    ? _selectedItemId
                    : null;

                return DropdownButtonFormField<String>(
                  initialValue: validItemId,
                  decoration: const InputDecoration(
                    labelText: 'Pilih Obat',
                    border: OutlineInputBorder(),
                  ),
                  items: items
                      .map(
                        (i) => DropdownMenuItem(
                          value: i.id,
                          child: Text(i.name.isEmpty ? i.id : i.name),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() {
                    _selectedItemId = v;
                    _selectedBatchId = null;
                  }),
                );
              },
            ),
            const SizedBox(height: 12),
            if (_selectedItemId != null) ...[
              StreamBuilder<List<BatchModel>>(
                stream: widget.batchService.watchBatches(
                  _selectedItemId!,
                  includeZeroCount: true,
                ),
                builder: (context, batchSnap) {
                  final batches = batchSnap.data ?? [];
                  final validBatchId =
                      batches.any((b) => b.id == _selectedBatchId)
                      ? _selectedBatchId
                      : null;

                  if (batches.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('Obat ini belum memiliki batch.'),
                    );
                  }

                  return DropdownButtonFormField<String>(
                    initialValue: validBatchId,
                    decoration: const InputDecoration(
                      labelText: 'Pilih Batch',
                      border: OutlineInputBorder(),
                    ),
                    items: batches.map((b) {
                      final label = b.name.isEmpty ? b.id : b.name;
                      final exp = DateFormat('dd/MM/yy').format(b.expiryDate);
                      return DropdownMenuItem(
                        value: b.id,
                        child: Text('$label (Stok: ${b.count} • Exp: $exp)'),
                      );
                    }).toList(),
                    onChanged: (v) => setState(() => _selectedBatchId = v),
                  );
                },
              ),
              const SizedBox(height: 12),
            ],
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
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
                selected: {_isAddition},
                onSelectionChanged: (sel) =>
                    setState(() => _isAddition = sel.first),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _qtyCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Jumlah Perubahan',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reasonCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Alasan Koreksi (wajib)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Simpan Koreksi'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────── Users Management Sheet ─────────────────────────────

class _UsersSheet extends StatefulWidget {
  const _UsersSheet({
    required this.userService,
    required this.scrollController,
    required this.currentManagerUid,
  });

  final UserService userService;
  final ScrollController scrollController;
  final String currentManagerUid;

  @override
  State<_UsersSheet> createState() => _UsersSheetState();
}

class _UsersSheetState extends State<_UsersSheet> {
  String _query = '';
  _UserRoleFilter _filter = _UserRoleFilter.all;

  /// Aturan peran:
  /// - Tamu -> hanya boleh dipromosikan ke Karyawan (bukan Manajer)
  /// - Karyawan -> hanya boleh diturunkan ke Tamu
  /// - Manajer -> tidak dapat diubah perannya
  Future<void> _changeRole(UserModel target, {required bool toEmployee}) async {
    if (target.isManager || target.uid == widget.currentManagerUid) return;

    final actionTitle = toEmployee ? 'Jadikan Karyawan' : 'Turunkan ke Tamu';
    final message = toEmployee
        ? 'Berikan akses Karyawan kepada "${target.name.isEmpty ? target.uid : target.name}"?'
        : 'Cabut akses Karyawan dari "${target.name.isEmpty ? target.uid : target.name}" dan ubah menjadi Tamu?';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(actionTitle),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Konfirmasi'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await widget.userService.setUserRole(
        uid: target.uid,
        role: toEmployee ? 'employee' : 'guest',
        hasAdmin: false,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              toEmployee
                  ? '${target.name.isEmpty ? target.uid : target.name} sekarang adalah Karyawan.'
                  : 'Akses ${target.name.isEmpty ? target.uid : target.name} telah diubah menjadi Tamu.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengubah peran pengguna: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      children: [
        Container(
          margin: const EdgeInsets.symmetric(vertical: 10),
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            'Kelola Pengguna',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Cari nama atau email...',
              prefixIcon: Icon(Icons.search, size: 20),
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: _UserRoleFilter.values.map((f) {
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilterChip(
                  label: Text(f.label),
                  selected: _filter == f,
                  onSelected: (_) => setState(() => _filter = f),
                  visualDensity: VisualDensity.compact,
                ),
              );
            }).toList(),
          ),
        ),
        Expanded(
          child: StreamBuilder<List<UserModel>>(
            stream: widget.userService.watchUsers(),
            builder: (ctx, snap) {
              if (snap.connectionState == ConnectionState.waiting &&
                  !snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) {
                return Center(
                  child: Text('Gagal memuat pengguna: ${snap.error}'),
                );
              }

              final users = (snap.data ?? []).where((u) {
                final matchesRole = switch (_filter) {
                  _UserRoleFilter.all => true,
                  _UserRoleFilter.guest => u.isGuest,
                  _UserRoleFilter.employee => u.isEmployee,
                  _UserRoleFilter.manager => u.isManager,
                };
                if (!matchesRole) return false;
                if (_query.isEmpty) return true;
                return u.name.toLowerCase().contains(_query) ||
                    u.contact.toLowerCase().contains(_query);
              }).toList();

              if (users.isEmpty) {
                return const Center(child: Text('Tidak ada pengguna sesuai.'));
              }

              return ListView.separated(
                controller: widget.scrollController,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                itemCount: users.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final u = users[index];
                  final isSelf = u.uid == widget.currentManagerUid;

                  Widget trailing;
                  if (isSelf) {
                    trailing = const Chip(
                      label: Text('Anda'),
                      visualDensity: VisualDensity.compact,
                    );
                  } else if (u.isManager) {
                    trailing = const Chip(
                      label: Text('Manajer'),
                      visualDensity: VisualDensity.compact,
                    );
                  } else if (u.isGuest) {
                    trailing = FilledButton.tonal(
                      onPressed: () => _changeRole(u, toEmployee: true),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text('Jadikan Karyawan'),
                    );
                  } else {
                    // u.isEmployee
                    trailing = OutlinedButton(
                      onPressed: () => _changeRole(u, toEmployee: false),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: Colors.red,
                      ),
                      child: const Text('Cabut Akses'),
                    );
                  }

                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: u.isManager
                            ? colorScheme.primaryContainer
                            : colorScheme.surfaceContainerHighest,
                        child: Icon(
                          u.isManager ? Icons.shield : Icons.person,
                          color: u.isManager
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                          size: 18,
                        ),
                      ),
                      title: Text(u.name.isEmpty ? u.uid : u.name),
                      subtitle: Text(
                        u.contact.isEmpty
                            ? u.roleLabel
                            : '${u.roleLabel}  •  ${u.contact}',
                      ),
                      trailing: trailing,
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

enum _UserRoleFilter {
  all('Semua'),
  guest('Tamu'),
  employee('Karyawan'),
  manager('Manajer');

  const _UserRoleFilter(this.label);
  final String label;
}
