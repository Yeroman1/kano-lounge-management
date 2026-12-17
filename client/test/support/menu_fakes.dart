import 'dart:math';
import 'dart:typed_data';

import 'package:kano_lounge_client/features/menu/domain/menu_models.dart';
import 'package:kano_lounge_client/features/menu/domain/menu_repository.dart';

MenuCategory testMenuCategory({
  String id = 'category-1',
  String name = 'Bread',
  MenuDepartment department = MenuDepartment.bakery,
  bool isActive = true,
  int? productCount = 1,
}) {
  return MenuCategory(
    id: id,
    name: name,
    description: null,
    department: department,
    sortOrder: 0,
    isActive: isActive,
    productCount: productCount,
  );
}

MenuProduct testMenuProduct({
  String id = 'product-1',
  String name = 'Fresh Bread',
  double unitPrice = 35.5,
  bool isActive = true,
  bool isAvailable = true,
  bool trackFinishedStock = false,
  String? imageUrl,
  MenuCategory? category,
}) {
  final parent = category ?? testMenuCategory();
  return MenuProduct(
    id: id,
    name: name,
    description: 'Baked daily.',
    sku: null,
    unitPrice: unitPrice,
    currency: 'ETB',
    unitOfMeasure: 'unit',
    trackFinishedStock: trackFinishedStock,
    lowStockThreshold: 0,
    isActive: isActive,
    isAvailable: isAvailable,
    imageUrl: imageUrl,
    category: MenuProductCategory(
      id: parent.id,
      name: parent.name,
      department: parent.department,
      isActive: parent.isActive,
    ),
  );
}

class FakeMenuRepository implements MenuRepository {
  FakeMenuRepository({
    List<MenuCategory>? categories,
    List<MenuProduct>? products,
    List<ProductHistoryEntry>? history,
  }) : categories = [...?categories],
       products = [...?products],
       history = [...?history];

  final List<MenuCategory> categories;
  final List<MenuProduct> products;
  final List<ProductHistoryEntry> history;

  bool createProductCalled = false;
  bool uploadImageCalled = false;
  MenuProductQuery? lastQuery;

  @override
  bool get isConfigured => true;

  @override
  Future<List<MenuCategory>> listCategories({
    MenuDepartment? department,
    bool? isActive,
  }) async {
    return categories
        .where(
          (category) =>
              (department == null || category.department == department) &&
              (isActive == null || category.isActive == isActive),
        )
        .toList(growable: false);
  }

  @override
  Future<MenuCategory> createCategory(MenuCategoryInput input) async {
    final category = MenuCategory(
      id: 'category-${categories.length + 1}',
      name: input.name,
      description: input.description,
      department: input.department,
      sortOrder: input.sortOrder,
      isActive: true,
      productCount: 0,
    );
    categories.add(category);
    return category;
  }

  @override
  Future<MenuCategory> updateCategory(
    String id,
    MenuCategoryInput input,
  ) async {
    final index = categories.indexWhere((category) => category.id == id);
    final updated = MenuCategory(
      id: id,
      name: input.name,
      description: input.description,
      department: input.department,
      sortOrder: input.sortOrder,
      isActive: index == -1 ? true : categories[index].isActive,
      productCount: index == -1 ? 0 : categories[index].productCount,
    );
    if (index != -1) {
      categories[index] = updated;
    }
    return updated;
  }

  @override
  Future<MenuCategory> setCategoryStatus(String id, bool isActive) async {
    final index = categories.indexWhere((category) => category.id == id);
    final current = categories[index];
    final updated = MenuCategory(
      id: current.id,
      name: current.name,
      description: current.description,
      department: current.department,
      sortOrder: current.sortOrder,
      isActive: isActive,
      productCount: current.productCount,
    );
    categories[index] = updated;
    return updated;
  }

