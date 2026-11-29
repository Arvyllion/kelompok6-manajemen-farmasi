import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pharmadex/models/history_model.dart';
import 'package:pharmadex/models/item_flow_model.dart';

class HistoryService {
  HistoryService({FirebaseFirestore? firestore}) : _firestore = firestore;

  final FirebaseFirestore? _firestore;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _flows(String setId) =>
      _db.collection('history').doc(setId).collection('item_flow');

  Future<void> addFlow(ItemFlowModel flow, {String? setId}) async {
    final groupId = setId ?? HistoryModel.monthlySetId(flow.dateInitiated);
    final ref = flow.id.isEmpty ? _flows(groupId).doc() : _flows(groupId).doc(flow.id);
    await ref.set(flow.toMap());
  }

  Stream<List<HistoryModel>> watchFlows(
    String setId, {
    String? itemId,
    FlowType? flowType,
  }) {
    Query<Map<String, dynamic>> query = _flows(setId)
        .orderBy('date_initiated', descending: true);
    if (itemId != null) query = query.where('item_id', isEqualTo: itemId);
    if (flowType != null) {
      query = query.where('flow_type', isEqualTo: flowType.value);
    }
    return query.snapshots().map(
      (snapshot) => snapshot.docs
          .map((doc) => HistoryModel.fromFirestore(setId, doc))
          .toList(),
    );
  }

  /// Mengambil seluruh dokumen history dalam rentang setId tertentu.
  /// Untuk laporan besar, lebih baik batasi periode dan gunakan pagination.
  Future<List<HistoryModel>> getFlows(String setId) async {
    final snapshot = await _flows(setId)
        .orderBy('date_initiated', descending: true)
        .get();
    return snapshot.docs
        .map((doc) => HistoryModel.fromFirestore(setId, doc))
        .toList();
  }
}
