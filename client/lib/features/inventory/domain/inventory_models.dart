enum IngredientScope {
  bakery('bakery', 'Bakery'),
  drinks('drinks', 'Drinks'),
  shared('shared', 'Shared');

  const IngredientScope(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static IngredientScope fromWire(Object? value) {
    for (final scope in IngredientScope.values) {
      if (scope.wireValue == value) {
        return scope;
      }
    }
    return IngredientScope.shared;
  }
}

class InventoryCategory {
  const InventoryCategory({
    required this.id,
    required this.name,
    required this.departmentScope,
    required this.description,
    required this.sortOrder,
    required this.isActive,
    required this.itemCount,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final IngredientScope departmentScope;
  final String? description;
  final int sortOrder;
  final bool isActive;
  final int itemCount;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory InventoryCategory.fromJson(Map<String, dynamic> json) {
    return InventoryCategory(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? '',
      departmentScope: IngredientScope.fromWire(json['departmentScope']),
      description: json['description'] as String?,
      sortOrder: _asInt(json['sortOrder']),
      isActive: json['isActive'] == true,
      itemCount: _asInt(json['itemCount']),
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? ''),
      updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? ''),
    );
  }
}

class InventoryCategoryInput {
  const InventoryCategoryInput({
    required this.name,
    required this.departmentScope,
    this.description,
    this.sortOrder = 0,
    this.isActive = true,
  });

  final String name;
  final IngredientScope departmentScope;
  final String? description;
  final int sortOrder;
  final bool isActive;

  Map<String, dynamic> toCreateJson() {
    final trimmed = description?.trim();
    return {
      'name': name.trim(),
      'departmentScope': departmentScope.wireValue,
      'description':
          trimmed == null || trimmed.isEmpty ? null : trimmed,
      'sortOrder': sortOrder,
      'isActive': isActive,
    };
  }

  Map<String, dynamic> toUpdateJson() {
    final trimmed = description?.trim();
    return {
      'name': name.trim(),
      'departmentScope': departmentScope.wireValue,
      'description':
          trimmed == null || trimmed.isEmpty ? null : trimmed,
      'sortOrder': sortOrder,
    };
  }
}

class InventoryCategoryQuery {
  const InventoryCategoryQuery({this.scope, this.isActive});

  final IngredientScope? scope;
  final bool? isActive;

  Map<String, String> toQueryParameters() {
    final params = <String, String>{};
    if (scope != null) {
      params['scope'] = scope!.wireValue;
    }
    if (isActive != null) {
      params['isActive'] = '$isActive';
    }
    return params;
  }

  @override
  bool operator ==(Object other) {
    return other is InventoryCategoryQuery &&
        other.scope == scope &&
        other.isActive == isActive;
  }

  @override
  int get hashCode => Object.hash(scope, isActive);
}

class Ingredient {
  const Ingredient({
    required this.id,
    required this.name,
    required this.departmentScope,
    required this.unitOfMeasure,
    required this.lowStockThreshold,
    required this.isActive,
    required this.quantityOnHand,
    required this.isLowStock,
    required this.createdAt,
    required this.updatedAt,
    this.categoryId,
    this.categoryName,
    this.latestUnitCostEtb,
    this.averageUnitCostEtb,
    this.stockValueEtb,
  });

  final String id;
  final String name;
  final IngredientScope departmentScope;
  final String unitOfMeasure;
  final double lowStockThreshold;
  final bool isActive;
  final double quantityOnHand;
  final bool isLowStock;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? categoryId;
  final String? categoryName;
  final double? latestUnitCostEtb;
  final double? averageUnitCostEtb;
  final double? stockValueEtb;

  String get stockLabel => '${_trim(quantityOnHand)} $unitOfMeasure';

  String get thresholdLabel => '${_trim(lowStockThreshold)} $unitOfMeasure';

  String? get costLabel {
    final cost = averageUnitCostEtb ?? latestUnitCostEtb;
    if (cost == null) {
      return null;
    }
    return 'ETB ${_trimMoney(cost)} / $unitOfMeasure';
  }

  String? get valueLabel {
    final value = stockValueEtb;
    if (value == null) {
      return null;
    }
    return 'ETB ${_trimMoney(value)}';
  }

  factory Ingredient.fromJson(Map<String, dynamic> json) {
    return Ingredient(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? '',
      departmentScope: IngredientScope.fromWire(json['departmentScope']),
      unitOfMeasure: (json['unitOfMeasure'] as String?) ?? 'unit',
      lowStockThreshold: _asDouble(json['lowStockThreshold']),
      isActive: json['isActive'] == true,
      quantityOnHand: _asDouble(json['quantityOnHand']),
      isLowStock: json['isLowStock'] == true,
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? ''),
      updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? ''),
      categoryId: json['categoryId'] as String?,
      categoryName: json['categoryName'] as String?,
      latestUnitCostEtb: _asNullableDouble(json['latestUnitCostEtb']),
      averageUnitCostEtb: _asNullableDouble(json['averageUnitCostEtb']),
      stockValueEtb: _asNullableDouble(json['stockValueEtb']),
    );
  }
}

