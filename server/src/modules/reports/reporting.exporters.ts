import { formatAddisDate } from './reporting.dates';
import { ExportLabelValue, ReportExportDocument } from './reporting.exports';
import {
  entryTypeLabel,
  formatDateTime,
  formatEtb,
  formatJson,
  formatMoney,
  formatPercent,
  formatQuantity,
  formatYesNo,
  movementTypeLabel,
  orderStatusLabel,
  stockStatusLabel,
} from './reporting.format';
import {
  ReportExportQuery,
  ReportKey,
} from './reporting.schemas';
import {
  ActivityReportResponse,
  InventoryLevelsReportResponse,
  InventoryMovementsReportResponse,
  InventoryReceiptsReportResponse,
  OrdersReportResponse,
  ProductsReportResponse,
  ProductionReportResponse,
  ReportResponse,
  SalesReportResponse,
  WaiterTransactionsReportResponse,
  WaitersReportResponse,
} from './reporting.types';

const FILTER_LABELS: Record<string, string> = {
  department: 'Department',
  categoryId: 'Category id',
  productId: 'Product id',
  waiterId: 'Waiter id',
  employeeId: 'Employee id',
  bakerId: 'Baker id',
  actorId: 'Actor id',
  ingredientId: 'Ingredient id',
  status: 'Status',
  sort: 'Sort',
  granularity: 'Granularity',
  includeInactive: 'Include inactive',
  entryType: 'Entry type',
  itemType: 'Item type',
  stockStatus: 'Stock status',
  movementType: 'Movement type',
  action: 'Action',
  entityType: 'Entity type',
  search: 'Search',
};

const FILTER_ORDER = Object.keys(FILTER_LABELS);

function collectFilters(query: ReportExportQuery): ExportLabelValue[] {
  const filters: ExportLabelValue[] = [];
  for (const key of FILTER_ORDER) {
    const value = (query as Record<string, unknown>)[key];
    if (value === undefined || value === null || value === '') {
      continue;
    }
    let display = String(value);
    if (key === 'entryType') {
      display = entryTypeLabel(display);
    } else if (key === 'movementType') {
      display = movementTypeLabel(display);
    } else if (key === 'status') {
      display = orderStatusLabel(display);
    } else if (key === 'includeInactive' && typeof value === 'boolean') {
      display = formatYesNo(value);
    }
    filters.push({ label: FILTER_LABELS[key], value: display });
  }
  return filters;
}

function rangeSuffix(fromDate: string | undefined, toDate: string | undefined): string {
  return fromDate && toDate ? `${fromDate}_to_${toDate}` : 'current';
}

function baseDocument(
  title: string,
  report: ReportKey,
  payloadReport: ReportKey,
  query: ReportExportQuery,
  remaining: Omit<
    ReportExportDocument,
    'report' | 'title' | 'timezone' | 'currency' | 'filters' | 'filenameBase'
  > & { metaTime?: string },
): ReportExportDocument {
  return {
    report,
    title,
    timezone: 'Africa/Addis_Ababa',
    currency: 'ETB',
    filters: collectFilters(query),
    ...remaining,
    filenameBase: `kano-lounge-${payloadReport}-${rangeSuffix(
      undefined,
      undefined,
    )}`,
  };
}

function withMeta(
  document: ReportExportDocument,
  report: ReportKey,
  fromDate?: string,
  toDate?: string,
): ReportExportDocument {
  return {
    ...document,
    report,
    filenameBase: `kano-lounge-${report}-${rangeSuffix(fromDate, toDate)}`,
  };
}

