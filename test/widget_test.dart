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
import 'package:pharmadex/screens/splash_screen.dart';
import 'package:pharmadex/services/notification_service.dart';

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
}