class IngredientInput {
  const IngredientInput({
    required this.name,
    required this.departmentScope,
    required this.unitOfMeasure,
    this.lowStockThreshold = 0,
    this.categoryId,
    this.includeCategoryId = true,
  });

  final String name;
  final IngredientScope departmentScope;
  final String unitOfMeasure;
  final double lowStockThreshold;
  final String? categoryId;
  final bool includeCategoryId;

  Map<String, dynamic> toJson() {
    return {
      'name': name.trim(),
      'departmentScope': departmentScope.wireValue,
      'unitOfMeasure': unitOfMeasure.trim(),
      'lowStockThreshold': lowStockThreshold,
      if (includeCategoryId) 'categoryId': categoryId,
    };
  }
}

class IngredientQuery {
  const IngredientQuery({
    this.scope,
    this.isActive,
    this.lowStock = false,
    this.search,
    this.categoryId,
  });

  final IngredientScope? scope;
  final bool? isActive;
  final bool lowStock;
  final String? search;
  final String? categoryId;

  Map<String, String> toQueryParameters() {
    final params = <String, String>{
      if (scope != null) 'scope': scope!.wireValue,
      if (isActive != null) 'isActive': '$isActive',
      if (lowStock) 'lowStock': 'true',
      if (search != null && search!.trim().isNotEmpty) 'search': search!.trim(),
    };
    if (categoryId != null) {
      params['categoryId'] = categoryId!;
    }
    return params;
  }

  @override
  bool operator ==(Object other) {
    return other is IngredientQuery &&
        other.scope == scope &&
        other.isActive == isActive &&
        other.lowStock == lowStock &&
        other.search == search &&
        other.categoryId == categoryId;
  }

  @override
  int get hashCode => Object.hash(scope, isActive, lowStock, search, categoryId);
}

class StockReceipt {
  const StockReceipt({
    required this.id,
    required this.ingredientId,
    required this.ingredientName,
    required this.quantityReceived,
    required this.unitOfMeasure,
    required this.baseQuantity,
    required this.ingredientUnit,
    required this.supplierName,
    required this.totalCostEtb,
    required this.unitCostEtb,
    required this.receivedAt,
    required this.deliveryReference,
    required this.isPartialDelivery,
    required this.notes,
    required this.receivedByName,
    required this.createdAt,
  });

  final String id;
  final String ingredientId;
  final String ingredientName;
  final double quantityReceived;
  final String unitOfMeasure;
  final double baseQuantity;
  final String ingredientUnit;
  final String? supplierName;
  final double? totalCostEtb;
  final double? unitCostEtb;
  final DateTime? receivedAt;
  final String? deliveryReference;
  final bool isPartialDelivery;
  final String? notes;
  final String? receivedByName;
  final DateTime? createdAt;

  String get quantityLabel =>
      '${_trim(quantityReceived)} $unitOfMeasure';

  String? get totalCostLabel {
    final cost = totalCostEtb;
    if (cost == null) {
      return null;
    }
    return 'ETB ${_trimMoney(cost)}';
  }

  factory StockReceipt.fromJson(Map<String, dynamic> json) {
    return StockReceipt(
      id: json['id'] as String,
      ingredientId: (json['ingredientId'] as String?) ?? '',
      ingredientName: (json['ingredientName'] as String?) ?? 'Unknown',
      quantityReceived: _asDouble(json['quantityReceived']),
      unitOfMeasure: (json['unitOfMeasure'] as String?) ?? 'unit',
      baseQuantity: _asDouble(json['baseQuantity']),
      ingredientUnit: (json['ingredientUnit'] as String?) ?? 'unit',
      supplierName: json['supplierName'] as String?,
      totalCostEtb: _asNullableDouble(json['totalCostEtb']),
      unitCostEtb: _asNullableDouble(json['unitCostEtb']),
      receivedAt: DateTime.tryParse((json['receivedAt'] as String?) ?? ''),
      deliveryReference: json['deliveryReference'] as String?,
      isPartialDelivery: json['isPartialDelivery'] == true,
      notes: json['notes'] as String?,
      receivedByName: json['receivedByName'] as String?,
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? ''),
    );
  }
}

