import 'package:cloud_firestore/cloud_firestore.dart';

class SupplierModel {
  const SupplierModel({
    required this.id,
    required this.name,
    required this.desc,
    required this.type,
    required this.location,
  });

  final String id;
  final String name;
  final String desc;
  final String type;
  final String location;

  factory SupplierModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? {};
    return SupplierModel(
      id: doc.id,
      name: data['name'] as String? ?? '',
      desc: data['desc'] as String? ?? '',
      type: data['type'] as String? ?? '',
      location: data['location'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() => {
    'name': name,
    'desc': desc,
    'type': type,
    'location': location,
  };

  SupplierModel copyWith({
    String? name,
    String? desc,
    String? type,
    String? location,
  }) => SupplierModel(
    id: id,
    name: name ?? this.name,
    desc: desc ?? this.desc,
    type: type ?? this.type,
    location: location ?? this.location,
  );
}
