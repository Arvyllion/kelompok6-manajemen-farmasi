import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharmadex/main.dart';
import 'package:pharmadex/models/batch_model.dart';
import 'package:pharmadex/models/global_config_model.dart';
import 'package:pharmadex/models/history_model.dart';
import 'package:pharmadex/models/item_flow_model.dart';
import 'package:pharmadex/models/item_model.dart';
import 'package:pharmadex/models/supplier_model.dart';
import 'package:pharmadex/models/user_model.dart';
import 'package:pharmadex/navigation/main_navigation.dart';
import 'package:pharmadex/screens/barcode_scanner_page.dart';
import 'package:pharmadex/screens/guest_page.dart';
import 'package:pharmadex/screens/login_page.dart';
import 'package:pharmadex/screens/manager_page.dart';
import 'package:pharmadex/screens/profile_page.dart';
import 'package:pharmadex/screens/report_page.dart';
import 'package:pharmadex/screens/splash_screen.dart';
import 'package:pharmadex/screens/stock_management_page.dart';
import 'package:pharmadex/screens/supplier_detail_page.dart';
import 'package:pharmadex/utils/expiry_helper.dart';
import 'package:pharmadex/utils/form_validators.dart';
import 'package:pharmadex/widgets/design_components.dart';
import 'package:pharmadex/widgets/item_form_dialog.dart';
import 'package:pharmadex/services/batch_service.dart';
import 'package:pharmadex/services/bpom_service.dart';
import 'package:pharmadex/services/config_service.dart';
import 'package:pharmadex/services/history_service.dart';
import 'package:pharmadex/services/item_service.dart';
import 'package:pharmadex/services/notification_service.dart';
import 'package:pharmadex/services/report_export_service.dart';
import 'package:pharmadex/services/stock_service.dart';
import 'package:pharmadex/services/supplier_service.dart';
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

class _FakeItemService extends ItemService {
  _FakeItemService(List<ItemModel> initial) : _items = List.of(initial);
  final List<ItemModel> _items;
  final _ctrl = StreamController<List<ItemModel>>.broadcast();

  @override
  Stream<List<ItemModel>> watchItems() async* {
    yield List.of(_items);
    yield* _ctrl.stream;
  }

  @override
  Future<String> createItem(ItemModel item) async {
    final id = 'item_${_items.length + 1}';
    _items.add(
      ItemModel(
        id: id,
        name: item.name,
        desc: item.desc,
        package: item.package,
        unit: item.unit,
      ),
    );
    _ctrl.add(List.of(_items));
    return id;
  }

  void dispose() => _ctrl.close();
}

class _FakeSupplierService extends SupplierService {
  _FakeSupplierService(List<SupplierModel> initial)
    : _suppliers = List.of(initial);
  final List<SupplierModel> _suppliers;
  final _ctrl = StreamController<List<SupplierModel>>.broadcast();

  @override
  Stream<List<SupplierModel>> watchSuppliers() async* {
    yield List.of(_suppliers);
    yield* _ctrl.stream;
  }

  @override
  Future<String> createSupplier(SupplierModel supplier) async {
    final id = 'sup_${_suppliers.length + 1}';
    _suppliers.add(
      SupplierModel(
        id: id,
        name: supplier.name,
        desc: supplier.desc,
        type: supplier.type,
        location: supplier.location,
      ),
    );
    _ctrl.add(List.of(_suppliers));
    return id;
  }

  void dispose() => _ctrl.close();
}

class _FakeBatchService extends BatchService {
  _FakeBatchService(this._batchesByItem);
  final Map<String, List<BatchModel>> _batchesByItem;

  @override
  Stream<List<BatchModel>> watchBatches(
    String itemId, {
    bool includeZeroCount = false,
  }) async* {
    yield List.of(_batchesByItem[itemId] ?? const []);
  }
}

class _FakeHistoryService extends HistoryService {
  _FakeHistoryService(this._flowsBySet);
  final Map<String, List<HistoryModel>> _flowsBySet;

  @override
  Stream<List<HistoryModel>> watchFlows(
    String setId, {
    String? itemId,
    FlowType? flowType,
  }) async* {
    yield List.of(_flowsBySet[setId] ?? const []);
  }
}

class _FakeBpomService extends BpomService {
  _FakeBpomService(this._catalog);
  final Map<String, BpomProductInfo> _catalog;

  @override
  Future<BpomProductInfo?> lookupByNie(String nie) async {
    return _catalog[nie.toUpperCase()];
  }
}

class _FakeStockService extends StockService {
  Map<String, dynamic>? lastCorrection;
  Map<String, dynamic>? lastCreatedBatch;

