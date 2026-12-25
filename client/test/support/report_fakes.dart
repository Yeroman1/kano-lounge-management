import 'package:kano_lounge_client/features/reports/domain/report_models.dart';
import 'package:kano_lounge_client/features/reports/domain/report_repository.dart';

Map<String, dynamic> reportMetaJson(String report, {String? preset = 'this_month'}) {
  return {
    'report': report,
    'generatedAt': '2026-12-20T10:00:00.000Z',
    'currency': 'ETB',
    'timezone': 'Africa/Addis_Ababa',
    'range': preset == null
        ? null
        : {
            'timezone': 'Africa/Addis_Ababa',
            'preset': preset,
            'fromDate': '2026-12-01',
            'toDate': '2026-12-20',
            'from': '2026-11-30T21:00:00.000Z',
            'to': '2026-12-20T21:00:00.000Z',
          },
  };
}

Map<String, dynamic> sampleOverviewJson() {
  return {
    'meta': reportMetaJson('overview'),
    'sales': {
      'summary': {
        'totalSales': 1250.5,
        'bakerySales': 900,
        'drinksSales': 350.5,
        'totalQuantityIssued': 12,
        'issueCount': 3,
        'lineCount': 5,
      },
      'series': [
        {
          'bucket': '2026-12-01',
          'sales': 600,
          'bakerySales': 400,
          'drinksSales': 200,
          'quantityIssued': 5,
        },
        {
          'bucket': '2026-12-02',
          'sales': 650.5,
          'bakerySales': 500,
          'drinksSales': 150.5,
          'quantityIssued': 7,
        },
      ],
      'departments': [
        {
          'department': 'bakery',
          'sales': 900,
          'quantityIssued': 8,
          'issueCount': 2,
        },
      ],
      'products': [
        {
          'productId': 'p1',
          'productName': 'Croissant',
          'categoryName': 'Pastry',
          'department': 'bakery',
          'sales': 1250.5,
          'quantityIssued': 12,
          'issueCount': 3,
        },
      ],
    },
    'orders': {
      'summary': {
        'totalOrders': 4,
        'completedOrders': 2,
        'collectedOrders': 1,
        'fulfilledOrders': 3,
        'pendingOrders': 1,
        'cancelledOrders': 1,
        'orderedValue': 700,
        'cancelledOrderValue': 100,
        'issuedValue': 1250.5,
        'completionRate': 0.6667,
      },
      'statusDistribution': [
        {'status': 'served', 'orderCount': 2, 'orderedValue': 500},
        {'status': 'pending', 'orderCount': 1, 'orderedValue': 100},
      ],
      'departments': [],
      'waiters': [],
      'recent': [
        {
          'id': 'o1',
          'orderNumber': 'ORD-001',
          'waiterId': 'w1',
          'waiterName': 'Amina Yusuf',
          'status': 'served',
          'totalAmount': 250,
          'issuedAmount': 250,
          'createdAt': '2026-12-19T08:00:00.000Z',
          'fulfillments': [],
        },
      ],
    },
    'waiters': {
      'summary': {
        'totalWaiters': 2,
        'activeWaiters': 2,
        'outstandingWaiters': 1,
        'totalDebits': 200,
        'totalCredits': 0,
        'totalOutstanding': 120.5,
        'totalBakeryOutstanding': 100.5,
        'totalDrinksOutstanding': 20,
        'periodDebits': 50,
        'periodCredits': 0,
        'paymentsReceived': 0,
      },
      'top': [
        {
          'waiterId': 'w1',
          'waiterName': 'Amina Yusuf',
          'isActive': true,
          'outstandingBalance': 120.5,
          'overallOutstandingBalance': 120.5,
        },
      ],
    },
    'inventoryLevels': {
      'summary': {
        'totalItems': 5,
        'ingredientCount': 3,
        'productCount': 2,
        'lowStockCount': 1,
        'outOfStockCount': 0,
        'inStockCount': 4,
        'totalIngredientValueEtb': 450,
        'ingredientsWithoutCostCount': 1,
      },
      'attention': [
        {
          'itemId': 'i1',
          'itemType': 'ingredient',
          'name': 'Bread Flour',
          'departmentScope': 'bakery',
          'unitOfMeasure': 'kg',
          'quantityOnHand': 2,
          'lowStockThreshold': 5,
          'isLowStock': true,
          'isOutOfStock': false,
          'unitCostEtb': 80,
          'valuationEtb': 160,
          'costSource': 'average',
        },
      ],
    },
    'production': {
      'summary': {
        'totalBatches': 3,
        'completedBatches': 2,
        'inProgressBatches': 1,
        'draftBatches': 0,
        'cancelledBatches': 0,
        'plannedQuantity': 25,
        'actualQuantity': 20,
        'wastageQuantity': 1,
        'netFinishedQuantity': 19,
      },
      'products': [
        {
          'productId': 'p1',
          'productName': 'Croissant',
          'batchCount': 2,
          'actualQuantity': 20,
          'wastageQuantity': 1,
          'netFinishedQuantity': 19,
          'lastCompletedAt': '2026-12-19T10:00:00.000Z',
        },
      ],
      'availability': [],
    },
    'activity': {
      'summary': {'totalEvents': 1, 'distinctActors': 1},
      'rows': [
        {
          'id': 'a1',
          'actorId': 'u1',
          'actorName': 'Admin One',
          'actorRole': 'admin',
          'action': 'inventory.receipt_recorded',
          'entityType': 'inventory_receipt',
          'entityId': 'r1',
          'metadata': {},
          'createdAt': '2026-12-19T09:00:00.000Z',
        },
      ],
    },
  };
}

