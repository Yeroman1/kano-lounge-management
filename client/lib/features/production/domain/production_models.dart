enum ProductionBatchStatus {
  draft('draft', 'Draft'),
  inProgress('in_progress', 'In progress'),
  completed('completed', 'Completed'),
  cancelled('cancelled', 'Cancelled');

  const ProductionBatchStatus(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static ProductionBatchStatus fromWire(Object? value) {
    for (final status in ProductionBatchStatus.values) {
      if (status.wireValue == value) {
        return status;
      }
    }
    return ProductionBatchStatus.draft;
  }

  bool get isEditable =>
      this == ProductionBatchStatus.draft ||
      this == ProductionBatchStatus.inProgress;
}

class BatchConsumption {
  const BatchConsumption({
    required this.id,
    required this.ingredientId,
    required this.ingredientName,
    required this.unitOfMeasure,
    required this.quantityUsed,
  });

  final String id;
  final String ingredientId;
  final String ingredientName;
  final String unitOfMeasure;
  final double quantityUsed;

  String get quantityLabel => '${_trim(quantityUsed)} $unitOfMeasure';

  factory BatchConsumption.fromJson(Map<String, dynamic> json) {
    return BatchConsumption(
      id: (json['id'] as String?) ?? '',
      ingredientId: (json['ingredientId'] as String?) ?? '',
      ingredientName: (json['ingredientName'] as String?) ?? 'Unknown',
      unitOfMeasure: (json['unitOfMeasure'] as String?) ?? 'unit',
      quantityUsed: _asDouble(json['quantityUsed']),
    );
  }
}

class ProductionBatch {
  const ProductionBatch({
    required this.id,
    required this.batchCode,
    required this.productId,
    required this.productName,
    required this.productUnitOfMeasure,
    required this.bakerId,
    required this.bakerName,
    required this.plannedQuantity,
    required this.actualQuantity,
    required this.wastageQuantity,
    required this.status,
    required this.notes,
    required this.producedAt,
    required this.startedAt,
    required this.completedAt,
    required this.completedByName,
    required this.recipeVersionId,
    required this.consumptions,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String batchCode;
  final String productId;
  final String productName;
  final String productUnitOfMeasure;
  final String bakerId;
  final String? bakerName;
  final double plannedQuantity;
  final double actualQuantity;
  final double wastageQuantity;
  final ProductionBatchStatus status;
  final String? notes;
  final DateTime? producedAt;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final String? completedByName;
  final String? recipeVersionId;
  final List<BatchConsumption> consumptions;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String get plannedLabel => '${_trim(plannedQuantity)} $productUnitOfMeasure';

  String get actualLabel => '${_trim(actualQuantity)} $productUnitOfMeasure';

  String get wastageLabel => '${_trim(wastageQuantity)} $productUnitOfMeasure';

  String get producedDateLabel => _formatDate(producedAt);

  String get completedDateLabel => _formatDate(completedAt ?? producedAt);

  factory ProductionBatch.fromJson(Map<String, dynamic> json) {
    final consumptions = json['consumptions'];
    return ProductionBatch(
      id: json['id'] as String,
      batchCode: (json['batchCode'] as String?) ?? '',
      productId: (json['productId'] as String?) ?? '',
      productName: (json['productName'] as String?) ?? 'Unknown product',
      productUnitOfMeasure: (json['productUnitOfMeasure'] as String?) ?? 'unit',
      bakerId: (json['bakerId'] as String?) ?? '',
      bakerName: json['bakerName'] as String?,
      plannedQuantity: _asDouble(json['plannedQuantity']),
      actualQuantity: _asDouble(json['actualQuantity']),
      wastageQuantity: _asDouble(json['wastageQuantity']),
      status: ProductionBatchStatus.fromWire(json['status']),
      notes: json['notes'] as String?,
      producedAt: DateTime.tryParse((json['producedAt'] as String?) ?? ''),
      startedAt: DateTime.tryParse((json['startedAt'] as String?) ?? ''),
      completedAt: DateTime.tryParse((json['completedAt'] as String?) ?? ''),
      completedByName: json['completedByName'] as String?,
      recipeVersionId: json['recipeVersionId'] as String?,
      consumptions: consumptions is List
          ? consumptions
                .whereType<Map<String, dynamic>>()
                .map(BatchConsumption.fromJson)
                .toList(growable: false)
          : const <BatchConsumption>[],
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? ''),
      updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? ''),
    );
  }
}

class ProductionBatchPage {
  const ProductionBatchPage({
    required this.batches,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
  });

  final List<ProductionBatch> batches;
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  factory ProductionBatchPage.fromJson(Map<String, dynamic> json) {
    final rows = json['batches'];
    final pagination = json['pagination'];
    final paginationMap = pagination is Map<String, dynamic>
        ? pagination
        : const <String, dynamic>{};

    return ProductionBatchPage(
      batches: rows is List
          ? rows
                .whereType<Map<String, dynamic>>()
                .map(ProductionBatch.fromJson)
                .toList(growable: false)
          : const <ProductionBatch>[],
      page: _asInt(paginationMap['page'], fallback: 1),
      pageSize: _asInt(paginationMap['pageSize'], fallback: 20),
      total: _asInt(paginationMap['total']),
      totalPages: _asInt(paginationMap['totalPages']),
    );
  }
}

class ProductionQuery {
  const ProductionQuery({
    this.status,
    this.productId,
    this.bakerId,
    this.from,
    this.to,
    this.page = 1,
    this.pageSize = 20,
  });

  final ProductionBatchStatus? status;
  final String? productId;
  final String? bakerId;
  final DateTime? from;
  final DateTime? to;
  final int page;
  final int pageSize;

  Map<String, String> toQueryParameters() {
    return {
      if (status != null) 'status': status!.wireValue,
      'productId': ?productId,
      'bakerId': ?bakerId,
      if (from != null) 'from': from!.toUtc().toIso8601String(),
      if (to != null) 'to': to!.toUtc().toIso8601String(),
      'page': '$page',
      'pageSize': '$pageSize',
    };
  }

  @override
  bool operator ==(Object other) {
    return other is ProductionQuery &&
        other.status == status &&
        other.productId == productId &&
        other.bakerId == bakerId &&
        other.from == from &&
        other.to == to &&
        other.page == page &&
        other.pageSize == pageSize;
  }

  @override
  int get hashCode =>
      Object.hash(status, productId, bakerId, from, to, page, pageSize);
}

class ConsumptionInput {
  const ConsumptionInput({
    required this.ingredientId,
    required this.quantityUsed,
  });

  final String ingredientId;
  final double quantityUsed;

  Map<String, dynamic> toJson() {
    return {'ingredientId': ingredientId, 'quantityUsed': quantityUsed};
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

String _trim(double value) {
  final text = value.toStringAsFixed(3);
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}

String _formatDate(DateTime? value) {
  if (value == null) {
    return '—';
  }
  final local = value.toLocal();
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '${local.year}-$month-$day $hour:$minute';
}
