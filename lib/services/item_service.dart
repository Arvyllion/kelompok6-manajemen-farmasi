import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pharmadex/models/item_model.dart';

class ItemService {
  ItemService({FirebaseFirestore? firestore}) : _firestore = firestore;

  final FirebaseFirestore? _firestore;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get _items =>
      _db.collection('items');

  Stream<List<ItemModel>> watchItems() => _items.snapshots().map(
    (snapshot) => snapshot.docs.map(ItemModel.fromFirestore).toList(),
  );

  Stream<ItemModel?> watchItem(String itemId) => _items.doc(itemId).snapshots()
      .map((doc) => doc.exists ? ItemModel.fromFirestore(doc) : null);

  Future<ItemModel?> getItem(String itemId) async {
    final doc = await _items.doc(itemId).get();
    return doc.exists ? ItemModel.fromFirestore(doc) : null;
  }

  Future<String> createItem(ItemModel item) async {
    final ref = item.id.isEmpty ? _items.doc() : _items.doc(item.id);
    await ref.set(item.toMap());
    return ref.id;
  }

  Future<void> updateItem(String itemId, Map<String, dynamic> changes) =>
      _items.doc(itemId).update(changes);

  Future<void> deleteItem(String itemId) => _items.doc(itemId).delete();

  DocumentReference<Map<String, dynamic>> itemRef(String itemId) =>
      _items.doc(itemId);
}
