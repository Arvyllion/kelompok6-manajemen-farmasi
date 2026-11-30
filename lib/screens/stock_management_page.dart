import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pharmadex/models/batch_model.dart';
import 'package:pharmadex/models/global_config_model.dart';
import 'package:pharmadex/models/item_model.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/screens/detail_page.dart';
import 'package:pharmadex/services/batch_service.dart';
import 'package:pharmadex/services/config_service.dart';
import 'package:pharmadex/services/item_service.dart';

/// Manajemen Stok – top-right of rough_sketches.png
/// Layout: search bar + filter chips, then a dense item+batch list
class StockManagementPage extends StatefulWidget {
  const StockManagementPage({super.key, required this.currentUser});

  final UserModel currentUser;

  @override
  State<StockManagementPage> createState() => _StockManagementPageState();
}

class _StockManagementPageState extends State<StockManagementPage> {
  final _itemService = ItemService();
  final _batchService = BatchService();
  final _configService = ConfigService();

  String _query = '';
  _StockFilter _filter = _StockFilter.all;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<GlobalConfigModel>(
      stream: _configService.watchConfig(),
      builder: (context, configSnap) {
        final isBlindCount = configSnap.data?.isBlindCountActive ?? false;
        final hideCounts = isBlindCount && !widget.currentUser.isManager;

        return Column(
          children: [
            if (isBlindCount)
              MaterialBanner(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                content: Text(
                  widget.currentUser.isManager
                      ? 'Mode hitung buta aktif untuk karyawan.'
                      : 'Mode hitung buta: jumlah stok disembunyikan.',
                  style: const TextStyle(fontSize: 13),
                ),
                leading: const Icon(Icons.visibility_off, size: 20),
                actions: const [SizedBox.shrink()],
              ),

            // ── Search bar ───────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'Cari nama atau kemasan obat...',
                  prefixIcon: Icon(Icons.search, size: 20),
                  isDense: true,
                  border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
            ),

            // ── Filter chips ─────────────────────────────────────────────
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: Row(
                children: _StockFilter.values.map((f) {
                  final selected = _filter == f;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(f.label),
                      selected: selected,
                      onSelected: (_) => setState(() => _filter = f),
                      avatar: Icon(f.icon, size: 14),
                      visualDensity: VisualDensity.compact,
                    ),
                  );
                }).toList(),
              ),
            ),

            // ── Item list ────────────────────────────────────────────────
            Expanded(
              child: StreamBuilder<List<ItemModel>>(
                stream: _itemService.watchItems(),
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snap.hasError) {
                    return Center(
                      child: Text('Terjadi kesalahan: ${snap.error}'),
                    );
                  }

                  final keyword = _query.toLowerCase();
                  final items = (snap.data ?? []).where((item) {
                    if (keyword.isNotEmpty &&
                        !item.name.toLowerCase().contains(keyword) &&
                        !item.package.toLowerCase().contains(keyword)) {
                      return false;
                    }
                    return true;
                  }).toList();

                  if (items.isEmpty) {
                    return const Center(
                      child: Text('Tidak ada obat yang sesuai.'),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) => _StockItemTile(
                      item: items[index],
                      batchService: _batchService,
                      filter: _filter,
                      hideCounts: hideCounts,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => DetailPage(
                            item: items[index],
                            currentUser: widget.currentUser,
                            isBlindCountActive: isBlindCount,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

enum _StockFilter {
  all('Semua', Icons.list_alt),
  nearExpiry('Hampir Exp.', Icons.warning_amber_rounded),
  expired('Kedaluwarsa', Icons.dangerous_outlined),
  lowStock('Stok Rendah', Icons.trending_down);

  const _StockFilter(this.label, this.icon);
  final String label;
  final IconData icon;
}

class _StockItemTile extends StatelessWidget {
  const _StockItemTile({
    required this.item,
    required this.batchService,
    required this.filter,
    required this.hideCounts,
    required this.onTap,
  });

  final ItemModel item;
  final BatchService batchService;
  final _StockFilter filter;
  final bool hideCounts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<BatchModel>>(
      stream: batchService.watchBatches(item.id),
      builder: (context, snap) {
        final batches = snap.data ?? [];
        final now = DateTime.now();
        final soon = now.add(const Duration(days: 30));
        final total = batches.fold<int>(0, (s, b) => s + b.count);

        final hasExpired = batches.any((b) => b.expiryDate.isBefore(now));
        final hasNear = batches.any(
          (b) => !b.expiryDate.isBefore(now) && b.expiryDate.isBefore(soon),
        );

        final passesFilter = switch (filter) {
          _StockFilter.all => true,
          _StockFilter.nearExpiry => hasNear,
          _StockFilter.expired => hasExpired,
          _StockFilter.lowStock => total < 10,
        };
        if (!passesFilter) return const SizedBox.shrink();

        final colorScheme = Theme.of(context).colorScheme;

        Color? accent;
        IconData statusIcon = Icons.inventory_2_outlined;
        if (hasExpired) {
          accent = Colors.red;
          statusIcon = Icons.dangerous_outlined;
        } else if (hasNear) {
          accent = Colors.orange;
          statusIcon = Icons.warning_amber_rounded;
        }

        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: (accent ?? colorScheme.primary)
                          .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      statusIcon,
                      color: accent ?? colorScheme.primary,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name.isEmpty ? '(Tanpa Nama)' : item.name,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${batches.length} batch  •  ${item.package.isEmpty ? item.unit : item.package}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (batches.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Exp. terdekat: ${DateFormat('dd/MM/yyyy').format(batches.first.expiryDate)}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: hasExpired
                                      ? Colors.red
                                      : hasNear
                                      ? Colors.orange
                                      : colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        hideCounts ? '•••' : '$total',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: accent ?? colorScheme.primary,
                        ),
                      ),
                      Text(
                        item.unit.isEmpty ? 'unit' : item.unit,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right,
                    color: colorScheme.onSurfaceVariant,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
