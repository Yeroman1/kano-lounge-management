import 'dart:math';

import '../../orders/domain/order_models.dart';

class CashierOrderSummary {
  const CashierOrderSummary({
    required this.id,
    required this.orderNumber,
    required this.waiterId,
    required this.waiterName,
    required this.tableReference,
    required this.notes,
    required this.status,
    required this.totalAmount,
    required this.currency,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String orderNumber;
  final String waiterId;
  final String? waiterName;
  final String? tableReference;
  final String? notes;
  final OrderStatus status;
  final double totalAmount;
  final String currency;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String get tableLabel {
    final table = tableReference?.trim();
    return table == null || table.isEmpty ? 'No table set' : table;
  }

  String get totalLabel => '$currency ${totalAmount.toStringAsFixed(2)}';

  factory CashierOrderSummary.fromJson(Map<String, dynamic> json) {
    return CashierOrderSummary(
      id: (json['id'] as String?) ?? '',
      orderNumber: (json['orderNumber'] as String?) ?? '',
      waiterId: (json['waiterId'] as String?) ?? '',
      waiterName: json['waiterName'] as String?,
      tableReference: json['tableReference'] as String?,
      notes: json['notes'] as String?,
      status: OrderStatus.fromWire(json['status']),
      totalAmount: _asDouble(json['totalAmount']),
      currency: (json['currency'] as String?) ?? 'ETB',
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? ''),
      updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? ''),
    );
  }
}

class CashierTask {
  const CashierTask({required this.order, required this.fulfillment});

  final CashierOrderSummary order;
  final OrderFulfillment fulfillment;

  factory CashierTask.fromJson(Map<String, dynamic> json) {
    final order = json['order'];
    final fulfillment = json['fulfillment'];
    if (order is! Map<String, dynamic> ||
        fulfillment is! Map<String, dynamic>) {
      throw const FormatException('Unexpected cashier task response.');
    }
    return CashierTask(
      order: CashierOrderSummary.fromJson(order),
      fulfillment: OrderFulfillment.fromJson(fulfillment),
    );
  }
}

class CashierQueueQuery {
  const CashierQueueQuery({this.status, this.page = 1, this.pageSize = 50});

  final String? status;
  final int page;
  final int pageSize;

  Map<String, String> toQueryParameters(OrderDepartment department) {
    return {
      'department': department.wireValue,
      'page': '$page',
      'pageSize': '$pageSize',
      'status': ?status,
    };
  }

  @override
  bool operator ==(Object other) {
    return other is CashierQueueQuery &&
        other.status == status &&
        other.page == page &&
        other.pageSize == pageSize;
  }

  @override
  int get hashCode => Object.hash(status, page, pageSize);
}

class CashierQueuePage {
  const CashierQueuePage({
    required this.tasks,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
  });

  final List<CashierTask> tasks;
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  factory CashierQueuePage.fromJson(Map<String, dynamic> json) {
    final rows = json['tasks'];
    final pagination = json['pagination'];
    final paginationMap = pagination is Map<String, dynamic>
        ? pagination
        : const <String, dynamic>{};

    return CashierQueuePage(
      tasks: rows is List
          ? rows
                .whereType<Map<String, dynamic>>()
                .map(CashierTask.fromJson)
                .toList(growable: false)
          : const <CashierTask>[],
      page: _asInt(paginationMap['page'], fallback: 1),
      pageSize: _asInt(paginationMap['pageSize'], fallback: 50),
      total: _asInt(paginationMap['total']),
      totalPages: _asInt(paginationMap['totalPages']),
    );
  }
}

enum CashierStockItemType {
  product('product', 'Finished product'),
  ingredient('ingredient', 'Ingredient');

  const CashierStockItemType(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static CashierStockItemType fromWire(Object? value) {
    return value == 'product'
        ? CashierStockItemType.product
        : CashierStockItemType.ingredient;
  }
}

class CashierStockItem {
  const CashierStockItem({
    required this.itemType,
    required this.id,
    required this.name,
    required this.department,
    required this.departmentScope,
    required this.unitOfMeasure,
    required this.quantityOnHand,
    required this.lowStockThreshold,
    required this.isLowStock,
  });

  final CashierStockItemType itemType;
  final String id;
  final String name;
  final OrderDepartment department;
  final String? departmentScope;
  final String unitOfMeasure;
  final double quantityOnHand;
  final double lowStockThreshold;
  final bool isLowStock;

  String get quantityLabel =>
      '${_trim(quantityOnHand)} ${unitOfMeasure.isEmpty ? 'unit' : unitOfMeasure}';

  String get thresholdLabel => _trim(lowStockThreshold);

  factory CashierStockItem.fromJson(Map<String, dynamic> json) {
    return CashierStockItem(
      itemType: CashierStockItemType.fromWire(json['itemType']),
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? 'Unknown stock item',
      department: OrderDepartment.fromWire(json['department']),
      departmentScope: json['departmentScope'] as String?,
      unitOfMeasure: (json['unitOfMeasure'] as String?) ?? 'unit',
      quantityOnHand: _asDouble(json['quantityOnHand']),
      lowStockThreshold: _asDouble(json['lowStockThreshold']),
      isLowStock: json['isLowStock'] == true,
    );
  }
}

class CashierTransactionItem {
  const CashierTransactionItem({
    required this.id,
    required this.orderItemId,
    required this.productId,
    required this.productName,
    required this.unitOfMeasure,
    required this.unitPrice,
    required this.quantityIssued,
    required this.lineTotal,
  });

  final String id;
  final String orderItemId;
  final String productId;
  final String productName;
  final String unitOfMeasure;
  final double unitPrice;
  final double quantityIssued;
  final double lineTotal;

