import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pharmadex/models/supplier_model.dart';

class SupplierService {
  SupplierService({FirebaseFirestore? firestore}) : _firestore = firestore;

  final FirebaseFirestore? _firestore;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get _suppliers =>
      _db.collection('supplier');

  Stream<List<SupplierModel>> watchSuppliers() => _suppliers.snapshots().map(
    (snapshot) => snapshot.docs.map(SupplierModel.fromFirestore).toList(),
  );

  Future<SupplierModel?> getSupplier(String id) async {
    final doc = await _suppliers.doc(id).get();
    return doc.exists ? SupplierModel.fromFirestore(doc) : null;
  }

  Future<String> createSupplier(SupplierModel supplier) async {
    final ref = supplier.id.isEmpty ? _suppliers.doc() : _suppliers.doc(supplier.id);
    await ref.set(supplier.toMap());
    return ref.id;
  }

  Future<void> updateSupplier(
    String id,
    Map<String, dynamic> changes,
  ) => _suppliers.doc(id).update(changes);

  Future<void> deleteSupplier(String id) => _suppliers.doc(id).delete();
}