  @override
  Future<MenuProductPage> listProducts(MenuProductQuery query) async {
    lastQuery = query;
    final search = query.search?.toLowerCase();
    final filtered = products.where((product) {
      if (search != null &&
          search.isNotEmpty &&
          !product.name.toLowerCase().contains(search)) {
        return false;
      }
      if (query.categoryId != null &&
          product.category?.id != query.categoryId) {
        return false;
      }
      if (query.department != null &&
          product.category?.department != query.department) {
        return false;
      }
      if (query.isActive != null && product.isActive != query.isActive) {
        return false;
      }
      if (query.isAvailable != null &&
          product.isAvailable != query.isAvailable) {
        return false;
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      final int result;
      switch (query.sortBy) {
        case 'price':
          result = a.unitPrice.compareTo(b.unitPrice);
        case 'active':
          result = (a.isActive ? 1 : 0).compareTo(b.isActive ? 1 : 0);
        case 'availability':
          result = (a.isAvailable ? 1 : 0).compareTo(b.isAvailable ? 1 : 0);
        case 'createdAt':
          result = (a.createdAt ?? DateTime(0)).compareTo(
            b.createdAt ?? DateTime(0),
          );
        case 'updatedAt':
          result = (a.updatedAt ?? DateTime(0)).compareTo(
            b.updatedAt ?? DateTime(0),
          );
        default:
          result = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      }
      final directed = query.sortDir == 'desc' ? -result : result;
      return directed != 0
          ? directed
          : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    final total = filtered.length;
    final start = (query.page - 1) * query.pageSize;
    final end = min(start + query.pageSize, total);
    final pageRows = start >= total
        ? const <MenuProduct>[]
        : filtered.sublist(start, end);

    return MenuProductPage(
      products: pageRows,
      page: query.page,
      pageSize: query.pageSize,
      total: total,
      totalPages: total == 0 ? 0 : (total / query.pageSize).ceil(),
    );
  }

  @override
  Future<MenuProduct> getProduct(String id) async {
    return products.firstWhere((product) => product.id == id);
  }

  @override
  Future<MenuProduct> createProduct(MenuProductInput input) async {
    createProductCalled = true;
    final category = _categorySummary(input.categoryId);
    final product = MenuProduct(
      id: 'product-${products.length + 1}',
      name: input.name,
      description: input.description,
      sku: input.sku,
      unitPrice: input.unitPrice,
      currency: 'ETB',
      unitOfMeasure: input.unitOfMeasure,
      trackFinishedStock: input.trackFinishedStock,
      lowStockThreshold: input.lowStockThreshold,
      isActive: true,
      isAvailable: input.isAvailable,
      imageUrl: null,
      category: category,
    );
    products.add(product);
    return product;
  }

  @override
  Future<MenuProduct> updateProduct(String id, MenuProductInput input) async {
    final index = products.indexWhere((product) => product.id == id);
    final current = products[index];
    final updated = MenuProduct(
      id: id,
      name: input.name,
      description: input.description,
      sku: input.sku,
      unitPrice: input.unitPrice,
      currency: current.currency,
      unitOfMeasure: input.unitOfMeasure,
      trackFinishedStock: input.trackFinishedStock,
      lowStockThreshold: input.lowStockThreshold,
      isActive: current.isActive,
      isAvailable: input.isAvailable,
      imageUrl: current.imageUrl,
      category: _categorySummary(input.categoryId),
    );
    products[index] = updated;
    return updated;
  }

  @override
  Future<MenuProduct> setProductStatus(String id, bool isActive) async {
    return _replaceProduct(id, isActive: isActive);
  }

  @override
  Future<MenuProduct> setProductAvailability(
    String id,
    bool isAvailable,
  ) async {
    return _replaceProduct(id, isAvailable: isAvailable);
  }

  @override
  Future<MenuProduct> uploadImage(
    String id,
    Uint8List bytes,
    String contentType,
  ) async {
    uploadImageCalled = true;
    return _replaceProduct(
      id,
      imageUrl: 'https://example.test/product-image.jpg',
    );
  }

  @override
  Future<MenuProduct> removeImage(String id) async {
    return _replaceProduct(id, clearImage: true);
  }

  @override
  Future<List<ProductHistoryEntry>> getHistory(String id) async {
    return List.unmodifiable(history);
  }

  MenuProductCategory _categorySummary(String id) {
    final index = categories.indexWhere((category) => category.id == id);
    final category = index == -1 ? testMenuCategory(id: id) : categories[index];
    return MenuProductCategory(
      id: category.id,
      name: category.name,
      department: category.department,
      isActive: category.isActive,
    );
  }

  MenuProduct _replaceProduct(
    String id, {
    bool? isActive,
    bool? isAvailable,
    String? imageUrl,
    bool clearImage = false,
  }) {
    final index = products.indexWhere((product) => product.id == id);
    final current = products[index];
    final updated = MenuProduct(
      id: current.id,
      name: current.name,
      description: current.description,
      sku: current.sku,
      unitPrice: current.unitPrice,
      currency: current.currency,
      unitOfMeasure: current.unitOfMeasure,
      trackFinishedStock: current.trackFinishedStock,
      lowStockThreshold: current.lowStockThreshold,
      isActive: isActive ?? current.isActive,
      isAvailable: isAvailable ?? current.isAvailable,
      imageUrl: clearImage ? null : (imageUrl ?? current.imageUrl),
      category: current.category,
    );
    products[index] = updated;
    return updated;
  }
}
