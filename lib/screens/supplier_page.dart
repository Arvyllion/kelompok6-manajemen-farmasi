import 'package:flutter/material.dart';
import 'package:pharmadex/models/supplier_model.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/services/supplier_service.dart';

class SupplierPage extends StatelessWidget {
  SupplierPage({super.key, required this.currentUser});

  final UserModel currentUser;
  final _supplierService = SupplierService();

  void _showSupplierDetail(BuildContext context, SupplierModel s) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.name.isEmpty ? '(Tanpa Nama)' : s.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Jenis: ${s.type.isEmpty ? '-' : s.type}'),
            const SizedBox(height: 6),
            Text('Lokasi: ${s.location.isEmpty ? '-' : s.location}'),
            const SizedBox(height: 6),
            Text('Deskripsi: ${s.desc.isEmpty ? '-' : s.desc}'),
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

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return StreamBuilder<List<SupplierModel>>(
      stream: _supplierService.watchSuppliers(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Text('Gagal memuat data pemasok: ${snapshot.error}'),
          );
        }

        final suppliers = snapshot.data ?? [];
        if (suppliers.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.local_shipping_outlined,
                  size: 64,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 12),
                Text(
                  'Belum ada data pemasok terdaftar.',
                  style: TextStyle(color: colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: suppliers.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final s = suppliers[index];
            return Card(
              child: ListTile(
                onTap: () => _showSupplierDetail(context, s),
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
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (s.type.isNotEmpty)
                      Text(s.type, style: const TextStyle(fontSize: 12)),
                    if (s.location.isNotEmpty)
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 12,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 2),
                          Flexible(
                            child: Text(
                              s.location,
                              style: const TextStyle(fontSize: 11),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    if (s.desc.isNotEmpty)
                      Text(
                        s.desc,
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
                isThreeLine: s.desc.isNotEmpty || s.location.isNotEmpty,
                trailing: const Icon(Icons.chevron_right),
              ),
            );
          },
        );
      },
    );
  }
}
