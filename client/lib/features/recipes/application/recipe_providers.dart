import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/disabled_recipe_repository.dart';
import '../data/supabase_recipe_repository.dart';
import '../domain/recipe_models.dart';
import '../domain/recipe_repository.dart';

final recipeRepositoryProvider = Provider<RecipeRepository>((ref) {
  final api = ref.watch(supabaseApiProvider);
  if (api == null) {
    return const DisabledRecipeRepository();
  }
  return SupabaseRecipeRepository(api);
});

final productRecipeProvider = FutureProvider.autoDispose
    .family<Recipe?, String>((ref, productId) {
      return ref.watch(recipeRepositoryProvider).getByProduct(productId);
    });

final recipeVersionsProvider = FutureProvider.autoDispose
    .family<List<RecipeVersion>, String>((ref, recipeId) {
      return ref.watch(recipeRepositoryProvider).listVersions(recipeId);
    });

final recipeVersionProvider = FutureProvider.autoDispose
    .family<RecipeVersion, String>((ref, versionId) {
      return ref.watch(recipeRepositoryProvider).getVersion(versionId);
    });
