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
