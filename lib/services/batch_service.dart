import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pharmadex/models/batch_model.dart';

class BatchService {
  BatchService({FirebaseFirestore? firestore}) : _firestore = firestore;

  final FirebaseFirestore? _firestore;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _batches(String itemId) =>
      _db.collection('items').doc(itemId).collection('batches');

  /// Default: batch dengan count 0 tidak ditampilkan.
  /// Diurutkan berdasarkan tanggal kedaluwarsa terdekat (FEFO).
  Stream<List<BatchModel>> watchBatches(
    String itemId, {
    bool includeZeroCount = false,
  }) {
    Query<Map<String, dynamic>> query = _batches(itemId);
    if (!includeZeroCount) {
      query = query.where('count', isGreaterThan: 0);
    }
    return query.snapshots().map((snapshot) {
      final batches = snapshot.docs.map(BatchModel.fromFirestore).toList()
        ..sort((a, b) => a.expiryDate.compareTo(b.expiryDate));
      return batches;
    });
  }

  Stream<List<BatchModel>> watchAllBatches(String itemId) =>
      watchBatches(itemId, includeZeroCount: true);

  Future<BatchModel?> getBatch(String itemId, String batchId) async {
    final doc = await _batches(itemId).doc(batchId).get();
    return doc.exists ? BatchModel.fromFirestore(doc) : null;
  }

  Future<String> createBatch(String itemId, BatchModel batch) async {
    if (batch.count < 0) {
      throw ArgumentError('Jumlah batch tidak boleh negatif.');
    }
    final ref = batch.id.isEmpty ? _batches(itemId).doc() : _batches(itemId).doc(batch.id);
    await ref.set(batch.toMap());
    return ref.id;
  }

  /// Untuk perubahan metadata batch. Perubahan count sebaiknya melalui
  /// StockService agar riwayat stok selalu tercatat.
  Future<void> updateBatchDetails(
    String itemId,
    String batchId,
    Map<String, dynamic> changes,
  ) async {
    if (changes.containsKey('count')) {
      throw ArgumentError('Ubah jumlah melalui StockService.');
    }
    await _batches(itemId).doc(batchId).update(changes);
  }

  Future<int> getTotalStock(String itemId) async {
    final snapshot = await _batches(itemId).get();
    return snapshot.docs.fold<int>(
      0,
      (total, doc) => total + ((doc.data()['count'] as num?)?.toInt() ?? 0),
    );
  }
}