class StockReceiptInput {
  const StockReceiptInput({
    required this.quantity,
    required this.idempotencyKey,
    this.unit,
    this.supplierName,
    this.totalCostEtb,
    this.receivedAt,
    this.deliveryReference,
    this.isPartialDelivery = false,
    this.notes,
  });

  final double quantity;
  final String idempotencyKey;
  final String? unit;
  final String? supplierName;
  final double? totalCostEtb;
  final DateTime? receivedAt;
  final String? deliveryReference;
  final bool isPartialDelivery;
  final String? notes;

  Map<String, dynamic> toJson() {
    String? text(String? value) {
      final trimmed = value?.trim();
      return trimmed == null || trimmed.isEmpty ? null : trimmed;
    }

    return {
      'quantity': quantity,
      'idempotencyKey': idempotencyKey,
      if (text(unit) != null) 'unit': text(unit),
      'supplierName': text(supplierName),
      'totalCostEtb': totalCostEtb,
      if (receivedAt != null) 'receivedAt': receivedAt!.toUtc().toIso8601String(),
      'deliveryReference': text(deliveryReference),
      'isPartialDelivery': isPartialDelivery,
      'notes': text(notes),
    };
  }
}

enum AdjustmentMode {
  set('set'),
  delta('delta');

  const AdjustmentMode(this.wireValue);

  final String wireValue;
}

enum AdjustmentType {
  adjustment('adjustment', 'Adjustment'),
  wastage('wastage', 'Wastage');

  const AdjustmentType(this.wireValue, this.label);

  final String wireValue;
  final String label;
}

class StockAdjustmentInput {
  const StockAdjustmentInput({
    required this.mode,
    required this.type,
    required this.quantity,
    required this.reason,
    required this.idempotencyKey,
    this.unit,
  });

  final AdjustmentMode mode;
  final AdjustmentType type;
  final double quantity;
  final String reason;
  final String idempotencyKey;
  final String? unit;

  Map<String, dynamic> toJson() {
    return {
      'mode': mode.wireValue,
      'movementType': type.wireValue,
      'quantity': quantity,
      if (unit != null && unit!.trim().isNotEmpty) 'unit': unit!.trim(),
      'reason': reason.trim(),
      'idempotencyKey': idempotencyKey,
    };
  }
}

class StockOperationResult {
  const StockOperationResult({
    required this.movementId,
    required this.targetType,
    required this.targetId,
    required this.quantityOnHand,
    required this.changed,
    required this.replayed,
  });

  final String? movementId;
  final String targetType;
  final String targetId;
  final double quantityOnHand;
  final bool changed;
  final bool replayed;

  factory StockOperationResult.fromJson(Map<String, dynamic> json) {
    return StockOperationResult(
      movementId: json['movementId'] as String?,
      targetType: (json['targetType'] as String?) ?? 'ingredient',
      targetId: (json['targetId'] as String?) ?? '',
      quantityOnHand: _asDouble(json['quantityOnHand']),
      changed: json['changed'] == true,
      replayed: json['replayed'] == true,
    );
  }
}

class ReceiptOperationResult {
  const ReceiptOperationResult({
    required this.receipt,
    required this.ingredient,
    required this.replayed,
  });

  final StockReceipt receipt;
  final Ingredient ingredient;
  final bool replayed;

  factory ReceiptOperationResult.fromJson(Map<String, dynamic> json) {
    return ReceiptOperationResult(
      receipt: StockReceipt.fromJson(
        (json['receipt'] as Map<String, dynamic>?) ?? const {},
      ),
      ingredient: Ingredient.fromJson(
        (json['ingredient'] as Map<String, dynamic>?) ?? const {},
      ),
      replayed: json['replayed'] == true,
    );
  }
}

class ReversalOperationResult {
  const ReversalOperationResult({
    required this.movementId,
    required this.reversedMovementId,
    required this.targetType,
    required this.targetId,
    required this.quantityOnHand,
    required this.replayed,
  });

  final String movementId;
  final String reversedMovementId;
  final String targetType;
  final String targetId;
  final double quantityOnHand;
  final bool replayed;

