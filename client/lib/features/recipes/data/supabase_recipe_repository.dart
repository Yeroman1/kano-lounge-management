import '../../../core/errors/app_exception.dart';
import '../../auth/data/supabase_api.dart';
import '../domain/recipe_models.dart';
import '../domain/recipe_repository.dart';

class SupabaseRecipeRepository implements RecipeRepository {
  SupabaseRecipeRepository(this._api);

  final SupabaseApi _api;

  @override
  bool get isConfigured => true;

  @override
  Future<Recipe?> getByProduct(String productId) async {
    final payload = await _api.get('/products/$productId/recipe');
    final recipe = payload['recipe'];
    if (recipe == null) {
      return null;
    }
    if (recipe is! Map<String, dynamic>) {
      throw const AppException(
        'Unexpected recipe response.',
        code: 'RECIPE_PARSE_FAILED',
      );
    }
    return Recipe.fromJson(recipe);
  }

  @override
  Future<Recipe> createRecipe({required String productId, String? name}) async {
    final payload = await _api.post(
      '/recipes',
      body: {
        'productId': productId,
        if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
      },
    );
    return _parseRecipe(payload);
  }

  @override
  Future<List<RecipeVersion>> listVersions(String recipeId) async {
    final payload = await _api.get('/recipes/$recipeId/versions');
    final rows = payload['versions'];
    if (rows is! List) {
      throw const AppException(
        'Unexpected recipe version response.',
        code: 'RECIPE_VERSIONS_PARSE_FAILED',
      );
    }
    return rows
        .whereType<Map<String, dynamic>>()
        .map(RecipeVersion.fromJson)
        .toList(growable: false);
  }

  @override
  Future<RecipeVersion> getVersion(String versionId) async {
    final payload = await _api.get('/recipe-versions/$versionId');
    return _parseVersion(payload);
  }

  @override
  Future<RecipeVersion> createVersion({
    required String recipeId,
    required List<RecipeItemInput> items,
    String? notes,
  }) async {
    final payload = await _api.post(
      '/recipes/$recipeId/versions',
      body: {
        'items': items.map((item) => item.toJson()).toList(growable: false),
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    return _parseVersion(payload);
  }

  @override
  Future<RecipeVersion> updateVersion({
    required String versionId,
    required List<RecipeItemInput> items,
    String? notes,
  }) async {
    final payload = await _api.patch(
      '/recipe-versions/$versionId',
      body: {
        'items': items.map((item) => item.toJson()).toList(growable: false),
        if (notes != null) 'notes': notes.trim(),
      },
    );
    return _parseVersion(payload);
  }

  @override
  Future<RecipeVersion> activateVersion(String versionId) async {
    final payload = await _api.post('/recipe-versions/$versionId/activate');
    return _parseVersion(payload);
  }

  Recipe _parseRecipe(Map<String, dynamic> payload) {
    final recipe = payload['recipe'];
    if (recipe is! Map<String, dynamic>) {
      throw const AppException(
        'Unexpected recipe response.',
        code: 'RECIPE_PARSE_FAILED',
      );
    }
    return Recipe.fromJson(recipe);
  }

  RecipeVersion _parseVersion(Map<String, dynamic> payload) {
    final version = payload['version'];
    if (version is! Map<String, dynamic>) {
      throw const AppException(
        'Unexpected recipe version response.',
        code: 'RECIPE_VERSION_PARSE_FAILED',
      );
    }
    return RecipeVersion.fromJson(version);
  }
}
