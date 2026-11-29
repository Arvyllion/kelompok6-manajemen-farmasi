import 'package:flutter/material.dart';
import 'package:pharmadex/models/item_model.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/screens/detail_page.dart';
import 'package:pharmadex/services/item_service.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.currentUser});

  final UserModel currentUser;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _itemService = ItemService();
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cari Obat')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Cari nama atau kemasan obat...',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => setState(() => _query = value.trim()),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<ItemModel>>(
              stream: _itemService.watchItems(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Text('Terjadi kesalahan: ${snapshot.error}'),
                  );
                }

                final keyword = _query.toLowerCase();
                final items = (snapshot.data ?? []).where((item) {
                  if (keyword.isEmpty) return true;
                  return item.name.toLowerCase().contains(keyword) ||
                      item.package.toLowerCase().contains(keyword) ||
                      item.desc.toLowerCase().contains(keyword);
                }).toList();

                if (items.isEmpty) {
                  return const Center(
                    child: Text('Obat tidak ditemukan.'),
                  );
                }

                return ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return ListTile(
                      leading: const Icon(Icons.medication_outlined),
                      title: Text(item.name),
                      subtitle: Text(
                        item.package.isEmpty ? item.unit : '${item.package} • ${item.unit}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => DetailPage(
                            item: item,
                            currentUser: widget.currentUser,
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
      ),
    );
  }
}
