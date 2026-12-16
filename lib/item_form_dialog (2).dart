import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pharmadex/models/user_model.dart';

class UserService {
  UserService({FirebaseFirestore? firestore}) : _firestore = firestore;

  final FirebaseFirestore? _firestore;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get _users =>
      _db.collection('users');

  Future<UserModel?> getUser(String uid) async {
    final doc = await _users.doc(uid).get();
    return doc.exists ? UserModel.fromFirestore(doc) : null;
  }

  Stream<UserModel?> watchUser(String uid) => _users.doc(uid).snapshots()
      .map((doc) => doc.exists ? UserModel.fromFirestore(doc) : null);

  Stream<List<UserModel>> watchUsers() => _users.snapshots().map(
    (snapshot) => snapshot.docs.map(UserModel.fromFirestore).toList(),
  );

  Future<void> createUser(UserModel user) =>
      _users.doc(user.uid).set(user.toMap());

  Future<void> updateUser(String uid, Map<String, dynamic> changes) =>
      _users.doc(uid).update(changes);

  Future<void> updatePreferences({
    required String uid,
    int? reminderInterval,
    bool? vibration,
    bool? isDarkTheme,
    int? uiSize,
  }) {
    final changes = <String, dynamic>{};
    if (reminderInterval != null) {
      changes['reminder_interval'] = reminderInterval;
    }
    if (vibration != null) changes['vibration'] = vibration;
    if (isDarkTheme != null) changes['is_dark_theme'] = isDarkTheme;
    if (uiSize != null) changes['ui_size'] = uiSize;
    if (changes.isEmpty) return Future.value();
    return _users.doc(uid).update(changes);
  }

  /// Gunakan dari panel manager saja; validasi otorisasi tetap wajib
  /// dilakukan di Security Rules, bukan hanya di UI.
  Future<void> setUserRole({
    required String uid,
    required String role,
    required bool hasAdmin,
  }) => _users.doc(uid).update({
    'role': role,
    'has_admin': hasAdmin,
  });
}
