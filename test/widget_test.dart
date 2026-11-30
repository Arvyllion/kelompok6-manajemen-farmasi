import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmadex/main.dart';
import 'package:pharmadex/models/global_config_model.dart';
import 'package:pharmadex/models/history_model.dart';
import 'package:pharmadex/models/item_flow_model.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/navigation/main_navigation.dart';
import 'package:pharmadex/screens/guest_page.dart';
import 'package:pharmadex/screens/login_page.dart';
import 'package:pharmadex/screens/manager_page.dart';
import 'package:pharmadex/screens/profile_page.dart';
import 'package:pharmadex/screens/splash_screen.dart';
import 'package:pharmadex/services/config_service.dart';
import 'package:pharmadex/services/notification_service.dart';
import 'package:pharmadex/services/user_service.dart';

class _FakeUserService extends UserService {
  _FakeUserService(List<UserModel> initialUsers)
    : _users = {for (final u in initialUsers) u.uid: u};

  final Map<String, UserModel> _users;
  final _listController = StreamController<List<UserModel>>.broadcast();
  final Map<String, StreamController<UserModel?>> _userControllers = {};

  void _emitAll() {
    _listController.add(_users.values.toList());
    for (final entry in _userControllers.entries) {
      entry.value.add(_users[entry.key]);
    }
  }

  @override
  Stream<UserModel?> watchUser(String uid) async* {
    yield _users[uid];
    final ctrl = _userControllers.putIfAbsent(
      uid,
      () => StreamController<UserModel?>.broadcast(),
    );
    yield* ctrl.stream;
  }

  @override
  Stream<List<UserModel>> watchUsers() async* {
    yield _users.values.toList();
    yield* _listController.stream;
  }

  @override
  Future<void> updatePreferences({
    required String uid,
    int? reminderInterval,
    bool? vibration,
    bool? isDarkTheme,
    int? uiSize,
  }) async {
    final current = _users[uid];
    if (current == null) return;
    _users[uid] = current.copyWith(
      reminderInterval: reminderInterval,
      vibration: vibration,
      isDarkTheme: isDarkTheme,
      uiSize: uiSize,
    );
    _emitAll();
  }

  @override
  Future<void> setUserRole({
    required String uid,
    required String role,
    required bool hasAdmin,
  }) async {
    final current = _users[uid];
    if (current == null) return;
    _users[uid] = current.copyWith(role: role, hasAdmin: hasAdmin);
    _emitAll();
  }

  void dispose() {
    _listController.close();
    for (final c in _userControllers.values) {
      c.close();
    }
  }
}

class _FakeConfigService extends ConfigService {
  bool _blind = false;
  final _ctrl = StreamController<GlobalConfigModel>.broadcast();

  @override
  Stream<GlobalConfigModel> watchConfig() async* {
    yield GlobalConfigModel(isBlindCountActive: _blind);
    yield* _ctrl.stream;
  }

  @override
  Future<void> setBlindCount(bool isActive) async {
    _blind = isActive;
    _ctrl.add(GlobalConfigModel(isBlindCountActive: _blind));
  }

  void dispose() => _ctrl.close();
}

