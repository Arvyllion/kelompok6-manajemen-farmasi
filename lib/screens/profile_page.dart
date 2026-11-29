import 'package:flutter/material.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/services/auth_service.dart';
import 'package:pharmadex/services/notification_service.dart';
import 'package:pharmadex/services/user_service.dart';

/// Setting – row 2 col 4 of rough_sketches.png
/// Layout: profile card, toggle rows, interval/size dropdowns, test + logout btns
class ProfilePage extends StatelessWidget {
  ProfilePage({super.key, required this.currentUser, this.photoUrl});

  final UserModel currentUser;
  final String? photoUrl;
  final _authService = AuthService();
  final _userService = UserService();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasPhoto =
        photoUrl != null && photoUrl!.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ── Profile card ───────────────────────────────────────────
          Card(
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              leading: CircleAvatar(
                radius: 24,
                backgroundColor: colorScheme.primaryContainer,
                foregroundImage:
                    hasPhoto ? NetworkImage(photoUrl!) : null,
                child: Icon(
                  Icons.person,
                  color: colorScheme.primary,
                  size: 22,
                ),
              ),
              title: Text(
                currentUser.name.isEmpty
                    ? 'Nama tidak tersedia'
                    : currentUser.name,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                currentUser.contact.isEmpty
                    ? currentUser.roleLabel
                    : '${currentUser.roleLabel}  •  ${currentUser.contact}',
              ),
            ),
          ),

          const SizedBox(height: 20),

          Text(
            'Preferensi Tampilan',
            style: Theme.of(context)
                .textTheme
                .labelLarge
                ?.copyWith(color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 6),

          // ── Display & notification settings ────────────────────────
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary:
                      const Icon(Icons.dark_mode_outlined),
                  title: const Text('Tema Gelap'),
                  subtitle: const Text('Tampilan hitam-biru'),
                  value: currentUser.isDarkTheme,
                  onChanged: (v) => _userService.updatePreferences(
                    uid: currentUser.uid,
                    isDarkTheme: v,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.text_fields),
                  title: const Text('Ukuran Teks & UI'),
                  trailing: DropdownButton<int>(
                    value: currentUser.uiSize.clamp(0, 2),
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(value: 0, child: Text('Kecil')),
                      DropdownMenuItem(value: 1, child: Text('Normal')),
                      DropdownMenuItem(value: 2, child: Text('Besar')),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      _userService.updatePreferences(
                          uid: currentUser.uid, uiSize: v);
                    },
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          Text(
            'Preferensi Notifikasi',
            style: Theme.of(context)
                .textTheme
                .labelLarge
                ?.copyWith(color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 6),

          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.vibration),
                  title: const Text('Getar Notifikasi'),
                  value: currentUser.vibration,
                  onChanged: (v) => _userService.updatePreferences(
                    uid: currentUser.uid,
                    vibration: v,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.alarm_outlined),
                  title: const Text('Interval Pengingat Kedaluwarsa'),
                  subtitle: Text(
                    'Setiap ${currentUser.reminderInterval} menit dari 00:00',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: DropdownButton<int>(
                    value: [15, 30, 60, 120, 240, 480]
                            .contains(currentUser.reminderInterval)
                        ? currentUser.reminderInterval
                        : 60,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(value: 15, child: Text('15 mnt')),
                      DropdownMenuItem(value: 30, child: Text('30 mnt')),
                      DropdownMenuItem(value: 60, child: Text('1 jam')),
                      DropdownMenuItem(value: 120, child: Text('2 jam')),
                      DropdownMenuItem(value: 240, child: Text('4 jam')),
                      DropdownMenuItem(value: 480, child: Text('8 jam')),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      _userService.updatePreferences(
                          uid: currentUser.uid, reminderInterval: v);
                    },
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          OutlinedButton.icon(
            onPressed: () => NotificationService.show(
              title: 'Pengingat Pharmadex',
              body: 'Notifikasi pengingat stok berhasil diuji.',
              payload: 'tes',
              enableVibration: currentUser.vibration,
            ),
            icon: const Icon(Icons.notifications_active_outlined),
            label: const Text('Tes Notifikasi'),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: _authService.logout,
            icon: const Icon(Icons.logout),
            label: const Text('Keluar'),
          ),
        ],
      ),
    );
  }
}