function salesDocument(
  payload: SalesReportResponse,
  query: ReportExportQuery,
  generatedAt: string,
): ReportExportDocument {
  const range = payload.meta.range;
  const rows = payload.products.map((product) => [
    product.productName,
    product.categoryName,
    product.department,
    formatQuantity(product.quantityIssued),
    formatMoney(product.sales),
    String(product.issueCount),
  ]);
  const doc = baseDocument('Sales Report', 'sales', 'sales', query, {
    generatedAt,
    range,
    summary: [
      { label: 'Total sales (issued value)', value: formatEtb(payload.summary.totalSales) },
      { label: 'Bakery sales', value: formatEtb(payload.summary.bakerySales) },
      { label: 'Drinks sales', value: formatEtb(payload.summary.drinksSales) },
      {
        label: 'Total quantity issued',
        value: formatQuantity(payload.summary.totalQuantityIssued),
      },
      { label: 'Issues', value: String(payload.summary.issueCount) },
      { label: 'Issue lines', value: String(payload.summary.lineCount) },
    ],
    columns: [
      'Product',
      'Category',
      'Department',
      'Quantity issued',
      'Sales (ETB)',
      'Issue count',
    ],
    rows,
    totalRows: rows.length,
    truncated: false,
    notes: [
      'Sales means issued value: SUM(fulfillment_issue_items.line_total) for issues created in the selected range. It is not ordered order value.',
      'Product rows list the top 20 products by issued sales for the selected filters.',
      `Time series buckets: ${payload.series.length} (granularity: ${query.granularity ?? 'day'}, zero-filled across the selected range).`,
    ],
  });
  return withMeta(doc, 'sales', range.fromDate, range.toDate);
}

function ordersDocument(
  payload: OrdersReportResponse,
  query: ReportExportQuery,
  generatedAt: string,
): ReportExportDocument {
  const range = payload.meta.range;
  const rows = payload.rows.map((order) => [
    order.orderNumber,
    orderStatusLabel(order.status),
    order.waiterName,
    order.tableReference ?? '',
    order.fulfillments
      .map((fulfillment) => `${fulfillment.department}:${fulfillment.status}`)
      .join('; '),
    formatMoney(order.totalAmount),
    formatMoney(order.issuedAmount),
    formatDateTime(order.createdAt),
    formatDateTime(order.collectedAt),
    formatDateTime(order.servedAt),
    formatDateTime(order.cancelledAt),
    order.notes ?? '',
  ]);
  const doc = baseDocument('Orders Report', 'orders', 'orders', query, {
    generatedAt,
    range,
    summary: [
      { label: 'Total orders', value: String(payload.summary.totalOrders) },
      { label: 'Completed (served) orders', value: String(payload.summary.completedOrders) },
      { label: 'Collected orders', value: String(payload.summary.collectedOrders) },
      { label: 'Fulfilled (collected or served)', value: String(payload.summary.fulfilledOrders) },
      { label: 'Pending orders', value: String(payload.summary.pendingOrders) },
      { label: 'Cancelled orders', value: String(payload.summary.cancelledOrders) },
      {
        label: 'Ordered value (excluding cancelled)',
        value: formatEtb(payload.summary.orderedValue),
      },
      {
        label: 'Cancelled order value',
        value: formatEtb(payload.summary.cancelledOrderValue),
      },
      { label: 'Issued value', value: formatEtb(payload.summary.issuedValue) },
      { label: 'Completion rate', value: formatPercent(payload.summary.completionRate) },
    ],
    columns: [
      'Order number',
      'Status',
      'Waiter',
      'Table',
      'Fulfillments',
      'Ordered value (ETB)',
      'Issued value (ETB)',
      'Created at',
      'Collected at',
      'Served at',
      'Cancelled at',
      'Notes',
    ],
    rows,
    totalRows: payload.pagination.total,
    truncated: payload.pagination.total > rows.length,
    notes: [
      'Completed order = status served. Fulfilled = collected or served. Pending = open, in_progress, or ready.',
      'Completion rate = served orders / (total orders - cancelled orders).',
      'Ordered value is orders.total_amount excluding cancelled orders. Issued value is fulfillment issue totals for the order.',
    ],
  });
  return withMeta(doc, 'orders', range.fromDate, range.toDate);
}

