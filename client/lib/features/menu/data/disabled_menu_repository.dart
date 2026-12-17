import 'dart:typed_data';

import '../../auth/domain/auth_failures.dart';
import '../domain/menu_models.dart';
import '../domain/menu_repository.dart';

class DisabledMenuRepository implements MenuRepository {
  const DisabledMenuRepository();

  @override
  bool get isConfigured => false;

  Never _disabled() => throw const SupabaseNotConfiguredFailure();

  @override
  Future<List<MenuCategory>> listCategories({
    MenuDepartment? department,
    bool? isActive,
  }) async => _disabled();

  @override
  Future<MenuCategory> createCategory(MenuCategoryInput input) async =>
      _disabled();

  @override
  Future<MenuCategory> updateCategory(
    String id,
    MenuCategoryInput input,
  ) async => _disabled();

  @override
  Future<MenuCategory> setCategoryStatus(String id, bool isActive) async =>
      _disabled();

  @override
  Future<MenuProductPage> listProducts(MenuProductQuery query) async =>
      _disabled();

  @override
  Future<MenuProduct> getProduct(String id) async => _disabled();

  @override
  Future<MenuProduct> createProduct(MenuProductInput input) async =>
      _disabled();

  @override
  Future<MenuProduct> updateProduct(String id, MenuProductInput input) async =>
      _disabled();

  @override
  Future<MenuProduct> setProductStatus(String id, bool isActive) async =>
      _disabled();

  @override
  Future<MenuProduct> setProductAvailability(
    String id,
    bool isAvailable,
  ) async => _disabled();

  @override
  Future<MenuProduct> uploadImage(
    String id,
    Uint8List bytes,
    String contentType,
  ) async => _disabled();

  @override
  Future<MenuProduct> removeImage(String id) async => _disabled();

  @override
  Future<List<ProductHistoryEntry>> getHistory(String id) async => _disabled();
}
