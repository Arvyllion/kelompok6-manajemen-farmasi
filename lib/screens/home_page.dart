import 'package:flutter/material.dart';
import 'package:pharmadex/models/batch_model.dart';
import 'package:pharmadex/models/global_config_model.dart';
import 'package:pharmadex/models/item_model.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/screens/detail_page.dart';
import 'package:pharmadex/services/batch_service.dart';
import 'package:pharmadex/services/config_service.dart';
import 'package:pharmadex/services/item_service.dart';
import 'package:intl/intl.dart';

/// Dashboard/Home – Row 1 Col 3 of rough_sketches.png
/// Layout: 3 stat summary chips, blind-count banner, search toggle, item list
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.currentUser});

  final UserModel currentUser;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _itemService = ItemService();
  final _batchService = BatchService();
  final _configService = ConfigService();

  String _query = '';
  bool _showSearch = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return StreamBuilder<GlobalConfigModel>(
      stream: _configService.watchConfig(),
      builder: (context, configSnapshot) {
        final isBlindCount = configSnapshot.data?.isBlindCountActive ?? false;
        final hideCounts = isBlindCount && !widget.currentUser.isManager;

        return Column(
          children: [
            // ── Blind-count banner ───────────────────────────────────────
            if (isBlindCount)
              MaterialBanner(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                content: Text(
                  widget.currentUser.isManager
                      ? 'Mode hitung buta aktif untuk karyawan.'
                      : 'Mode hitung buta: jumlah stok disembunyikan.',
                  style: const TextStyle(fontSize: 13),
                ),
                leading: const Icon(Icons.visibility_off, size: 20),
                actions: const [SizedBox.shrink()],
              ),

            // ── 3-stat summary row ───────────────────────────────────────
            _SummaryRow(
              itemService: _itemService,
              batchService: _batchService,
              hideCounts: hideCounts,
            ),

            // ── Search + filter toggle bar ───────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: AnimatedCrossFade(
                      duration: const Duration(milliseconds: 200),
                      crossFadeState: _showSearch
                          ? CrossFadeState.showSecond
                          : CrossFadeState.showFirst,
                      firstChild: const SizedBox.shrink(),
                      secondChild: TextField(
                        autofocus: true,
                        decoration: const InputDecoration(
                          hintText: 'Cari nama obat...',
                          isDense: true,
                          border: OutlineInputBorder(),
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        onChanged: (v) => setState(() => _query = v.trim()),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      _showSearch ? Icons.close : Icons.search,
                      color: colorScheme.primary,
                    ),
                    tooltip: _showSearch ? 'Tutup pencarian' : 'Cari obat',
                    onPressed: () => setState(() {
                      _showSearch = !_showSearch;
                      if (!_showSearch) _query = '';
                    }),
                  ),
                ],
              ),
            ),

            // ── Item list ────────────────────────────────────────────────
            Expanded(
              child: StreamBuilder<List<ItemModel>>(
                stream: _itemService.watchItems(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Text('Gagal memuat: ${snapshot.error}'),
                    );
                  }

                  final keyword = _query.toLowerCase();
                  final items = (snapshot.data ?? []).where((item) {
                    if (keyword.isEmpty) return true;
                    return item.name.toLowerCase().contains(keyword) ||
                        item.package.toLowerCase().contains(keyword);
                  }).toList();

                  if (items.isEmpty) {
                    return const Center(
                      child: Text('Belum ada data obat di apotek.'),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return _ItemCard(
                        item: item,
                        batchService: _batchService,
                        hideCounts: hideCounts,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => DetailPage(
                              item: item,
                              currentUser: widget.currentUser,
                              isBlindCountActive: isBlindCount,
                            ),
                          ),
                        ),
                      );
                    },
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

// ─────────────────────── Summary Row ────────────────────────────────────────

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.itemService,
    required this.batchService,
    required this.hideCounts,
  });

  final ItemService itemService;
  final BatchService batchService;
  final bool hideCounts;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ItemModel>>(
      stream: itemService.watchItems(),
      builder: (context, snapshot) {
        final items = snapshot.data ?? [];

        return FutureBuilder<_StockSummary>(
          future: _computeSummary(items),
          builder: (context, sumSnap) {
            final s = sumSnap.data ?? _StockSummary(0, 0, 0);
            return Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Row(
                children: [
                  _StatChip(
                    label: 'Total Jenis',
                    value: hideCounts ? '•••' : '${items.length}',
                    icon: Icons.medication,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  _StatChip(
                    label: 'Hampir Exp.',
                    value: hideCounts ? '•••' : '${s.nearExpiry}',
                    icon: Icons.warning_amber_rounded,
                    color: Colors.orange,
                  ),
                  const SizedBox(width: 8),
                  _StatChip(
                    label: 'Kedaluwarsa',
                    value: hideCounts ? '•••' : '${s.expired}',
                    icon: Icons.dangerous_outlined,
                    color: Colors.red,
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<_StockSummary> _computeSummary(List<ItemModel> items) async {
    int nearExpiry = 0;
    int expired = 0;
    final now = DateTime.now();
    final soon = now.add(const Duration(days: 30));

    for (final item in items) {
      final batches = await batchService.watchBatches(item.id).first;
      for (final b in batches) {
        if (b.expiryDate.isBefore(now)) {
          expired++;
        } else if (b.expiryDate.isBefore(soon)) {
          nearExpiry++;
        }
      }
    }
    return _StockSummary(items.length, nearExpiry, expired);
  }
}

class _StockSummary {
  _StockSummary(this.total, this.nearExpiry, this.expired);
  final int total;
  final int nearExpiry;
  final int expired;
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(height: 4),
            Text(
              value,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: color.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────── Item Card ──────────────────────────────────────────

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.item,
    required this.batchService,
    required this.hideCounts,
    required this.onTap,
  });

  final ItemModel item;
  final BatchService batchService;
  final bool hideCounts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: colorScheme.primaryContainer,
                child: Icon(
                  Icons.medication,
                  color: colorScheme.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: StreamBuilder<List<BatchModel>>(
                  stream: batchService.watchBatches(item.id),
                  builder: (context, snap) {
                    final batches = snap.data ?? [];
                    final now = DateTime.now();
                    final nearestExpiry = batches.isNotEmpty
                        ? batches
                            .reduce(
                              (a, b) => a.expiryDate.isBefore(b.expiryDate)
                                  ? a
                                  : b,
                            )
                            .expiryDate
                        : null;

                    final isExpired =
                        nearestExpiry != null &&
                        nearestExpiry.isBefore(now);
                    final isNear =
                        nearestExpiry != null &&
                        !isExpired &&
                        nearestExpiry
                            .isBefore(now.add(const Duration(days: 30)));

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name.isEmpty ? '(Tanpa Nama)' : item.name,
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Text(
                              item.package.isEmpty
                                  ? item.unit
                                  : item.package,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (nearestExpiry != null) ...[
                              const SizedBox(width: 6),
                              const Text('•',
                                  style: TextStyle(fontSize: 10)),
                              const SizedBox(width: 6),
                              Text(
                                'Exp: ${DateFormat('dd/MM/yyyy').format(nearestExpiry)}',
                                style:
                                    Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: isExpired
                                              ? Colors.red
                                              : isNear
                                                  ? Colors.orange
                                                  : null,
                                          fontWeight:
                                              (isExpired || isNear)
                                                  ? FontWeight.w600
                                                  : null,
                                        ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              StreamBuilder<List<BatchModel>>(
                stream: batchService.watchBatches(item.id),
                builder: (context, snap) {
                  final batches = snap.data ?? [];
                  final total =
                      batches.fold<int>(0, (s, b) => s + b.count);
                  final unitLabel = item.unit.isEmpty ? 'unit' : item.unit;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        hideCounts ? '•••' : '$total',
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: colorScheme.primary,
                            ),
                      ),
                      Text(
                        hideCounts ? unitLabel : unitLabel,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  );
                },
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
  }
}