function productsDocument(
  payload: ProductsReportResponse,
  query: ReportExportQuery,
  generatedAt: string,
): ReportExportDocument {
  const range = payload.meta.range;
  const rows = payload.rows.map((product) => [
    product.productName,
    product.currentProductName,
    product.categoryName,
    product.department,
    formatYesNo(product.isActive),
    formatYesNo(product.isAvailable),
    formatQuantity(product.quantityIssued),
    formatMoney(product.sales),
    String(product.issueCount),
    String(product.orderCount),
    formatDateTime(product.lastIssuedAt),
  ]);
  const doc = baseDocument('Product Performance Report', 'products', 'products', query, {
    generatedAt,
    range,
    summary: [
      { label: 'Total products', value: String(payload.summary.totalProducts) },
      { label: 'Products with sales', value: String(payload.summary.productsWithSales) },
      { label: 'Total sales', value: formatEtb(payload.summary.totalSales) },
      {
        label: 'Total quantity issued',
        value: formatQuantity(payload.summary.totalQuantityIssued),
      },
    ],
    columns: [
      'Product (latest snapshot / current)',
      'Current product name',
      'Category',
      'Department',
      'Active',
      'Available',
      'Quantity issued',
      'Sales (ETB)',
      'Issue count',
      'Order count',
      'Last issued at',
    ],
    rows,
    totalRows: payload.pagination.total,
    truncated: payload.pagination.total > rows.length,
    notes: [
      'Includes all menu products, including products with zero sales in the selected range.',
      'Sales means issued value. Product and category names reflect the latest issue snapshot in range, with current catalog names shown separately.',
    ],
  });
  return withMeta(doc, 'products', range.fromDate, range.toDate);
}

function waitersDocument(
  payload: WaitersReportResponse,
  query: ReportExportQuery,
  generatedAt: string,
): ReportExportDocument {
  const range = payload.meta.range;
  const rows = payload.rows.map((waiter) => [
    waiter.waiterName,
    formatYesNo(waiter.isActive),
    formatMoney(waiter.outstandingBalance),
    formatMoney(waiter.overallOutstandingBalance),
    formatMoney(waiter.totalDebits),
    formatMoney(waiter.totalCredits),
    formatMoney(waiter.bakeryOutstanding),
    formatMoney(waiter.drinksOutstanding),
    formatMoney(waiter.periodDebits),
    formatMoney(waiter.periodCredits),
    formatMoney(waiter.paymentsReceived),
    String(waiter.periodEntryCount),
    String(waiter.entryCount),
    formatDateTime(waiter.lastEntryAt),
  ]);
  const doc = baseDocument('Waiter Accounts Report', 'waiters', 'waiters', query, {
    generatedAt,
    range,
    summary: [
      { label: 'Total waiters', value: String(payload.summary.totalWaiters) },
      { label: 'Active waiters', value: String(payload.summary.activeWaiters) },
      { label: 'Waiters with outstanding balance', value: String(payload.summary.outstandingWaiters) },
      { label: 'Total outstanding', value: formatEtb(payload.summary.totalOutstanding) },
      { label: 'Total debits (selected scope)', value: formatEtb(payload.summary.totalDebits) },
      { label: 'Total credits (selected scope)', value: formatEtb(payload.summary.totalCredits) },
      { label: 'Period debits', value: formatEtb(payload.summary.periodDebits) },
      { label: 'Period credits', value: formatEtb(payload.summary.periodCredits) },
      { label: 'Payments received in period', value: formatEtb(payload.summary.paymentsReceived) },
      { label: 'Bakery outstanding', value: formatEtb(payload.summary.totalBakeryOutstanding) },
      { label: 'Drinks outstanding', value: formatEtb(payload.summary.totalDrinksOutstanding) },
    ],
    columns: [
      'Waiter',
      'Active',
      'Outstanding balance (selected scope)',
      'Overall outstanding',
      'Debits (selected scope)',
      'Credits (selected scope)',
      'Bakery outstanding',
      'Drinks outstanding',
      'Period debits',
      'Period credits',
      'Payments received',
      'Period entries',
      'Lifetime entries',
      'Last entry at',
    ],
    rows,
    totalRows: payload.pagination.total,
    truncated: payload.pagination.total > rows.length,
    notes: [
      'Outstanding balances are current all-time values from waiter_account_balances; they are not limited to the selected date range.',
      'When a department filter is applied, Outstanding/Debits/Credits columns use that department; period activity is also limited to that department.',
      'Payments received counts ledger credits with entry type credit_settlement. No settlement-writing workflow exists yet, so this is normally zero.',
    ],
  });
  return withMeta(doc, 'waiters', range.fromDate, range.toDate);
}

