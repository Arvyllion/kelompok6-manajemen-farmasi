import 'package:cloud_firestore/cloud_firestore.dart';

class ItemModel {
  const ItemModel({
    required this.id,
    required this.name,
    required this.desc,
    required this.package,
    required this.unit,
  });

  final String id;
  final String name;
  final String desc;
  final String package;
  final String unit;

  factory ItemModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? {};
    return ItemModel(
      id: doc.id,
      name: data['name'] as String? ?? '',
      desc: data['desc'] as String? ?? '',
      package: data['package'] as String? ?? '',
      unit: data['unit'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() => {
    'name': name,
    'desc': desc,
    'package': package,
    'unit': unit,
  };

  ItemModel copyWith({
    String? name, String? desc, String? package, String? unit,
  }) => ItemModel(
    id: id,
    name: name ?? this.name,
    desc: desc ?? this.desc,
    package: package ?? this.package,
    unit: unit ?? this.unit,
  );
}
