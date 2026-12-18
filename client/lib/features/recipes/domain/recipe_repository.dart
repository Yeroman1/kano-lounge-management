import 'recipe_models.dart';

abstract class RecipeRepository {
  bool get isConfigured;

  Future<Recipe?> getByProduct(String productId);

  Future<Recipe> createRecipe({required String productId, String? name});

  Future<List<RecipeVersion>> listVersions(String recipeId);

  Future<RecipeVersion> getVersion(String versionId);

  Future<RecipeVersion> createVersion({
    required String recipeId,
    required List<RecipeItemInput> items,
    String? notes,
  });

  Future<RecipeVersion> updateVersion({
    required String versionId,
    required List<RecipeItemInput> items,
    String? notes,
  });

  Future<RecipeVersion> activateVersion(String versionId);
}