  String get quantityLabel =>
      '${_trim(quantityIssued)} ${unitOfMeasure.isEmpty ? 'unit' : unitOfMeasure}';

  String get lineTotalLabel => 'ETB ${lineTotal.toStringAsFixed(2)}';

  factory CashierTransactionItem.fromJson(Map<String, dynamic> json) {
    return CashierTransactionItem(
      id: (json['id'] as String?) ?? '',
      orderItemId: (json['orderItemId'] as String?) ?? '',
      productId: (json['productId'] as String?) ?? '',
      productName: (json['productName'] as String?) ?? 'Unknown product',
      unitOfMeasure: (json['unitOfMeasure'] as String?) ?? 'unit',
      unitPrice: _asDouble(json['unitPrice']),
      quantityIssued: _asDouble(json['quantityIssued']),
      lineTotal: _asDouble(json['lineTotal']),
    );
  }
}

class CashierTransaction {
  const CashierTransaction({
    required this.id,
    required this.orderId,
    required this.orderNumber,
    required this.fulfillmentId,
    required this.department,
    required this.waiterId,
    required this.waiterName,
    required this.issuedById,
    required this.issuedByName,
    required this.totalAmount,
    required this.currency,
    required this.createdAt,
    required this.items,
  });

  final String id;
  final String orderId;
  final String orderNumber;
  final String fulfillmentId;
  final OrderDepartment department;
  final String waiterId;
  final String? waiterName;
  final String issuedById;
  final String? issuedByName;
  final double totalAmount;
  final String currency;
  final DateTime? createdAt;
  final List<CashierTransactionItem> items;

  String get totalLabel => '$currency ${totalAmount.toStringAsFixed(2)}';

  String get createdLabel => _formatDateTime(createdAt);

  factory CashierTransaction.fromJson(Map<String, dynamic> json) {
    final items = json['items'];
    return CashierTransaction(
      id: (json['id'] as String?) ?? '',
      orderId: (json['orderId'] as String?) ?? '',
      orderNumber: (json['orderNumber'] as String?) ?? '',
      fulfillmentId: (json['fulfillmentId'] as String?) ?? '',
      department: OrderDepartment.fromWire(json['department']),
      waiterId: (json['waiterId'] as String?) ?? '',
      waiterName: json['waiterName'] as String?,
      issuedById: (json['issuedById'] as String?) ?? '',
      issuedByName: json['issuedByName'] as String?,
      totalAmount: _asDouble(json['totalAmount']),
      currency: (json['currency'] as String?) ?? 'ETB',
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? ''),
      items: items is List
          ? items
                .whereType<Map<String, dynamic>>()
                .map(CashierTransactionItem.fromJson)
                .toList(growable: false)
          : const <CashierTransactionItem>[],
    );
  }
}

class CashierTransactionPage {
  const CashierTransactionPage({
    required this.transactions,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
  });

  final List<CashierTransaction> transactions;
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  factory CashierTransactionPage.fromJson(Map<String, dynamic> json) {
    final rows = json['transactions'];
    final pagination = json['pagination'];
    final paginationMap = pagination is Map<String, dynamic>
        ? pagination
        : const <String, dynamic>{};

    return CashierTransactionPage(
      transactions: rows is List
          ? rows
                .whereType<Map<String, dynamic>>()
                .map(CashierTransaction.fromJson)
                .toList(growable: false)
          : const <CashierTransaction>[],
      page: _asInt(paginationMap['page'], fallback: 1),
      pageSize: _asInt(paginationMap['pageSize'], fallback: 20),
      total: _asInt(paginationMap['total']),
      totalPages: _asInt(paginationMap['totalPages']),
    );
  }
}

class CashierIssueItemInput {
  const CashierIssueItemInput({
    required this.orderItemId,
    required this.quantity,
  });

  final String orderItemId;
  final double quantity;

  Map<String, dynamic> toJson() {
    return {'orderItemId': orderItemId, 'quantity': quantity};
  }
}

class CashierIssueResult {
  const CashierIssueResult({
    required this.issueId,
    required this.fulfillmentId,
    required this.totalAmount,
    required this.currency,
    required this.fulfillmentStatus,
    required this.idempotent,
  });

  final String issueId;
  final String fulfillmentId;
  final double totalAmount;
  final String currency;
  final OrderFulfillmentStatus fulfillmentStatus;
  final bool idempotent;

  factory CashierIssueResult.fromJson(Map<String, dynamic> json) {
    return CashierIssueResult(
      issueId: (json['issueId'] as String?) ?? '',
      fulfillmentId: (json['fulfillmentId'] as String?) ?? '',
      totalAmount: _asDouble(json['totalAmount']),
      currency: (json['currency'] as String?) ?? 'ETB',
      fulfillmentStatus: OrderFulfillmentStatus.fromWire(
        json['fulfillmentStatus'],
      ),
      idempotent: json['idempotent'] == true,
    );
  }
}

String newCashierIssueKey() {
  final random = Random();
  return 'issue-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-'
      '${random.nextInt(1 << 32).toRadixString(36)}';
}

double _asDouble(Object? value, {double fallback = 0}) {
  if (value is num) {
    return value.toDouble();
  }
  if (value is String) {
    return double.tryParse(value) ?? fallback;
  }
  return fallback;
}

int _asInt(Object? value, {int fallback = 0}) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value) ?? fallback;
  }
  return fallback;
}

String _trim(double value) {
  if (value == value.roundToDouble()) {
    return value.toStringAsFixed(0);
  }
  return value.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '');
}

String _formatDateTime(DateTime? value) {
  if (value == null) {
    return 'Unknown';
  }
  final local = value.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final period = local.hour >= 12 ? 'PM' : 'AM';
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')} $hour:$minute $period';
}
