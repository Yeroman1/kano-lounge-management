enum ReportKey {
  sales('sales', 'Sales', 'Issued sales, trends, and top products'),
  orders('orders', 'Orders', 'Order volume, statuses, and recent orders'),
  products('products', 'Products', 'Product performance and catalog coverage'),
  waiters('waiters', 'Waiters', 'Waiter outstanding balances and activity'),
  waiterTransactions(
    'waiter-transactions',
    'Waiter transactions',
    'Immutable waiter ledger transaction history',
  ),
  inventoryLevels(
    'inventory-levels',
    'Inventory levels',
    'Current ingredient and finished-stock snapshot',
  ),
  inventoryMovements(
    'inventory-movements',
    'Inventory movements',
    'Stock inflows, outflows, and costed movements',
  ),
  inventoryReceipts(
    'inventory-receipts',
    'Inventory receipts',
    'Delivered ingredient receipts and costs',
  ),
  production('production', 'Production', 'Batch output, wastage, and availability'),
  activity('activity', 'Activity', 'Audited employee activity events');

  const ReportKey(this.wireValue, this.label, this.description);

  final String wireValue;
  final String label;
  final String description;

  static ReportKey? fromWire(String? value) {
    for (final key in ReportKey.values) {
      if (key.wireValue == value) {
        return key;
      }
    }
    return null;
  }
}

enum ReportPreset {
  today('today', 'Today'),
  yesterday('yesterday', 'Yesterday'),
  thisWeek('this_week', 'This week'),
  thisMonth('this_month', 'This month'),
  previousMonth('previous_month', 'Previous month'),
  custom('custom', 'Custom range');

  const ReportPreset(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static ReportPreset? fromWire(String? value) {
    for (final preset in ReportPreset.values) {
      if (preset.wireValue == value) {
        return preset;
      }
    }
    return null;
  }
}

const _unset = Object();

String? _cleanString(String? value) {
  if (value == null) {
    return null;
  }
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

class ReportQuery {
  const ReportQuery({
    this.from,
    this.to,
    this.preset,
    this.department,
    this.categoryId,
    this.productId,
    this.waiterId,
    this.employeeId,
    this.bakerId,
    this.actorId,
    this.ingredientId,
    this.status,
    this.sort,
    this.granularity,
    this.includeInactive,
    this.entryType,
    this.itemType,
    this.stockStatus,
    this.movementType,
    this.action,
    this.entityType,
    this.search,
    this.page = 1,
    this.pageSize = 20,
  });

  final String? from;
  final String? to;
  final String? preset;
  final String? department;
  final String? categoryId;
  final String? productId;
  final String? waiterId;
  final String? employeeId;
  final String? bakerId;
  final String? actorId;
  final String? ingredientId;
  final String? status;
  final String? sort;
  final String? granularity;
  final bool? includeInactive;
  final String? entryType;
  final String? itemType;
  final String? stockStatus;
  final String? movementType;
  final String? action;
  final String? entityType;
  final String? search;
  final int page;
  final int pageSize;

  bool get isCustomRange => from != null || to != null;

  Map<String, String> toQueryParameters({
    bool includePaging = true,
    bool includeDate = true,
  }) {
    final params = <String, String>{};
    void put(String key, String? value) {
      final cleaned = _cleanString(value);
      if (cleaned != null) {
        params[key] = cleaned;
      }
    }

    if (includeDate) {
      if (_cleanString(from) != null || _cleanString(to) != null) {
        put('from', from);
        put('to', to);
      } else {
        put('preset', preset);
      }
    }
    put('department', department);
    put('categoryId', categoryId);
    put('productId', productId);
    put('waiterId', waiterId);
    put('employeeId', employeeId);
    put('bakerId', bakerId);
    put('actorId', actorId);
    put('ingredientId', ingredientId);
    put('status', status);
    put('sort', sort);
    put('granularity', granularity);
    if (includeInactive != null) {
      params['includeInactive'] = includeInactive! ? 'true' : 'false';
    }
    put('entryType', entryType);
    put('itemType', itemType);
    put('stockStatus', stockStatus);
    put('movementType', movementType);
    put('action', action);
    put('entityType', entityType);
    put('search', search);
    if (includePaging) {
      params['page'] = '$page';
      params['pageSize'] = '$pageSize';
    }
    return params;
  }

  ReportQuery copyWith({
    Object? from = _unset,
    Object? to = _unset,
    Object? preset = _unset,
    Object? department = _unset,
    Object? categoryId = _unset,
    Object? productId = _unset,
    Object? waiterId = _unset,
    Object? employeeId = _unset,
    Object? bakerId = _unset,
    Object? actorId = _unset,
    Object? ingredientId = _unset,
    Object? status = _unset,
    Object? sort = _unset,
    Object? granularity = _unset,
    Object? includeInactive = _unset,
    Object? entryType = _unset,
    Object? itemType = _unset,
    Object? stockStatus = _unset,
    Object? movementType = _unset,
    Object? action = _unset,
    Object? entityType = _unset,
    Object? search = _unset,
    int? page,
    int? pageSize,
  }) {
    String? text(Object? value, String? current) {
      if (identical(value, _unset)) {
        return current;
      }
      return _cleanString(value as String?);
    }

    return ReportQuery(
      from: text(from, this.from),
      to: text(to, this.to),
      preset: text(preset, this.preset),
      department: text(department, this.department),
      categoryId: text(categoryId, this.categoryId),
      productId: text(productId, this.productId),
      waiterId: text(waiterId, this.waiterId),
      employeeId: text(employeeId, this.employeeId),
      bakerId: text(bakerId, this.bakerId),
      actorId: text(actorId, this.actorId),
      ingredientId: text(ingredientId, this.ingredientId),
      status: text(status, this.status),
      sort: text(sort, this.sort),
      granularity: text(granularity, this.granularity),
      includeInactive: identical(includeInactive, _unset)
          ? this.includeInactive
          : includeInactive as bool?,
      entryType: text(entryType, this.entryType),
      itemType: text(itemType, this.itemType),
      stockStatus: text(stockStatus, this.stockStatus),
      movementType: text(movementType, this.movementType),
      action: text(action, this.action),
      entityType: text(entityType, this.entityType),
      search: text(search, this.search),
      page: page ?? this.page,
      pageSize: pageSize ?? this.pageSize,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ReportQuery &&
        other.from == from &&
        other.to == to &&
        other.preset == preset &&
        other.department == department &&
        other.categoryId == categoryId &&
        other.productId == productId &&
        other.waiterId == waiterId &&
        other.employeeId == employeeId &&
        other.bakerId == bakerId &&
        other.actorId == actorId &&
        other.ingredientId == ingredientId &&
        other.status == status &&
        other.sort == sort &&
        other.granularity == granularity &&
        other.includeInactive == includeInactive &&
        other.entryType == entryType &&
        other.itemType == itemType &&
        other.stockStatus == stockStatus &&
        other.movementType == movementType &&
        other.action == action &&
        other.entityType == entityType &&
        other.search == search &&
        other.page == page &&
        other.pageSize == pageSize;
  }

  @override
  int get hashCode => Object.hashAll([
    from,
    to,
    preset,
    department,
    categoryId,
    productId,
    waiterId,
    employeeId,
    bakerId,
    actorId,
    ingredientId,
    status,
    sort,
    granularity,
    includeInactive,
    entryType,
    itemType,
    stockStatus,
    movementType,
    action,
    entityType,
    search,
    page,
    pageSize,
  ]);
}

double _asDouble(Object? value) {
  if (value is num) {
    return value.toDouble();
  }
  if (value is String) {
    return double.tryParse(value) ?? 0;
  }
  return 0;
}

double? _asNullableDouble(Object? value) {
  if (value == null) {
    return null;
  }
  if (value is num) {
    return value.toDouble();
  }
  if (value is String) {
    return double.tryParse(value);
  }
  return null;
}

int _asInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value) ?? 0;
  }
  return 0;
}

String _asString(Object? value, [String fallback = '']) {
  return value is String ? value : fallback;
}

