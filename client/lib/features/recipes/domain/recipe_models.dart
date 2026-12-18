enum RecipeVersionStatus {
  draft('draft', 'Draft'),
  active('active', 'Active'),
  archived('archived', 'Archived');

  const RecipeVersionStatus(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static RecipeVersionStatus fromWire(Object? value) {
    for (final status in RecipeVersionStatus.values) {
      if (status.wireValue == value) {
        return status;
      }
    }
    return RecipeVersionStatus.draft;
  }
}

class RecipeItem {
  const RecipeItem({
    required this.id,
    required this.ingredientId,
    required this.ingredientName,
    required this.unitOfMeasure,
    required this.quantity,
  });

  final String id;
  final String ingredientId;
  final String ingredientName;
  final String unitOfMeasure;
  final double quantity;

  String get quantityLabel => '${_trim(quantity)} $unitOfMeasure';

  factory RecipeItem.fromJson(Map<String, dynamic> json) {
    return RecipeItem(
      id: (json['id'] as String?) ?? '',
      ingredientId: (json['ingredientId'] as String?) ?? '',
      ingredientName: (json['ingredientName'] as String?) ?? 'Unknown',
      unitOfMeasure: (json['unitOfMeasure'] as String?) ?? 'unit',
      quantity: _asDouble(json['quantity']),
    );
  }
}

class RecipeVersion {
  const RecipeVersion({
    required this.id,
    required this.recipeId,
    required this.versionNumber,
    required this.status,
    required this.notes,
    required this.createdByName,
    required this.createdAt,
    required this.activatedAt,
    required this.items,
  });

  final String id;
  final String recipeId;
  final int versionNumber;
  final RecipeVersionStatus status;
  final String? notes;
  final String? createdByName;
  final DateTime? createdAt;
  final DateTime? activatedAt;
  final List<RecipeItem> items;

  factory RecipeVersion.fromJson(Map<String, dynamic> json) {
    final items = json['items'];
    return RecipeVersion(
      id: json['id'] as String,
      recipeId: (json['recipeId'] as String?) ?? '',
      versionNumber: _asInt(json['versionNumber']),
      status: RecipeVersionStatus.fromWire(json['status']),
      notes: json['notes'] as String?,
      createdByName: json['createdByName'] as String?,
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? ''),
      activatedAt: DateTime.tryParse((json['activatedAt'] as String?) ?? ''),
      items: items is List
          ? items
                .whereType<Map<String, dynamic>>()
                .map(RecipeItem.fromJson)
                .toList(growable: false)
          : const <RecipeItem>[],
    );
  }
}

class Recipe {
  const Recipe({
    required this.id,
    required this.productId,
    required this.productName,
    required this.name,
    required this.isActive,
    required this.activeVersion,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String productId;
  final String productName;
  final String name;
  final bool isActive;
  final RecipeVersion? activeVersion;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory Recipe.fromJson(Map<String, dynamic> json) {
    final activeVersion = json['activeVersion'];
    return Recipe(
      id: json['id'] as String,
      productId: (json['productId'] as String?) ?? '',
      productName: (json['productName'] as String?) ?? 'Unknown product',
      name: (json['name'] as String?) ?? '',
      isActive: json['isActive'] == true,
      activeVersion: activeVersion is Map<String, dynamic>
          ? RecipeVersion.fromJson(activeVersion)
          : null,
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? ''),
      updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? ''),
    );
  }
}

class RecipeItemInput {
  const RecipeItemInput({required this.ingredientId, required this.quantity});

  final String ingredientId;
  final double quantity;

  Map<String, dynamic> toJson() {
    return {'ingredientId': ingredientId, 'quantity': quantity};
  }
}

int _asInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse('$value') ?? 0;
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
