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

  @override
  Future<List<InventoryCategory>> listCategories(
    InventoryCategoryQuery query,
  ) async {
    final uri = Uri(
      path: '/inventory/categories',
      queryParameters: query.toQueryParameters(),
    );
    final payload = await _api.get(uri.toString());
    final rows = payload['categories'];
    if (rows is! List) {
      throw const AppException(
        'Unexpected inventory category list response.',
        code: 'INVENTORY_CATEGORIES_PARSE_FAILED',
      );
    }
    return rows
        .whereType<Map<String, dynamic>>()
        .map(InventoryCategory.fromJson)
        .toList(growable: false);
  }

  @override
  Future<InventoryCategory> createCategory(InventoryCategoryInput input) async {
    final payload = await _api.post(
      '/inventory/categories',
      body: input.toCreateJson(),
    );
    return _parseCategory(payload);
  }

  @override
  Future<InventoryCategory> updateCategory(
    String id,
    InventoryCategoryInput input,
  ) async {
    final payload = await _api.patch(
      '/inventory/categories/$id',
      body: input.toUpdateJson(),
    );
    return _parseCategory(payload);
  }

  @override
  Future<InventoryCategory> setCategoryStatus(String id, bool isActive) async {
    final payload = await _api.patch(
      '/inventory/categories/$id/status',
      body: {'isActive': isActive},
    );
    return _parseCategory(payload);
  }

  @override
  Future<ReceiptOperationResult> recordReceipt(
    String ingredientId,
    StockReceiptInput input,
  ) async {
    final payload = await _api.post(
      '/ingredients/$ingredientId/receipts',
      body: input.toJson(),
    );
    return ReceiptOperationResult.fromJson(payload);
  }

  @override
  Future<List<StockReceipt>> listReceipts(StockReceiptsQuery query) async {
    final uri = Uri(
      path: '/inventory/receipts',
      queryParameters: query.toQueryParameters(),
    );
    final payload = await _api.get(uri.toString());
    final rows = payload['receipts'];
    if (rows is! List) {
      throw const AppException(
        'Unexpected stock receipt list response.',
        code: 'STOCK_RECEIPTS_PARSE_FAILED',
      );
    }
    return rows
        .whereType<Map<String, dynamic>>()
        .map(StockReceipt.fromJson)
        .toList(growable: false);
  }

  @override
  Future<StockOperationResult> adjustIngredientStock(
    String ingredientId,
    StockAdjustmentInput input,
  ) async {
    final payload = await _api.post(
      '/inventory/ingredients/$ingredientId/adjustments',
      body: input.toJson(),
    );
    return _parseOperation(payload);
  }

  @override
  Future<StockOperationResult> adjustProductStockDetailed(
    String productId,
    StockAdjustmentInput input,
  ) async {
    final payload = await _api.post(
      '/inventory/product-stock/$productId/adjustments',
      body: input.toJson(),
    );
    return _parseOperation(payload);
  }

  @override
  Future<List<StockMovement>> listMovements(
    InventoryMovementQuery query,
  ) async {
    final uri = Uri(
      path: '/inventory/movements',
      queryParameters: query.toQueryParameters(),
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
  Future<ReversalOperationResult> reverseMovement(
    String movementId, {
    required String reason,
    required String idempotencyKey,
  }) async {
    final payload = await _api.post(
      '/inventory/movements/$movementId/reverse',
      body: {'reason': reason.trim(), 'idempotencyKey': idempotencyKey},
    );
    final reversal = payload['reversal'];
    if (reversal is! Map<String, dynamic>) {
      throw const AppException(
        'Unexpected reversal response.',
        code: 'STOCK_REVERSAL_PARSE_FAILED',
      );
    }
    return ReversalOperationResult.fromJson(reversal);
  }

  @override
  Future<List<LowStockAlert>> listLowStock(LowStockQuery query) async {
    final uri = Uri(
      path: '/inventory/low-stock',
      queryParameters: query.toQueryParameters(),
    );
    final payload = await _api.get(uri.toString());
    final rows = payload['alerts'];
    if (rows is! List) {
      throw const AppException(
        'Unexpected low stock response.',
        code: 'LOW_STOCK_PARSE_FAILED',
      );
    }
    return rows
        .whereType<Map<String, dynamic>>()
        .map(LowStockAlert.fromJson)
        .toList(growable: false);
  }

  @override
  Future<StockValuation> getValuation() async {
    final payload = await _api.get('/inventory/valuation');
    final valuation = payload['valuation'];
    if (valuation is! Map<String, dynamic>) {
      throw const AppException(
        'Unexpected valuation response.',
        code: 'STOCK_VALUATION_PARSE_FAILED',
      );
    }
    return StockValuation.fromJson(valuation);
  }

  @override
  Future<InventorySummary> getSummary() async {
    final payload = await _api.get('/inventory/summary');
    final summary = payload['summary'];
    if (summary is! Map<String, dynamic>) {
      throw const AppException(
        'Unexpected inventory summary response.',
        code: 'INVENTORY_SUMMARY_PARSE_FAILED',
      );
    }
    return InventorySummary.fromJson(summary);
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

  StockOperationResult _parseOperation(Map<String, dynamic> payload) {
    final operation = payload['operation'];
    if (operation is! Map<String, dynamic>) {
      throw const AppException(
        'Unexpected stock adjustment response.',
        code: 'STOCK_OPERATION_PARSE_FAILED',
      );
    }
    return StockOperationResult.fromJson(operation);
  }

  InventoryCategory _parseCategory(Map<String, dynamic> payload) {
    final category = payload['category'];
    if (category is! Map<String, dynamic>) {
      throw const AppException(
        'Unexpected inventory category response.',
        code: 'INVENTORY_CATEGORY_PARSE_FAILED',
      );
    }
    return InventoryCategory.fromJson(category);
  }
}