function waiterTransactionsDocument(
  payload: WaiterTransactionsReportResponse,
  query: ReportExportQuery,
  generatedAt: string,
): ReportExportDocument {
  const range = payload.meta.range;
  const rows = payload.rows.map((entry) => [
    formatDateTime(entry.createdAt),
    entry.waiterName,
    entryTypeLabel(entry.entryType),
    entry.direction,
    entry.department,
    formatMoney(entry.amount),
    entry.orderNumber ?? '',
    entry.referenceNote ?? '',
    entry.recordedByName,
  ]);
  const doc = baseDocument(
    'Waiter Transaction History',
    'waiter-transactions',
    'waiter-transactions',
    query,
    {
      generatedAt,
      range,
      summary: [
        { label: 'Total entries', value: String(payload.summary.totalEntries) },
        { label: 'Total debits', value: formatEtb(payload.summary.totalDebits) },
        { label: 'Total credits', value: formatEtb(payload.summary.totalCredits) },
        { label: 'Net change (debits - credits)', value: formatEtb(payload.summary.netChange) },
        { label: 'Payments received', value: formatEtb(payload.summary.paymentsReceived) },
      ],
      columns: [
        'Date (EAT)',
        'Waiter',
        'Entry type',
        'Direction',
        'Department',
        'Amount (ETB)',
        'Order number',
        'Reference note',
        'Recorded by',
      ],
      rows,
      totalRows: payload.pagination.total,
      truncated: payload.pagination.total > rows.length,
      notes: [
        'Ledger entries are immutable history rows. Outstanding balances are not derived or restated in this table.',
        'Payments received counts credit_settlement entries; no settlement-writing workflow exists yet.',
      ],
    },
  );
  return withMeta(doc, 'waiter-transactions', range.fromDate, range.toDate);
}

