enum MenuDepartment {
  bakery('bakery', 'Bakery'),
  drinks('drinks', 'Drinks');

  const MenuDepartment(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static MenuDepartment? fromWire(Object? value) {
    for (final department in MenuDepartment.values) {
      if (department.wireValue == value) {
        return department;
      }
    }
    return null;
  }
}

class MenuCategory {
  const MenuCategory({
    required this.id,
    required this.name,
    required this.description,
    required this.department,
    required this.sortOrder,
    required this.isActive,
    required this.productCount,
  });

  final String id;
  final String name;
  final String? description;
  final MenuDepartment department;
  final int sortOrder;
  final bool isActive;
  final int? productCount;

  factory MenuCategory.fromJson(Map<String, dynamic> json) {
    return MenuCategory(
      id: json['id'] as String,
      name: json['name'] as String,
      description: json['description'] as String?,
      department:
          MenuDepartment.fromWire(json['department']) ?? MenuDepartment.bakery,
      sortOrder: _asInt(json['sortOrder']),
      isActive: json['isActive'] == true,
      productCount: json['productCount'] == null
          ? null
          : _asInt(json['productCount']),
    );
  }
}

class MenuProductCategory {
  const MenuProductCategory({
    required this.id,
    required this.name,
    required this.department,
    required this.isActive,
  });

  final String id;
  final String name;
  final MenuDepartment department;
  final bool isActive;

  factory MenuProductCategory.fromJson(Map<String, dynamic> json) {
    return MenuProductCategory(
      id: json['id'] as String,
      name: json['name'] as String,
      department:
          MenuDepartment.fromWire(json['department']) ?? MenuDepartment.bakery,
      isActive: json['isActive'] == true,
    );
  }
}

class MenuProduct {
  const MenuProduct({
    required this.id,
    required this.name,
    required this.description,
    required this.sku,
    required this.unitPrice,
    required this.currency,
    required this.unitOfMeasure,
    required this.trackFinishedStock,
    required this.lowStockThreshold,
    required this.isActive,
    required this.isAvailable,
    required this.imageUrl,
    required this.category,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String? description;
  final String? sku;
  final double unitPrice;
  final String currency;
  final String unitOfMeasure;
  final bool trackFinishedStock;
  final double lowStockThreshold;
  final bool isActive;
  final bool isAvailable;
  final String? imageUrl;
  final MenuProductCategory? category;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String get priceLabel => '$currency ${unitPrice.toStringAsFixed(2)}';

  factory MenuProduct.fromJson(Map<String, dynamic> json) {
    final category = json['category'];
    return MenuProduct(
      id: json['id'] as String,
      name: json['name'] as String,
      description: json['description'] as String?,
      sku: json['sku'] as String?,
      unitPrice: _asDouble(json['unitPrice']),
      currency: (json['currency'] as String?) ?? 'ETB',
      unitOfMeasure: (json['unitOfMeasure'] as String?) ?? 'unit',
      trackFinishedStock: json['trackFinishedStock'] == true,
      lowStockThreshold: _asDouble(json['lowStockThreshold']),
      isActive: json['isActive'] == true,
      isAvailable: json['isAvailable'] == true,
      imageUrl: json['imageUrl'] as String?,
      category: category is Map<String, dynamic>
          ? MenuProductCategory.fromJson(category)
          : null,
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? ''),
      updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? ''),
    );
  }
}

class MenuProductPage {
  const MenuProductPage({
    required this.products,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
  });

  final List<MenuProduct> products;
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  factory MenuProductPage.fromJson(Map<String, dynamic> json) {
    final rows = json['products'];
    final pagination = json['pagination'];
    final paginationMap = pagination is Map<String, dynamic>
        ? pagination
        : const <String, dynamic>{};

    return MenuProductPage(
      products: rows is List
          ? rows
                .whereType<Map<String, dynamic>>()
                .map(MenuProduct.fromJson)
                .toList(growable: false)
          : const <MenuProduct>[],
      page: _asInt(paginationMap['page'], fallback: 1),
      pageSize: _asInt(paginationMap['pageSize'], fallback: 20),
      total: _asInt(paginationMap['total']),
      totalPages: _asInt(paginationMap['totalPages']),
    );
  }
}

class MenuProductQuery {
  const MenuProductQuery({
    this.search,
    this.categoryId,
    this.department,
    this.isActive,
    this.isAvailable,
    this.sortBy = 'name',
    this.sortDir = 'asc',
    this.page = 1,
    this.pageSize = 20,
  });

  final String? search;
  final String? categoryId;
  final MenuDepartment? department;
  final bool? isActive;
  final bool? isAvailable;
  final String sortBy;
  final String sortDir;
  final int page;
  final int pageSize;