Map<String, dynamic> sampleSalesJson() {
  return {
    'meta': reportMetaJson('sales'),
    'summary': {
      'totalSales': 1250.5,
      'bakerySales': 900,
      'drinksSales': 350.5,
      'totalQuantityIssued': 12,
      'issueCount': 3,
      'lineCount': 5,
    },
    'series': [
      {
        'bucket': '2026-12-01',
        'sales': 600,
        'bakerySales': 400,
        'drinksSales': 200,
        'quantityIssued': 5,
      },
      {
        'bucket': '2026-12-02',
        'sales': 650.5,
        'bakerySales': 500,
        'drinksSales': 150.5,
        'quantityIssued': 7,
      },
    ],
    'departments': [
      {
        'department': 'bakery',
        'sales': 900,
        'quantityIssued': 8,
        'issueCount': 2,
      },
    ],
    'categories': [
      {
        'categoryName': 'Pastry',
        'sales': 900,
        'quantityIssued': 8,
        'issueCount': 2,
      },
    ],
    'products': [
      {
        'productId': 'p1',
        'productName': 'Croissant',
        'categoryName': 'Pastry',
        'department': 'bakery',
        'sales': 1250.5,
        'quantityIssued': 12,
        'issueCount': 3,
      },
    ],
  };
}

Map<String, dynamic> sampleOrdersJson() {
  return {
    'meta': reportMetaJson('orders'),
    'summary': {
      'totalOrders': 25,
      'completedOrders': 10,
      'collectedOrders': 5,
      'fulfilledOrders': 15,
      'pendingOrders': 12,
      'cancelledOrders': 3,
      'orderedValue': 5000,
      'cancelledOrderValue': 300,
      'issuedValue': 4200,
      'completionRate': 0.4545,
    },
    'statusDistribution': [
      {'status': 'served', 'orderCount': 10, 'orderedValue': 2000},
    ],
    'departments': [],
    'waiters': [],
    'rows': [
      {
        'id': 'o1',
        'orderNumber': 'ORD-001',
        'waiterId': 'w1',
        'waiterName': 'Amina Yusuf',
        'status': 'served',
        'totalAmount': 250,
        'issuedAmount': 250,
        'createdAt': '2026-12-19T08:00:00.000Z',
        'fulfillments': [
          {'department': 'bakery', 'status': 'collected'},
        ],
      },
    ],
    'pagination': {'page': 1, 'pageSize': 20, 'total': 25, 'totalPages': 2},
  };
}

Map<String, dynamic> sampleInventoryLevelsJson() {
  return {
    'meta': reportMetaJson('inventory-levels', preset: null),
    'summary': {
      'totalItems': 2,
      'ingredientCount': 1,
      'productCount': 1,
      'lowStockCount': 1,
      'outOfStockCount': 0,
      'inStockCount': 1,
      'totalIngredientValueEtb': 160,
      'ingredientsWithoutCostCount': 0,
    },
    'rows': [
      {
        'itemId': 'i1',
        'itemType': 'ingredient',
        'name': 'Bread Flour',
        'departmentScope': 'bakery',
        'unitOfMeasure': 'kg',
        'quantityOnHand': 2,
        'lowStockThreshold': 5,
        'isLowStock': true,
        'isOutOfStock': false,
        'unitCostEtb': 80,
        'valuationEtb': 160,
        'costSource': 'average',
      },
    ],
    'pagination': {'page': 1, 'pageSize': 20, 'total': 1, 'totalPages': 1},
  };
}

