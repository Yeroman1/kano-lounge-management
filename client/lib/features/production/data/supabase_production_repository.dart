import '../../../core/errors/app_exception.dart';
import '../../auth/data/supabase_api.dart';
import '../domain/production_models.dart';
import '../domain/production_repository.dart';

class SupabaseProductionRepository implements ProductionRepository {
  SupabaseProductionRepository(this._api);

  final SupabaseApi _api;

  @override
  bool get isConfigured => true;

  @override
  Future<ProductionBatchPage> listBatches(ProductionQuery query) async {
    final uri = Uri(
      path: '/production/batches',
      queryParameters: query.toQueryParameters(),
    );
    final payload = await _api.get(uri.toString());
    return ProductionBatchPage.fromJson(payload);
  }

  @override
  Future<ProductionBatch> getBatch(String id) async {
    final payload = await _api.get('/production/batches/$id');
    return _parseBatch(payload);
  }

  @override
  Future<ProductionBatch> createBatch({
    required String productId,
    required double plannedQuantity,
    String? recipeVersionId,
    String? notes,
  }) async {
    final payload = await _api.post(
      '/production/batches',
      body: {
        'productId': productId,
        'plannedQuantity': plannedQuantity,
        'recipeVersionId': ?recipeVersionId,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    return _parseBatch(payload);
  }

  @override
  Future<ProductionBatch> updateBatch(
    String id, {
    double? plannedQuantity,
    double? actualQuantity,
    double? wastageQuantity,
    String? notes,
  }) async {
    final payload = await _api.patch(
      '/production/batches/$id',
      body: {
        'plannedQuantity': ?plannedQuantity,
        'actualQuantity': ?actualQuantity,
        'wastageQuantity': ?wastageQuantity,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    return _parseBatch(payload);
  }

  @override
  Future<ProductionBatch> startBatch(String id) async {
    final payload = await _api.post('/production/batches/$id/start');
    return _parseBatch(payload);
  }

  @override
  Future<ProductionBatch> saveConsumptions(
    String id,
    List<ConsumptionInput> items,
  ) async {
    final payload = await _api.put(
      '/production/batches/$id/consumptions',
      body: {
        'items': items.map((item) => item.toJson()).toList(growable: false),
      },
    );
    return _parseBatch(payload);
  }

  @override
  Future<ProductionBatch> completeBatch(
    String id, {
    required double actualQuantity,
    required double wastageQuantity,
    String? notes,
  }) async {
    final payload = await _api.post(
      '/production/batches/$id/complete',
      body: {
        'actualQuantity': actualQuantity,
        'wastageQuantity': wastageQuantity,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    return _parseBatch(payload);
  }

  @override
  Future<ProductionBatch> cancelBatch(String id, {String? reason}) async {
    final payload = await _api.post(
      '/production/batches/$id/cancel',
      body: {
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
    return _parseBatch(payload);
  }

  ProductionBatch _parseBatch(Map<String, dynamic> payload) {
    final batch = payload['batch'];
    if (batch is! Map<String, dynamic>) {
      throw const AppException(
        'Unexpected production batch response.',
        code: 'PRODUCTION_BATCH_PARSE_FAILED',
      );
    }
    return ProductionBatch.fromJson(batch);
  }
}