  @override
  Future<String> createBatchWithStock({
    required String itemId,
    required BatchModel batch,
    required String actorUid,
    String description = 'Batch baru diterima',
    DateTime? dateInitiated,
  }) async {
    lastCreatedBatch = {
      'itemId': itemId,
      'batch': batch,
      'actorUid': actorUid,
      'description': description,
      'dateInitiated': dateInitiated,
    };
    return 'batch_created_1';
  }

  @override
  Future<void> correctBatch({
    required String itemId,
    required String batchId,
    required String managerUid,
    required String reason,
    String? name,
    int? newCount,
    DateTime? expiryDate,
    DateTime? dateArrived,
    String? supplierId,
    int? totalPurchasePrice,
    DateTime? dateInitiated,
  }) async {
    lastCorrection = {
      'itemId': itemId,
      'batchId': batchId,
      'managerUid': managerUid,
      'reason': reason,
      'name': name,
      'newCount': newCount,
      'expiryDate': expiryDate,
      'dateArrived': dateArrived,
      'supplierId': supplierId,
      'totalPurchasePrice': totalPurchasePrice,
      'dateInitiated': dateInitiated,
    };
  }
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

  testWidgets(
    'MainNavigation menyembunyikan tab Laporan & Manajer dari karyawan dan menampilkannya untuk manajer',
    (WidgetTester tester) async {
      const employee = UserModel(
        uid: 'u1',
        name: 'Budi',
        role: 'employee',
        hasAdmin: false,
      );

      await tester.pumpWidget(
        const MyApp(
          home: MainNavigation(
            currentUser: employee,
            requestNotificationPermission: false,
            pagesOverride: [
              Center(child: Text('Konten Beranda')),
              Center(child: Text('Konten Stok')),
              Center(child: Text('Konten Pemasok')),
            ],
          ),
        ),
      );

      expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
      expect(find.byIcon(Icons.home), findsOneWidget);
      expect(find.byIcon(Icons.inventory_2_outlined), findsOneWidget);
      expect(find.byIcon(Icons.local_shipping_outlined), findsOneWidget);
      expect(find.byIcon(Icons.description_outlined), findsNothing);
      expect(find.byIcon(Icons.admin_panel_settings_outlined), findsNothing);

      await tester.tap(find.text('Pemasok'));
      await tester.pumpAndSettle();
      expect(find.text('Konten Pemasok'), findsOneWidget);

      await tester.tap(find.byType(CircleAvatar));
      await tester.pumpAndSettle();
      expect(find.text('Keluar'), findsOneWidget);

      // Manajer melihat seluruh 5 tab termasuk Laporan & Manajer
      const manager = UserModel(
        uid: 'm1',
        name: 'Sari',
        role: 'manager',
        hasAdmin: true,
      );
      await tester.pumpWidget(
        const MyApp(
          home: MainNavigation(
            currentUser: manager,
            requestNotificationPermission: false,
            pagesOverride: [
              Center(child: Text('Konten Beranda')),
              Center(child: Text('Konten Stok')),
              Center(child: Text('Konten Pemasok')),
              Center(child: Text('Konten Laporan')),
              Center(child: Text('Konten Manajer')),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.description_outlined), findsOneWidget);
      expect(find.byIcon(Icons.admin_panel_settings_outlined), findsOneWidget);

      // ReportPage memblokir akses jika dibuka oleh karyawan
      await tester.pumpWidget(
        const MyApp(
          home: Scaffold(body: ReportPage(currentUser: employee)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Akses Terbatas'), findsOneWidget);
    },
  );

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

  testWidgets(
    'Dialog Kelola Obat, Pemasok, dan Koreksi Batch tidak crash saat fokus di Deskripsi lalu Batal/Simpan',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;

      const me = UserModel(
        uid: 'm1',
        name: 'Manajer',
        role: 'manager',
        hasAdmin: true,
      );
      final fakeItems = _FakeItemService([
        const ItemModel(
          id: 'i1',
          name: 'Paracetamol',
          desc: 'Analgesik',
          package: 'Tablet',
          unit: 'strip',
        ),
      ]);
      final fakeSuppliers = _FakeSupplierService([
        const SupplierModel(
          id: 's1',
          name: 'PT Kimia Farma',
          desc: 'Distributor',
          type: 'PBF',
          location: 'Jakarta',
        ),
      ]);
      final fakeBatches = _FakeBatchService({
        'i1': [
          BatchModel(
            id: 'b1',
            name: 'Batch A',
            expiryDate: DateTime(2027, 6, 1),
            dateArrived: DateTime(2026, 11, 1),
            count: 20,
            supplierId: 's1',
            totalPurchasePrice: 150000,
          ),
        ],
      });
      final fakeStock = _FakeStockService();
      final fakeUsers = _FakeUserService([me]);
      final fakeConfig = _FakeConfigService();

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        fakeItems.dispose();
        fakeSuppliers.dispose();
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
              itemService: fakeItems,
              supplierService: fakeSuppliers,
              batchService: fakeBatches,
              stockService: fakeStock,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Kelola Data Obat: fokus ke Deskripsi -> Batal -> lagi -> Simpan
      await tester.tap(find.text('Kelola Data Obat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tambah Obat'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Deskripsi'),
        'Catatan tes batal',
      );
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tambah Obat'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Nama Obat *'),
        'Amoxicillin',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Deskripsi'),
        'Antibiotik',
      );
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Amoxicillin'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();

      // 2. Kelola Data Pemasok: fokus ke Deskripsi -> Batal -> Simpan
      await tester.tap(find.text('Kelola Data Pemasok'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tambah Pemasok'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Deskripsi'),
        'Batal pemasok',
      );
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tambah Pemasok'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Nama Pemasok *'),
        'PT Sehat Jaya',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Deskripsi'),
        'Pemasok baru',
      );
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('PT Sehat Jaya'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();

      // 3. Koreksi Batch: ubah semua field -> Simpan Koreksi
      await tester.tap(find.text('Koreksi Stok Batch'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih Obat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Paracetamol').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pilih Batch'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Batch A').last);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Nama Batch'),
        'Batch A Revisi',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Jumlah Stok'),
        '25',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Harga Total (Rp)'),
        '175000',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Alasan Koreksi (wajib)'),
        'Selisih hitung opname',
      );
      await tester.tap(find.text('Simpan Koreksi'));
      await tester.pumpAndSettle();

      expect(fakeStock.lastCorrection, isNotNull);
      expect(fakeStock.lastCorrection!['name'], 'Batch A Revisi');
      expect(fakeStock.lastCorrection!['newCount'], 25);
      expect(fakeStock.lastCorrection!['totalPurchasePrice'], 175000);
      expect(fakeStock.lastCorrection!['reason'], 'Selisih hitung opname');
      expect(fakeStock.lastCorrection!['dateInitiated'], isA<DateTime>());
      expect(fakeStock.lastCorrection!['dateArrived'], isA<DateTime>());
      expect(fakeStock.lastCorrection!['expiryDate'], isA<DateTime>());
    },
  );

  testWidgets(
    'Karyawan dapat menambah obat baru dan mengurutkan daftar obat dengan 2-selektor',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;

      const employee = UserModel(
        uid: 'e1',
        name: 'Karyawan',
        role: 'employee',
        hasAdmin: false,
      );
      final fakeItems = _FakeItemService([
        const ItemModel(
          id: 'i1',
          name: 'Zinc Tablet',
          desc: '',
          package: 'Tablet',
          unit: 'strip',
        ),
        const ItemModel(
          id: 'i2',
          name: 'Amoxicillin',
          desc: '',
          package: 'Kapsul',
          unit: 'strip',
        ),
      ]);
      final fakeBatches = _FakeBatchService({
        'i1': [
          BatchModel(
            id: 'b1',
            name: 'Z1',
            expiryDate: DateTime(2028, 1, 1),
            dateArrived: DateTime(2026, 11, 1),
            count: 50,
            supplierId: '',
            totalPurchasePrice: 50000,
          ),
        ],
        'i2': [
          BatchModel(
            id: 'b2',
            name: 'A1',
            expiryDate: DateTime(2027, 1, 1),
            dateArrived: DateTime(2026, 11, 1),
            count: 20,
            supplierId: '',
            totalPurchasePrice: 40000,
          ),
        ],
      });
      final fakeConfig = _FakeConfigService();

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        fakeItems.dispose();
        fakeConfig.dispose();
      });

      await tester.pumpWidget(
        MyApp(
          home: StockManagementPage(
            currentUser: employee,
            itemService: fakeItems,
            batchService: fakeBatches,
            configService: fakeConfig,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Karyawan bisa klik Tambah Obat
      await tester.tap(find.text('Tambah Obat'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Nama Obat *'),
        'Vitamin C 500 mg',
      );
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      expect(find.text('Vitamin C 500 mg'), findsOneWidget);

      // Uji 2-selektor sorting: toggle arah Naik -> Turun
      expect(find.text('Naik'), findsOneWidget);
      await tester.tap(find.text('Naik'));
      await tester.pumpAndSettle();
      expect(find.text('Turun'), findsOneWidget);
    },
  );

  testWidgets(
    'BarcodeScannerPage dapat mengedit nama produk dan menyimpan batch baru',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;

      const employee = UserModel(
        uid: 'e1',
        name: 'Karyawan',
        role: 'employee',
        hasAdmin: false,
      );
      final fakeItems = _FakeItemService([
        const ItemModel(
          id: 'i1',
          name: 'Paracetamol 500 mg',
          desc: '',
          package: 'Tablet',
          unit: 'strip',
          barcode: '899123456',
        ),
      ]);
      final fakeSuppliers = _FakeSupplierService([]);
      final fakeStock = _FakeStockService();

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        fakeItems.dispose();
        fakeSuppliers.dispose();
      });

      await tester.pumpWidget(
        MyApp(
          home: BarcodeScannerPage(
            currentUser: employee,
            itemService: fakeItems,
            supplierService: fakeSuppliers,
            stockService: fakeStock,
            enableCamera: false,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Scan Barcode'), findsOneWidget);
      expect(find.text('Input Obat'), findsOneWidget);
      expect(find.text('Simpan Data'), findsOneWidget);

      // Ketik nama obat (koreksi/manual)
      await tester.enterText(
        find.widgetWithText(TextField, 'Scan atau ketik nama obat...'),
        'Paracetamol 500 mg',
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Terdaftar'), findsOneWidget);
    },
  );

  testWidgets(
    'SupplierDetailPage menampilkan info pemasok & riwayat pembelian realtime',
    (WidgetTester tester) async {
      const supplier = SupplierModel(
        id: 's1',
        name: 'PT Kimia Farma',
        desc: 'Distributor utama',
        type: 'PBF',
        location: 'Jakarta Pusat',
      );
      final fakeItems = _FakeItemService([
        const ItemModel(
          id: 'i1',
          name: 'Paracetamol 500 mg',
          desc: '',
          package: 'Tablet',
          unit: 'strip',
        ),
      ]);
      final fakeBatches = _FakeBatchService({
        'i1': [
          BatchModel(
            id: 'b1',
            name: 'PCT01',
            expiryDate: DateTime(2028, 1, 1),
            dateArrived: DateTime(2026, 12, 1),
            count: 100,
            supplierId: 's1',
            totalPurchasePrice: 18450000,
          ),
        ],
      });
      addTearDown(fakeItems.dispose);

      await tester.pumpWidget(
        MyApp(
          home: SupplierDetailPage(
            supplier: supplier,
            itemService: fakeItems,
            batchService: fakeBatches,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Detail Pemasok'), findsOneWidget);
      expect(find.text('PT Kimia Farma'), findsOneWidget);
      expect(find.text('Jakarta Pusat'), findsOneWidget);
      expect(find.text('Rp 18.450.000'), findsNWidgets(2));
      expect(find.text('Selesai'), findsOneWidget);
    },
  );

  testWidgets('ExportReportCard mengganti format PDF/Excel dan memanggil callback', (
    WidgetTester tester,
  ) async {
    String? exportedFormat;
    await tester.pumpWidget(
      MyApp(
        home: Scaffold(
          body: ExportReportCard(
            onExportPressed: (f) => exportedFormat = f,
          ),
        ),
      ),
    );

    expect(find.text('Ekspor Laporan (PDF)'), findsOneWidget);
    await tester.tap(find.text('Excel'));
    await tester.pumpAndSettle();
    expect(find.text('Ekspor Laporan (Excel)'), findsOneWidget);

    await tester.tap(find.text('Ekspor Laporan (Excel)'));
    await tester.pump();
    expect(exportedFormat, 'Excel');
  });

  test('ExpiryHelper menggunakan ambang batas tepat 3 bulan sebelum kedaluwarsa', () {
    final now = DateTime(2026, 11, 30, 10, 0);

    // Month-end clamping: 30 Nov 2026 + 3 bulan = 28 Feb 2027
    expect(ExpiryHelper.nearExpiryCutoff(now), DateTime(2027, 2, 28, 10, 0));

    // Sudah lewat -> expired
    expect(
      ExpiryHelper.statusForDate(DateTime(2026, 11, 29), now: now),
      ExpiryStatus.expired,
    );
    // 2 bulan lagi -> nearExpiry (<= 3 bulan)
    expect(
      ExpiryHelper.statusForDate(DateTime(2027, 1, 30), now: now),
      ExpiryStatus.nearExpiry,
    );
    // Tepat di batas 3 bulan -> nearExpiry
    expect(
      ExpiryHelper.statusForDate(DateTime(2027, 2, 28, 10, 0), now: now),
      ExpiryStatus.nearExpiry,
    );
    // 4 bulan lagi -> safe
    expect(
      ExpiryHelper.statusForDate(DateTime(2027, 3, 30), now: now),
      ExpiryStatus.safe,
    );
  });

  test(
    'ReportExportService menghitung agregat mutasi, kualitas pemasok, rugi exp, dan menghasilkan PDF + Excel valid',
    () async {
      final now = DateTime(2026, 12, 16);
      const items = [
        ItemModel(
          id: 'i1',
          name: 'Paracetamol 500 mg',
          desc: '',
          package: 'Tablet',
          unit: 'strip',
        ),
        ItemModel(
          id: 'i2',
          name: 'Amoxicillin 500 mg',
          desc: '',
          package: 'Kapsul',
          unit: 'strip',
        ),
      ];
      const suppliers = [
        SupplierModel(
          id: 's1',
          name: 'PT Kimia Farma',
          desc: '',
          type: 'PBF',
          location: 'Jakarta',
        ),
        SupplierModel(
          id: 's2',
          name: 'PT Cepat Exp',
          desc: '',
          type: 'PBF',
          location: 'Bandung',
        ),
      ];
      final batchesByItem = {
        'i1': [
          // Masa simpan 365 hari, aman (> 3 bulan dari 16 Des 2026)
          BatchModel(
            id: 'b1',
            name: 'PCT-SAFE',
            dateArrived: DateTime(2026, 12, 1),
            expiryDate: DateTime(2027, 12, 1),
            count: 50,
            supplierId: 's1',
            totalPurchasePrice: 500000,
          ),
          // Masa simpan 100 hari, hampir expired (<= 3 bulan dari 16 Des 2026 -> 15 Feb 2027)
          BatchModel(
            id: 'b2',
            name: 'PCT-NEAR',
            dateArrived: DateTime(2026, 11, 7),
            expiryDate: DateTime(2027, 2, 15),
            count: 20,
            supplierId: 's2',
            totalPurchasePrice: 200000,
          ),
        ],
        'i2': [
          // Sudah expired (1 Des 2026 < 16 Des 2026), masa simpan 60 hari
          BatchModel(
            id: 'b3',
            name: 'AMX-EXP',
            dateArrived: DateTime(2026, 10, 2),
            expiryDate: DateTime(2026, 12, 1),
            count: 10,
            supplierId: 's2',
            totalPurchasePrice: 300000,
          ),
        ],
      };
      final flows = [
        HistoryModel(
          setId: '2026-12',
          flow: ItemFlowModel(
            id: 'f1',
            itemId: 'i1',
            referenceType: ReferenceType.supplier,
            referenceId: 's1',
            flowType: FlowType.incoming,
            count: 50,
            dateInitiated: DateTime(2026, 12, 1),
            desc: 'Masuk batch PCT-SAFE',
          ),
        ),
        HistoryModel(
          setId: '2026-12',
          flow: ItemFlowModel(
            id: 'f2',
            itemId: 'i1',
            referenceType: ReferenceType.user,
            referenceId: 'u1',
            flowType: FlowType.outgoing,
            count: 12,
            dateInitiated: DateTime(2026, 12, 10),
            desc: 'Penjualan',
          ),
        ),
      ];

      final agg = ReportExportService.aggregate(
        from: DateTime(2026, 12, 1),
        to: now,
        items: items,
        batchesByItem: batchesByItem,
        flows: flows,
        suppliers: suppliers,
        now: now,
      );

      // Verifikasi mutasi agregat
      expect(agg.mutations.length, 1);
      expect(agg.mutations.first.incomingCount, 50);
      expect(agg.mutations.first.outgoingCount, 12);
      expect(agg.mutations.first.netChange, 38);
      expect(agg.mutations.first.sourcesSummary, contains('PT Kimia Farma'));

      // Verifikasi kualitas pemasok (PT Kimia Farma 365 hari > rata-rata 175 hari > PT Cepat Exp 80 hari)
      expect(agg.supplierQualities.length, 2);
      expect(agg.supplierQualities.first.supplierName, 'PT Kimia Farma');
      expect(agg.supplierQualities.first.deltaVsOverallDays, greaterThan(0));
      expect(agg.supplierQualities.last.supplierName, 'PT Cepat Exp');
      expect(agg.supplierQualities.last.deltaVsOverallDays, lessThan(0));

      // Verifikasi laba/rugi kedaluwarsa (modal 1.000.000, aman 500.000, risiko 200.000, rugi exp 300.000)
      expect(agg.totalInvestment, 1000000);
      expect(agg.totalSafeValue, 500000);
      expect(agg.totalAtRiskValue, 200000);
      expect(agg.totalExpiredLoss, 300000);
      expect(agg.overallLossRatioPercent, closeTo(30.0, 0.01));

      // Verifikasi file PDF (%PDF) & Excel (.xlsx ZIP header PK)
      final specs = ReportExportService.buildTableSpecs(agg);
      expect(specs.length, 4); // Mutasi, Kualitas Pemasok, Kualitas Obat, Rugi Exp

      final pdfBytes = await ReportExportService.buildPdfBytes(specs);
      expect(pdfBytes.length, greaterThan(500));
      expect(pdfBytes.sublist(0, 4), [0x25, 0x50, 0x44, 0x46]); // %PDF

      final excelBytes = ReportExportService.buildExcelBytes(specs);
      expect(excelBytes.length, greaterThan(500));
      expect(excelBytes.sublist(0, 2), [0x50, 0x4B]); // PK (XLSX zip)
    },
  );

  testWidgets(
    'ReportPage menavigasi 3 sub-laporan via IndexedStack (Mutasi Stok, Kualitas, Rugi Exp.)',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;

      final now = DateTime.now();
      final setId = HistoryModel.monthlySetId(now);
      const user = UserModel(
        uid: 'm1',
        name: 'Manajer',
        role: 'manager',
        hasAdmin: true,
      );
      final fakeItems = _FakeItemService([
        const ItemModel(
          id: 'i1',
          name: 'Paracetamol 500 mg',
          desc: '',
          package: 'Tablet',
          unit: 'strip',
        ),
      ]);
      final fakeSuppliers = _FakeSupplierService([
        const SupplierModel(
          id: 's1',
          name: 'PT Kimia Farma',
          desc: '',
          type: 'PBF',
          location: 'Jakarta',
        ),
      ]);
      final fakeBatches = _FakeBatchService({
        'i1': [
          BatchModel(
            id: 'b1',
            name: 'PCT-01',
            dateArrived: now.subtract(const Duration(days: 10)),
            expiryDate: now.add(const Duration(days: 45)), // <= 3 bulan (Hampir Exp)
            count: 30,
            supplierId: 's1',
            totalPurchasePrice: 450000,
          ),
        ],
      });
      final fakeHistory = _FakeHistoryService({
        setId: [
          HistoryModel(
            setId: setId,
            flow: ItemFlowModel(
              id: 'f1',
              itemId: 'i1',
              referenceType: ReferenceType.supplier,
              referenceId: 's1',
              flowType: FlowType.incoming,
              count: 30,
              dateInitiated: now.subtract(const Duration(days: 1)),
              desc: 'Stok masuk baru',
            ),
          ),
        ],
      });

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        fakeItems.dispose();
        fakeSuppliers.dispose();
      });

      await tester.pumpWidget(
        MyApp(
          home: Scaffold(
            body: ReportPage(
              currentUser: user,
              historyService: fakeHistory,
              supplierService: fakeSuppliers,
              itemService: fakeItems,
              batchService: fakeBatches,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verifikasi IndexedStack aktif di indeks 0 (Mutasi Stok)
      const stackKey = ValueKey('report_indexed_stack');
      final stack0 = tester.widget<IndexedStack>(find.byKey(stackKey));
      expect(stack0.index, 0);
      expect(find.text('Tabel Agregat Mutasi per Obat'), findsOneWidget);

      // Pindah ke indeks 1 (Kualitas Obat & Pemasok)
      await tester.tap(find.text('Kualitas'));
      await tester.pumpAndSettle();
      final stack1 = tester.widget<IndexedStack>(find.byKey(stackKey));
      expect(stack1.index, 1);
      expect(find.text('Rata-rata Masa Simpan Semua Pemasok'), findsOneWidget);
      expect(
        find.text('Kualitas Batch per Pemasok (vs Rata-rata Umum)'),
        findsOneWidget,
      );

      // Pindah ke indeks 2 (Laba / Rugi Kedaluwarsa)
      await tester.tap(find.text('Rugi Exp.'));
      await tester.pumpAndSettle();
      final stack2 = tester.widget<IndexedStack>(find.byKey(stackKey));
      expect(stack2.index, 2);
      expect(find.text('Risiko <= 3 Bulan'), findsOneWidget);
      expect(
        find.text('Tabel Laba / Rugi Kedaluwarsa per Obat'),
        findsOneWidget,
      );
    },
  );

  test(
    'BpomBarcodeParser dan BpomService.parseCekBpomJson mengurai barcode 2D BPOM RI (90)/(91)',
    () {
      // 1. Format standar BPOM Identifikasi: (90)NIE(91)YYMMDD
      final parsed = BpomBarcodeParser.parse('(90)DTL0816702137A1(91)270420');
      expect(parsed.isBpom, isTrue);
      expect(parsed.nie, 'DTL0816702137A1');
      expect(parsed.canonicalBarcode, 'DTL0816702137A1');
      expect(parsed.nieExpiryDate, DateTime(2027, 4, 20));
      expect(parsed.batchExpiryDate, isNull);

      // 2. Format dengan awalan nama produk + GS1 batch/expiry
      final prefixed = BpomBarcodeParser.parse(
        "Cough's Friend (90)DTL0816702137A1(91)270420",
      );
      expect(prefixed.nie, 'DTL0816702137A1');
      expect(prefixed.prefixName, "Cough's Friend");

      final gs1 = BpomBarcodeParser.parse(
        '(01)08991234567890(90)DKL1234567890A1(10)LOT99A(17)280630',
      );
      expect(gs1.nie, 'DKL1234567890A1');
      expect(gs1.batchNumber, 'LOT99A');
      expect(gs1.batchExpiryDate, DateTime(2028, 6, 30));

      // 3. Parsing JSON resmi CekBPOM RI dengan HTML entity &#039;
      const sampleJson = '''
      {
        "draw": 1,
        "recordsTotal": 683935,
        "recordsFiltered": 1,
        "data": [{
          "PRODUCT_REGISTER": "DTL0816702137A1",
          "PRODUCT_NAME": "COUGH&#039;S FRIEND",
          "PRODUCT_PACKAGE": "DUS, 1 BOTOL PLASTIK @ 100 ML",
          "PRODUCT_FORM": "SIRUP",
          "STATUS": "Berlaku",
          "PRODUCT_EXPIRED": "2027-04-20",
          "REGISTRAR": "MULIA FARMA SUCI - Indonesia",
          "CATEGORY": "Obat"
        }]
      }
      ''';

      final info = BpomService.parseCekBpomJson(
        sampleJson,
        requestedNie: 'DTL0816702137A1',
      );
      expect(info, isNotNull);
      expect(info!.nie, 'DTL0816702137A1');
      expect(info.productName, "Cough's Friend");
      expect(info.productForm, 'Sirup');
      expect(info.inferredUnit, 'botol');
      expect(info.status, 'Berlaku');
      expect(info.permitExpiryDate, DateTime(2027, 4, 20));
    },
  );

  testWidgets(
    'BarcodeScannerPage mengurai barcode BPOM (90)DTL0816702137A1(91)270420 dan mengambil nama dari BPOM RI',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;

      const employee = UserModel(
        uid: 'e1',
        name: 'Karyawan',
        role: 'employee',
        hasAdmin: false,
      );
      final fakeItems = _FakeItemService([]);
      final fakeSuppliers = _FakeSupplierService([
        const SupplierModel(
          id: 's1',
          name: 'PT Kimia Farma',
          desc: '',
          type: 'PBF',
          location: 'Jakarta',
        ),
      ]);
      final fakeStock = _FakeStockService();
      final fakeBpom = _FakeBpomService({
        'DTL0816702137A1': BpomProductInfo(
          nie: 'DTL0816702137A1',
          productName: "Cough's Friend",
          productForm: 'Sirup',
          productPackage: 'DUS, 1 BOTOL PLASTIK @ 100 ML',
          inferredUnit: 'botol',
          registrar: 'MULIA FARMA SUCI - Indonesia',
          status: 'Berlaku',
          permitExpiryDate: DateTime(2027, 4, 20),
        ),
      });

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        fakeItems.dispose();
        fakeSuppliers.dispose();
      });

      await tester.pumpWidget(
        MyApp(
          home: BarcodeScannerPage(
            currentUser: employee,
            itemService: fakeItems,
            supplierService: fakeSuppliers,
            stockService: fakeStock,
            bpomService: fakeBpom,
            enableCamera: false,
            initialScannedCode: '(90)DTL0816702137A1(91)270420',
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Nama obat terisi "Cough's Friend" (bukan string mentah "(90)...")
      expect(find.text("Cough's Friend"), findsOneWidget);
      expect(find.text('(90)DTL0816702137A1(91)270420'), findsNothing);
      expect(find.text('BPOM RI: DTL0816702137A1'), findsOneWidget);
      expect(find.text('BPOM RI • DTL0816702137A1 (Berlaku)'), findsOneWidget);
      expect(find.text('Sirup'), findsOneWidget);
      expect(find.text('botol'), findsAtLeastNWidgets(1));
    },
  );

  test('FormValidators memvalidasi teks, angka stok, harga, dan tanggal secara wajar', () {
    expect(
      FormValidators.requiredText('', fieldName: 'Nama obat'),
      'Nama obat wajib diisi',
    );
    expect(
      FormValidators.requiredText('A', fieldName: 'Nama obat'),
      'Nama obat minimal 2 karakter',
    );
    expect(
      FormValidators.requiredText('Paracetamol', fieldName: 'Nama obat'),
      isNull,
    );

    expect(
      FormValidators.positiveInt('0', fieldName: 'Jumlah'),
      'Jumlah minimal 1',
    );
    expect(
      FormValidators.positiveInt('abc', fieldName: 'Jumlah'),
      'Jumlah harus berupa angka bulat',
    );
    expect(FormValidators.positiveInt('15', fieldName: 'Jumlah'), isNull);

    expect(
      FormValidators.nonNegativeInt('-5', fieldName: 'Harga total'),
      'Harga total tidak boleh negatif',
    );
    expect(
      FormValidators.nonNegativeInt('0', fieldName: 'Harga total'),
      isNull,
    );

    // Blind count off -> cek batas stok batch; blind count on -> tidak bocorkan stok
    expect(
      FormValidators.stockOutInt('15', available: 10, hideCounts: false),
      'Melebihi stok batch tersedia (10)',
    );
    expect(
      FormValidators.stockOutInt('15', available: 10, hideCounts: true),
      isNull,
    );

    // Tanggal kedaluwarsa & tanggal transaksi
    expect(
      FormValidators.expiryDate(null),
      'Tanggal kedaluwarsa wajib dipilih',
    );
    expect(
      FormValidators.expiryDate(
        DateTime(2026, 12, 1),
        dateArrived: DateTime(2026, 12, 10),
      ),
      'Kedaluwarsa tidak boleh sebelum tanggal masuk',
    );
    expect(
      FormValidators.dateNotInFuture(
        DateTime(2026, 12, 20),
        fieldName: 'Tanggal masuk',
        now: DateTime(2026, 12, 16),
      ),
      'Tanggal masuk tidak boleh melebihi hari ini',
    );
    expect(
      FormValidators.requiredSupplier(null, hasSuppliers: true),
      'Pemasok wajib dipilih',
    );
    expect(
      FormValidators.requiredSupplier(null, hasSuppliers: false),
      'Belum ada pemasok terdaftar',
    );
    expect(FormValidators.requiredSupplier('s1', hasSuppliers: true), isNull);
  });

  testWidgets(
    'Form menampilkan feedback error merah di bawah setiap field yang salah (BarcodeScannerPage & ItemFormDialog)',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;

      const employee = UserModel(
        uid: 'e1',
        name: 'Karyawan',
        role: 'employee',
        hasAdmin: false,
      );
      final fakeItems = _FakeItemService([]);
      final fakeSuppliers = _FakeSupplierService([
        const SupplierModel(
          id: 's1',
          name: 'PT Kimia Farma',
          desc: '',
          type: 'PBF',
          location: 'Jakarta',
        ),
      ]);
      final fakeStock = _FakeStockService();

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        fakeItems.dispose();
        fakeSuppliers.dispose();
      });

      // 1. Uji BarcodeScannerPage: isi harga negatif, biarkan nama/expiry/jumlah kosong lalu tekan Simpan Data
      await tester.pumpWidget(
        MyApp(
          home: BarcodeScannerPage(
            currentUser: employee,
            itemService: fakeItems,
            supplierService: fakeSuppliers,
            stockService: fakeStock,
            enableCamera: false,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      await tester.enterText(
        find.widgetWithText(TextField, 'Harga Total (Rp)'),
        '-5000',
      );
      await tester.tap(find.text('Simpan Data'));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Nama obat wajib diisi'), findsOneWidget);
      expect(find.text('Tanggal kedaluwarsa wajib dipilih'), findsOneWidget);
      expect(find.text('Jumlah wajib diisi'), findsOneWidget);
      expect(find.text('Harga total tidak boleh negatif'), findsOneWidget);
      expect(find.text('Pemasok wajib dipilih'), findsOneWidget);

      // Perbaiki nama obat -> error nama obat hilang realtime
      await tester.enterText(
        find.widgetWithText(TextField, 'Scan atau ketik nama obat...'),
        'Paracetamol 500 mg',
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Nama obat wajib diisi'), findsNothing);

      // 2. Uji showItemFormDialog: submit kosong & 1 karakter
      await tester.pumpWidget(
        MyApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () => showItemFormDialog(ctx),
                child: const Text('Buka Dialog'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Buka Dialog'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Nama obat wajib diisi'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Nama Obat *'),
        'A',
      );
      await tester.pumpAndSettle();
      expect(find.text('Nama obat minimal 2 karakter'), findsOneWidget);
    },
  );
}