class FakeReportRepository implements ReportRepository {
  FakeReportRepository({
    this.overview,
    this.sales,
    this.orders,
    this.inventoryLevels,
    this.overviewError,
    this.salesError,
    this.ordersError,
    this.inventoryLevelsError,
    this.exportDownload,
    this.exportError,
  });

  OverviewReport? overview;
  SalesReport? sales;
  OrdersReport? orders;
  InventoryLevelsReport? inventoryLevels;
  Object? overviewError;
  Object? salesError;
  Object? ordersError;
  Object? inventoryLevelsError;
  ReportDownload? exportDownload;
  Object? exportError;

  final overviewQueries = <ReportQuery>[];
  final ordersQueries = <ReportQuery>[];
  final inventoryLevelsQueries = <ReportQuery>[];
  final exportCalls = <({ReportKey report, ReportQuery query, String format})>[];

  @override
  bool get isConfigured => true;

  @override
  Future<OverviewReport> getOverview(ReportQuery query) async {
    overviewQueries.add(query);
    if (overviewError != null) {
      throw overviewError!;
    }
    final report = overview;
    if (report == null) {
      throw StateError('overview not configured');
    }
    return report;
  }

  @override
  Future<SalesReport> getSales(ReportQuery query) async {
    if (salesError != null) {
      throw salesError!;
    }
    final report = sales;
    if (report == null) {
      throw StateError('sales not configured');
    }
    return report;
  }

  @override
  Future<OrdersReport> getOrders(ReportQuery query) async {
    ordersQueries.add(query);
    if (ordersError != null) {
      throw ordersError!;
    }
    final report = orders;
    if (report == null) {
      throw StateError('orders not configured');
    }
    return report;
  }

  @override
  Future<InventoryLevelsReport> getInventoryLevels(ReportQuery query) async {
    inventoryLevelsQueries.add(query);
    if (inventoryLevelsError != null) {
      throw inventoryLevelsError!;
    }
    final report = inventoryLevels;
    if (report == null) {
      throw StateError('inventory levels not configured');
    }
    return report;
  }

  @override
  Future<ReportDownload> exportReport(
    ReportKey report,
    ReportQuery query, {
    String format = 'csv',
  }) async {
    exportCalls.add((report: report, query: query, format: format));
    if (exportError != null) {
      throw exportError!;
    }
    return exportDownload ??
        ReportDownload(
          bytes: const [1, 2, 3],
          filename: 'kano-lounge-${report.wireValue}.$format',
          contentType: format == 'pdf' ? 'application/pdf' : 'text/csv',
          format: format,
          rowCount: 1,
        );
  }

  @override
  Future<ActivityReport> getActivity(ReportQuery query) async =>
      throw UnimplementedError();

  @override
  Future<InventoryMovementsReport> getInventoryMovements(
    ReportQuery query,
  ) async => throw UnimplementedError();

  @override
  Future<InventoryReceiptsReport> getInventoryReceipts(
    ReportQuery query,
  ) async => throw UnimplementedError();

  @override
  Future<ProductsReport> getProducts(ReportQuery query) async =>
      throw UnimplementedError();

  @override
  Future<ProductionReport> getProduction(ReportQuery query) async =>
      throw UnimplementedError();

  @override
  Future<WaiterTransactionsReport> getWaiterTransactions(
    ReportQuery query,
  ) async => throw UnimplementedError();

  @override
  Future<WaitersReport> getWaiters(ReportQuery query) async =>
      throw UnimplementedError();
}

class FakeReportFileSaver implements ReportFileSaver {
  final saved =
      <({String filename, List<int> bytes, String format})>[];

  @override
  Future<String?> save({
    required String filename,
    required List<int> bytes,
    required String format,
  }) async {
    saved.add((filename: filename, bytes: bytes, format: format));
    return '/downloads/$filename';
  }
}
