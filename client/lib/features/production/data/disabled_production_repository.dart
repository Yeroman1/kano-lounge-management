import '../../auth/domain/auth_failures.dart';
import '../domain/production_models.dart';
import '../domain/production_repository.dart';

class DisabledProductionRepository implements ProductionRepository {
  const DisabledProductionRepository();

  @override
  bool get isConfigured => false;

  Never _disabled() => throw const SupabaseNotConfiguredFailure();

  @override
  Future<ProductionBatchPage> listBatches(ProductionQuery query) async =>
      _disabled();

  @override
  Future<ProductionBatch> getBatch(String id) async => _disabled();

  @override
  Future<ProductionBatch> createBatch({
    required String productId,
    required double plannedQuantity,
    String? recipeVersionId,
    String? notes,
  }) async => _disabled();

  @override
  Future<ProductionBatch> updateBatch(
    String id, {
    double? plannedQuantity,
    double? actualQuantity,
    double? wastageQuantity,
    String? notes,
  }) async => _disabled();

  @override
  Future<ProductionBatch> startBatch(String id) async => _disabled();

  @override
  Future<ProductionBatch> saveConsumptions(
    String id,
    List<ConsumptionInput> items,
  ) async => _disabled();

  @override
  Future<ProductionBatch> completeBatch(
    String id, {
    required double actualQuantity,
    required double wastageQuantity,
    String? notes,
  }) async => _disabled();

  @override
  Future<ProductionBatch> cancelBatch(String id, {String? reason}) async =>
      _disabled();
}
