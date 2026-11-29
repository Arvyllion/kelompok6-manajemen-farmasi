import 'package:flutter/material.dart';
import 'package:pharmadex/models/global_config_model.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/services/config_service.dart';
import 'package:pharmadex/services/user_service.dart';

/// Admin Page – row 2 col 3 of rough_sketches.png
/// Layout: manager profile card, 2 nav sections (items/users), blind-count toggle
class ManagerPage extends StatelessWidget {
  ManagerPage({super.key, required this.currentUser});

  final UserModel currentUser;
  final _configService = ConfigService();
  final _userService = UserService();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Panel Admin')),
      body: ListView(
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

          // ── Navigation sections (sketch arrows) ────────────────────
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.medication, color: colorScheme.primary),
                  title: const Text('Kelola Data Obat'),
                  subtitle: const Text('Tambah, ubah, atau hapus item obat'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {},
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.people, color: colorScheme.primary),
                  title: const Text('Kelola Pengguna'),
                  subtitle: const Text('Atur peran dan akses pengguna'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _showUsersSheet(context),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ── Blind count toggle ──────────────────────────────────────
          StreamBuilder<GlobalConfigModel>(
            stream: _configService.watchConfig(),
            builder: (context, snap) {
              final isBlindCount = snap.data?.isBlindCountActive ?? false;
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
                  onChanged: (v) => _configService.setBlindCount(v),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  void _showUsersSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (ctx, controller) => _UsersSheet(
          userService: _userService,
          scrollController: controller,
          currentManagerUid: currentUser.uid,
        ),
      ),
    );
  }
}

class _UsersSheet extends StatelessWidget {
  const _UsersSheet({
    required this.userService,
    required this.scrollController,
    required this.currentManagerUid,
  });

  final UserService userService;
  final ScrollController scrollController;
  final String currentManagerUid;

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
            'Daftar Pengguna',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        Expanded(
          child: StreamBuilder<List<UserModel>>(
            stream: userService.watchUsers(),
            builder: (ctx, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              final users = snap.data ?? [];
              if (users.isEmpty) {
                return const Center(child: Text('Belum ada pengguna.'));
              }
              return ListView.separated(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                itemCount: users.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final u = users[index];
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
                      trailing: u.uid == currentManagerUid
                          ? Chip(
                              label: const Text('Anda'),
                              visualDensity: VisualDensity.compact,
                            )
                          : PopupMenuButton<String>(
                              icon: const Icon(Icons.more_vert, size: 18),
                              onSelected: (val) async {
                                if (val == 'promote') {
                                  await userService.setUserRole(
                                    uid: u.uid,
                                    role: 'manager',
                                    hasAdmin: true,
                                  );
                                } else if (val == 'demote') {
                                  await userService.setUserRole(
                                    uid: u.uid,
                                    role: 'employee',
                                    hasAdmin: false,
                                  );
                                } else if (val == 'guest') {
                                  await userService.setUserRole(
                                    uid: u.uid,
                                    role: 'guest',
                                    hasAdmin: false,
                                  );
                                }
                              },
                              itemBuilder: (_) => [
                                if (!u.isManager)
                                  const PopupMenuItem(
                                    value: 'promote',
                                    child: Text('Jadikan Manajer'),
                                  ),
                                if (u.isManager)
                                  const PopupMenuItem(
                                    value: 'demote',
                                    child: Text('Jadikan Karyawan'),
                                  ),
                                if (!u.isGuest)
                                  const PopupMenuItem(
                                    value: 'guest',
                                    child: Text('Cabut Akses (Tamu)'),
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
    );
  }
}
