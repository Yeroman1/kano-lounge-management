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

  String get stockLabel => '${_trim(quantityOnHand)} $unitOfMeasure';

  String get thresholdLabel => '${_trim(lowStockThreshold)} $unitOfMeasure';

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
    );
  }
}

class IngredientInput {
  const IngredientInput({
    required this.name,
    required this.departmentScope,
    required this.unitOfMeasure,
    this.lowStockThreshold = 0,
  });

  final String name;
  final IngredientScope departmentScope;
  final String unitOfMeasure;
  final double lowStockThreshold;

  Map<String, dynamic> toJson() {
    return {
      'name': name.trim(),
      'departmentScope': departmentScope.wireValue,
      'unitOfMeasure': unitOfMeasure.trim(),
      'lowStockThreshold': lowStockThreshold,
    };
  }
}

class IngredientQuery {
  const IngredientQuery({
    this.scope,
    this.isActive,
    this.lowStock = false,
    this.search,
  });

  final IngredientScope? scope;
  final bool? isActive;
  final bool lowStock;
  final String? search;

  Map<String, String> toQueryParameters() {
    return {
      if (scope != null) 'scope': scope!.wireValue,
      if (isActive != null) 'isActive': '$isActive',
      if (lowStock) 'lowStock': 'true',
      if (search != null && search!.trim().isNotEmpty) 'search': search!.trim(),
    };
  }

  @override
  bool operator ==(Object other) {
    return other is IngredientQuery &&
        other.scope == scope &&
        other.isActive == isActive &&
        other.lowStock == lowStock &&
        other.search == search;
  }

  @override
  int get hashCode => Object.hash(scope, isActive, lowStock, search);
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

  String get typeLabel {
    return switch (movementType) {
      'purchase_in' => 'Purchase in',
      'production_in' => 'Production in',
      'ingredient_consume' => 'Ingredient consumed',
      'sale_issue' => 'Sale issue',
      'wastage' => 'Wastage',
      'adjustment' => 'Adjustment',
      _ => movementType,
    };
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
    );
  }
}

double _asDouble(Object? value) {
  if (value is num) {
    return value.toDouble();
  }
  return double.tryParse('$value') ?? 0;
}

String _trim(double value) {
  final text = value.toStringAsFixed(3);
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}
