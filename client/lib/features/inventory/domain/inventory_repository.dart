import 'inventory_models.dart';

abstract class InventoryRepository {
  bool get isConfigured;

  Future<List<Ingredient>> listIngredients(IngredientQuery query);

  Future<Ingredient> getIngredient(String id);

  Future<Ingredient> createIngredient(IngredientInput input);

  Future<Ingredient> updateIngredient(String id, IngredientInput input);

  Future<Ingredient> setIngredientStatus(String id, bool isActive);

  Future<Ingredient> recordPurchase(
    String id,
    double quantity, {
    String? reason,
  });

  Future<Ingredient> adjustStock(String id, double newQuantity, String reason);

  Future<List<StockMovement>> listIngredientMovements(
    String id, {
    int limit = 25,
  });

  Future<List<ProductStock>> listProductStock();

  Future<ProductStock> adjustProductStock(
    String productId,
    double newQuantity,
    String reason,
  );

  Future<List<InventoryCategory>> listCategories(InventoryCategoryQuery query);

  Future<InventoryCategory> createCategory(InventoryCategoryInput input);

  Future<InventoryCategory> updateCategory(
    String id,
    InventoryCategoryInput input,
  );

  Future<InventoryCategory> setCategoryStatus(String id, bool isActive);

  Future<ReceiptOperationResult> recordReceipt(
    String ingredientId,
    StockReceiptInput input,
  );

  Future<List<StockReceipt>> listReceipts(StockReceiptsQuery query);

  Future<StockOperationResult> adjustIngredientStock(
    String ingredientId,
    StockAdjustmentInput input,
  );

  Future<StockOperationResult> adjustProductStockDetailed(
    String productId,
    StockAdjustmentInput input,
  );

  Future<List<StockMovement>> listMovements(InventoryMovementQuery query);

  Future<ReversalOperationResult> reverseMovement(
    String movementId, {
    required String reason,
    required String idempotencyKey,
  });

  Future<List<LowStockAlert>> listLowStock(LowStockQuery query);

  Future<StockValuation> getValuation();

  Future<InventorySummary> getSummary();
}
