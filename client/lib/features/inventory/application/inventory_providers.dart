import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/disabled_inventory_repository.dart';
import '../data/supabase_inventory_repository.dart';
import '../domain/inventory_models.dart';
import '../domain/inventory_repository.dart';

final inventoryRepositoryProvider = Provider<InventoryRepository>((ref) {
  final api = ref.watch(supabaseApiProvider);
  if (api == null) {
    return const DisabledInventoryRepository();
  }
  return SupabaseInventoryRepository(api);
});

final ingredientsProvider = FutureProvider.autoDispose
    .family<List<Ingredient>, IngredientQuery>((ref, query) {
      return ref.watch(inventoryRepositoryProvider).listIngredients(query);
    });

final ingredientProvider = FutureProvider.autoDispose
    .family<Ingredient, String>((ref, id) {
      return ref.watch(inventoryRepositoryProvider).getIngredient(id);
    });

final ingredientMovementsProvider = FutureProvider.autoDispose
    .family<List<StockMovement>, String>((ref, id) {
      return ref.watch(inventoryRepositoryProvider).listIngredientMovements(id);
    });

final productStockProvider = FutureProvider.autoDispose<List<ProductStock>>((
  ref,
) {
  return ref.watch(inventoryRepositoryProvider).listProductStock();
});

final inventoryCategoriesProvider = FutureProvider.autoDispose
    .family<List<InventoryCategory>, InventoryCategoryQuery>((ref, query) {
      return ref.watch(inventoryRepositoryProvider).listCategories(query);
    });

final inventorySummaryProvider = FutureProvider.autoDispose<InventorySummary>((
  ref,
) {
  return ref.watch(inventoryRepositoryProvider).getSummary();
});

final inventoryValuationProvider = FutureProvider.autoDispose<StockValuation>((
  ref,
) {
  return ref.watch(inventoryRepositoryProvider).getValuation();
});

final inventoryMovementsProvider = FutureProvider.autoDispose
    .family<List<StockMovement>, InventoryMovementQuery>((ref, query) {
      return ref.watch(inventoryRepositoryProvider).listMovements(query);
    });

final inventoryLowStockProvider = FutureProvider.autoDispose
    .family<List<LowStockAlert>, LowStockQuery>((ref, query) {
      return ref.watch(inventoryRepositoryProvider).listLowStock(query);
    });

final inventoryReceiptsProvider = FutureProvider.autoDispose
    .family<List<StockReceipt>, StockReceiptsQuery>((ref, query) {
      return ref.watch(inventoryRepositoryProvider).listReceipts(query);
    });

void invalidateInventoryData(WidgetRef ref) {
  ref.invalidate(ingredientsProvider);
  ref.invalidate(ingredientProvider);
  ref.invalidate(ingredientMovementsProvider);
  ref.invalidate(productStockProvider);
  ref.invalidate(inventoryCategoriesProvider);
  ref.invalidate(inventorySummaryProvider);
  ref.invalidate(inventoryValuationProvider);
  ref.invalidate(inventoryMovementsProvider);
  ref.invalidate(inventoryLowStockProvider);
  ref.invalidate(inventoryReceiptsProvider);
}
