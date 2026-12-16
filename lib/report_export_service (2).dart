import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pharmadex/models/global_config_model.dart';

class ConfigService {
  ConfigService({
    FirebaseFirestore? firestore,
    this.documentId = 'app',
  }) : _firestore = firestore;

  final FirebaseFirestore? _firestore;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;
  final String documentId;

  DocumentReference<Map<String, dynamic>> get _configRef =>
      _db.collection('global_config').doc(documentId);

  Stream<GlobalConfigModel> watchConfig() => _configRef.snapshots().map(
    GlobalConfigModel.fromFirestore,
  );

  Future<GlobalConfigModel> getConfig() async {
    final doc = await _configRef.get();
    return GlobalConfigModel.fromMap(doc.data());
  }

  /// Panggil hanya dari aksi manager; aturan akses harus ditegakkan
  /// kembali di Firestore Security Rules.
  Future<void> setBlindCount(bool active) =>
      _configRef.set(
        {'is_blind_count_active': active},
        SetOptions(merge: true),
      );
}
