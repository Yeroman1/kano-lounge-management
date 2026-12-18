import '../../auth/domain/auth_failures.dart';
import '../domain/recipe_models.dart';
import '../domain/recipe_repository.dart';

class DisabledRecipeRepository implements RecipeRepository {
  const DisabledRecipeRepository();

  @override
  bool get isConfigured => false;

  Never _disabled() => throw const SupabaseNotConfiguredFailure();

  @override
  Future<Recipe?> getByProduct(String productId) async => _disabled();

  @override
  Future<Recipe> createRecipe({
    required String productId,
    String? name,
  }) async => _disabled();

  @override
  Future<List<RecipeVersion>> listVersions(String recipeId) async =>
      _disabled();

  @override
  Future<RecipeVersion> getVersion(String versionId) async => _disabled();

  @override
  Future<RecipeVersion> createVersion({
    required String recipeId,
    required List<RecipeItemInput> items,
    String? notes,
  }) async => _disabled();

  @override
  Future<RecipeVersion> updateVersion({
    required String versionId,
    required List<RecipeItemInput> items,
    String? notes,
  }) async => _disabled();

  @override
  Future<RecipeVersion> activateVersion(String versionId) async => _disabled();
}
