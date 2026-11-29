import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pharmadex/models/batch_model.dart';
import 'package:pharmadex/models/history_model.dart';
import 'package:pharmadex/models/item_flow_model.dart';

/// Operasi stok yang mengubah jumlah batch sekaligus membuat history
/// dalam satu transaksi Firestore.
class StockService {
  StockService({FirebaseFirestore? firestore}) : _firestore = firestore;

  final FirebaseFirestore? _firestore;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _batchCollection(String itemId) =>
      _db.collection('items').doc(itemId).collection('batches');

  DocumentReference<Map<String, dynamic>> _batchRef(
    String itemId,
    String batchId,
  ) => _batchCollection(itemId).doc(batchId);

  CollectionReference<Map<String, dynamic>> _flowCollection(String setId) =>
      _db.collection('history').doc(setId).collection('item_flow');

  /// Membuat batch baru sekaligus mencatat riwayat stok masuk bila count > 0.
  Future<String> createBatchWithStock({
    required String itemId,
    required BatchModel batch,
    required String actorUid,
    String description = 'Batch baru diterima',
  }) async {
    if (batch.count < 0) {
      throw ArgumentError('Jumlah batch tidak boleh negatif.');
    }

    final batchRef = batch.id.isEmpty
        ? _batchCollection(itemId).doc()
        : _batchRef(itemId, batch.id);
    final now = DateTime.now();
    final setId = HistoryModel.monthlySetId(now);
    final flowRef = _flowCollection(setId).doc();

    await _db.runTransaction((transaction) async {
      transaction.set(batchRef, batch.toMap());
      if (batch.count > 0) {
        transaction.set(
          flowRef,
          ItemFlowModel(
            id: flowRef.id,
            itemId: itemId,
            referenceType: ReferenceType.supplier,
            referenceId: batch.supplierId,
            flowType: FlowType.incoming,
            count: batch.count,
            dateInitiated: now,
            desc: description,
            batchId: batchRef.id,
            actorUid: actorUid,
          ).toMap(),
        );
      }
    });

    return batchRef.id;
  }

  Future<void> receiveStock({
    required String itemId,
    required String batchId,
    required int quantity,
    required String supplierId,
    required String actorUid,
    String description = 'Stok masuk',
  }) async {
    if (quantity <= 0) throw ArgumentError('Jumlah harus lebih dari 0.');

    final batchRef = _batchRef(itemId, batchId);
    final now = DateTime.now();
    final setId = HistoryModel.monthlySetId(now);
    final flowRef = _flowCollection(setId).doc();

    await _db.runTransaction((transaction) async {
      final batchSnapshot = await transaction.get(batchRef);
      if (!batchSnapshot.exists) {
        throw StateError('Batch tidak ditemukan.');
      }
      final current = (batchSnapshot.data()?['count'] as num?)?.toInt() ?? 0;
      transaction.update(batchRef, {'count': current + quantity});
      transaction.set(flowRef, ItemFlowModel(
        id: flowRef.id,
        itemId: itemId,
        referenceType: ReferenceType.supplier,
        referenceId: supplierId,
        flowType: FlowType.incoming,
        count: quantity,
        dateInitiated: now,
        desc: description,
        batchId: batchId,
        actorUid: actorUid,
      ).toMap());
    });
  }

  Future<void> issueStock({
    required String itemId,
    required String batchId,
    required int quantity,
    required String actorUid,
    String description = 'Stok keluar',
  }) async {
    if (quantity <= 0) throw ArgumentError('Jumlah harus lebih dari 0.');

    final batchRef = _batchRef(itemId, batchId);
    final now = DateTime.now();
    final setId = HistoryModel.monthlySetId(now);
    final flowRef = _flowCollection(setId).doc();

    await _db.runTransaction((transaction) async {
      final batchSnapshot = await transaction.get(batchRef);
      if (!batchSnapshot.exists) throw StateError('Batch tidak ditemukan.');
      final current = (batchSnapshot.data()?['count'] as num?)?.toInt() ?? 0;
      if (current < quantity) {
        throw StateError('Stok batch tidak mencukupi. Stok tersedia: $current');
      }
      transaction.update(batchRef, {'count': current - quantity});
      transaction.set(flowRef, ItemFlowModel(
        id: flowRef.id,
        itemId: itemId,
        referenceType: ReferenceType.user,
        referenceId: actorUid,
        flowType: FlowType.outgoing,
        count: quantity,
        dateInitiated: now,
        desc: description,
        batchId: batchId,
        actorUid: actorUid,
      ).toMap());
    });
  }

  /// Koreksi stok oleh manager. delta positif menambah, delta negatif
  /// mengurangi. History flow_type=3 menyimpan nilai absolut delta.
  Future<void> correctStock({
    required String itemId,
    required String batchId,
    required int delta,
    required String managerUid,
    required String reason,
  }) async {
    if (delta == 0) throw ArgumentError('Perubahan stok tidak boleh 0.');
    if (reason.trim().isEmpty) {
      throw ArgumentError('Alasan koreksi wajib diisi.');
    }

    final batchRef = _batchRef(itemId, batchId);
    final now = DateTime.now();
    final setId = HistoryModel.monthlySetId(now);
    final flowRef = _flowCollection(setId).doc();

    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(batchRef);
      if (!snapshot.exists) throw StateError('Batch tidak ditemukan.');
      final current = (snapshot.data()?['count'] as num?)?.toInt() ?? 0;
      final updated = current + delta;
      if (updated < 0) {
        throw StateError('Koreksi akan membuat stok menjadi negatif.');
      }
      transaction.update(batchRef, {'count': updated});
      transaction.set(flowRef, ItemFlowModel(
        id: flowRef.id,
        itemId: itemId,
        referenceType: ReferenceType.user,
        referenceId: managerUid,
        flowType: FlowType.modification,
        count: delta.abs(),
        dateInitiated: now,
        desc: '${delta > 0 ? 'Penambahan' : 'Pengurangan'}: $reason',
        batchId: batchId,
        actorUid: managerUid,
      ).toMap());
    });
  }

  /// Catat stok kedaluwarsa sekaligus kurangi jumlah batch.
  Future<void> recordExpiry({
    required String itemId,
    required String batchId,
    required int quantity,
    required String actorUid,
    String description = 'Stok kedaluwarsa',
  }) async {
    if (quantity <= 0) throw ArgumentError('Jumlah harus lebih dari 0.');

    final batchRef = _batchRef(itemId, batchId);
    final now = DateTime.now();
    final setId = HistoryModel.monthlySetId(now);
    final flowRef = _flowCollection(setId).doc();

    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(batchRef);
      if (!snapshot.exists) throw StateError('Batch tidak ditemukan.');
      final current = (snapshot.data()?['count'] as num?)?.toInt() ?? 0;
      if (current < quantity) {
        throw StateError('Jumlah kedaluwarsa melebihi stok batch.');
      }
      transaction.update(batchRef, {'count': current - quantity});
      transaction.set(flowRef, ItemFlowModel(
        id: flowRef.id,
        itemId: itemId,
        referenceType: ReferenceType.user,
        referenceId: actorUid,
        flowType: FlowType.expiry,
        count: quantity,
        dateInitiated: now,
        desc: description,
        batchId: batchId,
        actorUid: actorUid,
      ).toMap());
    });
  }
}
