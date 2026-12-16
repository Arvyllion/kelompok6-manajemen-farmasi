import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pharmadex/models/item_flow_model.dart';

/// Satu dokumen aliran stok di:
/// history/{setId}/item_flow/{flowId}
///
/// setId dapat berupa YYYY-MM atau format pengelompokan lain.
class HistoryModel {
  const HistoryModel({required this.setId, required this.flow});

  final String setId;
  final ItemFlowModel flow;

  static String monthlySetId(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}';

  factory HistoryModel.fromFirestore(
    String setId,
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) => HistoryModel(
    setId: setId,
    flow: ItemFlowModel.fromFirestore(doc),
  );
}
