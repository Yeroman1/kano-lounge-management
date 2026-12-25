import 'dart:convert';

import '../../../core/utils/formatters.dart';
import '../domain/report_labels.dart';
import '../domain/report_models.dart';
import '../domain/report_repository.dart';

class ReportViewRequest {
  const ReportViewRequest({required this.report, required this.query});

  final ReportKey report;
  final ReportQuery query;

  @override
  bool operator ==(Object other) {
    return other is ReportViewRequest &&
        other.report == report &&
        other.query == query;
  }

  @override
  int get hashCode => Object.hash(report, query);
}

class ReportViewMetric {
  const ReportViewMetric(this.label, this.value);

  final String label;
  final String value;
}

class ReportViewBreakdown {
  const ReportViewBreakdown({
    required this.title,
    required this.columns,
    required this.rows,
  });

  final String title;
  final List<String> columns;
  final List<List<String>> rows;
}

class ReportChartPoint {
  const ReportChartPoint({required this.label, required this.value});

  final String label;
  final double value;
}

class ReportChartData {
  const ReportChartData({
    required this.title,
    required this.points,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<ReportChartPoint> points;
}

class ReportViewData {
  const ReportViewData({
    required this.meta,
    required this.metrics,
    required this.columns,
    required this.rows,
    required this.notes,
    this.pagination,
    this.breakdowns = const [],
    this.chart,
    this.emptyMessage = 'No records match the selected filters.',
  });

  final ReportMeta meta;
  final List<ReportViewMetric> metrics;
  final List<ReportViewBreakdown> breakdowns;
  final ReportChartData? chart;
  final List<String> columns;
  final List<List<String>> rows;
  final ReportPagination? pagination;
  final List<String> notes;
  final String emptyMessage;

  int get totalRows => pagination?.total ?? rows.length;
}

Future<ReportViewData> loadReportView(
  ReportRepository repository,
  ReportKey report,
  ReportQuery query,
) async {
  switch (report) {
    case ReportKey.sales:
      return salesReportToView(await repository.getSales(query));
    case ReportKey.orders:
      return ordersReportToView(await repository.getOrders(query));
    case ReportKey.products:
      return productsReportToView(await repository.getProducts(query));
    case ReportKey.waiters:
      return waitersReportToView(await repository.getWaiters(query));
    case ReportKey.waiterTransactions:
      return waiterTransactionsReportToView(
        await repository.getWaiterTransactions(query),
      );
    case ReportKey.inventoryLevels:
      return inventoryLevelsReportToView(
        await repository.getInventoryLevels(query),
      );
    case ReportKey.inventoryMovements:
      return inventoryMovementsReportToView(
        await repository.getInventoryMovements(query),
      );
    case ReportKey.inventoryReceipts:
      return inventoryReceiptsReportToView(
        await repository.getInventoryReceipts(query),
      );
    case ReportKey.production:
      return productionReportToView(await repository.getProduction(query));
    case ReportKey.activity:
      return activityReportToView(await repository.getActivity(query));
  }
}

ReportViewData salesReportToView(SalesReport report) {
  final commission = report.summary;
  return ReportViewData(
    meta: report.meta,
    metrics: [
      ReportViewMetric('Total sales (issued)', formatEtb(commission.totalSales)),
      ReportViewMetric('Bakery sales', formatEtb(commission.bakerySales)),
      ReportViewMetric('Drinks sales', formatEtb(commission.drinksSales)),
      ReportViewMetric(
        'Quantity issued',
        formatQuantity(commission.totalQuantityIssued),
      ),
      ReportViewMetric('Issues', '${commission.issueCount}'),
      ReportViewMetric('Issue lines', '${commission.lineCount}'),
    ],
    chart: ReportChartData(
      title: 'Sales trend',
      subtitle: 'Issued sales value by bucket (ETB)',
      points: [
        for (final point in report.series)
          ReportChartPoint(
            label: formatShortDateLabel(point.bucket),
            value: point.sales,
          ),
      ],
    ),
    breakdowns: [
      ReportViewBreakdown(
        title: 'By department',
        columns: const ['Department', 'Sales (ETB)', 'Qty issued', 'Issues'],
        rows: [
          for (final row in report.departments)
            [
              formatDepartment(row.department),
              formatMoney(row.sales),
              formatQuantity(row.quantityIssued),
              '${row.issueCount}',
            ],
        ],
      ),
      ReportViewBreakdown(
        title: 'By category',
        columns: const ['Category', 'Sales (ETB)', 'Qty issued', 'Issues'],
        rows: [
          for (final row in report.categories)
            [
              row.categoryName,
              formatMoney(row.sales),
              formatQuantity(row.quantityIssued),
              '${row.issueCount}',
            ],
        ],
      ),
    ],
    columns: const [
      'Product',
      'Category',
      'Department',
      'Qty issued',
      'Sales (ETB)',
      'Issues',
    ],
    rows: [
      for (final row in report.products)
        [
          row.productName,
          row.categoryName,
          formatDepartment(row.department),
          formatQuantity(row.quantityIssued),
          formatMoney(row.sales),
          '${row.issueCount}',
        ],
    ],
    notes: const [
      'Sales means issued value: fulfillment issue line totals for issues created in the selected range. It is not ordered order value.',
      'Top product rows show up to 20 products by issued sales for the selected filters.',
    ],
  );
}

ReportViewData ordersReportToView(OrdersReport report) {
  final summary = report.summary;
  return ReportViewData(
    meta: report.meta,
    metrics: [
      ReportViewMetric('Total orders', '${summary.totalOrders}'),
      ReportViewMetric('Completed (served)', '${summary.completedOrders}'),
      ReportViewMetric('Collected', '${summary.collectedOrders}'),
      ReportViewMetric('Pending', '${summary.pendingOrders}'),
      ReportViewMetric('Cancelled', '${summary.cancelledOrders}'),
      ReportViewMetric(
        'Ordered value',
        formatEtb(summary.orderedValue),
      ),
      ReportViewMetric('Issued value', formatEtb(summary.issuedValue)),
      ReportViewMetric(
        'Completion rate',
        formatPercent(summary.completionRate),
      ),
    ],
    chart: ReportChartData(
      title: 'Orders by status',
      subtitle: 'Order count per status',
      points: [
        for (final row in report.statusDistribution)
          ReportChartPoint(
            label: formatOrderStatus(row.status),
            value: row.orderCount.toDouble(),
          ),
      ],
    ),
    breakdowns: [
      ReportViewBreakdown(
        title: 'By department',
        columns: const ['Department', 'Orders', 'Ordered value (ETB)', 'Qty ordered'],
        rows: [
          for (final row in report.departments)
            [
              formatDepartment(row.department),
              '${row.orderCount}',
              formatMoney(row.orderedValue),
              formatQuantity(row.quantityOrdered),
            ],
        ],
      ),
      ReportViewBreakdown(
        title: 'By waiter',
        columns: const ['Waiter', 'Orders', 'Completed', 'Pending', 'Cancelled', 'Ordered value (ETB)'],
        rows: [
          for (final row in report.waiters)
            [
              row.waiterName,
              '${row.orderCount}',
              '${row.completedOrders}',
              '${row.pendingOrders}',
              '${row.cancelledOrders}',
              formatMoney(row.orderedValue),
            ],
        ],
      ),
    ],
    columns: const [
      'Order',
      'Status',
      'Waiter',
      'Table',
      'Fulfillments',
      'Ordered (ETB)',
      'Issued (ETB)',
      'Created (EAT)',
      'Notes',
    ],
    rows: [
      for (final row in report.rows)
        [
          row.orderNumber,
          formatOrderStatus(row.status),
          row.waiterName,
          row.tableReference ?? '',
          row.fulfillments
              .map((f) => '${formatDepartment(f.department)}: ${formatOrderStatus(f.status)}')
              .join('; '),
          formatMoney(row.totalAmount),
          formatMoney(row.issuedAmount),
          formatReportDateTime(row.createdAt),
          row.notes ?? '',
        ],
    ],
    pagination: report.pagination,
    notes: const [
      'Completed order = status served. Fulfilled = collected or served. Pending = open, in_progress, or ready.',
      'Completion rate = served orders / (total orders - cancelled orders). Ordered value excludes cancelled orders.',
    ],
  );
}

ReportViewData productsReportToView(ProductsReport report) {
  final summary = report.summary;
  return ReportViewData(
    meta: report.meta,
    metrics: [
      ReportViewMetric('Total products', '${summary.totalProducts}'),
      ReportViewMetric('Products with sales', '${summary.productsWithSales}'),
      ReportViewMetric('Total sales', formatEtb(summary.totalSales)),
      ReportViewMetric(
        'Quantity issued',
        formatQuantity(summary.totalQuantityIssued),
      ),
    ],
    chart: ReportChartData(
      title: 'Top products by issued sales',
      subtitle: 'First 8 rows in the current sort order (ETB)',
      points: [
        for (final row in report.rows.take(8))
          ReportChartPoint(label: row.productName, value: row.sales),
      ],
    ),
    breakdowns: [
      ReportViewBreakdown(
        title: 'By category',
        columns: const ['Category', 'Sales (ETB)', 'Qty issued', 'Issues'],
        rows: [
          for (final row in report.categories)
            [
              row.categoryName,
              formatMoney(row.sales),
              formatQuantity(row.quantityIssued),
              '${row.issueCount}',
            ],
        ],
      ),
    ],
    columns: const [
      'Product (snapshot)',
      'Current name',
      'Category',
      'Department',
      'Qty issued',
      'Sales (ETB)',
      'Issues',
      'Orders',
      'Active',
      'Available',
      'Last issued (EAT)',
    ],
    rows: [
      for (final row in report.rows)
        [
          row.productName,
          row.currentProductName,
          row.categoryName,
          formatDepartment(row.department),
          formatQuantity(row.quantityIssued),
          formatMoney(row.sales),
          '${row.issueCount}',
          '${row.orderCount}',
          formatYesNo(row.isActive),
          formatYesNo(row.isAvailable),
          formatReportDateTime(row.lastIssuedAt, empty: 'Never'),
        ],
    ],
    pagination: report.pagination,
    notes: const [
      'Includes all menu products, including products with zero sales in the selected range.',
      'Product and category names reflect the latest issue snapshot in range; current catalog names are shown separately.',
    ],
  );
}

ReportViewData waitersReportToView(WaitersReport report) {
  final summary = report.summary;
  return ReportViewData(
    meta: report.meta,
    metrics: [
      ReportViewMetric('Total waiters', '${summary.totalWaiters}'),
      ReportViewMetric('Active waiters', '${summary.activeWaiters}'),
      ReportViewMetric('With outstanding', '${summary.outstandingWaiters}'),
      ReportViewMetric('Total outstanding', formatEtb(summary.totalOutstanding)),
      ReportViewMetric(
        'Bakery outstanding',
        formatEtb(summary.totalBakeryOutstanding),
      ),
      ReportViewMetric(
        'Drinks outstanding',
        formatEtb(summary.totalDrinksOutstanding),
      ),
      ReportViewMetric('Period debits', formatEtb(summary.periodDebits)),
      ReportViewMetric('Period credits', formatEtb(summary.periodCredits)),
      ReportViewMetric(
        'Payments received',
        formatEtb(summary.paymentsReceived),
      ),
    ],
    columns: const [
      'Waiter',
      'Active',
      'Outstanding (scope)',
      'Overall outstanding',
      'Period debits',
      'Period credits',
      'Payments received',
      'Period entries',
      'Lifetime entries',
      'Last entry (EAT)',
    ],
    rows: [
      for (final row in report.rows)
        [
          row.waiterName,
          formatYesNo(row.isActive),
          formatMoney(row.outstandingBalance),
          formatMoney(row.overallOutstandingBalance),
          formatMoney(row.periodDebits),
          formatMoney(row.periodCredits),
          formatMoney(row.paymentsReceived),
          '${row.periodEntryCount}',
          '${row.entryCount}',
          formatReportDateTime(row.lastEntryAt, empty: 'Never'),
        ],
    ],
    pagination: report.pagination,
    notes: const [
      'Outstanding balances are current all-time values and are not limited to the selected date range.',
      'Payments received counts ledger credits with entry type credit_settlement. No settlement-writing workflow exists yet.',
    ],
  );
}

ReportViewData waiterTransactionsReportToView(WaiterTransactionsReport report) {
  final summary = report.summary;
  return ReportViewData(
    meta: report.meta,
    metrics: [
      ReportViewMetric('Total entries', '${summary.totalEntries}'),
      ReportViewMetric('Total debits', formatEtb(summary.totalDebits)),
      ReportViewMetric('Total credits', formatEtb(summary.totalCredits)),
      ReportViewMetric('Net change', formatEtb(summary.netChange)),
      ReportViewMetric('Payments received', formatEtb(summary.paymentsReceived)),
    ],
    columns: const [
      'Date (EAT)',
      'Waiter',
      'Entry type',
      'Direction',
      'Department',
      'Amount (ETB)',
      'Order',
      'Reference note',
      'Recorded by',
    ],
    rows: [
      for (final row in report.rows)
        [
          formatReportDateTime(row.createdAt),
          row.waiterName,
          formatEntryType(row.entryType),
          row.direction,
          formatDepartment(row.department),
          formatMoney(row.amount),
          row.orderNumber ?? '',
          row.referenceNote ?? '',
          row.recordedByName,
        ],
    ],
    pagination: report.pagination,
    notes: const [
      'Ledger entries are immutable history rows. Outstanding balances are not restated in this table.',
      'Payments received counts credit_settlement entries; no settlement-writing workflow exists yet.',
    ],
  );
}

ReportViewData inventoryLevelsReportToView(InventoryLevelsReport report) {
  final summary = report.summary;
  return ReportViewData(
    meta: report.meta,
    metrics: [
      ReportViewMetric('Total items', '${summary.totalItems}'),
      ReportViewMetric('Ingredients', '${summary.ingredientCount}'),
      ReportViewMetric('Finished products', '${summary.productCount}'),
      ReportViewMetric('Low stock', '${summary.lowStockCount}'),
      ReportViewMetric('Out of stock', '${summary.outOfStockCount}'),
      ReportViewMetric('With stock on hand', '${summary.inStockCount}'),
      ReportViewMetric(
        'Ingredient valuation',
        formatEtb(summary.totalIngredientValueEtb),
      ),
      ReportViewMetric(
        'Ingredients without cost',
        '${summary.ingredientsWithoutCostCount}',
      ),
    ],
    columns: const [
      'Type',
      'Item',
      'Scope',
      'Category',
      'Unit',
      'On hand',
      'Threshold',
      'Status',
      'Unit cost (ETB)',
      'Valuation (ETB)',
      'Cost source',
    ],
    rows: [
      for (final row in report.rows)
        [
          formatItemType(row.itemType),
          row.name,
          row.scope,
          row.categoryName ?? '',
          row.unitOfMeasure,
          formatQuantity(row.quantityOnHand),
          formatQuantity(row.lowStockThreshold),
          row.stockStatus,
          row.unitCostEtb == null ? '' : formatMoney(row.unitCostEtb),
          row.valuationEtb == null ? '' : formatMoney(row.valuationEtb),
          formatCostSource(row.costSource),
        ],
    ],
    pagination: report.pagination,
    notes: const [
      'Inventory levels are a current snapshot and are not filtered by a date range.',
      'Low stock = threshold > 0 AND quantity on hand <= threshold. Out of stock = quantity on hand = 0.',
      'Ingredient valuation uses average cost where available, otherwise latest receipt cost. Finished products are not valued.',
    ],
  );
}

ReportViewData inventoryMovementsReportToView(InventoryMovementsReport report) {
  final summary = report.summary;
  return ReportViewData(
    meta: report.meta,
    metrics: [
      ReportViewMetric('Total movements', '${summary.totalMovements}'),
      ReportViewMetric('Total movement cost', formatEtb(summary.totalCostEtb)),
      ReportViewMetric(
        'Movements without cost',
        '${summary.movementsWithoutCostCount}',
      ),
    ],
    breakdowns: [
      ReportViewBreakdown(
        title: 'By movement type',
        columns: const ['Movement type', 'Movements', 'Total cost (ETB)'],
        rows: [
          for (final row in report.byType)
            [
              formatMovementType(row.movementType),
              '${row.movementCount}',
              formatMoney(row.totalCostEtb),
            ],
        ],
      ),
      ReportViewBreakdown(
        title: 'By item (top 50)',
        columns: const ['Item', 'Type', 'Movements', 'In', 'Out', 'Net', 'Unit', 'Total cost (ETB)'],
        rows: [
          for (final row in report.items)
            [
              row.itemName,
              formatItemType(row.itemType),
              '${row.movementCount}',
              formatQuantity(row.quantityIn),
              formatQuantity(row.quantityOut),
              formatQuantity(row.netQuantity),
              row.unitOfMeasure,
              formatMoney(row.totalCostEtb),
            ],
        ],
      ),
    ],
    columns: const [
      'Date (EAT)',
      'Type',
      'Item',
      'Scope',
      'Movement',
      'Delta',
      'Balance',
      'Cost (ETB)',
      'Reason',
      'Recorded by',
    ],
    rows: [
      for (final row in report.rows)
        [
          formatReportDateTime(row.createdAt),
          formatItemType(row.itemType),
          row.itemName,
          row.departmentScope ?? '',
          formatMovementType(row.movementType),
          formatQuantity(row.quantityDelta),
          formatQuantity(row.balanceAfter),
          row.totalCostEtb == null ? '' : formatMoney(row.totalCostEtb),
          row.reason ?? '',
          row.recordedByName,
        ],
    ],
    pagination: report.pagination,
    notes: const [
      'Movement quantity deltas are signed; positive values increase stock and negative values decrease stock.',
      'Cost fields are blank when the source movement recorded no cost.',
    ],
  );
}

ReportViewData inventoryReceiptsReportToView(InventoryReceiptsReport report) {
  final summary = report.summary;
  return ReportViewData(
    meta: report.meta,
    metrics: [
      ReportViewMetric('Total receipts', '${summary.totalReceipts}'),
      ReportViewMetric('Total receipt cost', formatEtb(summary.totalCostEtb)),
      ReportViewMetric(
        'Receipts without cost',
        '${summary.receiptsWithoutCostCount}',
      ),
      ReportViewMetric(
        'Distinct ingredients',
        '${summary.distinctIngredients}',
      ),
      ReportViewMetric('Partial deliveries', '${summary.partialDeliveries}'),
    ],
    columns: const [
      'Received (EAT)',
      'Ingredient',
      'Scope',
      'Qty received',
      'Unit',
      'Supplier',
      'Total cost (ETB)',
      'Unit cost (ETB)',
      'Reference',
      'Partial',
      'Received by',
      'Notes',
    ],
    rows: [
      for (final row in report.rows)
        [
          formatReportDateTime(row.receivedAt),
          row.ingredientName,
          row.departmentScope,
          formatQuantity(row.quantityReceived),
          row.unitOfMeasure,
          row.supplierName ?? '',
          row.totalCostEtb == null ? '' : formatMoney(row.totalCostEtb),
          row.unitCostEtb == null ? '' : formatMoney(row.unitCostEtb),
          row.deliveryReference ?? '',
          formatYesNo(row.isPartialDelivery),
          row.receivedByName,
          row.notes ?? '',
        ],
    ],
    pagination: report.pagination,
    notes: const [
      'Receipts are filtered by received date. Cost fields are blank when no cost was recorded.',
    ],
  );
}

ReportViewData productionReportToView(ProductionReport report) {
  final summary = report.summary;
  return ReportViewData(
    meta: report.meta,
    metrics: [
      ReportViewMetric('Total batches', '${summary.totalBatches}'),
      ReportViewMetric('Completed', '${summary.completedBatches}'),
      ReportViewMetric('In progress', '${summary.inProgressBatches}'),
      ReportViewMetric('Draft', '${summary.draftBatches}'),
      ReportViewMetric('Cancelled', '${summary.cancelledBatches}'),
      ReportViewMetric(
        'Planned (excl. cancelled)',
        formatQuantity(summary.plannedQuantity),
      ),
      ReportViewMetric(
        'Actual (completed)',
        formatQuantity(summary.actualQuantity),
      ),
      ReportViewMetric(
        'Wastage (completed)',
        formatQuantity(summary.wastageQuantity),
      ),
      ReportViewMetric(
        'Net finished (completed)',
        formatQuantity(summary.netFinishedQuantity),
      ),
    ],
    breakdowns: [
      ReportViewBreakdown(
        title: 'Completed output by product',
        columns: const ['Product', 'Batches', 'Actual', 'Wastage', 'Net finished'],
        rows: [
          for (final row in report.products)
            [
              row.productName,
              '${row.batchCount}',
              formatQuantity(row.actualQuantity),
              formatQuantity(row.wastageQuantity),
              formatQuantity(row.netFinishedQuantity),
            ],
        ],
      ),
      ReportViewBreakdown(
        title: 'Ingredient usage (completed batches)',
        columns: const ['Ingredient', 'Unit', 'Quantity used', 'Batches'],
        rows: [
          for (final row in report.ingredients)
            [
              row.ingredientName,
              row.unitOfMeasure,
              formatQuantity(row.quantityUsed),
              '${row.batchCount}',
            ],
        ],
      ),
      ReportViewBreakdown(
        title: 'Current finished availability',
        columns: const ['Product', 'Category', 'Unit', 'On hand', 'Threshold', 'Status'],
        rows: [
          for (final row in report.availability)
            [
              row.productName,
              row.categoryName,
              row.unitOfMeasure,
              formatQuantity(row.quantityOnHand),
              formatQuantity(row.lowStockThreshold),
              row.stockStatus,
            ],
        ],
      ),
    ],
    columns: const [
      'Batch',
      'Product',
      'Unit',
      'Baker',
      'Status',
      'Planned',
      'Actual',
      'Wastage',
      'Net finished',
      'Produced (EAT)',
      'Completed (EAT)',
    ],
    rows: [
      for (final row in report.rows)
        [
          row.batchCode,
          row.productName,
          row.productUnit,
          row.bakerName,
          formatProductionStatus(row.status),
          formatQuantity(row.plannedQuantity),
          formatQuantity(row.actualQuantity),
          formatQuantity(row.wastageQuantity),
          formatQuantity(row.netFinishedQuantity),
          formatReportDateTime(row.producedAt),
          formatReportDateTime(row.completedAt),
        ],
    ],
    pagination: report.pagination,
    notes: const [
      'Production totals (actual, wastage, net finished, ingredient usage, and product breakdown) include completed batches only. Planned quantity excludes cancelled batches.',
      'Net finished quantity = actual quantity - wastage quantity. Quantities are never summed across different products or units.',
    ],
  );
}

ReportViewData activityReportToView(ActivityReport report) {
  final summary = report.summary;
  return ReportViewData(
    meta: report.meta,
    metrics: [
      ReportViewMetric('Total events', '${summary.totalEvents}'),
      ReportViewMetric('Distinct actors', '${summary.distinctActors}'),
    ],
    breakdowns: [
      ReportViewBreakdown(
        title: 'Top actions',
        columns: const ['Action', 'Events', 'Last event (EAT)'],
        rows: [
          for (final row in report.actions)
            [
              row.action,
              '${row.eventCount}',
              formatReportDateTime(row.lastEventAt),
            ],
        ],
      ),
      ReportViewBreakdown(
        title: 'Top actors',
        columns: const ['Actor', 'Role', 'Events', 'Last event (EAT)'],
        rows: [
          for (final row in report.actors)
            [
              row.actorName,
              formatRole(row.actorRole),
              '${row.eventCount}',
              formatReportDateTime(row.lastEventAt),
            ],
        ],
      ),
    ],
    columns: const [
      'Date (EAT)',
      'Actor',
      'Role',
      'Action',
      'Entity type',
      'Entity id',
      'Metadata',
    ],
    rows: [
      for (final row in report.rows)
        [
          formatReportDateTime(row.createdAt),
          row.actorName,
          formatRole(row.actorRole),
          row.action,
          row.entityType,
          row.entityId ?? '',
          row.metadata.isEmpty ? '' : jsonEncode(row.metadata),
        ],
    ],
    pagination: report.pagination,
    notes: const [
      'Activity is sourced from audit logs recorded by the backend. Coverage is limited to actions that currently write audit entries.',
    ],
  );
}