function inventoryLevelsDocument(
  payload: InventoryLevelsReportResponse,
  query: ReportExportQuery,
  generatedAt: string,
): ReportExportDocument {
  const rows = payload.rows.map((item) => [
    item.itemType,
    item.name,
    item.departmentScope ?? item.department ?? '',
    item.categoryName ?? '',
    item.unitOfMeasure,
    formatQuantity(item.quantityOnHand),
    formatQuantity(item.lowStockThreshold),
    stockStatusLabel(item),
    item.unitCostEtb === null ? '' : formatMoney(item.unitCostEtb),
    item.valuationEtb === null ? '' : formatMoney(item.valuationEtb),
    item.costSource,
  ]);
  const snapshotDate = formatAddisDate(new Date(generatedAt));
  const doc = baseDocument(
    'Inventory Levels Report',
    'inventory-levels',
    'inventory-levels',
    query,
    {
      generatedAt,
      summary: [
        { label: 'Total items', value: String(payload.summary.totalItems) },
        { label: 'Ingredients', value: String(payload.summary.ingredientCount) },
        { label: 'Finished-stock products', value: String(payload.summary.productCount) },
        { label: 'Low stock items', value: String(payload.summary.lowStockCount) },
        { label: 'Out of stock items', value: String(payload.summary.outOfStockCount) },
        { label: 'Items with stock on hand', value: String(payload.summary.inStockCount) },
        {
          label: 'Total ingredient valuation',
          value: formatEtb(payload.summary.totalIngredientValueEtb),
        },
        {
          label: 'Ingredients without cost',
          value: String(payload.summary.ingredientsWithoutCostCount),
        },
      ],
      columns: [
        'Item type',
        'Item',
        'Department / scope',
        'Category',
        'Unit',
        'On hand',
        'Low stock threshold',
        'Stock status',
        'Unit cost (ETB)',
        'Valuation (ETB)',
        'Cost source',
      ],
      rows,
      totalRows: payload.pagination.total,
      truncated: payload.pagination.total > rows.length,
      notes: [
        'Inventory levels are a current snapshot and are not filtered by a date range.',
        'Low stock = threshold > 0 AND quantity_on_hand <= threshold. Out of stock = quantity_on_hand = 0. Low-stock counts include out-of-stock items.',
        'Ingredient valuation uses average unit cost where available, otherwise latest receipt cost. Products with tracked finished stock are quantities only and are not valued.',
      ],
    },
  );
  return {
    ...doc,
    filenameBase: `kano-lounge-inventory-levels-${snapshotDate}`,
  };
}

function inventoryMovementsDocument(
  payload: InventoryMovementsReportResponse,
  query: ReportExportQuery,
  generatedAt: string,
): ReportExportDocument {
  const range = payload.meta.range;
  const rows = payload.rows.map((movement) => [
    formatDateTime(movement.createdAt),
    movement.itemType,
    movement.itemName,
    movement.departmentScope ?? '',
    movementTypeLabel(movement.movementType),
    formatQuantity(movement.quantityDelta),
    movement.unitOfMeasure,
    formatQuantity(movement.balanceAfter),
    formatQuantity(movement.inputQuantity),
    movement.inputUnit,
    movement.unitCostEtb === null ? '' : formatMoney(movement.unitCostEtb),
    movement.totalCostEtb === null ? '' : formatMoney(movement.totalCostEtb),
    movement.referenceType ?? '',
    movement.referenceId ?? '',
    movement.reason ?? '',
    movement.recordedByName,
  ]);
  const summary: ExportLabelValue[] = [
    { label: 'Total movements', value: String(payload.summary.totalMovements) },
    { label: 'Total movement cost', value: formatEtb(payload.summary.totalCostEtb) },
    {
      label: 'Movements without cost',
      value: String(payload.summary.movementsWithoutCostCount),
    },
    ...payload.byType.map((type) => ({
      label: `Movements - ${movementTypeLabel(type.movementType)}`,
      value: `${type.movementCount} (${formatEtb(type.totalCostEtb)})`,
    })),
  ];
  const doc = baseDocument(
    'Inventory Movements Report',
    'inventory-movements',
    'inventory-movements',
    query,
    {
      generatedAt,
      range,
      summary,
      columns: [
        'Date (EAT)',
        'Item type',
        'Item',
        'Department / scope',
        'Movement type',
        'Quantity delta',
        'Unit',
        'Balance after',
        'Input quantity',
        'Input unit',
        'Unit cost (ETB)',
        'Total cost (ETB)',
        'Reference type',
        'Reference id',
        'Reason',
        'Recorded by',
      ],
      rows,
      totalRows: payload.pagination.total,
      truncated: payload.pagination.total > rows.length,
      notes: [
        'Movement quantity deltas are signed; positive values increase stock and negative values decrease stock.',
        'Cost fields are left blank when the source movement recorded no cost. Wastage and other movements are never assigned an invented cost.',
      ],
    },
  );
  return withMeta(doc, 'inventory-movements', range.fromDate, range.toDate);
}

