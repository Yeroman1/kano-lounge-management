import 'production_models.dart';

abstract class ProductionRepository {
  bool get isConfigured;

  Future<ProductionBatchPage> listBatches(ProductionQuery query);

  Future<ProductionBatch> getBatch(String id);

  Future<ProductionBatch> createBatch({
    required String productId,
    required double plannedQuantity,
    String? recipeVersionId,
    String? notes,
  });

  Future<ProductionBatch> updateBatch(
    String id, {
    double? plannedQuantity,
    double? actualQuantity,
    double? wastageQuantity,
    String? notes,
  });

  Future<ProductionBatch> startBatch(String id);

  Future<ProductionBatch> saveConsumptions(
    String id,
    List<ConsumptionInput> items,
  );

  Future<ProductionBatch> completeBatch(
    String id, {
    required double actualQuantity,
    required double wastageQuantity,
    String? notes,
  });

  Future<ProductionBatch> cancelBatch(String id, {String? reason});
}
