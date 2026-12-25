import '../../auth/domain/auth_failures.dart';
import '../domain/inventory_models.dart';
import '../domain/inventory_repository.dart';

class DisabledInventoryRepository implements InventoryRepository {
  const DisabledInventoryRepository();

  @override
  bool get isConfigured => false;

  Never _disabled() => throw const SupabaseNotConfiguredFailure();

  @override
  Future<List<Ingredient>> listIngredients(IngredientQuery query) async =>
      _disabled();

  @override
  Future<Ingredient> getIngredient(String id) async => _disabled();

  @override
  Future<Ingredient> createIngredient(IngredientInput input) async =>
      _disabled();

  @override
  Future<Ingredient> updateIngredient(String id, IngredientInput input) async =>
      _disabled();

  @override
  Future<Ingredient> setIngredientStatus(String id, bool isActive) async =>
      _disabled();

  @override
  Future<Ingredient> recordPurchase(
    String id,
    double quantity, {
    String? reason,
  }) async => _disabled();

  @override
  Future<Ingredient> adjustStock(
    String id,
    double newQuantity,
    String reason,
  ) async => _disabled();

  @override
  Future<List<StockMovement>> listIngredientMovements(
    String id, {
    int limit = 25,
  }) async => _disabled();

  @override
  Future<List<ProductStock>> listProductStock() async => _disabled();

  @override
  Future<ProductStock> adjustProductStock(
    String productId,
    double newQuantity,
    String reason,
  ) async => _disabled();

  @override
  Future<List<InventoryCategory>> listCategories(
    InventoryCategoryQuery query,
  ) async => _disabled();

  @override
  Future<InventoryCategory> createCategory(InventoryCategoryInput input) async =>
      _disabled();

  @override
  Future<InventoryCategory> updateCategory(
    String id,
    InventoryCategoryInput input,
  ) async => _disabled();

  @override
  Future<InventoryCategory> setCategoryStatus(String id, bool isActive) async =>
      _disabled();

  @override
  Future<ReceiptOperationResult> recordReceipt(
    String ingredientId,
    StockReceiptInput input,
  ) async => _disabled();

  @override
  Future<List<StockReceipt>> listReceipts(StockReceiptsQuery query) async =>
      _disabled();

  @override
  Future<StockOperationResult> adjustIngredientStock(
    String ingredientId,
    StockAdjustmentInput input,
  ) async => _disabled();

  @override
  Future<StockOperationResult> adjustProductStockDetailed(
    String productId,
    StockAdjustmentInput input,
  ) async => _disabled();

  @override
  Future<List<StockMovement>> listMovements(
    InventoryMovementQuery query,
  ) async => _disabled();

  @override
  Future<ReversalOperationResult> reverseMovement(
    String movementId, {
    required String reason,
    required String idempotencyKey,
  }) async => _disabled();

  @override
  Future<List<LowStockAlert>> listLowStock(LowStockQuery query) async =>
      _disabled();

  @override
  Future<StockValuation> getValuation() async => _disabled();

  @override
  Future<InventorySummary> getSummary() async => _disabled();
}
