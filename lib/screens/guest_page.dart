import 'package:flutter/material.dart';
import 'package:pharmadex/services/auth_service.dart';

class GuestPage extends StatelessWidget {
  const GuestPage({super.key, this.authService});

  final AuthService? authService;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final _auth = authService ?? AuthService();

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lock_person_outlined,
                  size: 72,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 20),
                Text(
                  'Akses Terbatas',
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Text(
                  'Anda saat ini masuk sebagai Tamu (Guest).\n'
                  'Jika Anda adalah karyawan apotek, silakan hubungi '
                  'pihak berwenang untuk mendapatkan akses.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 32),
                OutlinedButton.icon(
                  onPressed: _auth.logout,
                  icon: const Icon(Icons.logout),
                  label: const Text('Keluar dari Akun'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
