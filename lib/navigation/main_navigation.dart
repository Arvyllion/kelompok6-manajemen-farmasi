import 'package:flutter/material.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/screens/barcode_scanner_page.dart';
import 'package:pharmadex/screens/home_page.dart';
import 'package:pharmadex/screens/manager_page.dart';
import 'package:pharmadex/screens/profile_page.dart';
import 'package:pharmadex/screens/report_page.dart';
import 'package:pharmadex/screens/stock_management_page.dart';
import 'package:pharmadex/screens/supplier_page.dart';
import 'package:pharmadex/services/auth_service.dart';
import 'package:pharmadex/services/notification_service.dart';

class MainNavigation extends StatefulWidget {
  const MainNavigation({
    super.key,
    required this.currentUser,
    this.photoUrl,
    this.authService,
    this.pagesOverride,
    this.requestNotificationPermission = true,
  });

  final UserModel currentUser;
  final String? photoUrl;
  final AuthService? authService;
  final List<Widget>? pagesOverride;
  final bool requestNotificationPermission;

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _selectedIndex = 0;
  late final AuthService _authService = widget.authService ?? AuthService();

  @override
  void initState() {
    super.initState();
    if (widget.requestNotificationPermission) {
      NotificationService.requestPermission();
    }
  }

  void _openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProfilePage(
          currentUser: widget.currentUser,
          photoUrl: widget.photoUrl,
        ),
      ),
    );
  }

  void _openScanner() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BarcodeScannerPage(currentUser: widget.currentUser),
      ),
    );
  }

  Widget _buildProfileAvatar(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final url = widget.photoUrl;
    final hasPhoto = url != null && url.trim().isNotEmpty;

    return PopupMenuButton<String>(
      tooltip: 'Menu Akun',
      offset: const Offset(0, 48),
      onSelected: (value) async {
        if (value == 'logout') {
          await _authService.logout();
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.currentUser.name.isEmpty
                    ? 'Pengguna'
                    : widget.currentUser.name,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              Text(
                widget.currentUser.roleLabel,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem<String>(
          value: 'logout',
          child: Row(
            children: [
              Icon(Icons.logout, size: 20),
              SizedBox(width: 10),
              Text('Keluar'),
            ],
          ),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: CircleAvatar(
          backgroundColor: colorScheme.primary,
          foregroundImage: hasPhoto ? NetworkImage(url) : null,
          child: Text(
            _initials(widget.currentUser.name),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final list = parts.toList();
    if (list.isEmpty) return 'P';
    if (list.length == 1) return list.first[0].toUpperCase();
    return '${list.first[0]}${list[1][0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final isManager = widget.currentUser.isManager;
    final destinations = <NavigationDestination>[
      const NavigationDestination(
        icon: Icon(Icons.home_outlined),
        selectedIcon: Icon(Icons.home),
        label: 'Beranda',
      ),
      const NavigationDestination(
        icon: Icon(Icons.inventory_2_outlined),
        selectedIcon: Icon(Icons.inventory_2),
        label: 'Stok',
      ),
      const NavigationDestination(
        icon: Icon(Icons.local_shipping_outlined),
        selectedIcon: Icon(Icons.local_shipping),
        label: 'Pemasok',
      ),
      if (isManager) ...[
        const NavigationDestination(
          icon: Icon(Icons.description_outlined),
          selectedIcon: Icon(Icons.description),
          label: 'Laporan',
        ),
        const NavigationDestination(
          icon: Icon(Icons.admin_panel_settings_outlined),
          selectedIcon: Icon(Icons.admin_panel_settings),
          label: 'Manajer',
        ),
      ],
    ];

    final titles = <String>[
      'Beranda',
      'Daftar Obat',
      'Pemasok',
      if (isManager) ...['Laporan', 'Panel Manajer'],
    ];

    final pages =
        widget.pagesOverride ??
        <Widget>[
          HomePage(
            currentUser: widget.currentUser,
            onNavigateToStock: () => setState(() => _selectedIndex = 1),
            onOpenScanner: _openScanner,
          ),
          StockManagementPage(
            currentUser: widget.currentUser,
            onOpenScanner: _openScanner,
          ),
          SupplierPage(currentUser: widget.currentUser),
          if (isManager) ...[
            ReportPage(currentUser: widget.currentUser),
            ManagerPage(currentUser: widget.currentUser),
          ],
        ];

    final safeIndex = _selectedIndex.clamp(0, pages.length - 1);
    final navDestinations = destinations.take(pages.length).toList();
    final safeTitle = safeIndex < titles.length
        ? titles[safeIndex]
        : 'Pharmadex';

    return Scaffold(
      appBar: AppBar(
        leading: _buildProfileAvatar(context),
        title: Text(safeTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner_rounded),
            tooltip: 'Scan Barcode / QR',
            onPressed: _openScanner,
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Pengaturan',
            onPressed: _openSettings,
          ),
        ],
      ),
      body: IndexedStack(index: safeIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: safeIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
        destinations: navDestinations,
      ),
    );
  }
}
