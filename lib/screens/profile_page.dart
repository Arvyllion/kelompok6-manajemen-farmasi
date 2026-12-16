import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pharmadex/main.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/services/auth_service.dart';
import 'package:pharmadex/services/notification_service.dart';
import 'package:pharmadex/services/user_service.dart';
import 'package:pharmadex/widgets/design_components.dart';

/// Setting – row 2 col 4 of rough_sketches.png
/// Layout: profile card, toggle rows, interval/size dropdowns, test + logout btns
class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    required this.currentUser,
    this.photoUrl,
    this.authService,
    this.userService,
  });

  final UserModel currentUser;
  final String? photoUrl;
  final AuthService? authService;
  final UserService? userService;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late final AuthService _authService = widget.authService ?? AuthService();
  late final UserService _userService = widget.userService ?? UserService();

  late UserModel _user = widget.currentUser;
  StreamSubscription<UserModel?>? _userSub;

  @override
  void initState() {
    super.initState();
    _userSub = _userService.watchUser(widget.currentUser.uid).listen((latest) {
      if (!mounted || latest == null) return;
      setState(() => _user = latest);
      MyApp.applyUserPreferences(latest);
    });
  }

  @override
  void dispose() {
    _userSub?.cancel();
    super.dispose();
  }

  Future<void> _updatePreference({
    bool? isDarkTheme,
    int? uiSize,
    bool? vibration,
    int? reminderInterval,
  }) async {
    final previous = _user;
    final optimistic = _user.copyWith(
      isDarkTheme: isDarkTheme,
      uiSize: uiSize,
      vibration: vibration,
      reminderInterval: reminderInterval,
    );

    setState(() => _user = optimistic);
    MyApp.applyUserPreferences(optimistic);

    try {
      await _userService.updatePreferences(
        uid: _user.uid,
        isDarkTheme: isDarkTheme,
        uiSize: uiSize,
        vibration: vibration,
        reminderInterval: reminderInterval,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _user = previous);
      MyApp.applyUserPreferences(previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan pengaturan: $e')),
      );
    }
  }

  Future<void> _logout() async {
    await _authService.logout();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasPhoto =
        widget.photoUrl != null && widget.photoUrl!.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ── Profile card (matching 08_pengaturan.png) ──────────────
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: colorScheme.primary,
                    foregroundImage:
                        hasPhoto ? NetworkImage(widget.photoUrl!) : null,
                    child: Text(
                      userInitials(_user.name),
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
                          _user.name.isEmpty
                              ? 'Nama tidak tersedia'
                              : _user.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _user.contact.isEmpty
                              ? _user.roleLabel
                              : '${_user.roleLabel}  •  ${_user.contact}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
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

          // ── Display settings ───────────────────────────────────────
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: Icon(
                    _user.isDarkTheme
                        ? Icons.dark_mode
                        : Icons.dark_mode_outlined,
                  ),
                  title: const Text('Tema Gelap'),
                  subtitle: Text(
                    _user.isDarkTheme
                        ? 'Aktif (Hitam-Biru)'
                        : 'Nonaktif (Putih-Biru)',
                  ),
                  value: _user.isDarkTheme,
                  onChanged: (v) => _updatePreference(isDarkTheme: v),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.text_fields),
                  title: const Text('Ukuran Teks & UI'),
                  trailing: DropdownButton<int>(
                    value: _user.uiSize.clamp(0, 2),
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(value: 0, child: Text('Kecil')),
                      DropdownMenuItem(value: 1, child: Text('Normal')),
                      DropdownMenuItem(value: 2, child: Text('Besar')),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      _updatePreference(uiSize: v);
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
                  subtitle: Text(_user.vibration ? 'Aktif' : 'Nonaktif'),
                  value: _user.vibration,
                  onChanged: (v) => _updatePreference(vibration: v),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.alarm_outlined),
                  title: const Text('Interval Pengingat Kedaluwarsa'),
                  subtitle: Text(
                    'Setiap ${_user.reminderInterval} menit dari 00:00',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: DropdownButton<int>(
                    value: [15, 30, 60, 120, 240, 480]
                            .contains(_user.reminderInterval)
                        ? _user.reminderInterval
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
                      _updatePreference(reminderInterval: v);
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
              enableVibration: _user.vibration,
            ),
            icon: const Icon(Icons.notifications_active_outlined),
            label: const Text('Tes Notifikasi'),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: _logout,
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Keluar'),
            ),
          ),
        ],
      ),
    );
  }
}