  factory ReversalOperationResult.fromJson(Map<String, dynamic> json) {
    return ReversalOperationResult(
      movementId: (json['movementId'] as String?) ?? '',
      reversedMovementId: (json['reversedMovementId'] as String?) ?? '',
      targetType: (json['targetType'] as String?) ?? 'ingredient',
      targetId: (json['targetId'] as String?) ?? '',
      quantityOnHand: _asDouble(json['quantityOnHand']),
      replayed: json['replayed'] == true,
    );
  }
}

class ProductStock {
  const ProductStock({
    required this.productId,
    required this.name,
    required this.categoryName,
    required this.unitOfMeasure,
    required this.quantityOnHand,
    required this.lowStockThreshold,
    required this.isLowStock,
    required this.isActive,
    required this.updatedAt,
  });

  final String productId;
  final String name;
  final String? categoryName;
  final String unitOfMeasure;
  final double quantityOnHand;
  final double lowStockThreshold;
  final bool isLowStock;
  final bool isActive;
  final DateTime? updatedAt;

  String get stockLabel => '${_trim(quantityOnHand)} $unitOfMeasure';

  factory ProductStock.fromJson(Map<String, dynamic> json) {
    return ProductStock(
      productId: json['productId'] as String,
      name: (json['name'] as String?) ?? '',
      categoryName: json['categoryName'] as String?,
      unitOfMeasure: (json['unitOfMeasure'] as String?) ?? 'unit',
      quantityOnHand: _asDouble(json['quantityOnHand']),
      lowStockThreshold: _asDouble(json['lowStockThreshold']),
      isLowStock: json['isLowStock'] == true,
      isActive: json['isActive'] == true,
      updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? ''),
    );
  }
}

class StockMovement {
  const StockMovement({
    required this.id,
    required this.itemType,
    required this.itemId,
    required this.itemName,
    required this.unitOfMeasure,
    required this.movementType,
    required this.quantityDelta,
    required this.balanceAfter,
    required this.referenceType,
    required this.referenceId,
    required this.reason,
    required this.recordedByName,
    required this.createdAt,
    this.previousBalance,
    this.inputQuantity,
    this.inputUnit,
    this.unitCostEtb,
    this.totalCostEtb,
    this.relatedMovementId,
    this.isReversible = false,
  });

  final String id;
  final String itemType;
  final String itemId;
  final String itemName;
  final String? unitOfMeasure;
  final String movementType;
  final double quantityDelta;
  final double balanceAfter;
  final String? referenceType;
  final String? referenceId;
  final String? reason;
  final String? recordedByName;
  final DateTime? createdAt;
  final double? previousBalance;
  final double? inputQuantity;
  final String? inputUnit;
  final double? unitCostEtb;
  final double? totalCostEtb;
  final String? relatedMovementId;
  final bool isReversible;

  double get effectivePreviousBalance =>
      previousBalance ?? (balanceAfter - quantityDelta);

  String get typeLabel {
    return switch (movementType) {
      'purchase_in' => 'Purchase in',
      'production_in' => 'Production in',
      'ingredient_consume' => 'Ingredient consumed',
      'sale_issue' => 'Sale issue',
      'wastage' => 'Wastage',
      'adjustment' => 'Adjustment',
      'reversal' => 'Reversal',
      _ => movementType,
    };
  }

  String? get totalCostLabel {
    final cost = totalCostEtb;
    if (cost == null) {
      return null;
    }
    return 'ETB ${_trimMoney(cost)}';
  }

  factory StockMovement.fromJson(Map<String, dynamic> json) {
    return StockMovement(
      id: json['id'] as String,
      itemType: (json['itemType'] as String?) ?? 'ingredient',
      itemId: (json['itemId'] as String?) ?? '',
      itemName: (json['itemName'] as String?) ?? 'Unknown item',
      unitOfMeasure: json['unitOfMeasure'] as String?,
      movementType: (json['movementType'] as String?) ?? '',
      quantityDelta: _asDouble(json['quantityDelta']),
      balanceAfter: _asDouble(json['balanceAfter']),
      referenceType: json['referenceType'] as String?,
      referenceId: json['referenceId'] as String?,
      reason: json['reason'] as String?,
      recordedByName: json['recordedByName'] as String?,
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? ''),
      previousBalance: _asNullableDouble(json['previousBalance']),
      inputQuantity: _asNullableDouble(json['inputQuantity']),
      inputUnit: json['inputUnit'] as String?,
      unitCostEtb: _asNullableDouble(json['unitCostEtb']),
      totalCostEtb: _asNullableDouble(json['totalCostEtb']),
      relatedMovementId: json['relatedMovementId'] as String?,
      isReversible: json['isReversible'] == true,
    );
  }
}

