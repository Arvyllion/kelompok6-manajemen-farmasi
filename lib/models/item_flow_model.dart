import 'package:cloud_firestore/cloud_firestore.dart';

enum FlowType {
  incoming(0, 'Masuk'),
  outgoing(1, 'Keluar'),
  expiry(2, 'Kedaluwarsa'),
  modification(3, 'Koreksi');

  const FlowType(this.value, this.label);
  final int value;
  final String label;

  static FlowType fromValue(int value) =>
      FlowType.values.firstWhere(
        (type) => type.value == value,
        orElse: () => FlowType.modification,
      );
}

enum ReferenceType {
  user(0, 'Pengguna'),
  supplier(1, 'Pemasok');

  const ReferenceType(this.value, this.label);
  final int value;
  final String label;

  static ReferenceType fromValue(int value) =>
      ReferenceType.values.firstWhere(
        (type) => type.value == value,
        orElse: () => ReferenceType.user,
      );
}

class ItemFlowModel {
  const ItemFlowModel({
    required this.id,
    required this.itemId,
    required this.referenceType,
    required this.referenceId,
    required this.flowType,
    required this.count,
    required this.dateInitiated,
    this.desc = '',
    this.batchId,
    this.actorUid,
  });

  final String id;
  final String itemId;
  final ReferenceType referenceType;
  final String referenceId;
  final FlowType flowType;
  /// Jumlah unit yang berubah. Untuk koreksi, simpan besar selisih absolut;
  /// arah perubahan dijelaskan pada desc (atau tambahkan field khusus nanti).
  final int count;
  final DateTime dateInitiated;
  final String desc;

  /// Field opsional untuk melacak batch dan pelaku perubahan.
  final String? batchId;
  final String? actorUid;

  factory ItemFlowModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? {};
    final timestamp = data['date_initiated'];
    return ItemFlowModel(
      id: doc.id,
      itemId: data['item_id'] as String? ?? '',
      referenceType: ReferenceType.fromValue(
        (data['reference_type'] as num?)?.toInt() ?? 0,
      ),
      referenceId: data['reference_id'] as String? ?? '',
      flowType: FlowType.fromValue(
        (data['flow_type'] as num?)?.toInt() ?? 0,
      ),
      count: (data['count'] as num?)?.toInt() ?? 0,
      dateInitiated: timestamp is Timestamp
          ? timestamp.toDate()
          : DateTime.fromMillisecondsSinceEpoch(0),
      desc: data['desc'] as String? ?? '',
      batchId: data['batch_id'] as String?,
      actorUid: data['actor_uid'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
    'item_id': itemId,
    'reference_type': referenceType.value,
    'reference_id': referenceId,
    'flow_type': flowType.value,
    'count': count,
    'date_initiated': Timestamp.fromDate(dateInitiated),
    'desc': desc,
    if (batchId != null) 'batch_id': batchId,
    if (actorUid != null) 'actor_uid': actorUid,
  };
}