String? _asNullableString(Object? value) {
  return value is String ? value : null;
}

bool _asBool(Object? value) {
  return value == true;
}

DateTime? _asDate(Object? value) {
  if (value is String) {
    return DateTime.tryParse(value);
  }
  return null;
}

Map<String, dynamic> _asMap(Object? value) {
  if (value is Map<String, dynamic>) {
    return value;
  }
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), item));
  }
  return const <String, dynamic>{};
}

List<Map<String, dynamic>> _asMapList(Object? value) {
  if (value is! List) {
    return const [];
  }
  return value.map(_asMap).toList(growable: false);
}

class ReportDateRange {
  const ReportDateRange({
    required this.timezone,
    required this.fromDate,
    required this.toDate,
    required this.from,
    required this.to,
    this.preset,
  });

  final String timezone;
  final String? preset;
  final String fromDate;
  final String toDate;
  final DateTime from;
  final DateTime to;

  String get presetLabel {
    final value = ReportPreset.fromWire(preset);
    return value?.label ?? 'Custom range';
  }

  factory ReportDateRange.fromJson(Map<String, dynamic> json) {
    return ReportDateRange(
      timezone: _asString(json['timezone'], 'Africa/Addis_Ababa'),
      preset: _asNullableString(json['preset']),
      fromDate: _asString(json['fromDate']),
      toDate: _asString(json['toDate']),
      from: _asDate(json['from']) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      to: _asDate(json['to']) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

class ReportMeta {
  const ReportMeta({
    required this.report,
    required this.generatedAt,
    required this.currency,
    required this.timezone,
    this.range,
  });

  final String report;
  final DateTime generatedAt;
  final String currency;
  final String timezone;
  final ReportDateRange? range;

  factory ReportMeta.fromJson(Map<String, dynamic> json) {
    final range = json['range'];
    return ReportMeta(
      report: _asString(json['report']),
      generatedAt:
          _asDate(json['generatedAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      currency: _asString(json['currency'], 'ETB'),
      timezone: _asString(json['timezone'], 'Africa/Addis_Ababa'),
      range: range is Map ? ReportDateRange.fromJson(_asMap(range)) : null,
    );
  }
}

class ReportPagination {
  const ReportPagination({
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
  });

  final int page;
  final int pageSize;
  final int total;
  final int totalPages;

  bool get hasPrevious => page > 1;
  bool get hasNext => page < totalPages;

  factory ReportPagination.fromJson(Map<String, dynamic> json) {
    return ReportPagination(
      page: _asInt(json['page']),
      pageSize: _asInt(json['pageSize']),
      total: _asInt(json['total']),
      totalPages: _asInt(json['totalPages']),
    );
  }
}

// --- Sales -----------------------------------------------------------------

class SalesSummary {
  const SalesSummary({
    required this.totalSales,
    required this.bakerySales,
    required this.drinksSales,
    required this.totalQuantityIssued,
    required this.issueCount,
    required this.lineCount,
  });

  final double totalSales;
  final double bakerySales;
  final double drinksSales;
  final double totalQuantityIssued;
  final int issueCount;
  final int lineCount;

  factory SalesSummary.fromJson(Map<String, dynamic> json) {
    return SalesSummary(
      totalSales: _asDouble(json['totalSales']),
      bakerySales: _asDouble(json['bakerySales']),
      drinksSales: _asDouble(json['drinksSales']),
      totalQuantityIssued: _asDouble(json['totalQuantityIssued']),
      issueCount: _asInt(json['issueCount']),
      lineCount: _asInt(json['lineCount']),
    );
  }
}

class SalesSeriesPoint {
  const SalesSeriesPoint({
    required this.bucket,
    required this.sales,
    required this.bakerySales,
    required this.drinksSales,
    required this.quantityIssued,
  });

  final String bucket;
  final double sales;
  final double bakerySales;
  final double drinksSales;
  final double quantityIssued;

  factory SalesSeriesPoint.fromJson(Map<String, dynamic> json) {
    return SalesSeriesPoint(
      bucket: _asString(json['bucket']),
      sales: _asDouble(json['sales']),
      bakerySales: _asDouble(json['bakerySales']),
      drinksSales: _asDouble(json['drinksSales']),
      quantityIssued: _asDouble(json['quantityIssued']),
    );
  }
}

class SalesDepartmentRow {
  const SalesDepartmentRow({
    required this.department,
    required this.sales,
    required this.quantityIssued,
    required this.issueCount,
  });

  final String department;
  final double sales;
  final double quantityIssued;
  final int issueCount;

  factory SalesDepartmentRow.fromJson(Map<String, dynamic> json) {
    return SalesDepartmentRow(
      department: _asString(json['department']),
      sales: _asDouble(json['sales']),
      quantityIssued: _asDouble(json['quantityIssued']),
      issueCount: _asInt(json['issueCount']),
    );
  }
}

class SalesCategoryRow {
  const SalesCategoryRow({
    required this.categoryName,
    required this.sales,
    required this.quantityIssued,
    required this.issueCount,
  });

  final String categoryName;
  final double sales;
  final double quantityIssued;
  final int issueCount;

  factory SalesCategoryRow.fromJson(Map<String, dynamic> json) {
    return SalesCategoryRow(
      categoryName: _asString(json['categoryName']),
      sales: _asDouble(json['sales']),
      quantityIssued: _asDouble(json['quantityIssued']),
      issueCount: _asInt(json['issueCount']),
    );
  }
}

class SalesProductRow {
  const SalesProductRow({
    required this.productId,
    required this.productName,
    required this.categoryName,
    required this.department,
    required this.sales,
    required this.quantityIssued,
    required this.issueCount,
  });

  final String productId;
  final String productName;
  final String categoryName;
  final String department;
  final double sales;
  final double quantityIssued;
  final int issueCount;

  factory SalesProductRow.fromJson(Map<String, dynamic> json) {
    return SalesProductRow(
      productId: _asString(json['productId']),
      productName: _asString(json['productName']),
      categoryName: _asString(json['categoryName']),
      department: _asString(json['department']),
      sales: _asDouble(json['sales']),
      quantityIssued: _asDouble(json['quantityIssued']),
      issueCount: _asInt(json['issueCount']),
    );
  }
}

class SalesReport {
  const SalesReport({
    required this.meta,
    required this.summary,
    required this.series,
    required this.departments,
    required this.categories,
    required this.products,
  });

  final ReportMeta meta;
  final SalesSummary summary;
  final List<SalesSeriesPoint> series;
  final List<SalesDepartmentRow> departments;
  final List<SalesCategoryRow> categories;
  final List<SalesProductRow> products;

  factory SalesReport.fromJson(Map<String, dynamic> json) {
    return SalesReport(
      meta: ReportMeta.fromJson(_asMap(json['meta'])),
      summary: SalesSummary.fromJson(_asMap(json['summary'])),
      series: _asMapList(json['series'])
          .map(SalesSeriesPoint.fromJson)
          .toList(growable: false),
      departments: _asMapList(json['departments'])
          .map(SalesDepartmentRow.fromJson)
          .toList(growable: false),
      categories: _asMapList(json['categories'])
          .map(SalesCategoryRow.fromJson)
          .toList(growable: false),
      products: _asMapList(json['products'])
          .map(SalesProductRow.fromJson)
          .toList(growable: false),
    );
  }
}

// --- Orders ----------------------------------------------------------------

class OrdersSummary {
  const OrdersSummary({
    required this.totalOrders,
    required this.completedOrders,
    required this.collectedOrders,
    required this.fulfilledOrders,
    required this.pendingOrders,
    required this.cancelledOrders,
    required this.orderedValue,
    required this.cancelledOrderValue,
    required this.issuedValue,
    required this.completionRate,
  });

  final int totalOrders;
  final int completedOrders;
  final int collectedOrders;
  final int fulfilledOrders;
  final int pendingOrders;
  final int cancelledOrders;
  final double orderedValue;
  final double cancelledOrderValue;
  final double issuedValue;
  final double completionRate;

  factory OrdersSummary.fromJson(Map<String, dynamic> json) {
    return OrdersSummary(
      totalOrders: _asInt(json['totalOrders']),
      completedOrders: _asInt(json['completedOrders']),
      collectedOrders: _asInt(json['collectedOrders']),
      fulfilledOrders: _asInt(json['fulfilledOrders']),
      pendingOrders: _asInt(json['pendingOrders']),
      cancelledOrders: _asInt(json['cancelledOrders']),
      orderedValue: _asDouble(json['orderedValue']),
      cancelledOrderValue: _asDouble(json['cancelledOrderValue']),
      issuedValue: _asDouble(json['issuedValue']),
      completionRate: _asDouble(json['completionRate']),
    );
  }
}

class OrderStatusRow {
  const OrderStatusRow({
    required this.status,
    required this.orderCount,
    required this.orderedValue,
  });

  final String status;
  final int orderCount;
  final double orderedValue;

  factory OrderStatusRow.fromJson(Map<String, dynamic> json) {
    return OrderStatusRow(
      status: _asString(json['status']),
      orderCount: _asInt(json['orderCount']),
      orderedValue: _asDouble(json['orderedValue']),
    );
  }
}

class OrdersDepartmentRow {
  const OrdersDepartmentRow({
    required this.department,
    required this.orderCount,
    required this.orderedValue,
    required this.quantityOrdered,
  });

  final String department;
  final int orderCount;
  final double orderedValue;
  final double quantityOrdered;

  factory OrdersDepartmentRow.fromJson(Map<String, dynamic> json) {
    return OrdersDepartmentRow(
      department: _asString(json['department']),
      orderCount: _asInt(json['orderCount']),
      orderedValue: _asDouble(json['orderedValue']),
      quantityOrdered: _asDouble(json['quantityOrdered']),
    );
  }
}

class OrdersWaiterRow {
  const OrdersWaiterRow({
    required this.waiterId,
    required this.waiterName,
    required this.orderCount,
    required this.completedOrders,
    required this.pendingOrders,
    required this.cancelledOrders,
    required this.orderedValue,
  });

  final String waiterId;
  final String waiterName;
  final int orderCount;
  final int completedOrders;
  final int pendingOrders;
  final int cancelledOrders;
  final double orderedValue;

  factory OrdersWaiterRow.fromJson(Map<String, dynamic> json) {
    return OrdersWaiterRow(
      waiterId: _asString(json['waiterId']),
      waiterName: _asString(json['waiterName']),
      orderCount: _asInt(json['orderCount']),
      completedOrders: _asInt(json['completedOrders']),
      pendingOrders: _asInt(json['pendingOrders']),
      cancelledOrders: _asInt(json['cancelledOrders']),
      orderedValue: _asDouble(json['orderedValue']),
    );
  }
}

class OrderFulfillmentRow {
  const OrderFulfillmentRow({
    required this.department,
    required this.status,
    required this.handledById,
    required this.issuedAt,
  });

  final String department;
  final String status;
  final String? handledById;
  final DateTime? issuedAt;

  factory OrderFulfillmentRow.fromJson(Map<String, dynamic> json) {
    return OrderFulfillmentRow(
      department: _asString(json['department']),
      status: _asString(json['status']),
      handledById: _asNullableString(json['handledById']),
      issuedAt: _asDate(json['issuedAt']),
    );
  }
}

class OrderReportRow {
  const OrderReportRow({
    required this.id,
    required this.orderNumber,
    required this.waiterId,
    required this.waiterName,
    required this.tableReference,
    required this.notes,
    required this.status,
    required this.totalAmount,
    required this.issuedAmount,
    required this.createdAt,
    required this.updatedAt,
    required this.collectedAt,
    required this.servedAt,
    required this.cancelledAt,
    required this.fulfillments,
  });

  final String id;
  final String orderNumber;
  final String waiterId;
  final String waiterName;
  final String? tableReference;
  final String? notes;
  final String status;
  final double totalAmount;
  final double issuedAmount;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? collectedAt;
  final DateTime? servedAt;
  final DateTime? cancelledAt;
  final List<OrderFulfillmentRow> fulfillments;

  factory OrderReportRow.fromJson(Map<String, dynamic> json) {
    return OrderReportRow(
      id: _asString(json['id']),
      orderNumber: _asString(json['orderNumber']),
      waiterId: _asString(json['waiterId']),
      waiterName: _asString(json['waiterName']),
      tableReference: _asNullableString(json['tableReference']),
      notes: _asNullableString(json['notes']),
      status: _asString(json['status']),
      totalAmount: _asDouble(json['totalAmount']),
      issuedAmount: _asDouble(json['issuedAmount']),
      createdAt: _asDate(json['createdAt']),
      updatedAt: _asDate(json['updatedAt']),
      collectedAt: _asDate(json['collectedAt']),
      servedAt: _asDate(json['servedAt']),
      cancelledAt: _asDate(json['cancelledAt']),
      fulfillments: _asMapList(json['fulfillments'])
          .map(OrderFulfillmentRow.fromJson)
          .toList(growable: false),
    );
  }
}

class OrdersReport {
  const OrdersReport({
    required this.meta,
    required this.summary,
    required this.statusDistribution,
    required this.departments,
    required this.waiters,
    required this.rows,
    required this.pagination,
  });

  final ReportMeta meta;
  final OrdersSummary summary;
  final List<OrderStatusRow> statusDistribution;
  final List<OrdersDepartmentRow> departments;
  final List<OrdersWaiterRow> waiters;
  final List<OrderReportRow> rows;
  final ReportPagination pagination;

  factory OrdersReport.fromJson(Map<String, dynamic> json) {
    return OrdersReport(
      meta: ReportMeta.fromJson(_asMap(json['meta'])),
      summary: OrdersSummary.fromJson(_asMap(json['summary'])),
      statusDistribution: _asMapList(json['statusDistribution'])
          .map(OrderStatusRow.fromJson)
          .toList(growable: false),
      departments: _asMapList(json['departments'])
          .map(OrdersDepartmentRow.fromJson)
          .toList(growable: false),
      waiters: _asMapList(json['waiters'])
          .map(OrdersWaiterRow.fromJson)
          .toList(growable: false),
      rows: _asMapList(json['rows'])
          .map(OrderReportRow.fromJson)
          .toList(growable: false),
      pagination: ReportPagination.fromJson(_asMap(json['pagination'])),
    );
  }
}

// --- Products --------------------------------------------------------------

class ProductsSummary {
  const ProductsSummary({
    required this.totalProducts,
    required this.productsWithSales,
    required this.totalSales,
    required this.totalQuantityIssued,
  });

  final int totalProducts;
  final int productsWithSales;
  final double totalSales;
  final double totalQuantityIssued;

  factory ProductsSummary.fromJson(Map<String, dynamic> json) {
    return ProductsSummary(
      totalProducts: _asInt(json['totalProducts']),
      productsWithSales: _asInt(json['productsWithSales']),
      totalSales: _asDouble(json['totalSales']),
      totalQuantityIssued: _asDouble(json['totalQuantityIssued']),
    );
  }
}

class ProductCategoryRow {
  const ProductCategoryRow({
    required this.categoryName,
    required this.sales,
    required this.quantityIssued,
    required this.issueCount,
  });

  final String categoryName;
  final double sales;
  final double quantityIssued;
  final int issueCount;

  factory ProductCategoryRow.fromJson(Map<String, dynamic> json) {
    return ProductCategoryRow(
      categoryName: _asString(json['categoryName']),
      sales: _asDouble(json['sales']),
      quantityIssued: _asDouble(json['quantityIssued']),
      issueCount: _asInt(json['issueCount']),
    );
  }
}

class ProductReportRow {
  const ProductReportRow({
    required this.productId,
    required this.productName,
    required this.currentProductName,
    required this.categoryId,
    required this.categoryName,
    required this.currentCategoryName,
    required this.department,
    required this.sales,
    required this.quantityIssued,
    required this.issueCount,
    required this.orderCount,
    required this.lastIssuedAt,
    required this.isActive,
    required this.isAvailable,
  });

  final String productId;
  final String productName;
  final String currentProductName;
  final String categoryId;
  final String categoryName;
  final String currentCategoryName;
  final String department;
  final double sales;
  final double quantityIssued;
  final int issueCount;
  final int orderCount;
  final DateTime? lastIssuedAt;
  final bool isActive;
  final bool isAvailable;

  factory ProductReportRow.fromJson(Map<String, dynamic> json) {
    return ProductReportRow(
      productId: _asString(json['productId']),
      productName: _asString(json['productName']),
      currentProductName: _asString(json['currentProductName'], _asString(json['productName'])),
      categoryId: _asString(json['categoryId']),
      categoryName: _asString(json['categoryName']),
      currentCategoryName: _asString(json['currentCategoryName'], _asString(json['categoryName'])),
      department: _asString(json['department']),
      sales: _asDouble(json['sales']),
      quantityIssued: _asDouble(json['quantityIssued']),
      issueCount: _asInt(json['issueCount']),
      orderCount: _asInt(json['orderCount']),
      lastIssuedAt: _asDate(json['lastIssuedAt']),
      isActive: _asBool(json['isActive']),
      isAvailable: _asBool(json['isAvailable']),
    );
  }
}

class ProductsReport {
  const ProductsReport({
    required this.meta,
    required this.summary,
    required this.categories,
    required this.rows,
    required this.pagination,
  });

  final ReportMeta meta;
  final ProductsSummary summary;
  final List<ProductCategoryRow> categories;
  final List<ProductReportRow> rows;
  final ReportPagination pagination;

  factory ProductsReport.fromJson(Map<String, dynamic> json) {
    return ProductsReport(
      meta: ReportMeta.fromJson(_asMap(json['meta'])),
      summary: ProductsSummary.fromJson(_asMap(json['summary'])),
      categories: _asMapList(json['categories'])
          .map(ProductCategoryRow.fromJson)
          .toList(growable: false),
      rows: _asMapList(json['rows'])
          .map(ProductReportRow.fromJson)
          .toList(growable: false),
      pagination: ReportPagination.fromJson(_asMap(json['pagination'])),
    );
  }
}

// --- Waiters ---------------------------------------------------------------

class WaitersSummary {
  const WaitersSummary({
    required this.totalWaiters,
    required this.activeWaiters,
    required this.outstandingWaiters,
    required this.totalDebits,
    required this.totalCredits,
    required this.totalOutstanding,
    required this.totalBakeryOutstanding,
    required this.totalDrinksOutstanding,
    required this.periodDebits,
    required this.periodCredits,
    required this.paymentsReceived,
  });

  final int totalWaiters;
  final int activeWaiters;
  final int outstandingWaiters;
  final double totalDebits;
  final double totalCredits;
  final double totalOutstanding;
  final double totalBakeryOutstanding;
  final double totalDrinksOutstanding;
  final double periodDebits;
  final double periodCredits;
  final double paymentsReceived;

  factory WaitersSummary.fromJson(Map<String, dynamic> json) {
    return WaitersSummary(
      totalWaiters: _asInt(json['totalWaiters']),
      activeWaiters: _asInt(json['activeWaiters']),
      outstandingWaiters: _asInt(json['outstandingWaiters']),
      totalDebits: _asDouble(json['totalDebits']),
      totalCredits: _asDouble(json['totalCredits']),
      totalOutstanding: _asDouble(json['totalOutstanding']),
      totalBakeryOutstanding: _asDouble(json['totalBakeryOutstanding']),
      totalDrinksOutstanding: _asDouble(json['totalDrinksOutstanding']),
      periodDebits: _asDouble(json['periodDebits']),
      periodCredits: _asDouble(json['periodCredits']),
      paymentsReceived: _asDouble(json['paymentsReceived']),
    );
  }
}

class WaiterReportRow {
  const WaiterReportRow({
    required this.waiterId,
    required this.waiterName,
    required this.isActive,
    required this.outstandingBalance,
    required this.totalDebits,
    required this.totalCredits,
    required this.overallOutstandingBalance,
    required this.bakeryDebits,
    required this.bakeryCredits,
    required this.bakeryOutstanding,
    required this.drinksDebits,
    required this.drinksCredits,
    required this.drinksOutstanding,
    required this.entryCount,
    required this.lastEntryAt,
    required this.periodDebits,
    required this.periodCredits,
    required this.paymentsReceived,
    required this.periodEntryCount,
  });

  final String waiterId;
  final String waiterName;
  final bool isActive;
  final double outstandingBalance;
  final double totalDebits;
  final double totalCredits;
  final double overallOutstandingBalance;
  final double bakeryDebits;
  final double bakeryCredits;
  final double bakeryOutstanding;
  final double drinksDebits;
  final double drinksCredits;
  final double drinksOutstanding;
  final int entryCount;
  final DateTime? lastEntryAt;
  final double periodDebits;
  final double periodCredits;
  final double paymentsReceived;
  final int periodEntryCount;

  factory WaiterReportRow.fromJson(Map<String, dynamic> json) {
    return WaiterReportRow(
      waiterId: _asString(json['waiterId']),
      waiterName: _asString(json['waiterName']),
      isActive: _asBool(json['isActive']),
      outstandingBalance: _asDouble(json['outstandingBalance']),
      totalDebits: _asDouble(json['totalDebits']),
      totalCredits: _asDouble(json['totalCredits']),
      overallOutstandingBalance: _asDouble(json['overallOutstandingBalance']),
      bakeryDebits: _asDouble(json['bakeryDebits']),
      bakeryCredits: _asDouble(json['bakeryCredits']),
      bakeryOutstanding: _asDouble(json['bakeryOutstanding']),
      drinksDebits: _asDouble(json['drinksDebits']),
      drinksCredits: _asDouble(json['drinksCredits']),
      drinksOutstanding: _asDouble(json['drinksOutstanding']),
      entryCount: _asInt(json['entryCount']),
      lastEntryAt: _asDate(json['lastEntryAt']),
      periodDebits: _asDouble(json['periodDebits']),
      periodCredits: _asDouble(json['periodCredits']),
      paymentsReceived: _asDouble(json['paymentsReceived']),
      periodEntryCount: _asInt(json['periodEntryCount']),
    );
  }
}

class WaitersReport {
  const WaitersReport({
    required this.meta,
    required this.summary,
    required this.rows,
    required this.pagination,
  });

  final ReportMeta meta;
  final WaitersSummary summary;
  final List<WaiterReportRow> rows;
  final ReportPagination pagination;

  factory WaitersReport.fromJson(Map<String, dynamic> json) {
    return WaitersReport(
      meta: ReportMeta.fromJson(_asMap(json['meta'])),
      summary: WaitersSummary.fromJson(_asMap(json['summary'])),
      rows: _asMapList(json['rows'])
          .map(WaiterReportRow.fromJson)
          .toList(growable: false),
      pagination: ReportPagination.fromJson(_asMap(json['pagination'])),
    );
  }
}

// --- Waiter transactions ---------------------------------------------------

class WaiterTransactionsSummary {
  const WaiterTransactionsSummary({
    required this.totalEntries,
    required this.totalDebits,
    required this.totalCredits,
    required this.netChange,
    required this.paymentsReceived,
  });

  final int totalEntries;
  final double totalDebits;
  final double totalCredits;
  final double netChange;
  final double paymentsReceived;

  factory WaiterTransactionsSummary.fromJson(Map<String, dynamic> json) {
    return WaiterTransactionsSummary(
      totalEntries: _asInt(json['totalEntries']),
      totalDebits: _asDouble(json['totalDebits']),
      totalCredits: _asDouble(json['totalCredits']),
      netChange: _asDouble(json['netChange']),
      paymentsReceived: _asDouble(json['paymentsReceived']),
    );
  }
}

class WaiterTransactionReportRow {
  const WaiterTransactionReportRow({
    required this.id,
    required this.waiterId,
    required this.waiterName,
    required this.entryType,
    required this.direction,
    required this.amount,
    required this.department,
    required this.orderId,
    required this.orderNumber,
    required this.referenceNote,
    required this.sourceType,
    required this.recordedById,
    required this.recordedByName,
    required this.createdAt,
  });

  final String id;
  final String waiterId;
  final String waiterName;
  final String entryType;
  final String direction;
  final double amount;
  final String department;
  final String? orderId;
  final String? orderNumber;
  final String? referenceNote;
  final String sourceType;
  final String recordedById;
  final String recordedByName;
  final DateTime? createdAt;

  factory WaiterTransactionReportRow.fromJson(Map<String, dynamic> json) {
    return WaiterTransactionReportRow(
      id: _asString(json['id']),
      waiterId: _asString(json['waiterId']),
      waiterName: _asString(json['waiterName']),
      entryType: _asString(json['entryType']),
      direction: _asString(json['direction']),
      amount: _asDouble(json['amount']),
      department: _asString(json['department']),
      orderId: _asNullableString(json['orderId']),
      orderNumber: _asNullableString(json['orderNumber']),
      referenceNote: _asNullableString(json['referenceNote']),
      sourceType: _asString(json['sourceType']),
      recordedById: _asString(json['recordedById']),
      recordedByName: _asString(json['recordedByName']),
      createdAt: _asDate(json['createdAt']),
    );
  }
}

class WaiterTransactionsReport {
  const WaiterTransactionsReport({
    required this.meta,
    required this.summary,
    required this.rows,
    required this.pagination,
  });

  final ReportMeta meta;
  final WaiterTransactionsSummary summary;
  final List<WaiterTransactionReportRow> rows;
  final ReportPagination pagination;

  factory WaiterTransactionsReport.fromJson(Map<String, dynamic> json) {
    return WaiterTransactionsReport(
      meta: ReportMeta.fromJson(_asMap(json['meta'])),
      summary: WaiterTransactionsSummary.fromJson(_asMap(json['summary'])),
      rows: _asMapList(json['rows'])
          .map(WaiterTransactionReportRow.fromJson)
          .toList(growable: false),
      pagination: ReportPagination.fromJson(_asMap(json['pagination'])),
    );
  }
}

// --- Inventory levels ------------------------------------------------------

class InventoryLevelsSummary {
  const InventoryLevelsSummary({
    required this.totalItems,
    required this.ingredientCount,
    required this.productCount,
    required this.lowStockCount,
    required this.outOfStockCount,
    required this.inStockCount,
    required this.totalIngredientValueEtb,
    required this.ingredientsWithoutCostCount,
  });

  final int totalItems;
  final int ingredientCount;
  final int productCount;
  final int lowStockCount;
  final int outOfStockCount;
  final int inStockCount;
  final double totalIngredientValueEtb;
  final int ingredientsWithoutCostCount;

  factory InventoryLevelsSummary.fromJson(Map<String, dynamic> json) {
    return InventoryLevelsSummary(
      totalItems: _asInt(json['totalItems']),
      ingredientCount: _asInt(json['ingredientCount']),
      productCount: _asInt(json['productCount']),
      lowStockCount: _asInt(json['lowStockCount']),
      outOfStockCount: _asInt(json['outOfStockCount']),
      inStockCount: _asInt(json['inStockCount']),
      totalIngredientValueEtb: _asDouble(json['totalIngredientValueEtb']),
      ingredientsWithoutCostCount: _asInt(json['ingredientsWithoutCostCount']),
    );
  }
}

class InventoryLevelRow {
  const InventoryLevelRow({
    required this.itemId,
    required this.itemType,
    required this.name,
    required this.departmentScope,
    required this.department,
    required this.categoryId,
    required this.categoryName,
    required this.unitOfMeasure,
    required this.quantityOnHand,
    required this.lowStockThreshold,
    required this.isLowStock,
    required this.isOutOfStock,
    required this.unitCostEtb,
    required this.costSource,
    required this.valuationEtb,
  });

  final String itemId;
  final String itemType;
  final String name;
  final String? departmentScope;
  final String? department;
  final String? categoryId;
  final String? categoryName;
  final String unitOfMeasure;
  final double quantityOnHand;
  final double lowStockThreshold;
  final bool isLowStock;
  final bool isOutOfStock;
  final double? unitCostEtb;
  final String costSource;
  final double? valuationEtb;

  String get stockStatus {
    if (isOutOfStock) {
      return 'Out of stock';
    }
    if (isLowStock) {
      return 'Low stock';
    }
    return 'In stock';
  }

  String get scope => departmentScope ?? department ?? '';

  factory InventoryLevelRow.fromJson(Map<String, dynamic> json) {
    return InventoryLevelRow(
      itemId: _asString(json['itemId']),
      itemType: _asString(json['itemType']),
      name: _asString(json['name']),
      departmentScope: _asNullableString(json['departmentScope']),
      department: _asNullableString(json['department']),
      categoryId: _asNullableString(json['categoryId']),
      categoryName: _asNullableString(json['categoryName']),
      unitOfMeasure: _asString(json['unitOfMeasure'], 'unit'),
      quantityOnHand: _asDouble(json['quantityOnHand']),
      lowStockThreshold: _asDouble(json['lowStockThreshold']),
      isLowStock: _asBool(json['isLowStock']),
      isOutOfStock: _asBool(json['isOutOfStock']),
      unitCostEtb: _asNullableDouble(json['unitCostEtb']),
      costSource: _asString(json['costSource'], 'none'),
      valuationEtb: _asNullableDouble(json['valuationEtb']),
    );
  }
}

class InventoryLevelsReport {
  const InventoryLevelsReport({
    required this.meta,
    required this.summary,
    required this.rows,
    required this.pagination,
  });

  final ReportMeta meta;
  final InventoryLevelsSummary summary;
  final List<InventoryLevelRow> rows;
  final ReportPagination pagination;

  factory InventoryLevelsReport.fromJson(Map<String, dynamic> json) {
    return InventoryLevelsReport(
      meta: ReportMeta.fromJson(_asMap(json['meta'])),
      summary: InventoryLevelsSummary.fromJson(_asMap(json['summary'])),
      rows: _asMapList(json['rows'])
          .map(InventoryLevelRow.fromJson)
          .toList(growable: false),
      pagination: ReportPagination.fromJson(_asMap(json['pagination'])),
    );
  }
}

// --- Inventory movements ---------------------------------------------------

class InventoryMovementsSummary {
  const InventoryMovementsSummary({
    required this.totalMovements,
    required this.totalCostEtb,
    required this.movementsWithoutCostCount,
  });

  final int totalMovements;
  final double totalCostEtb;
  final int movementsWithoutCostCount;

  factory InventoryMovementsSummary.fromJson(Map<String, dynamic> json) {
    return InventoryMovementsSummary(
      totalMovements: _asInt(json['totalMovements']),
      totalCostEtb: _asDouble(json['totalCostEtb']),
      movementsWithoutCostCount: _asInt(json['movementsWithoutCostCount']),
    );
  }
}

class MovementTypeRow {
  const MovementTypeRow({
    required this.movementType,
    required this.movementCount,
    required this.totalCostEtb,
  });

  final String movementType;
  final int movementCount;
  final double totalCostEtb;

  factory MovementTypeRow.fromJson(Map<String, dynamic> json) {
    return MovementTypeRow(
      movementType: _asString(json['movementType']),
      movementCount: _asInt(json['movementCount']),
      totalCostEtb: _asDouble(json['totalCostEtb']),
    );
  }
}

class MovementItemRow {
  const MovementItemRow({
    required this.itemType,
    required this.itemId,
    required this.itemName,
    required this.unitOfMeasure,
    required this.movementCount,
    required this.quantityIn,
    required this.quantityOut,
    required this.netQuantity,
    required this.totalCostEtb,
  });

  final String itemType;
  final String itemId;
  final String itemName;
  final String unitOfMeasure;
  final int movementCount;
  final double quantityIn;
  final double quantityOut;
  final double netQuantity;
  final double totalCostEtb;

  factory MovementItemRow.fromJson(Map<String, dynamic> json) {
    return MovementItemRow(
      itemType: _asString(json['itemType']),
      itemId: _asString(json['itemId']),
      itemName: _asString(json['itemName']),
      unitOfMeasure: _asString(json['unitOfMeasure'], 'unit'),
      movementCount: _asInt(json['movementCount']),
      quantityIn: _asDouble(json['quantityIn']),
      quantityOut: _asDouble(json['quantityOut']),
      netQuantity: _asDouble(json['netQuantity']),
      totalCostEtb: _asDouble(json['totalCostEtb']),
    );
  }
}

class MovementReportRow {
  const MovementReportRow({
    required this.id,
    required this.itemType,
    required this.itemId,
    required this.ingredientId,
    required this.productId,
    required this.itemName,
    required this.unitOfMeasure,
    required this.departmentScope,
    required this.movementType,
    required this.quantityDelta,
    required this.balanceAfter,
    required this.previousBalance,
    required this.inputQuantity,
    required this.inputUnit,
    required this.unitCostEtb,
    required this.totalCostEtb,
    required this.referenceType,
    required this.referenceId,
    required this.reason,
    required this.recordedById,
    required this.recordedByName,
    required this.createdAt,
  });

  final String id;
  final String itemType;
  final String itemId;
  final String? ingredientId;
  final String? productId;
  final String itemName;
  final String unitOfMeasure;
  final String? departmentScope;
  final String movementType;
  final double quantityDelta;
  final double balanceAfter;
  final double previousBalance;
  final double inputQuantity;
  final String inputUnit;
  final double? unitCostEtb;
  final double? totalCostEtb;
  final String? referenceType;
  final String? referenceId;
  final String? reason;
  final String recordedById;
  final String recordedByName;
  final DateTime? createdAt;

  factory MovementReportRow.fromJson(Map<String, dynamic> json) {
    return MovementReportRow(
      id: _asString(json['id']),
      itemType: _asString(json['itemType']),
      itemId: _asString(json['itemId']),
      ingredientId: _asNullableString(json['ingredientId']),
      productId: _asNullableString(json['productId']),
      itemName: _asString(json['itemName']),
      unitOfMeasure: _asString(json['unitOfMeasure'], 'unit'),
      departmentScope: _asNullableString(json['departmentScope']),
      movementType: _asString(json['movementType']),
      quantityDelta: _asDouble(json['quantityDelta']),
      balanceAfter: _asDouble(json['balanceAfter']),
      previousBalance: _asDouble(json['previousBalance']),
      inputQuantity: _asDouble(json['inputQuantity']),
      inputUnit: _asString(json['inputUnit']),
      unitCostEtb: _asNullableDouble(json['unitCostEtb']),
      totalCostEtb: _asNullableDouble(json['totalCostEtb']),
      referenceType: _asNullableString(json['referenceType']),
      referenceId: _asNullableString(json['referenceId']),
      reason: _asNullableString(json['reason']),
      recordedById: _asString(json['recordedById']),
      recordedByName: _asString(json['recordedByName']),
      createdAt: _asDate(json['createdAt']),
    );
  }
}

class InventoryMovementsReport {
  const InventoryMovementsReport({
    required this.meta,
    required this.summary,
    required this.byType,
    required this.items,
    required this.rows,
    required this.pagination,
  });

  final ReportMeta meta;
  final InventoryMovementsSummary summary;
  final List<MovementTypeRow> byType;
  final List<MovementItemRow> items;
  final List<MovementReportRow> rows;
  final ReportPagination pagination;

  factory InventoryMovementsReport.fromJson(Map<String, dynamic> json) {
    return InventoryMovementsReport(
      meta: ReportMeta.fromJson(_asMap(json['meta'])),
      summary: InventoryMovementsSummary.fromJson(_asMap(json['summary'])),
      byType: _asMapList(json['byType'])
          .map(MovementTypeRow.fromJson)
          .toList(growable: false),
      items: _asMapList(json['items'])
          .map(MovementItemRow.fromJson)
          .toList(growable: false),
      rows: _asMapList(json['rows'])
          .map(MovementReportRow.fromJson)
          .toList(growable: false),
      pagination: ReportPagination.fromJson(_asMap(json['pagination'])),
    );
  }
}

// --- Inventory receipts ----------------------------------------------------

class InventoryReceiptsSummary {
  const InventoryReceiptsSummary({
    required this.totalReceipts,
    required this.totalCostEtb,
    required this.receiptsWithoutCostCount,
    required this.distinctIngredients,
    required this.partialDeliveries,
  });

  final int totalReceipts;
  final double totalCostEtb;
  final int receiptsWithoutCostCount;
  final int distinctIngredients;
  final int partialDeliveries;

  factory InventoryReceiptsSummary.fromJson(Map<String, dynamic> json) {
    return InventoryReceiptsSummary(
      totalReceipts: _asInt(json['totalReceipts']),
      totalCostEtb: _asDouble(json['totalCostEtb']),
      receiptsWithoutCostCount: _asInt(json['receiptsWithoutCostCount']),
      distinctIngredients: _asInt(json['distinctIngredients']),
      partialDeliveries: _asInt(json['partialDeliveries']),
    );
  }
}

class ReceiptReportRow {
  const ReceiptReportRow({
    required this.id,
    required this.ingredientId,
    required this.ingredientName,
    required this.departmentScope,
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
    required this.receivedById,
    required this.receivedByName,
  });

  final String id;
  final String ingredientId;
  final String ingredientName;
  final String departmentScope;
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
  final String receivedById;
  final String receivedByName;

  factory ReceiptReportRow.fromJson(Map<String, dynamic> json) {
    return ReceiptReportRow(
      id: _asString(json['id']),
      ingredientId: _asString(json['ingredientId']),
      ingredientName: _asString(json['ingredientName']),
      departmentScope: _asString(json['departmentScope']),
      quantityReceived: _asDouble(json['quantityReceived']),
      unitOfMeasure: _asString(json['unitOfMeasure']),
      baseQuantity: _asDouble(json['baseQuantity']),
      ingredientUnit: _asString(json['ingredientUnit']),
      supplierName: _asNullableString(json['supplierName']),
      totalCostEtb: _asNullableDouble(json['totalCostEtb']),
      unitCostEtb: _asNullableDouble(json['unitCostEtb']),
      receivedAt: _asDate(json['receivedAt']),
      deliveryReference: _asNullableString(json['deliveryReference']),
      isPartialDelivery: _asBool(json['isPartialDelivery']),
      notes: _asNullableString(json['notes']),
      receivedById: _asString(json['receivedById']),
      receivedByName: _asString(json['receivedByName']),
    );
  }
}

class InventoryReceiptsReport {
  const InventoryReceiptsReport({
    required this.meta,
    required this.summary,
    required this.rows,
    required this.pagination,
  });

  final ReportMeta meta;
  final InventoryReceiptsSummary summary;
  final List<ReceiptReportRow> rows;
  final ReportPagination pagination;

  factory InventoryReceiptsReport.fromJson(Map<String, dynamic> json) {
    return InventoryReceiptsReport(
      meta: ReportMeta.fromJson(_asMap(json['meta'])),
      summary: InventoryReceiptsSummary.fromJson(_asMap(json['summary'])),
      rows: _asMapList(json['rows'])
          .map(ReceiptReportRow.fromJson)
          .toList(growable: false),
      pagination: ReportPagination.fromJson(_asMap(json['pagination'])),
    );
  }
}

// --- Production ------------------------------------------------------------

class ProductionSummary {
  const ProductionSummary({
    required this.totalBatches,
    required this.completedBatches,
    required this.inProgressBatches,
    required this.draftBatches,
    required this.cancelledBatches,
    required this.plannedQuantity,
    required this.actualQuantity,
    required this.wastageQuantity,
    required this.netFinishedQuantity,
  });

  final int totalBatches;
  final int completedBatches;
  final int inProgressBatches;
  final int draftBatches;
  final int cancelledBatches;
  final double plannedQuantity;
  final double actualQuantity;
  final double wastageQuantity;
  final double netFinishedQuantity;

  factory ProductionSummary.fromJson(Map<String, dynamic> json) {
    return ProductionSummary(
      totalBatches: _asInt(json['totalBatches']),
      completedBatches: _asInt(json['completedBatches']),
      inProgressBatches: _asInt(json['inProgressBatches']),
      draftBatches: _asInt(json['draftBatches']),
      cancelledBatches: _asInt(json['cancelledBatches']),
      plannedQuantity: _asDouble(json['plannedQuantity']),
      actualQuantity: _asDouble(json['actualQuantity']),
      wastageQuantity: _asDouble(json['wastageQuantity']),
      netFinishedQuantity: _asDouble(json['netFinishedQuantity']),
    );
  }
}

class ProductionProductRow {
  const ProductionProductRow({
    required this.productId,
    required this.productName,
    required this.batchCount,
    required this.actualQuantity,
    required this.wastageQuantity,
    required this.netFinishedQuantity,
    required this.lastCompletedAt,
  });

  final String productId;
  final String productName;
  final int batchCount;
  final double actualQuantity;
  final double wastageQuantity;
  final double netFinishedQuantity;
  final DateTime? lastCompletedAt;

  factory ProductionProductRow.fromJson(Map<String, dynamic> json) {
    return ProductionProductRow(
      productId: _asString(json['productId']),
      productName: _asString(json['productName']),
      batchCount: _asInt(json['batchCount']),
      actualQuantity: _asDouble(json['actualQuantity']),
      wastageQuantity: _asDouble(json['wastageQuantity']),
      netFinishedQuantity: _asDouble(json['netFinishedQuantity']),
      lastCompletedAt: _asDate(json['lastCompletedAt']),
    );
  }
}

class ProductionIngredientRow {
  const ProductionIngredientRow({
    required this.ingredientId,
    required this.ingredientName,
    required this.unitOfMeasure,
    required this.quantityUsed,
    required this.batchCount,
  });

  final String ingredientId;
  final String ingredientName;
  final String unitOfMeasure;
  final double quantityUsed;
  final int batchCount;

  factory ProductionIngredientRow.fromJson(Map<String, dynamic> json) {
    return ProductionIngredientRow(
      ingredientId: _asString(json['ingredientId']),
      ingredientName: _asString(json['ingredientName']),
      unitOfMeasure: _asString(json['unitOfMeasure'], 'unit'),
      quantityUsed: _asDouble(json['quantityUsed']),
      batchCount: _asInt(json['batchCount']),
    );
  }
}

class ProductionAvailabilityRow {
  const ProductionAvailabilityRow({
    required this.productId,
    required this.productName,
    required this.categoryName,
    required this.unitOfMeasure,
    required this.quantityOnHand,
    required this.lowStockThreshold,
    required this.isLowStock,
    required this.isOutOfStock,
  });

  final String productId;
  final String productName;
  final String categoryName;
  final String unitOfMeasure;
  final double quantityOnHand;
  final double lowStockThreshold;
  final bool isLowStock;
  final bool isOutOfStock;

  String get stockStatus {
    if (isOutOfStock) {
      return 'Out of stock';
    }
    if (isLowStock) {
      return 'Low stock';
    }
    return 'In stock';
  }

  factory ProductionAvailabilityRow.fromJson(Map<String, dynamic> json) {
    return ProductionAvailabilityRow(
      productId: _asString(json['productId']),
      productName: _asString(json['productName']),
      categoryName: _asString(json['categoryName']),
      unitOfMeasure: _asString(json['unitOfMeasure'], 'unit'),
      quantityOnHand: _asDouble(json['quantityOnHand']),
      lowStockThreshold: _asDouble(json['lowStockThreshold']),
      isLowStock: _asBool(json['isLowStock']),
      isOutOfStock: _asBool(json['isOutOfStock']),
    );
  }
}

class ProductionBatchRow {
  const ProductionBatchRow({
    required this.id,
    required this.batchCode,
    required this.productId,
    required this.productName,
    required this.productUnit,
    required this.bakerId,
    required this.bakerName,
    required this.status,
    required this.plannedQuantity,
    required this.actualQuantity,
    required this.wastageQuantity,
    required this.netFinishedQuantity,
    required this.producedAt,
    required this.completedAt,
    required this.completedByName,
    required this.notes,
  });

  final String id;
  final String batchCode;
  final String productId;
  final String productName;
  final String productUnit;
  final String bakerId;
  final String bakerName;
  final String status;
  final double plannedQuantity;
  final double actualQuantity;
  final double wastageQuantity;
  final double netFinishedQuantity;
  final DateTime? producedAt;
  final DateTime? completedAt;
  final String? completedByName;
  final String? notes;

  factory ProductionBatchRow.fromJson(Map<String, dynamic> json) {
    return ProductionBatchRow(
      id: _asString(json['id']),
      batchCode: _asString(json['batchCode']),
      productId: _asString(json['productId']),
      productName: _asString(json['productName']),
      productUnit: _asString(json['productUnit'], 'unit'),
      bakerId: _asString(json['bakerId']),
      bakerName: _asString(json['bakerName']),
      status: _asString(json['status']),
      plannedQuantity: _asDouble(json['plannedQuantity']),
      actualQuantity: _asDouble(json['actualQuantity']),
      wastageQuantity: _asDouble(json['wastageQuantity']),
      netFinishedQuantity: _asDouble(json['netFinishedQuantity']),
      producedAt: _asDate(json['producedAt']),
      completedAt: _asDate(json['completedAt']),
      completedByName: _asNullableString(json['completedByName']),
      notes: _asNullableString(json['notes']),
    );
  }
}

class ProductionReport {
  const ProductionReport({
    required this.meta,
    required this.summary,
    required this.products,
    required this.ingredients,
    required this.availability,
    required this.rows,
    required this.pagination,
  });

  final ReportMeta meta;
  final ProductionSummary summary;
  final List<ProductionProductRow> products;
  final List<ProductionIngredientRow> ingredients;
  final List<ProductionAvailabilityRow> availability;
  final List<ProductionBatchRow> rows;
  final ReportPagination pagination;

  factory ProductionReport.fromJson(Map<String, dynamic> json) {
    return ProductionReport(
      meta: ReportMeta.fromJson(_asMap(json['meta'])),
      summary: ProductionSummary.fromJson(_asMap(json['summary'])),
      products: _asMapList(json['products'])
          .map(ProductionProductRow.fromJson)
          .toList(growable: false),
      ingredients: _asMapList(json['ingredients'])
          .map(ProductionIngredientRow.fromJson)
          .toList(growable: false),
      availability: _asMapList(json['availability'])
          .map(ProductionAvailabilityRow.fromJson)
          .toList(growable: false),
      rows: _asMapList(json['rows'])
          .map(ProductionBatchRow.fromJson)
          .toList(growable: false),
      pagination: ReportPagination.fromJson(_asMap(json['pagination'])),
    );
  }
}

// --- Activity --------------------------------------------------------------

class ActivitySummary {
  const ActivitySummary({required this.totalEvents, required this.distinctActors});

  final int totalEvents;
  final int distinctActors;

  factory ActivitySummary.fromJson(Map<String, dynamic> json) {
    return ActivitySummary(
      totalEvents: _asInt(json['totalEvents']),
      distinctActors: _asInt(json['distinctActors']),
    );
  }
}

class ActivityActionRow {
  const ActivityActionRow({
    required this.action,
    required this.eventCount,
    required this.lastEventAt,
  });

  final String action;
  final int eventCount;
  final DateTime? lastEventAt;

  factory ActivityActionRow.fromJson(Map<String, dynamic> json) {
    return ActivityActionRow(
      action: _asString(json['action']),
      eventCount: _asInt(json['eventCount']),
      lastEventAt: _asDate(json['lastEventAt']),
    );
  }
}

class ActivityActorRow {
  const ActivityActorRow({
    required this.actorId,
    required this.actorName,
    required this.actorRole,
    required this.eventCount,
    required this.lastEventAt,
  });

  final String actorId;
  final String actorName;
  final String actorRole;
  final int eventCount;
  final DateTime? lastEventAt;

  factory ActivityActorRow.fromJson(Map<String, dynamic> json) {
    return ActivityActorRow(
      actorId: _asString(json['actorId']),
      actorName: _asString(json['actorName']),
      actorRole: _asString(json['actorRole']),
      eventCount: _asInt(json['eventCount']),
      lastEventAt: _asDate(json['lastEventAt']),
    );
  }
}

class ActivityReportRow {
  const ActivityReportRow({
    required this.id,
    required this.actorId,
    required this.actorName,
    required this.actorRole,
    required this.action,
    required this.entityType,
    required this.entityId,
    required this.metadata,
    required this.createdAt,
  });

  final String id;
  final String actorId;
  final String actorName;
  final String actorRole;
  final String action;
  final String entityType;
  final String? entityId;
  final Map<String, dynamic> metadata;
  final DateTime? createdAt;

  factory ActivityReportRow.fromJson(Map<String, dynamic> json) {
    return ActivityReportRow(
      id: _asString(json['id']),
      actorId: _asString(json['actorId']),
      actorName: _asString(json['actorName']),
      actorRole: _asString(json['actorRole']),
      action: _asString(json['action']),
      entityType: _asString(json['entityType']),
      entityId: _asNullableString(json['entityId']),
      metadata: _asMap(json['metadata']),
      createdAt: _asDate(json['createdAt']),
    );
  }
}

class ActivityReport {
  const ActivityReport({
    required this.meta,
    required this.summary,
    required this.actions,
    required this.actors,
    required this.rows,
    required this.pagination,
  });

  final ReportMeta meta;
  final ActivitySummary summary;
  final List<ActivityActionRow> actions;
  final List<ActivityActorRow> actors;
  final List<ActivityReportRow> rows;
  final ReportPagination pagination;

  factory ActivityReport.fromJson(Map<String, dynamic> json) {
    return ActivityReport(
      meta: ReportMeta.fromJson(_asMap(json['meta'])),
      summary: ActivitySummary.fromJson(_asMap(json['summary'])),
      actions: _asMapList(json['actions'])
          .map(ActivityActionRow.fromJson)
          .toList(growable: false),
      actors: _asMapList(json['actors'])
          .map(ActivityActorRow.fromJson)
          .toList(growable: false),
      rows: _asMapList(json['rows'])
          .map(ActivityReportRow.fromJson)
          .toList(growable: false),
      pagination: ReportPagination.fromJson(_asMap(json['pagination'])),
    );
  }
}

// --- Overview --------------------------------------------------------------

class OverviewSales {
  const OverviewSales({
    required this.summary,
    required this.series,
    required this.departments,
    required this.products,
  });

  final SalesSummary summary;
  final List<SalesSeriesPoint> series;
  final List<SalesDepartmentRow> departments;
  final List<SalesProductRow> products;

  factory OverviewSales.fromJson(Map<String, dynamic> json) {
    return OverviewSales(
      summary: SalesSummary.fromJson(_asMap(json['summary'])),
      series: _asMapList(json['series'])
          .map(SalesSeriesPoint.fromJson)
          .toList(growable: false),
      departments: _asMapList(json['departments'])
          .map(SalesDepartmentRow.fromJson)
          .toList(growable: false),
      products: _asMapList(json['products'])
          .map(SalesProductRow.fromJson)
          .toList(growable: false),
    );
  }
}

class OverviewOrders {
  const OverviewOrders({
    required this.summary,
    required this.statusDistribution,
    required this.departments,
    required this.waiters,
    required this.recent,
  });

  final OrdersSummary summary;
  final List<OrderStatusRow> statusDistribution;
  final List<OrdersDepartmentRow> departments;
  final List<OrdersWaiterRow> waiters;
  final List<OrderReportRow> recent;

  factory OverviewOrders.fromJson(Map<String, dynamic> json) {
    return OverviewOrders(
      summary: OrdersSummary.fromJson(_asMap(json['summary'])),
      statusDistribution: _asMapList(json['statusDistribution'])
          .map(OrderStatusRow.fromJson)
          .toList(growable: false),
      departments: _asMapList(json['departments'])
          .map(OrdersDepartmentRow.fromJson)
          .toList(growable: false),
      waiters: _asMapList(json['waiters'])
          .map(OrdersWaiterRow.fromJson)
          .toList(growable: false),
      recent: _asMapList(json['recent'])
          .map(OrderReportRow.fromJson)
          .toList(growable: false),
    );
  }
}

class OverviewWaiters {
  const OverviewWaiters({required this.summary, required this.top});

  final WaitersSummary summary;
  final List<WaiterReportRow> top;

  factory OverviewWaiters.fromJson(Map<String, dynamic> json) {
    return OverviewWaiters(
      summary: WaitersSummary.fromJson(_asMap(json['summary'])),
      top: _asMapList(json['top'])
          .map(WaiterReportRow.fromJson)
          .toList(growable: false),
    );
  }
}

class OverviewInventoryLevels {
  const OverviewInventoryLevels({
    required this.summary,
    required this.attention,
  });

  final InventoryLevelsSummary summary;
  final List<InventoryLevelRow> attention;

  factory OverviewInventoryLevels.fromJson(Map<String, dynamic> json) {
    return OverviewInventoryLevels(
      summary: InventoryLevelsSummary.fromJson(_asMap(json['summary'])),
      attention: _asMapList(json['attention'])
          .map(InventoryLevelRow.fromJson)
          .toList(growable: false),
    );
  }
}

class OverviewProduction {
  const OverviewProduction({
    required this.summary,
    required this.products,
    required this.availability,
  });

  final ProductionSummary summary;
  final List<ProductionProductRow> products;
  final List<ProductionAvailabilityRow> availability;

  factory OverviewProduction.fromJson(Map<String, dynamic> json) {
    return OverviewProduction(
      summary: ProductionSummary.fromJson(_asMap(json['summary'])),
      products: _asMapList(json['products'])
          .map(ProductionProductRow.fromJson)
          .toList(growable: false),
      availability: _asMapList(json['availability'])
          .map(ProductionAvailabilityRow.fromJson)
          .toList(growable: false),
    );
  }
}

class OverviewActivity {
  const OverviewActivity({required this.summary, required this.rows});

  final ActivitySummary summary;
  final List<ActivityReportRow> rows;

  factory OverviewActivity.fromJson(Map<String, dynamic> json) {
    return OverviewActivity(
      summary: ActivitySummary.fromJson(_asMap(json['summary'])),
      rows: _asMapList(json['rows'])
          .map(ActivityReportRow.fromJson)
          .toList(growable: false),
    );
  }
}

class OverviewReport {
  const OverviewReport({
    required this.meta,
    required this.sales,
    required this.orders,
    required this.waiters,
    required this.inventoryLevels,
    required this.production,
    required this.activity,
  });

  final ReportMeta meta;
  final OverviewSales sales;
  final OverviewOrders orders;
  final OverviewWaiters waiters;
  final OverviewInventoryLevels inventoryLevels;
  final OverviewProduction production;
  final OverviewActivity activity;

  factory OverviewReport.fromJson(Map<String, dynamic> json) {
    return OverviewReport(
      meta: ReportMeta.fromJson(_asMap(json['meta'])),
      sales: OverviewSales.fromJson(_asMap(json['sales'])),
      orders: OverviewOrders.fromJson(_asMap(json['orders'])),
      waiters: OverviewWaiters.fromJson(_asMap(json['waiters'])),
      inventoryLevels: OverviewInventoryLevels.fromJson(
        _asMap(json['inventoryLevels']),
      ),
      production: OverviewProduction.fromJson(_asMap(json['production'])),
      activity: OverviewActivity.fromJson(_asMap(json['activity'])),
    );
  }
}

