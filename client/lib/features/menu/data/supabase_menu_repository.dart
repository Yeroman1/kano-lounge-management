import 'dart:typed_data';

import '../../../core/errors/app_exception.dart';
import '../../auth/data/supabase_api.dart';
import '../domain/menu_models.dart';
import '../domain/menu_repository.dart';

class SupabaseMenuRepository implements MenuRepository {
  SupabaseMenuRepository(this._api);

  final SupabaseApi _api;

  @override
  bool get isConfigured => true;

  @override
  Future<List<MenuCategory>> listCategories({
    MenuDepartment? department,
    bool? isActive,
  }) async {
    final uri = Uri(
      path: '/categories',
      queryParameters: {
        if (department != null) 'department': department.wireValue,
        if (isActive != null) 'isActive': '$isActive',
      },
    );
    final payload = await _api.get(uri.toString());
    final rows = payload['categories'];
    if (rows is! List) {
      throw const AppException(
        'Unexpected category list response.',
        code: 'CATEGORIES_PARSE_FAILED',
      );
    }

    return rows
        .whereType<Map<String, dynamic>>()
        .map(MenuCategory.fromJson)
        .toList(growable: false);
  }

  @override
  Future<MenuCategory> createCategory(MenuCategoryInput input) async {
    final payload = await _api.post('/categories', body: input.toJson());
    return _parseCategory(payload);
  }

  @override
  Future<MenuCategory> updateCategory(
    String id,
    MenuCategoryInput input,
  ) async {
    final payload = await _api.patch('/categories/$id', body: input.toJson());
    return _parseCategory(payload);
  }

  @override
  Future<MenuCategory> setCategoryStatus(String id, bool isActive) async {
    final payload = await _api.patch(
      '/categories/$id/status',
      body: {'isActive': isActive},
    );
    return _parseCategory(payload);
  }

  @override
  Future<MenuProductPage> listProducts(MenuProductQuery query) async {
    final uri = Uri(
      path: '/products',
      queryParameters: query.toQueryParameters(),
    );
    final payload = await _api.get(uri.toString());
    return MenuProductPage.fromJson(payload);
  }

  @override
  Future<MenuProduct> getProduct(String id) async {
    final payload = await _api.get('/products/$id');
    return _parseProduct(payload);
  }

  @override
  Future<MenuProduct> createProduct(MenuProductInput input) async {
    final payload = await _api.post('/products', body: input.toJson());
    return _parseProduct(payload);
  }

  @override
  Future<MenuProduct> updateProduct(String id, MenuProductInput input) async {
    final payload = await _api.patch('/products/$id', body: input.toJson());
    return _parseProduct(payload);
  }

  @override
  Future<MenuProduct> setProductStatus(String id, bool isActive) async {
    final payload = await _api.patch(
      '/products/$id/status',
      body: {'isActive': isActive},
    );
    return _parseProduct(payload);
  }

  @override
  Future<MenuProduct> setProductAvailability(
    String id,
    bool isAvailable,
  ) async {
    final payload = await _api.patch(
      '/products/$id/availability',
      body: {'isAvailable': isAvailable},
    );
    return _parseProduct(payload);
  }

  @override
  Future<MenuProduct> uploadImage(
    String id,
    Uint8List bytes,
    String contentType,
  ) async {
    final payload = await _api.putBytes(
      '/products/$id/image',
      bytes: bytes,
      contentType: contentType,
    );
    return _parseProduct(payload);
  }

  @override
  Future<MenuProduct> removeImage(String id) async {
    final payload = await _api.delete('/products/$id/image');
    return _parseProduct(payload);
  }

  @override
  Future<List<ProductHistoryEntry>> getHistory(String id) async {
    final payload = await _api.get('/products/$id/history');
    final rows = payload['history'];
    if (rows is! List) {
      throw const AppException(
        'Unexpected product history response.',
        code: 'PRODUCT_HISTORY_PARSE_FAILED',
      );
    }

    return rows
        .whereType<Map<String, dynamic>>()
        .map(ProductHistoryEntry.fromJson)
        .toList(growable: false);
  }

  MenuCategory _parseCategory(Map<String, dynamic> payload) {
    final category = payload['category'];
    if (category is! Map<String, dynamic>) {
      throw const AppException(
        'Unexpected category response.',
        code: 'CATEGORY_PARSE_FAILED',
      );
    }
    return MenuCategory.fromJson(category);
  }

  MenuProduct _parseProduct(Map<String, dynamic> payload) {
    final product = payload['product'];
    if (product is! Map<String, dynamic>) {
      throw const AppException(
        'Unexpected product response.',
        code: 'PRODUCT_PARSE_FAILED',
      );
    }
    return MenuProduct.fromJson(product);
  }
}
