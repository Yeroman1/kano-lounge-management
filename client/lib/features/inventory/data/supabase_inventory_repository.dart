import '../../../core/errors/app_exception.dart';
import '../../auth/data/supabase_api.dart';
import '../domain/inventory_models.dart';
import '../domain/inventory_repository.dart';

class SupabaseInventoryRepository implements InventoryRepository {
  SupabaseInventoryRepository(this._api);

  final SupabaseApi _api;

  @override
  bool get isConfigured => true;

  @override
  Future<List<Ingredient>> listIngredients(IngredientQuery query) async {
    final uri = Uri(
      path: '/ingredients',
      queryParameters: query.toQueryParameters(),
    );
    final payload = await _api.get(uri.toString());
    final rows = payload['ingredients'];
    if (rows is! List) {
      throw const AppException(
        'Unexpected ingredient list response.',
        code: 'INGREDIENTS_PARSE_FAILED',
      );
    }

    return rows
        .whereType<Map<String, dynamic>>()
        .map(Ingredient.fromJson)
        .toList(growable: false);
  }

  @override
  Future<Ingredient> getIngredient(String id) async {
    final payload = await _api.get('/ingredients/$id');
    return _parseIngredient(payload);
  }

  @override
  Future<Ingredient> createIngredient(IngredientInput input) async {
    final payload = await _api.post('/ingredients', body: input.toJson());
    return _parseIngredient(payload);
  }

  @override
  Future<Ingredient> updateIngredient(String id, IngredientInput input) async {
    final payload = await _api.patch('/ingredients/$id', body: input.toJson());
    return _parseIngredient(payload);
  }

  @override
  Future<Ingredient> setIngredientStatus(String id, bool isActive) async {
    final payload = await _api.patch(
      '/ingredients/$id/status',
      body: {'isActive': isActive},
    );
    return _parseIngredient(payload);
  }

  @override
  Future<Ingredient> recordPurchase(
    String id,
    double quantity, {
    String? reason,
  }) async {
    final payload = await _api.post(
      '/ingredients/$id/purchases',
      body: {
        'quantity': quantity,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
    return _parseIngredient(payload);
  }

  @override
  Future<Ingredient> adjustStock(
    String id,
    double newQuantity,
    String reason,
  ) async {
    final payload = await _api.post(
      '/ingredients/$id/adjustments',
      body: {'newQuantity': newQuantity, 'reason': reason.trim()},
    );
    return _parseIngredient(payload);
  }

  @override
  Future<List<StockMovement>> listIngredientMovements(
    String id, {
    int limit = 25,
  }) async {
    final uri = Uri(
      path: '/ingredients/$id/movements',
      queryParameters: {'limit': '$limit'},
    );
    final payload = await _api.get(uri.toString());
    final rows = payload['movements'];
    if (rows is! List) {
      throw const AppException(
        'Unexpected stock movement response.',
        code: 'STOCK_MOVEMENTS_PARSE_FAILED',
      );
    }

    return rows
        .whereType<Map<String, dynamic>>()
        .map(StockMovement.fromJson)
        .toList(growable: false);
  }

  @override
  Future<List<ProductStock>> listProductStock() async {
    final payload = await _api.get('/product-stock');
    final rows = payload['productStock'];
    if (rows is! List) {
      throw const AppException(
        'Unexpected finished stock response.',
        code: 'PRODUCT_STOCK_PARSE_FAILED',
      );
    }

    return rows
        .whereType<Map<String, dynamic>>()
        .map(ProductStock.fromJson)
        .toList(growable: false);
  }

  @override
  Future<ProductStock> adjustProductStock(
    String productId,
    double newQuantity,
    String reason,
  ) async {
    final payload = await _api.post(
      '/product-stock/$productId/adjustments',
      body: {'newQuantity': newQuantity, 'reason': reason.trim()},
    );
    final stock = payload['productStock'];
    if (stock is! Map<String, dynamic>) {
      throw const AppException(
        'Unexpected finished stock response.',
        code: 'PRODUCT_STOCK_PARSE_FAILED',
      );
    }
    return ProductStock.fromJson(stock);
  }

  Ingredient _parseIngredient(Map<String, dynamic> payload) {
    final ingredient = payload['ingredient'];
    if (ingredient is! Map<String, dynamic>) {
      throw const AppException(
        'Unexpected ingredient response.',
        code: 'INGREDIENT_PARSE_FAILED',
      );
    }
    return Ingredient.fromJson(ingredient);
  }
}