  MenuProductQuery copyWith({
    String? search,
    String? categoryId,
    MenuDepartment? department,
    bool? isActive,
    bool? isAvailable,
    String? sortBy,
    String? sortDir,
    int? page,
    int? pageSize,
    bool clearSearch = false,
    bool clearCategory = false,
    bool clearDepartment = false,
    bool clearActive = false,
    bool clearAvailable = false,
  }) {
    return MenuProductQuery(
      search: clearSearch ? null : (search ?? this.search),
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      department: clearDepartment ? null : (department ?? this.department),
      isActive: clearActive ? null : (isActive ?? this.isActive),
      isAvailable: clearAvailable ? null : (isAvailable ?? this.isAvailable),
      sortBy: sortBy ?? this.sortBy,
      sortDir: sortDir ?? this.sortDir,
      page: page ?? this.page,
      pageSize: pageSize ?? this.pageSize,
    );
  }

  Map<String, String> toQueryParameters() {
    final parameters = <String, String>{
      'sortBy': sortBy,
      'sortDir': sortDir,
      'page': '$page',
      'pageSize': '$pageSize',
    };

    final searchValue = search?.trim();
    if (searchValue != null && searchValue.isNotEmpty) {
      parameters['search'] = searchValue;
    }
    if (categoryId != null) {
      parameters['categoryId'] = categoryId!;
    }
    if (department != null) {
      parameters['department'] = department!.wireValue;
    }
    if (isActive != null) {
      parameters['isActive'] = '$isActive';
    }
    if (isAvailable != null) {
      parameters['isAvailable'] = '$isAvailable';
    }

    return parameters;
  }

  @override
  bool operator ==(Object other) {
    return other is MenuProductQuery &&
        other.search == search &&
        other.categoryId == categoryId &&
        other.department == department &&
        other.isActive == isActive &&
        other.isAvailable == isAvailable &&
        other.sortBy == sortBy &&
        other.sortDir == sortDir &&
        other.page == page &&
        other.pageSize == pageSize;
  }

  @override
  int get hashCode => Object.hash(
    search,
    categoryId,
    department,
    isActive,
    isAvailable,
    sortBy,
    sortDir,
    page,
    pageSize,
  );
}

class MenuCategoryInput {
  const MenuCategoryInput({
    required this.name,
    required this.department,
    this.description,
    this.sortOrder = 0,
  });

  final String name;
  final MenuDepartment department;
  final String? description;
  final int sortOrder;

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'department': department.wireValue,
      'description': (description?.trim().isEmpty ?? true) ? null : description,
      'sortOrder': sortOrder,
    };
  }
}

class MenuProductInput {
  const MenuProductInput({
    required this.name,
    required this.categoryId,
    required this.unitPrice,
    this.description,
    this.sku,
    this.unitOfMeasure = 'unit',
    this.trackFinishedStock = false,
    this.lowStockThreshold = 0,
    this.isAvailable = true,
  });

  final String name;
  final String categoryId;
  final double unitPrice;
  final String? description;
  final String? sku;
  final String unitOfMeasure;
  final bool trackFinishedStock;
  final double lowStockThreshold;
  final bool isAvailable;

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'categoryId': categoryId,
      'unitPrice': unitPrice,
      'description': (description?.trim().isEmpty ?? true) ? null : description,
      'sku': (sku?.trim().isEmpty ?? true) ? null : sku,
      'unitOfMeasure': unitOfMeasure,
      'trackFinishedStock': trackFinishedStock,
      'lowStockThreshold': lowStockThreshold,
      'isAvailable': isAvailable,
    };
  }
}

class ProductHistoryEntry {
  const ProductHistoryEntry({
    required this.id,
    required this.action,
    required this.actorRole,
    required this.actorName,
    required this.metadata,
    required this.createdAt,
  });

  final String id;
  final String action;
  final String actorRole;
  final String? actorName;
  final Map<String, dynamic> metadata;
  final DateTime? createdAt;

  String get actionLabel {
    return switch (action) {
      'menu.product.created' => 'Product created',
      'menu.product.updated' => 'Product updated',
      'menu.product.status.changed' => 'Product availability/status changed',
      'menu.product.availability.changed' => 'Availability changed',
      'menu.product.image.updated' => 'Image updated',
      'menu.product.image.removed' => 'Image removed',
      _ => action.replaceAll('menu.product.', '').replaceAll('.', ' '),
    };
  }

  factory ProductHistoryEntry.fromJson(Map<String, dynamic> json) {
    final actor = json['actor'];
    final metadata = json['metadata'];
    return ProductHistoryEntry(
      id: json['id'] as String,
      action: (json['action'] as String?) ?? '',
      actorRole: (json['actorRole'] as String?) ?? '',
      actorName: actor is Map<String, dynamic>
          ? actor['fullName'] as String?
          : null,
      metadata: metadata is Map<String, dynamic>
          ? metadata
          : const <String, dynamic>{},
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? ''),
    );
  }
}

int _asInt(Object? value, {int fallback = 0}) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse('$value') ?? fallback;
}

double _asDouble(Object? value) {
  if (value is num) {
    return value.toDouble();
  }
  return double.tryParse('$value') ?? 0;
}
