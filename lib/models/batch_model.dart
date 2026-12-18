import 'package:cloud_firestore/cloud_firestore.dart';

class BatchModel {
  const BatchModel({
    required this.id,
    required this.name,
    required this.expiryDate,
    required this.dateArrived,
    required this.count,
    required this.supplierId,
    required this.totalPurchasePrice,
  });

  final String id;
  final String name;
  final DateTime expiryDate;
  final DateTime dateArrived;
  final int count;
  final String supplierId;
  final int totalPurchasePrice;

  factory BatchModel.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    return BatchModel(
      id: doc.id,
      name: data['name'] as String? ?? '',
      expiryDate: _date(data['expiry_date']),
      dateArrived: _date(data['date_arrived']),
      count: (data['count'] as num?)?.toInt() ?? 0,
      supplierId: data['supplier_id'] as String? ?? '',
      totalPurchasePrice: (data['total_purchase_price'] as num?)?.toInt() ?? 0,
    );
  }

  static DateTime _date(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  Map<String, dynamic> toMap() => {
    'name': name,
    'expiry_date': Timestamp.fromDate(expiryDate),
    'date_arrived': Timestamp.fromDate(dateArrived),
    'count': count,
    'supplier_id': supplierId,
    'total_purchase_price': totalPurchasePrice,
  };

  BatchModel copyWith({String? name, DateTime? expiryDate, DateTime? dateArrived, int? count, String? supplierId, int? totalPurchasePrice}) =>
      BatchModel(
        id: id,
        name: name ?? this.name,
        expiryDate: expiryDate ?? this.expiryDate,
        dateArrived: dateArrived ?? this.dateArrived,
        count: count ?? this.count,
        supplierId: supplierId ?? this.supplierId,
        totalPurchasePrice: totalPurchasePrice ?? this.totalPurchasePrice,
      );
}