class InventoryMovementQuery {
  const InventoryMovementQuery({
    this.itemType,
    this.itemId,
    this.movementType,
    this.limit = 50,
  });

  final String? itemType;
  final String? itemId;
  final String? movementType;
  final int limit;

  Map<String, String> toQueryParameters() {
    final params = <String, String>{'limit': '$limit'};
    if (itemType != null) {
      params['itemType'] = itemType!;
    }
    if (itemId != null) {
      params['itemId'] = itemId!;
    }
    if (movementType != null) {
      params['movementType'] = movementType!;
    }
    return params;
  }

  @override
  bool operator ==(Object other) {
    return other is InventoryMovementQuery &&
        other.itemType == itemType &&
        other.itemId == itemId &&
        other.movementType == movementType &&
        other.limit == limit;
  }

  @override
  int get hashCode => Object.hash(itemType, itemId, movementType, limit);
}

class StockReceiptsQuery {
  const StockReceiptsQuery({this.ingredientId, this.limit = 50});

  final String? ingredientId;
  final int limit;

  Map<String, String> toQueryParameters() {
    final params = <String, String>{'limit': '$limit'};
    if (ingredientId != null) {
      params['ingredientId'] = ingredientId!;
    }
    return params;
  }

  @override
  bool operator ==(Object other) {
    return other is StockReceiptsQuery &&
        other.ingredientId == ingredientId &&
        other.limit == limit;
  }

  @override
  int get hashCode => Object.hash(ingredientId, limit);
}

class LowStockAlert {
  const LowStockAlert({
    required this.id,
    required this.itemType,
    required this.itemId,
    required this.itemName,
    required this.unitOfMeasure,
    required this.status,
    required this.currentQuantity,
    required this.thresholdQuantity,
    required this.triggeredAt,
    required this.resolvedAt,
    required this.updatedAt,
  });

  final String id;
  final String itemType;
  final String itemId;
  final String itemName;
  final String? unitOfMeasure;
  final String status;
  final double currentQuantity;
  final double thresholdQuantity;
  final DateTime? triggeredAt;
  final DateTime? resolvedAt;
  final DateTime? updatedAt;

  String get quantityLabel =>
      '${_trim(currentQuantity)} / ${_trim(thresholdQuantity)} ${unitOfMeasure ?? ''}'
          .trim();

  factory LowStockAlert.fromJson(Map<String, dynamic> json) {
    return LowStockAlert(
      id: json['id'] as String,
      itemType: (json['itemType'] as String?) ?? 'ingredient',
      itemId: (json['itemId'] as String?) ?? '',
      itemName: (json['itemName'] as String?) ?? 'Unknown item',
      unitOfMeasure: json['unitOfMeasure'] as String?,
      status: (json['status'] as String?) ?? 'active',
      currentQuantity: _asDouble(json['currentQuantity']),
      thresholdQuantity: _asDouble(json['thresholdQuantity']),
      triggeredAt: DateTime.tryParse((json['triggeredAt'] as String?) ?? ''),
      resolvedAt: DateTime.tryParse((json['resolvedAt'] as String?) ?? ''),
      updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? ''),
    );
  }
}

class LowStockQuery {
  const LowStockQuery({
    this.status = 'active',
    this.itemType,
    this.limit = 100,
  });

  final String status;
  final String? itemType;
  final int limit;

  Map<String, String> toQueryParameters() {
    final params = <String, String>{
      'status': status,
      'limit': '$limit',
    };
    if (itemType != null) {
      params['itemType'] = itemType!;
    }
    return params;
  }

  @override
  bool operator ==(Object other) {
    return other is LowStockQuery &&
        other.status == status &&
        other.itemType == itemType &&
        other.limit == limit;
  }

  @override
  int get hashCode => Object.hash(status, itemType, limit);
}

class StockValuationItem {
  const StockValuationItem({
    required this.itemType,
    required this.itemId,
    required this.name,
    required this.unitOfMeasure,
    required this.quantityOnHand,
    required this.unitCostEtb,
    required this.valueEtb,
    required this.costSource,
  });