function inventoryReceiptsDocument(
  payload: InventoryReceiptsReportResponse,
  query: ReportExportQuery,
  generatedAt: string,
): ReportExportDocument {
  const range = payload.meta.range;
  const rows = payload.rows.map((receipt) => [
    formatDateTime(receipt.receivedAt),
    receipt.ingredientName,
    receipt.departmentScope,
    formatQuantity(receipt.quantityReceived),
    receipt.unitOfMeasure,
    formatQuantity(receipt.baseQuantity),
    receipt.ingredientUnit,
    receipt.supplierName ?? '',
    receipt.totalCostEtb === null ? '' : formatMoney(receipt.totalCostEtb),
    receipt.unitCostEtb === null ? '' : formatMoney(receipt.unitCostEtb),
    receipt.deliveryReference ?? '',
    formatYesNo(receipt.isPartialDelivery),
    receipt.receivedByName,
    receipt.notes ?? '',
  ]);
  const doc = baseDocument(
    'Inventory Receipts Report',
    'inventory-receipts',
    'inventory-receipts',
    query,
    {
      generatedAt,
      range,
      summary: [
        { label: 'Total receipts', value: String(payload.summary.totalReceipts) },
        { label: 'Total receipt cost', value: formatEtb(payload.summary.totalCostEtb) },
        {
          label: 'Receipts without cost',
          value: String(payload.summary.receiptsWithoutCostCount),
        },
        {
          label: 'Distinct ingredients',
          value: String(payload.summary.distinctIngredients),
        },
        { label: 'Partial deliveries', value: String(payload.summary.partialDeliveries) },
      ],
      columns: [
        'Received at (EAT)',
        'Ingredient',
        'Department scope',
        'Quantity received',
        'Unit',
        'Base quantity',
        'Ingredient base unit',
        'Supplier',
        'Total cost (ETB)',
        'Unit cost (ETB)',
        'Delivery reference',
        'Partial delivery',
        'Received by',
        'Notes',
      ],
      rows,
      totalRows: payload.pagination.total,
      truncated: payload.pagination.total > rows.length,
      notes: [
        'Receipts are filtered by received_at. Cost fields are blank when no cost was recorded.',
      ],
    },
  );
  return withMeta(doc, 'inventory-receipts', range.fromDate, range.toDate);
}

function productionDocument(
  payload: ProductionReportResponse,
  query: ReportExportQuery,
  generatedAt: string,
): ReportExportDocument {
  const range = payload.meta.range;
  const rows = payload.rows.map((batch) => [
    batch.batchCode,
    batch.productName,
    batch.productUnit,
    batch.bakerName,
    batch.status,
    formatQuantity(batch.plannedQuantity),
    formatQuantity(batch.actualQuantity),
    formatQuantity(batch.wastageQuantity),
    formatQuantity(batch.netFinishedQuantity),
    formatDateTime(batch.producedAt),
    formatDateTime(batch.completedAt),
    batch.completedByName ?? '',
    batch.notes ?? '',
  ]);
  const doc = baseDocument('Production Report', 'production', 'production', query, {
    generatedAt,
    range,
    summary: [
      { label: 'Total batches', value: String(payload.summary.totalBatches) },
      { label: 'Completed batches', value: String(payload.summary.completedBatches) },
      { label: 'In-progress batches', value: String(payload.summary.inProgressBatches) },
      { label: 'Draft batches', value: String(payload.summary.draftBatches) },
      { label: 'Cancelled batches', value: String(payload.summary.cancelledBatches) },
      {
        label: 'Planned quantity (excluding cancelled)',
        value: formatQuantity(payload.summary.plannedQuantity),
      },
      {
        label: 'Actual quantity (completed batches)',
        value: formatQuantity(payload.summary.actualQuantity),
      },
      {
        label: 'Wastage quantity (completed batches)',
        value: formatQuantity(payload.summary.wastageQuantity),
      },
      {
        label: 'Net finished quantity (completed batches)',
        value: formatQuantity(payload.summary.netFinishedQuantity),
      },
    ],
    columns: [
      'Batch code',
      'Product',
      'Product unit',
      'Baker',
      'Status',
      'Planned quantity',
      'Actual quantity',
      'Wastage quantity',
      'Net finished quantity',
      'Produced at',
      'Completed at',
      'Completed by',
      'Notes',
    ],
    rows,
    totalRows: payload.pagination.total,
    truncated: payload.pagination.total > rows.length,
    notes: [
      'Production totals (actual, wastage, net finished, ingredient usage, and product breakdown) include completed batches only. Planned quantity excludes cancelled batches.',
      'Net finished quantity = actual quantity - wastage quantity. Quantities are listed per row and are never summed across different products or units.',
      'Availability shown on the dashboard is current finished stock for active bakery products that track finished stock, not a date-filtered figure.',
    ],
  });
  return withMeta(doc, 'production', range.fromDate, range.toDate);
}

