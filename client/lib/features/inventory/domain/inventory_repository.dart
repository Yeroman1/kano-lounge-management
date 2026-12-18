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
}