  final String itemType;
  final String itemId;
  final String name;
  final String unitOfMeasure;
  final double quantityOnHand;
  final double? unitCostEtb;
  final double? valueEtb;
  final String costSource;

  String get quantityLabel => '${_trim(quantityOnHand)} $unitOfMeasure';

  String get unitCostLabel {
    final cost = unitCostEtb;
    return cost == null ? 'No cost recorded' : 'ETB ${_trimMoney(cost)}';
  }

  String get valueLabel {
    final value = valueEtb;
    return value == null ? '—' : 'ETB ${_trimMoney(value)}';
  }

  String get costSourceLabel {
    return switch (costSource) {
      'average' => 'Weighted average',
      'latest' => 'Latest cost',
      _ => 'Missing',
    };
  }

  factory StockValuationItem.fromJson(Map<String, dynamic> json) {
    return StockValuationItem(
      itemType: (json['itemType'] as String?) ?? 'ingredient',
      itemId: (json['itemId'] as String?) ?? '',
      name: (json['name'] as String?) ?? 'Unknown item',
      unitOfMeasure: (json['unitOfMeasure'] as String?) ?? 'unit',
      quantityOnHand: _asDouble(json['quantityOnHand']),
      unitCostEtb: _asNullableDouble(json['unitCostEtb']),
      valueEtb: _asNullableDouble(json['valueEtb']),
      costSource: (json['costSource'] as String?) ?? 'none',
    );
  }
}

class StockValuation {
  const StockValuation({
    required this.totalItems,
    required this.itemsWithCost,
    required this.itemsMissingCost,
    required this.totalValueEtb,
    required this.items,
  });

  final int totalItems;
  final int itemsWithCost;
  final int itemsMissingCost;
  final double totalValueEtb;
  final List<StockValuationItem> items;

  String get totalValueLabel => 'ETB ${_trimMoney(totalValueEtb)}';

  factory StockValuation.fromJson(Map<String, dynamic> json) {
    final rows = json['items'];
    return StockValuation(
      totalItems: _asInt(json['totalItems']),
      itemsWithCost: _asInt(json['itemsWithCost']),
      itemsMissingCost: _asInt(json['itemsMissingCost']),
      totalValueEtb: _asDouble(json['totalValueEtb']),
      items: rows is List
          ? rows
                .whereType<Map<String, dynamic>>()
                .map(StockValuationItem.fromJson)
                .toList(growable: false)
          : const [],
    );
  }
}

class InventorySummary {
  const InventorySummary({
    required this.totalIngredients,
    required this.activeIngredients,
    required this.totalFinishedProducts,
    required this.lowStockIngredients,
    required this.lowStockProducts,
    required this.activeAlerts,
    required this.totalCategories,
    required this.totalValuationEtb,
    required this.recentMovements,
  });

  final int totalIngredients;
  final int activeIngredients;
  final int totalFinishedProducts;
  final int lowStockIngredients;
  final int lowStockProducts;
  final int activeAlerts;
  final int totalCategories;
  final double totalValuationEtb;
  final List<StockMovement> recentMovements;

  String get valuationLabel => 'ETB ${_trimMoney(totalValuationEtb)}';

  factory InventorySummary.fromJson(Map<String, dynamic> json) {
    final rows = json['recentMovements'];
    return InventorySummary(
      totalIngredients: _asInt(json['totalIngredients']),
      activeIngredients: _asInt(json['activeIngredients']),
      totalFinishedProducts: _asInt(json['totalFinishedProducts']),
      lowStockIngredients: _asInt(json['lowStockIngredients']),
      lowStockProducts: _asInt(json['lowStockProducts']),
      activeAlerts: _asInt(json['activeAlerts']),
      totalCategories: _asInt(json['totalCategories']),
      totalValuationEtb: _asDouble(json['totalValuationEtb']),
      recentMovements: rows is List
          ? rows
                .whereType<Map<String, dynamic>>()
                .map(StockMovement.fromJson)
                .toList(growable: false)
          : const [],
    );
  }
}

int _asInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.round();
  }
  return int.tryParse('$value') ?? 0;
}

double? _asNullableDouble(Object? value) {
  if (value == null) {
    return null;
  }
  if (value is num) {
    return value.toDouble();
  }
  return double.tryParse('$value');
}

double _asDouble(Object? value) => _asNullableDouble(value) ?? 0;

String _trim(double value) {
  final text = value.toStringAsFixed(3);
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}

String _trimMoney(double value) {
  final text = value.toStringAsFixed(2);
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}
