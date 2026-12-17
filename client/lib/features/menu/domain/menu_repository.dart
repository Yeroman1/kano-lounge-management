import 'dart:typed_data';

import 'menu_models.dart';

/// Backed by the Express API. Read operations are role-filtered server-side.
abstract class MenuRepository {
  bool get isConfigured;

  Future<List<MenuCategory>> listCategories({
    MenuDepartment? department,
    bool? isActive,
  });

  Future<MenuCategory> createCategory(MenuCategoryInput input);

  Future<MenuCategory> updateCategory(String id, MenuCategoryInput input);

  Future<MenuCategory> setCategoryStatus(String id, bool isActive);

  Future<MenuProductPage> listProducts(MenuProductQuery query);

  Future<MenuProduct> getProduct(String id);

  Future<MenuProduct> createProduct(MenuProductInput input);

  Future<MenuProduct> updateProduct(String id, MenuProductInput input);

  Future<MenuProduct> setProductStatus(String id, bool isActive);

  Future<MenuProduct> setProductAvailability(String id, bool isAvailable);

  Future<MenuProduct> uploadImage(
    String id,
    Uint8List bytes,
    String contentType,
  );

  Future<MenuProduct> removeImage(String id);

  Future<List<ProductHistoryEntry>> getHistory(String id);
}