function activityDocument(
  payload: ActivityReportResponse,
  query: ReportExportQuery,
  generatedAt: string,
): ReportExportDocument {
  const range = payload.meta.range;
  const rows = payload.rows.map((event) => [
    formatDateTime(event.createdAt),
    event.actorName,
    event.actorRole,
    event.action,
    event.entityType,
    event.entityId ?? '',
    formatJson(event.metadata),
  ]);
  const doc = baseDocument('Employee Activity Report', 'activity', 'activity', query, {
    generatedAt,
    range,
    summary: [
      { label: 'Total events', value: String(payload.summary.totalEvents) },
      { label: 'Distinct actors', value: String(payload.summary.distinctActors) },
      ...payload.actions.map((action) => ({
        label: `Action - ${action.action}`,
        value: `${action.eventCount} (last ${formatDateTime(action.lastEventAt)})`,
      })),
    ],
    columns: [
      'Date (EAT)',
      'Actor',
      'Role',
      'Action',
      'Entity type',
      'Entity id',
      'Metadata',
    ],
    rows,
    totalRows: payload.pagination.total,
    truncated: payload.pagination.total > rows.length,
    notes: [
      'Activity is sourced from audit_logs recorded by the backend. Coverage is limited to actions that currently write audit entries.',
    ],
  });
  return withMeta(doc, 'activity', range.fromDate, range.toDate);
}

export function buildReportExportDocument(
  report: ReportKey,
  payload: ReportResponse,
  query: ReportExportQuery,
  generatedAt: string,
): ReportExportDocument {
  switch (report) {
    case 'sales':
      return salesDocument(payload as SalesReportResponse, query, generatedAt);
    case 'orders':
      return ordersDocument(payload as OrdersReportResponse, query, generatedAt);
    case 'products':
      return productsDocument(payload as ProductsReportResponse, query, generatedAt);
    case 'waiters':
      return waitersDocument(payload as WaitersReportResponse, query, generatedAt);
    case 'waiter-transactions':
      return waiterTransactionsDocument(
        payload as WaiterTransactionsReportResponse,
        query,
        generatedAt,
      );
    case 'inventory-levels':
      return inventoryLevelsDocument(
        payload as InventoryLevelsReportResponse,
        query,
        generatedAt,
      );
    case 'inventory-movements':
      return inventoryMovementsDocument(
        payload as InventoryMovementsReportResponse,
        query,
        generatedAt,
      );
    case 'inventory-receipts':
      return inventoryReceiptsDocument(
        payload as InventoryReceiptsReportResponse,
        query,
        generatedAt,
      );
    case 'production':
      return productionDocument(
        payload as ProductionReportResponse,
        query,
        generatedAt,
      );
    case 'activity':
      return activityDocument(
        payload as ActivityReportResponse,
        query,
        generatedAt,
      );
  }
}
