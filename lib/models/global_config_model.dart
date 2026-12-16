import 'package:cloud_firestore/cloud_firestore.dart';

class GlobalConfigModel {
  const GlobalConfigModel({this.isBlindCountActive = false});

  final bool isBlindCountActive;

  factory GlobalConfigModel.fromMap(Map<String, dynamic>? data) =>
      GlobalConfigModel(
        isBlindCountActive: data?['is_blind_count_active'] as bool? ?? false,
      );

  Map<String, dynamic> toMap() => {
    'is_blind_count_active': isBlindCountActive,
  };

  factory GlobalConfigModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) => GlobalConfigModel.fromMap(doc.data());
}
