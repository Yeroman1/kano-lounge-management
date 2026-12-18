import 'dart:math';

enum OrderStatus {
  open('open', 'Open'),
  inProgress('in_progress', 'In progress'),
  ready('ready', 'Ready'),
  collected('collected', 'Collected'),
  served('served', 'Served'),
  cancelled('cancelled', 'Cancelled');

  const OrderStatus(this.wireValue, this.label);

  final String wireValue;
  final String label;

  bool get isActive =>
      this == OrderStatus.open ||
      this == OrderStatus.inProgress ||
      this == OrderStatus.ready ||
      this == OrderStatus.collected;

  static OrderStatus fromWire(Object? value) {
    for (final status in OrderStatus.values) {
      if (status.wireValue == value) {
        return status;
      }
    }
    return OrderStatus.open;
  }
}

enum OrderFulfillmentStatus {
  pending('pending', 'Pending'),
  preparing('preparing', 'Preparing'),
  ready('ready', 'Ready'),
  issued('issued', 'Issued'),
  cancelled('cancelled', 'Cancelled');

  const OrderFulfillmentStatus(this.wireValue, this.label);

  final String wireValue;
  final String label;

  bool get isReady =>
      this == OrderFulfillmentStatus.ready ||
      this == OrderFulfillmentStatus.issued;

  static OrderFulfillmentStatus fromWire(Object? value) {
    for (final status in OrderFulfillmentStatus.values) {
      if (status.wireValue == value) {
        return status;
      }
    }
    return OrderFulfillmentStatus.pending;
  }
}

enum OrderDepartment {
  bakery('bakery', 'Bakery'),
  drinks('drinks', 'Drinks');

  const OrderDepartment(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static OrderDepartment fromWire(Object? value) {
    for (final department in OrderDepartment.values) {
      if (department.wireValue == value) {
        return department;
      }
    }
    return OrderDepartment.bakery;
  }
}

enum OrderListView {
  active('active', 'Active'),
  history('history', 'History');

  const OrderListView(this.wireValue, this.label);

  final String wireValue;
  final String label;
}

class OrderItem {
  const OrderItem({
    required this.id,
    required this.fulfillmentId,
    required this.productId,
    required this.productName,
    required this.categoryName,
    required this.department,
    required this.unitOfMeasure,
    required this.unitPrice,
    required this.quantity,
    this.issuedQuantity = 0,
    required this.lineTotal,
    required this.status,
    required this.note,
    required this.createdAt,
    required this.updatedAt,
    this.imageUrl,
  });

  final String id;
  final String fulfillmentId;
  final String productId;
  final String productName;
  final String categoryName;
  final OrderDepartment department;
  final String unitOfMeasure;
  final double unitPrice;
  final double quantity;
  final double issuedQuantity;
  final double lineTotal;
  final OrderFulfillmentStatus status;
  final String? note;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? imageUrl;

  String get quantityLabel =>
      '${_trim(quantity)} ${unitOfMeasure.isEmpty ? 'unit' : unitOfMeasure}';

  double get outstandingQuantity => max(0, quantity - issuedQuantity);

  bool get isFullyIssued => outstandingQuantity <= 0;

  String get issuedQuantityLabel => _trim(issuedQuantity);

  String get outstandingQuantityLabel => _trim(outstandingQuantity);

  String get unitPriceLabel => 'ETB ${unitPrice.toStringAsFixed(2)}';

  String get lineTotalLabel => 'ETB ${lineTotal.toStringAsFixed(2)}';

  factory OrderItem.fromJson(Map<String, dynamic> json) {
    return OrderItem(
      id: (json['id'] as String?) ?? '',
      fulfillmentId: (json['fulfillmentId'] as String?) ?? '',
      productId: (json['productId'] as String?) ?? '',
      productName: (json['productName'] as String?) ?? 'Unknown product',
      categoryName: (json['categoryName'] as String?) ?? '',
      department: OrderDepartment.fromWire(json['department']),
      unitOfMeasure: (json['unitOfMeasure'] as String?) ?? 'unit',
      unitPrice: _asDouble(json['unitPrice']),
      quantity: _asDouble(json['quantity']),
      issuedQuantity: _asDouble(json['issuedQuantity']),
      lineTotal: _asDouble(json['lineTotal']),
      status: OrderFulfillmentStatus.fromWire(json['status']),
      note: json['note'] as String?,
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? ''),
      updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? ''),
      imageUrl: json['imageUrl'] as String?,
    );
  }
}

