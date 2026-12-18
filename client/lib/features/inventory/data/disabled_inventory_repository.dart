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
}
