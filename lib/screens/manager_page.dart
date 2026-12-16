import 'dart:async';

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
import 'package:pharmadex/theme/app_colors.dart';
import 'package:pharmadex/utils/expiry_helper.dart';
import 'package:pharmadex/utils/form_validators.dart';
import 'package:pharmadex/widgets/design_components.dart';
import 'package:pharmadex/widgets/item_form_dialog.dart';
import 'package:pharmadex/widgets/sort_bar.dart';

/// Panel Manajer – terinspirasi dari frame "Owner Dashboard" di Best Design.
/// Menampilkan ringkasan aset & estimasi kerugian expired secara realtime,
/// kelola obat, pemasok, koreksi batch menyeluruh, kelola pengguna, dan blind count.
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
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        // ── Manager profile header (matching 07_panel_manajer.png) ─
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: colorScheme.primary,
                  child: Text(
                    userInitials(
                      currentUser.name.isEmpty ? 'Manajer' : currentUser.name,
                    ),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        currentUser.name.isEmpty ? 'Manajer' : currentUser.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 4),
                      StatusBadge(
                        label: currentUser.roleLabel,
                        foregroundColor: colorScheme.primary,
                        backgroundColor: AppColors.softBlueBg(context),
                      ),
                      if (currentUser.contact.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          currentUser.contact,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),

        // ── Owner Asset + Expired Loss Summary (realtime) ──────────
        _OwnerMetricsSection(
          itemService: _itemService,
          batchService: _batchService,
        ),

        const SizedBox(height: 18),

        // ── Management actions (individual elevated cards per 07_panel_manajer.png) ─
        Text(
          'Manajemen Apotek',
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        _ManagerActionCard(
          icon: Icons.medication_rounded,
          iconColor: colorScheme.primary,
          iconBg: AppColors.softBlueBg(context),
          title: 'Kelola Data Obat',
          subtitle: 'Tambah, ubah, atau hapus item obat',
          onTap: () => _openManageItems(context),
        ),
        const SizedBox(height: 10),
        _ManagerActionCard(
          icon: Icons.local_shipping_outlined,
          iconColor: AppColors.safe,
          iconBg: AppColors.safeBg(context),
          title: 'Kelola Data Pemasok',
          subtitle: 'Tambah, ubah, atau hapus pemasok',
          onTap: () => _openManageSuppliers(context),
        ),
        const SizedBox(height: 10),
        _ManagerActionCard(
          icon: Icons.tune_rounded,
          iconColor: AppColors.warning,
          iconBg: AppColors.warningBg(context),
          title: 'Koreksi Stok Batch',
          subtitle: 'Ubah seluruh detail batch dan perbaiki kesalahan pencatatan',
          onTap: () => _showStockCorrectionSheet(context),
        ),
        const SizedBox(height: 10),
        _ManagerActionCard(
          icon: Icons.people_outline_rounded,
          iconColor: colorScheme.primary,
          iconBg: AppColors.softBlueBg(context),
          title: 'Kelola Pengguna',
          subtitle: 'Promosikan tamu ke karyawan atau cabut akses karyawan',
          onTap: () => _showUsersSheet(context),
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
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => BatchCorrectionSheet(
        itemService: _itemService,
        batchService: _batchService,
        supplierService: _supplierService,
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
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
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

// ─────────────────────── Owner Metrics Section (Best Design) ────────────────

class _OwnerMetricsSection extends StatefulWidget {
  const _OwnerMetricsSection({
    required this.itemService,
    required this.batchService,
  });

  final ItemService itemService;
  final BatchService batchService;

  @override
  State<_OwnerMetricsSection> createState() => _OwnerMetricsSectionState();
}

class _OwnerMetricsSectionState extends State<_OwnerMetricsSection> {
  StreamSubscription<List<ItemModel>>? _itemSub;
  final Map<String, StreamSubscription<List<BatchModel>>> _batchSubs = {};
  final Map<String, List<BatchModel>> _batchesByItem = {};
  int _skuCount = 0;

  @override
  void initState() {
    super.initState();
    try {
      _itemSub = widget.itemService.watchItems().listen(
        _onItemsChanged,
        onError: (_) {},
      );
    } catch (_) {
      // Aman saat widget test belum menginisialisasi Firebase untuk ItemService
    }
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
      _batchSubs[item.id] = widget.batchService.watchBatches(item.id).listen(
        (batches) {
          if (!mounted) return;
          setState(() => _batchesByItem[item.id] = batches);
        },
        onError: (_) {},
      );
    }
    if (mounted) setState(() => _skuCount = items.length);
  }

  @override
  void dispose() {
    _itemSub?.cancel();
    for (final sub in _batchSubs.values) {
      sub.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();

    int totalAsset = 0;
    int expiredLoss = 0;
    int expiredCount = 0;
    int nearCount = 0;

    for (final batches in _batchesByItem.values) {
      for (final b in batches) {
        totalAsset += b.totalPurchasePrice;
        if (ExpiryHelper.isExpired(b.expiryDate, now: now)) {
          expiredCount++;
          expiredLoss += b.totalPurchasePrice;
        } else if (ExpiryHelper.isNearExpiry(b.expiryDate, now: now)) {
          nearCount++;
        }
      }
    }

    return Column(
      children: [
        HeroBlueCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Total Aset Persediaan',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 13,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.inventory_2_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                formatRupiah(totalAsset),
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
                    'Nilai persediaan aktif',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    '$_skuCount SKU',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.dangerBg(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AppColors.danger.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Estimasi Kerugian Expired',
                      style: TextStyle(
                        color: AppColors.dangerFg(context),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatRupiah(expiredLoss),
                      style: TextStyle(
                        color: AppColors.dangerFg(context),
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '$expiredCount batch sudah expired  •  $nearCount hampir expired',
                      style: TextStyle(
                        color: AppColors.dangerFg(
                          context,
                        ).withValues(alpha: 0.85),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.warning_rounded,
                  color: AppColors.dangerFg(context),
                  size: 22,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ManagerActionCard extends StatelessWidget {
  const _ManagerActionCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return AccentCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Row(
        children: [
          TintedIconBox(
            icon: icon,
            color: iconColor,
            backgroundColor: iconBg,
            size: 40,
            iconSize: 20,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Icon(
            Icons.chevron_right_rounded,
            color: colorScheme.onSurfaceVariant,
          ),
        ],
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
            title: const Text(
              'Mode Hitung Buta (Opname)',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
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

enum _ManageItemSortBy { name, package, unit }

class _ManageItemsPage extends StatefulWidget {
  const _ManageItemsPage({required this.itemService});

  final ItemService itemService;

  @override
  State<_ManageItemsPage> createState() => _ManageItemsPageState();
}

class _ManageItemsPageState extends State<_ManageItemsPage> {
  String _query = '';
  _ManageItemSortBy _sortBy = _ManageItemSortBy.name;
  bool _ascending = true;
  late final Stream<List<ItemModel>> _itemsStream = widget.itemService
      .watchItems();

  Future<void> _showItemForm({ItemModel? existing}) async {
    final result = await showItemFormDialog(context, existing: existing);
    if (result == null || !mounted) return;

    if (result.name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama obat tidak boleh kosong.')),
      );
      return;
    }

    try {
      final unit = result.unit.isEmpty ? 'unit' : result.unit;
      if (existing == null) {
        await widget.itemService.createItem(
          ItemModel(
            id: '',
            name: result.name,
            desc: result.desc,
            package: result.package,
            unit: unit,
            barcode: result.barcode,
          ),
        );
      } else {
        await widget.itemService.updateItem(existing.id, {
          'name': result.name,
          'desc': result.desc,
          'package': result.package,
          'unit': unit,
          'barcode': result.barcode,
        });
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              existing == null
                  ? 'Obat "${result.name}" berhasil ditambahkan.'
                  : 'Data obat "${result.name}" berhasil diperbarui.',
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
      floatingActionButton: SoftBlueFab(
        heroTag: 'manage_items_fab',
        label: 'Tambah Obat',
        onPressed: () => _showItemForm(),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SearchInputBar(
              hintText: 'Cari nama, kemasan, atau barcode...',
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          CategorizedSortBar<_ManageItemSortBy>(
            options: const [
              SortOption(value: _ManageItemSortBy.name, label: 'Nama Obat'),
              SortOption(value: _ManageItemSortBy.package, label: 'Kemasan'),
              SortOption(value: _ManageItemSortBy.unit, label: 'Satuan'),
            ],
            selectedCategory: _sortBy,
            ascending: _ascending,
            onCategoryChanged: (v) => setState(() => _sortBy = v),
            onDirectionChanged: (asc) => setState(() => _ascending = asc),
          ),
          Expanded(
            child: StreamBuilder<List<ItemModel>>(
              stream: _itemsStream,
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
                      item.package.toLowerCase().contains(_query) ||
                      item.barcode.toLowerCase().contains(_query);
                }).toList();

                items.sort((a, b) {
                  final cmp = switch (_sortBy) {
                    _ManageItemSortBy.name => a.name.toLowerCase().compareTo(
                      b.name.toLowerCase(),
                    ),
                    _ManageItemSortBy.package => a.package
                        .toLowerCase()
                        .compareTo(b.package.toLowerCase()),
                    _ManageItemSortBy.unit => a.unit.toLowerCase().compareTo(
                      b.unit.toLowerCase(),
                    ),
                  };
                  return _ascending ? cmp : -cmp;
                });

                if (items.isEmpty) {
                  return const Center(child: Text('Belum ada data obat.'));
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 84),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return Card(
                      child: ListTile(
                        leading: TintedIconBox(
                          icon: Icons.medication_rounded,
                          color: colorScheme.primary,
                          backgroundColor: AppColors.softBlueBg(context),
                          size: 40,
                          iconSize: 20,
                        ),
                        title: Text(
                          item.name.isEmpty ? '(Tanpa Nama)' : item.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          [
                            if (item.package.isNotEmpty) item.package,
                            if (item.unit.isNotEmpty) 'Satuan: ${item.unit}',
                            if (item.barcode.isNotEmpty) item.barcode,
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

enum _ManageSupplierSortBy { name, type, location }

class _SupplierFormResult {
  const _SupplierFormResult({
    required this.name,
    required this.type,
    required this.location,
    required this.desc,
  });

  final String name;
  final String type;
  final String location;
  final String desc;
}

class _SupplierFormDialog extends StatefulWidget {
  const _SupplierFormDialog({this.existing});

  final SupplierModel? existing;

  @override
  State<_SupplierFormDialog> createState() => _SupplierFormDialogState();
}

class _SupplierFormDialogState extends State<_SupplierFormDialog> {
  final _formKey = GlobalKey<FormState>();
  bool _submitted = false;

  late final TextEditingController _nameCtrl = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late final TextEditingController _typeCtrl = TextEditingController(
    text: widget.existing?.type ?? '',
  );
  late final TextEditingController _locCtrl = TextEditingController(
    text: widget.existing?.location ?? '',
  );
  late final TextEditingController _descCtrl = TextEditingController(
    text: widget.existing?.desc ?? '',
  );

  @override
  void dispose() {
    _nameCtrl.dispose();
    _typeCtrl.dispose();
    _locCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() => _submitted = true);
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop(
      context,
      _SupplierFormResult(
        name: _nameCtrl.text.trim(),
        type: _typeCtrl.text.trim(),
        location: _locCtrl.text.trim(),
        desc: _descCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Tambah Pemasok Baru' : 'Ubah Data Pemasok',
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
                  labelText: 'Nama Pemasok *',
                  hintText: 'Contoh: PT Kimia Farma',
                ),
                validator: (v) => FormValidators.requiredText(
                  v,
                  fieldName: 'Nama pemasok',
                  minLength: 2,
                  maxLength: 100,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _typeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Jenis (mis. Distributor, PBF)',
                ),
                validator: (v) => FormValidators.optionalText(
                  v,
                  fieldName: 'Jenis pemasok',
                  maxLength: 50,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _locCtrl,
                decoration: const InputDecoration(labelText: 'Lokasi / Alamat'),
                validator: (v) => FormValidators.optionalText(
                  v,
                  fieldName: 'Lokasi / alamat',
                  maxLength: 150,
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

class _ManageSuppliersPage extends StatefulWidget {
  const _ManageSuppliersPage({required this.supplierService});

  final SupplierService supplierService;

  @override
  State<_ManageSuppliersPage> createState() => _ManageSuppliersPageState();
}

class _ManageSuppliersPageState extends State<_ManageSuppliersPage> {
  String _query = '';
  _ManageSupplierSortBy _sortBy = _ManageSupplierSortBy.name;
  bool _ascending = true;
  late final Stream<List<SupplierModel>> _suppliersStream = widget
      .supplierService
      .watchSuppliers();

  Future<void> _showSupplierForm({SupplierModel? existing}) async {
    final result = await showDialog<_SupplierFormResult>(
      context: context,
      builder: (_) => _SupplierFormDialog(existing: existing),
    );

    if (result == null || !mounted) return;

    if (result.name.isEmpty) {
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
            name: result.name,
            desc: result.desc,
            type: result.type,
            location: result.location,
          ),
        );
      } else {
        await widget.supplierService.updateSupplier(existing.id, {
          'name': result.name,
          'desc': result.desc,
          'type': result.type,
          'location': result.location,
        });
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              existing == null
                  ? 'Pemasok "${result.name}" berhasil ditambahkan.'
                  : 'Data pemasok "${result.name}" berhasil diperbarui.',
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
      floatingActionButton: SoftBlueFab(
        heroTag: 'manage_suppliers_fab',
        label: 'Tambah Pemasok',
        onPressed: () => _showSupplierForm(),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SearchInputBar(
              hintText: 'Cari nama atau lokasi pemasok...',
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          CategorizedSortBar<_ManageSupplierSortBy>(
            options: const [
              SortOption(
                value: _ManageSupplierSortBy.name,
                label: 'Nama Pemasok',
              ),
              SortOption(value: _ManageSupplierSortBy.type, label: 'Jenis'),
              SortOption(
                value: _ManageSupplierSortBy.location,
                label: 'Lokasi',
              ),
            ],
            selectedCategory: _sortBy,
            ascending: _ascending,
            onCategoryChanged: (v) => setState(() => _sortBy = v),
            onDirectionChanged: (asc) => setState(() => _ascending = asc),
          ),
          Expanded(
            child: StreamBuilder<List<SupplierModel>>(
              stream: _suppliersStream,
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

                suppliers.sort((a, b) {
                  final cmp = switch (_sortBy) {
                    _ManageSupplierSortBy.name => a.name
                        .toLowerCase()
                        .compareTo(b.name.toLowerCase()),
                    _ManageSupplierSortBy.type => a.type
                        .toLowerCase()
                        .compareTo(b.type.toLowerCase()),
                    _ManageSupplierSortBy.location => a.location
                        .toLowerCase()
                        .compareTo(b.location.toLowerCase()),
                  };
                  return _ascending ? cmp : -cmp;
                });

                if (suppliers.isEmpty) {
                  return const Center(child: Text('Belum ada data pemasok.'));
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 84),
                  itemCount: suppliers.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final s = suppliers[index];
                    return Card(
                      child: ListTile(
                        leading: TintedIconBox(
                          icon: Icons.local_shipping_outlined,
                          color: colorScheme.primary,
                          backgroundColor: AppColors.softBlueBg(context),
                          size: 40,
                          iconSize: 20,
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

// ─────────────────────── Full Managerial Batch Correction Sheet ─────────────

/// Lembar koreksi batch penuh khusus manajer:
/// dapat mengubah seluruh data batch (nama, jumlah, pemasok, harga, tanggal masuk,
/// tanggal kedaluwarsa) serta tanggal pencatatan koreksi & alasan wajib.
class BatchCorrectionSheet extends StatefulWidget {
  const BatchCorrectionSheet({
    super.key,
    required this.itemService,
    required this.batchService,
    required this.supplierService,
    required this.stockService,
    required this.managerUid,
    this.initialItemId,
    this.initialBatch,
  });

  final ItemService itemService;
  final BatchService batchService;
  final SupplierService supplierService;
  final StockService stockService;
  final String managerUid;
  final String? initialItemId;
  final BatchModel? initialBatch;

  @override
  State<BatchCorrectionSheet> createState() => _BatchCorrectionSheetState();
}

class _BatchCorrectionSheetState extends State<BatchCorrectionSheet> {
  final _formKey = GlobalKey<FormState>();
  bool _submitted = false;

  late final Stream<List<ItemModel>> _itemsStream = widget.itemService
      .watchItems();
  late final Stream<List<SupplierModel>> _suppliersStream = widget
      .supplierService
      .watchSuppliers();
  Stream<List<BatchModel>>? _batchesStream;

  String? _selectedItemId;
  String? _selectedBatchId;
  int _originalCount = 0;

  final _nameCtrl = TextEditingController();
  final _countCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();

  String _supplierId = '';
  DateTime _dateArrived = DateTime.now();
  DateTime _expiryDate = DateTime.now().add(const Duration(days: 365));
  DateTime _correctionDate = DateTime.now();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedItemId = widget.initialItemId;
    if (_selectedItemId != null) {
      _batchesStream = widget.batchService.watchBatches(
        _selectedItemId!,
        includeZeroCount: true,
      );
    }
    if (widget.initialBatch != null) {
      _populateFromBatch(widget.initialBatch!);
    }
  }

  void _populateFromBatch(BatchModel batch) {
    _selectedBatchId = batch.id;
    _originalCount = batch.count;
    _nameCtrl.text = batch.name;
    _countCtrl.text = '${batch.count}';
    _priceCtrl.text = '${batch.totalPurchasePrice}';
    _supplierId = batch.supplierId;
    _dateArrived = batch.dateArrived;
    _expiryDate = batch.expiryDate;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _countCtrl.dispose();
    _priceCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate({
    required DateTime current,
    required ValueChanged<DateTime> onPicked,
  }) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      onPicked(
        DateTime(
          picked.year,
          picked.month,
          picked.day,
          current.hour,
          current.minute,
        ),
      );
    }
  }

  Future<void> _submit() async {
    setState(() => _submitted = true);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final messenger = ScaffoldMessenger.of(context);
    final itemId = _selectedItemId;
    final batchId = _selectedBatchId;
    if (itemId == null || batchId == null) return;

    final newCount = int.parse(_countCtrl.text.trim());
    final totalPrice = _priceCtrl.text.trim().isEmpty
        ? 0
        : int.parse(_priceCtrl.text.trim());
    final reason = _reasonCtrl.text.trim();

    setState(() => _saving = true);
    try {
      await widget.stockService.correctBatch(
        itemId: itemId,
        batchId: batchId,
        managerUid: widget.managerUid,
        reason: reason,
        name: _nameCtrl.text.trim(),
        newCount: newCount,
        expiryDate: _expiryDate,
        dateArrived: _dateArrived,
        supplierId: _supplierId,
        totalPurchasePrice: totalPrice,
        dateInitiated: _correctionDate,
      );
      if (mounted) {
        Navigator.pop(context);
        messenger.showSnackBar(
          const SnackBar(content: Text('Koreksi batch berhasil disimpan.')),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Gagal melakukan koreksi: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM/yyyy');
    final parsedCount = int.tryParse(_countCtrl.text.trim());
    final delta = parsedCount != null ? parsedCount - _originalCount : 0;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          autovalidateMode: _submitted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Koreksi Batch (Manajer)',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              if (widget.initialBatch == null) ...[
                StreamBuilder<List<ItemModel>>(
                  stream: _itemsStream,
                  builder: (context, itemSnap) {
                    final items = itemSnap.data ?? [];
                    final validItemId = items.any((i) => i.id == _selectedItemId)
                        ? _selectedItemId
                        : null;

                    return DropdownButtonFormField<String>(
                      key: ValueKey('item_$validItemId'),
                      initialValue: validItemId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Pilih Obat',
                      ),
                      validator: (v) =>
                          v == null ? 'Pilih obat terlebih dahulu' : null,
                      items: items
                          .map(
                            (i) => DropdownMenuItem(
                              value: i.id,
                              child: Text(
                                i.name.isEmpty ? i.id : i.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        setState(() {
                          _selectedItemId = v;
                          _selectedBatchId = null;
                          _batchesStream = v == null
                              ? null
                              : widget.batchService.watchBatches(
                                  v,
                                  includeZeroCount: true,
                                );
                        });
                      },
                    );
                  },
                ),
                const SizedBox(height: 12),
                if (_batchesStream != null) ...[
                  StreamBuilder<List<BatchModel>>(
                    stream: _batchesStream,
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
                        key: ValueKey('batch_${_selectedItemId}_$validBatchId'),
                        initialValue: validBatchId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Pilih Batch',
                        ),
                        validator: (v) =>
                            v == null ? 'Pilih batch terlebih dahulu' : null,
                        items: batches.map((b) {
                          final label = b.name.isEmpty ? b.id : b.name;
                          final exp = DateFormat('dd/MM/yy').format(b.expiryDate);
                          return DropdownMenuItem(
                            value: b.id,
                            child: Text(
                              '$label (Stok: ${b.count} • Exp: $exp)',
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (v) {
                          if (v == null) return;
                          final chosen = batches.firstWhere((b) => b.id == v);
                          setState(() => _populateFromBatch(chosen));
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                ],
              ],

              if (_selectedBatchId != null) ...[
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama Batch'),
                  validator: (v) => FormValidators.optionalText(
                    v,
                    fieldName: 'Nama batch',
                    maxLength: 60,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _countCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Jumlah Stok',
                          helperText:
                              'Awal: $_originalCount (${delta >= 0 ? '+$delta' : '$delta'})',
                        ),
                        validator: (v) => FormValidators.nonNegativeInt(
                          v,
                          fieldName: 'Jumlah stok',
                          max: FormValidators.maxStockQty,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _priceCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Harga Total (Rp)',
                          helperText: ' ',
                        ),
                        validator: (v) => FormValidators.nonNegativeInt(
                          v,
                          fieldName: 'Harga total',
                          allowEmptyAsZero: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                StreamBuilder<List<SupplierModel>>(
                  stream: _suppliersStream,
                  builder: (context, supSnap) {
                    final suppliers = supSnap.data ?? [];
                    final validSupId =
                        suppliers.any((s) => s.id == _supplierId)
                        ? _supplierId
                        : null;
                    return DropdownButtonFormField<String>(
                      key: ValueKey('sup_${_selectedBatchId}_$validSupId'),
                      initialValue: validSupId,
                      isExpanded: true,
                      hint: Text(
                        suppliers.isEmpty
                            ? 'Belum ada pemasok terdaftar'
                            : 'Pilih pemasok',
                        overflow: TextOverflow.ellipsis,
                      ),
                      decoration: const InputDecoration(labelText: 'Pemasok *'),
                      validator: (v) => FormValidators.requiredSupplier(
                        v,
                        hasSuppliers: suppliers.isNotEmpty,
                      ),
                      items: suppliers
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
                      onChanged: suppliers.isEmpty
                          ? null
                          : (v) => setState(() => _supplierId = v ?? ''),
                    );
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: DatePickerFormField(
                        value: _dateArrived,
                        labelText: 'Tanggal Masuk',
                        displayText: fmt.format(_dateArrived),
                        icon: Icons.login,
                        onTap: () => _pickDate(
                          current: _dateArrived,
                          onPicked: (d) => setState(() => _dateArrived = d),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DatePickerFormField(
                        value: _expiryDate,
                        labelText: 'Kedaluwarsa',
                        displayText: fmt.format(_expiryDate),
                        icon: Icons.event_busy,
                        onTap: () => _pickDate(
                          current: _expiryDate,
                          onPicked: (d) => setState(() => _expiryDate = d),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DatePickerFormField(
                  value: _correctionDate,
                  labelText: 'Tanggal Koreksi',
                  displayText: fmt.format(_correctionDate),
                  icon: Icons.calendar_month_outlined,
                  onTap: () => _pickDate(
                    current: _correctionDate,
                    onPicked: (d) => setState(() => _correctionDate = d),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _reasonCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Alasan Koreksi (wajib)',
                    hintText: 'Contoh: Selisih hitung opname',
                  ),
                  validator: (v) => FormValidators.requiredText(
                    v,
                    fieldName: 'Alasan koreksi',
                    minLength: 3,
                    maxLength: 250,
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
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Simpan Koreksi'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────── Users Management Sheet ─────────────────────────────

enum _UserSortBy { name, role }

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
  _UserSortBy _sortBy = _UserSortBy.name;
  bool _ascending = true;
  late final Stream<List<UserModel>> _usersStream = widget.userService
      .watchUsers();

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

  int _roleRank(UserModel u) {
    if (u.isManager) return 0;
    if (u.isEmployee) return 1;
    return 2;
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
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: SearchInputBar(
            hintText: 'Cari nama atau email...',
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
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
        CategorizedSortBar<_UserSortBy>(
          options: const [
            SortOption(value: _UserSortBy.name, label: 'Nama Pengguna'),
            SortOption(value: _UserSortBy.role, label: 'Peran'),
          ],
          selectedCategory: _sortBy,
          ascending: _ascending,
          onCategoryChanged: (v) => setState(() => _sortBy = v),
          onDirectionChanged: (asc) => setState(() => _ascending = asc),
        ),
        Expanded(
          child: StreamBuilder<List<UserModel>>(
            stream: _usersStream,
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

              users.sort((a, b) {
                final cmp = switch (_sortBy) {
                  _UserSortBy.name => a.name.toLowerCase().compareTo(
                    b.name.toLowerCase(),
                  ),
                  _UserSortBy.role => _roleRank(a).compareTo(_roleRank(b)),
                };
                return _ascending ? cmp : -cmp;
              });

              if (users.isEmpty) {
                return const Center(child: Text('Tidak ada pengguna sesuai.'));
              }

              return ListView.separated(
                controller: widget.scrollController,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                itemCount: users.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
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
                      title: Text(
                        u.name.isEmpty ? u.uid : u.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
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