class OrderFulfillment {
  const OrderFulfillment({
    required this.id,
    required this.department,
    required this.status,
    required this.handledById,
    required this.handledByName,
    required this.issuedAt,
    required this.createdAt,
    required this.updatedAt,
    required this.items,
  });

  final String id;
  final OrderDepartment department;
  final OrderFulfillmentStatus status;
  final String? handledById;
  final String? handledByName;
  final DateTime? issuedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final List<OrderItem> items;

  bool get isReady => status.isReady;

  factory OrderFulfillment.fromJson(Map<String, dynamic> json) {
    final items = json['items'];
    return OrderFulfillment(
      id: (json['id'] as String?) ?? '',
      department: OrderDepartment.fromWire(json['department']),
      status: OrderFulfillmentStatus.fromWire(json['status']),
      handledById: json['handledById'] as String?,
      handledByName: json['handledByName'] as String?,
      issuedAt: DateTime.tryParse((json['issuedAt'] as String?) ?? ''),
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? ''),
      updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? ''),
      items: items is List
          ? items
                .whereType<Map<String, dynamic>>()
                .map(OrderItem.fromJson)
                .toList(growable: false)
          : const <OrderItem>[],
    );
  }
}

class CustomerOrder {
  const CustomerOrder({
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
    required this.collectedAt,
    required this.servedAt,
    required this.cancelledAt,
    required this.fulfillments,
    required this.items,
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
  final DateTime? collectedAt;
  final DateTime? servedAt;
  final DateTime? cancelledAt;
  final List<OrderFulfillment> fulfillments;
  final List<OrderItem> items;

  String get totalLabel => '$currency ${totalAmount.toStringAsFixed(2)}';

  String get tableLabel {
    final table = tableReference?.trim();
    return table == null || table.isEmpty ? 'No table set' : table;
  }

  String get createdLabel => _formatDateTime(createdAt);

  String get itemCountLabel =>
      '${items.length} ${items.length == 1 ? 'item' : 'items'}';

  double get totalQuantity =>
      items.fold(0, (total, item) => total + item.quantity);

  bool get hasPartiallyReady {
    final relevant = fulfillments.where(
      (fulfillment) => fulfillment.status != OrderFulfillmentStatus.cancelled,
    );
    final someReady = relevant.any((fulfillment) => fulfillment.isReady);
    final someNotReady = relevant.any((fulfillment) => !fulfillment.isReady);
    return someReady && someNotReady;
  }

  String get displayStatusLabel {
    if ((status == OrderStatus.open || status == OrderStatus.inProgress) &&
        hasPartiallyReady) {
      return 'Partially ready';
    }
    return status.label;
  }

  bool get canCollect {
    if (status != OrderStatus.ready) {
      return false;
    }
    final relevant = fulfillments
        .where(
          (fulfillment) =>
              fulfillment.status != OrderFulfillmentStatus.cancelled,
        )
        .toList(growable: false);
    if (relevant.isEmpty) {
      return false;
    }
    final allReady = relevant.every((fulfillment) => fulfillment.isReady);
    final someReady = relevant.any(
      (fulfillment) => fulfillment.status == OrderFulfillmentStatus.ready,
    );
    return allReady && someReady;
  }

  bool get canServe => status == OrderStatus.collected;

  bool get canCancel =>
      status == OrderStatus.open &&
      fulfillments.every(
        (fulfillment) => fulfillment.status == OrderFulfillmentStatus.pending,
      );

  factory CustomerOrder.fromJson(Map<String, dynamic> json) {
    final fulfillments = json['fulfillments'];
    final items = json['items'];
    return CustomerOrder(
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
      collectedAt: DateTime.tryParse((json['collectedAt'] as String?) ?? ''),
      servedAt: DateTime.tryParse((json['servedAt'] as String?) ?? ''),
      cancelledAt: DateTime.tryParse((json['cancelledAt'] as String?) ?? ''),
      fulfillments: fulfillments is List
          ? fulfillments
                .whereType<Map<String, dynamic>>()
                .map(OrderFulfillment.fromJson)
                .toList(growable: false)
          : const <OrderFulfillment>[],
      items: items is List
          ? items
                .whereType<Map<String, dynamic>>()
                .map(OrderItem.fromJson)
                .toList(growable: false)
          : const <OrderItem>[],
    );
  }
}

class OrderPage {
  const OrderPage({
    required this.orders,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
  });

  final List<CustomerOrder> orders;
  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  factory OrderPage.fromJson(Map<String, dynamic> json) {
    final rows = json['orders'];
    final pagination = json['pagination'];
    final paginationMap = pagination is Map<String, dynamic>
        ? pagination
        : const <String, dynamic>{};

    return OrderPage(
      orders: rows is List
          ? rows
                .whereType<Map<String, dynamic>>()
                .map(CustomerOrder.fromJson)
                .toList(growable: false)
          : const <CustomerOrder>[],
      page: _asInt(paginationMap['page'], fallback: 1),
      pageSize: _asInt(paginationMap['pageSize'], fallback: 50),
      total: _asInt(paginationMap['total']),
      totalPages: _asInt(paginationMap['totalPages']),
    );
  }
}

class OrderListQuery {
  const OrderListQuery({
    this.view = OrderListView.active,
    this.search,
    this.page = 1,
    this.pageSize = 50,
  });

  final OrderListView view;
  final String? search;
  final int page;
  final int pageSize;

  OrderListQuery copyWith({
    OrderListView? view,
    String? search,
    int? page,
    int? pageSize,
    bool clearSearch = false,
  }) {
    return OrderListQuery(
      view: view ?? this.view,
      search: clearSearch ? null : (search ?? this.search),
      page: page ?? this.page,
      pageSize: pageSize ?? this.pageSize,
    );
  }

  Map<String, String> toQueryParameters() {
    final parameters = <String, String>{
      'view': view.wireValue,
      'page': '$page',
      'pageSize': '$pageSize',
    };
    final term = search?.trim();
    if (term != null && term.isNotEmpty) {
      parameters['search'] = term;
    }
    return parameters;
  }

  @override
  bool operator ==(Object other) {
    return other is OrderListQuery &&
        other.view == view &&
        other.search == search &&
        other.page == page &&
        other.pageSize == pageSize;
  }

  @override
  int get hashCode => Object.hash(view, search, page, pageSize);
}

class CreateOrderItemInput {
  const CreateOrderItemInput({
    required this.productId,
    required this.quantity,
    this.itemNote,
  });

  final String productId;
  final double quantity;
  final String? itemNote;

  Map<String, dynamic> toJson() {
    final note = itemNote?.trim();
    return {
      'productId': productId,
      'quantity': quantity,
      if (note != null && note.isNotEmpty) 'itemNote': note,
    };
  }
}

class CreateOrderInput {
  const CreateOrderInput({
    required this.idempotencyKey,
    required this.items,
    this.tableReference,
    this.notes,
  });

  final String idempotencyKey;
  final String? tableReference;
  final String? notes;
  final List<CreateOrderItemInput> items;

  Map<String, dynamic> toJson() {
    final table = tableReference?.trim();
    final note = notes?.trim();
    return {
      'idempotencyKey': idempotencyKey,
      if (table != null && table.isNotEmpty) 'tableReference': table,
      if (note != null && note.isNotEmpty) 'notes': note,
      'items': items.map((item) => item.toJson()).toList(growable: false),
    };
  }
}

String newOrderIdempotencyKey() {
  final random = Random();
  return 'order-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-'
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