void main() {
  testWidgets('SplashScreen menampilkan logo dan judul Pharmadex', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MyApp(home: SplashScreen(delay: Duration(days: 1))),
    );

    expect(find.text('Pharmadex'), findsOneWidget);
    expect(find.text('Manajemen Stok Obat Apotek'), findsOneWidget);
  });

  testWidgets('LoginPage hanya memiliki opsi masuk dengan Google', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp(home: LoginPage()));

    expect(find.text('Pharmadex'), findsOneWidget);
    expect(find.text('Masuk dengan Google'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('GuestPage hanya menampilkan pesan tamu', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp(home: GuestPage()));

    expect(find.textContaining('Tamu (Guest)'), findsOneWidget);
    expect(find.textContaining('hubungi pihak berwenang'), findsOneWidget);
    expect(find.byType(ElevatedButton), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('MainNavigation menampilkan top navbar dan 4 tab bottom navbar', (
    WidgetTester tester,
  ) async {
    const user = UserModel(
      uid: 'u1',
      name: 'Budi',
      role: 'employee',
      hasAdmin: false,
    );

    await tester.pumpWidget(
      const MyApp(
        home: MainNavigation(
          currentUser: user,
          requestNotificationPermission: false,
          pagesOverride: [
            Center(child: Text('Konten Beranda')),
            Center(child: Text('Konten Stok')),
            Center(child: Text('Konten Pemasok')),
            Center(child: Text('Konten Laporan')),
          ],
        ),
      ),
    );

    expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
    expect(find.byIcon(Icons.home), findsOneWidget);
    expect(find.byIcon(Icons.inventory_2_outlined), findsOneWidget);
    expect(find.byIcon(Icons.local_shipping_outlined), findsOneWidget);
    expect(find.byIcon(Icons.description_outlined), findsOneWidget);

    await tester.tap(find.text('Pemasok'));
    await tester.pumpAndSettle();
    expect(find.text('Konten Pemasok'), findsOneWidget);

    await tester.tap(find.byType(CircleAvatar));
    await tester.pumpAndSettle();
    expect(find.text('Keluar'), findsOneWidget);
  });

  test('UserModel mengenali peran tamu, karyawan, manajer, dan skala UI', () {
    const guest = UserModel(
      uid: 'u0',
      name: 'Tamu',
      role: 'guest',
      hasAdmin: false,
    );
    const employee = UserModel(
      uid: 'u1',
      name: 'Budi',
      role: 'employee',
      hasAdmin: false,
      uiSize: 0,
    );
    const manager = UserModel(
      uid: 'u2',
      name: 'Sari',
      role: 'manager',
      hasAdmin: true,
      uiSize: 2,
    );

    expect(guest.isGuest, isTrue);
    expect(guest.roleLabel, 'Tamu');

    expect(employee.isGuest, isFalse);
    expect(employee.isEmployee, isTrue);
    expect(employee.roleLabel, 'Karyawan');
    expect(employee.uiScaleFactor, 0.9);

    expect(manager.isManager, isTrue);
    expect(manager.roleLabel, 'Manajer');
    expect(manager.uiScaleFactor, 1.15);
  });

  test('HistoryModel dan ItemFlowModel memetakan nilai schema Firestore', () {
    expect(HistoryModel.monthlySetId(DateTime(2026, 3, 5)), '2026-03');
    expect(FlowType.fromValue(0), FlowType.incoming);
    expect(FlowType.fromValue(1), FlowType.outgoing);
    expect(FlowType.fromValue(2), FlowType.expiry);
    expect(FlowType.fromValue(3), FlowType.modification);
    expect(ReferenceType.fromValue(0), ReferenceType.user);
    expect(ReferenceType.fromValue(1), ReferenceType.supplier);
    expect(GlobalConfigModel.fromMap(null).isBlindCountActive, isFalse);
  });

  test('NotificationService.nextIntervalOccurrence menghitung slot dari 00:00', () {
    final next = NotificationService.nextIntervalOccurrence(
      60,
      from: DateTime(2026, 11, 29, 1, 25),
    );
    expect(next, DateTime(2026, 11, 29, 2, 0));
  });

  testWidgets('ProfilePage memperbarui tema dan switch secara realtime', (
    WidgetTester tester,
  ) async {
    MyApp.resetPreferences();
    const user = UserModel(
      uid: 'u1',
      name: 'Budi',
      role: 'employee',
      hasAdmin: false,
      isDarkTheme: false,
      vibration: true,
    );
    final fakeUsers = _FakeUserService([user]);
    addTearDown(() {
      fakeUsers.dispose();
      MyApp.resetPreferences();
    });

    await tester.pumpWidget(
      MyApp(
        home: ProfilePage(currentUser: user, userService: fakeUsers),
      ),
    );
    await tester.pumpAndSettle();

    expect(MyApp.preferencesNotifier.value.themeMode, ThemeMode.light);
    expect(find.text('Nonaktif (Putih-Biru)'), findsOneWidget);

    await tester.tap(find.text('Tema Gelap'));
    await tester.pumpAndSettle();

    expect(MyApp.preferencesNotifier.value.themeMode, ThemeMode.dark);
    expect(find.text('Aktif (Hitam-Biru)'), findsOneWidget);
  });

  testWidgets(
    'ManagerPage hanya mengizinkan promosi tamu->karyawan dan cabut akses karyawan',
    (WidgetTester tester) async {
      const me = UserModel(
        uid: 'm1',
        name: 'Manajer Utama',
        role: 'manager',
        hasAdmin: true,
      );
      const otherManager = UserModel(
        uid: 'm2',
        name: 'Manajer Kedua',
        role: 'manager',
        hasAdmin: true,
      );
      const guest = UserModel(
        uid: 'g1',
        name: 'Tamu Baru',
        role: 'guest',
        hasAdmin: false,
      );
      const emp = UserModel(
        uid: 'e1',
        name: 'Karyawan Satu',
        role: 'employee',
        hasAdmin: false,
      );

      final fakeUsers = _FakeUserService([me, otherManager, guest, emp]);
      final fakeConfig = _FakeConfigService();
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        fakeUsers.dispose();
        fakeConfig.dispose();
      });

      await tester.pumpWidget(
        MyApp(
          home: Scaffold(
            body: ManagerPage(
              currentUser: me,
              userService: fakeUsers,
              configService: fakeConfig,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open Kelola Pengguna sheet
      await tester.tap(find.text('Kelola Pengguna'));
      await tester.pumpAndSettle();

      // Self -> Anda, Other manager -> Manajer (tidak bisa diturunkan),
      // Guest -> Jadikan Karyawan, Employee -> Cabut Akses
      expect(find.text('Anda'), findsOneWidget);
      expect(find.text('Jadikan Karyawan'), findsOneWidget);
      expect(find.text('Cabut Akses'), findsOneWidget);
      expect(find.text('Jadikan Manajer'), findsNothing);

      // Promote guest to employee
      await tester.tap(find.text('Jadikan Karyawan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Konfirmasi'));
      await tester.pumpAndSettle();

      // Now both guest (now employee) and emp have 'Cabut Akses', none have 'Jadikan Karyawan'
      expect(find.text('Jadikan Karyawan'), findsNothing);
      expect(find.text('Cabut Akses'), findsNWidgets(2));

      // Demote one employee back to guest
      await tester.tap(find.text('Cabut Akses').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Konfirmasi'));
      await tester.pumpAndSettle();

      expect(find.text('Jadikan Karyawan'), findsOneWidget);
      expect(find.text('Cabut Akses'), findsOneWidget);
    },
  );
}
