import assert from 'node:assert/strict';
import test from 'node:test';
import { SupabaseClient } from '@supabase/supabase-js';

import { AuthContext, UserRole } from '../src/modules/auth/auth.service';
import { REPORT_TIMEZONE } from '../src/modules/reports/reporting.dates';
import {
  ReportExportQuery,
  SalesReportQuery,
} from '../src/modules/reports/reporting.schemas';
import {
  REPORT_EXPORT_MAX_ROWS,
  SupabaseReportingService,
} from '../src/modules/reports/reporting.service';
import { AppError } from '../src/utils/appError';
import { makeProfile } from './support/server';

const NOW = '2026-12-16T10:00:00.000Z';
const ORDER_ID = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const PRODUCT_ID = '11111111-1111-4111-8111-111111111111';
const WAITER_ID = '99999999-9999-4999-8999-999999999999';
const USER_ID = 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee';

function actor(role: UserRole = 'admin', userId = USER_ID): AuthContext {
  const profile = makeProfile({ id: userId, role });
  return { userId: profile.id, email: profile.email, role: profile.role, profile };
}

const SALES_PAYLOAD = {
  summary: {
    totalSales: 100.5,
    bakerySales: 60.25,
    drinksSales: 40.25,
    totalQuantityIssued: 3,
    issueCount: 1,
    lineCount: 2,
  },
  series: [
    {
      bucket: '2026-12-01',
      sales: 100.5,
      bakerySales: 60.25,
      drinksSales: 40.25,
      quantityIssued: 3,
    },
  ],
  departments: [
    { department: 'bakery', sales: 60.25, quantityIssued: 2, issueCount: 1 },
  ],
  categories: [
    { categoryName: 'Breads', sales: 60.25, quantityIssued: 2, issueCount: 1 },
  ],
  products: [
    {
      productId: PRODUCT_ID,
      productName: 'Fresh Bread',
      categoryName: 'Breads',
      department: 'bakery',
      sales: 60.25,
      quantityIssued: 2,
      issueCount: 1,
    },
  ],
};

const ORDERS_PAYLOAD = {
  summary: {
    totalOrders: 2,
    completedOrders: 1,
    collectedOrders: 0,
    fulfilledOrders: 1,
    pendingOrders: 0,
    cancelledOrders: 1,
    orderedValue: 150,
    cancelledOrderValue: 30,
    issuedValue: 100.5,
    completionRate: 1,
  },
  statusDistribution: [
    { status: 'open', orderCount: 0, orderedValue: 0 },
    { status: 'served', orderCount: 1, orderedValue: 150 },
  ],
  departments: [
    {
      department: 'bakery',
      orderCount: 1,
      orderedValue: 150,
      quantityOrdered: 2,
    },
  ],
  waiters: [
    {
      waiterId: WAITER_ID,
      waiterName: 'Demo Waiter One',
      orderCount: 2,
      completedOrders: 1,
      pendingOrders: 0,
      cancelledOrders: 1,
      orderedValue: 150,
    },
  ],
  rows: [
    {
      id: ORDER_ID,
      orderNumber: 'ORD-000123',
      waiterId: WAITER_ID,
      waiterName: 'Demo Waiter One',
      tableReference: 'Table 4',
      notes: 'No ice, "extra" lemon\nsecond line',
      status: 'served',
      totalAmount: 150,
      issuedAmount: 100.5,
      currency: 'ETB',
      createdAt: NOW,
      updatedAt: NOW,
      collectedAt: null,
      servedAt: NOW,
      cancelledAt: null,
      fulfillments: [
        {
          department: 'bakery',
          status: 'issued',
          handledById: USER_ID,
          issuedAt: NOW,
        },
      ],
    },
  ],
  pagination: { page: 1, pageSize: 20, total: 1, totalPages: 1 },
};

const PRODUCTS_PAYLOAD = {
  summary: {
    totalProducts: 1,
    productsWithSales: 1,
    totalSales: 60.25,
    totalQuantityIssued: 2,
  },
  categories: [
    { categoryName: 'Breads', sales: 60.25, quantityIssued: 2, issueCount: 1 },
  ],
  rows: [
    {
      productId: PRODUCT_ID,
      productName: 'Fresh Bread',
      currentProductName: 'Fresh Bread',
      categoryId: '22222222-2222-4222-8222-222222222222',
      categoryName: 'Breads',
      currentCategoryName: 'Breads',
      department: 'bakery',
      sales: 60.25,
      quantityIssued: 2,
      issueCount: 1,
      orderCount: 1,
      lastIssuedAt: NOW,
      isActive: true,
      isAvailable: true,
    },
  ],
  pagination: { page: 1, pageSize: 20, total: 1, totalPages: 1 },
};

const WAITERS_PAYLOAD = {
  summary: {
    totalWaiters: 1,
    activeWaiters: 1,
    outstandingWaiters: 1,
    totalDebits: 120,
    totalCredits: 20,
    totalOutstanding: 100,
    totalBakeryOutstanding: 60,
    totalDrinksOutstanding: 40,
    periodDebits: 35,
    periodCredits: 0,
    paymentsReceived: 0,
  },
  rows: [
    {
      waiterId: WAITER_ID,
      waiterName: 'Demo Waiter One',
      isActive: true,
      outstandingBalance: 100,
      totalDebits: 120,
      totalCredits: 20,
      overallOutstandingBalance: 100,
      bakeryDebits: 70,
      bakeryCredits: 10,
      bakeryOutstanding: 60,
      drinksDebits: 50,
      drinksCredits: 10,
      drinksOutstanding: 40,
      entryCount: 3,
      lastEntryAt: NOW,
      periodDebits: 35,
      periodCredits: 0,
      paymentsReceived: 0,
      periodEntryCount: 1,
    },
  ],
  pagination: { page: 1, pageSize: 20, total: 1, totalPages: 1 },
};

const TRANSACTIONS_PAYLOAD = {
  summary: {
    totalEntries: 1,
    totalDebits: 35,
    totalCredits: 0,
    netChange: 35,
    paymentsReceived: 0,
  },
  rows: [
    {
      id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      waiterId: WAITER_ID,
      waiterName: 'Demo Waiter One',
      entryType: 'debit_issuance',
      direction: 'debit',
      amount: 35,
      currency: 'ETB',
      department: 'bakery',
      orderId: ORDER_ID,
      orderNumber: 'ORD-000123',
      fulfillmentId: null,
      issueId: null,
      relatedEntryId: null,
      referenceNote: 'Issued bakery items',
      sourceType: 'fulfillment_issue',
      sourceReference: null,
      recordedById: USER_ID,
      recordedByName: 'Demo Cashier',
      createdAt: NOW,
    },
  ],
  pagination: { page: 1, pageSize: 20, total: 1, totalPages: 1 },
};

const LEVELS_PAYLOAD = {
  summary: {
    totalItems: 2,
    ingredientCount: 1,
    productCount: 1,
    lowStockCount: 1,
    outOfStockCount: 0,
    inStockCount: 2,
    totalIngredientValueEtb: 250,
    ingredientsWithoutCostCount: 0,
  },
  rows: [
    {
      itemId: '33333333-3333-4333-8333-333333333333',
      itemType: 'ingredient',
      name: 'Flour',
      departmentScope: 'shared',
      department: null,
      categoryId: '44444444-4444-4444-8444-444444444444',
      categoryName: 'Dry goods',
      unitOfMeasure: 'kg',
      quantityOnHand: 5,
      lowStockThreshold: 10,
      isLowStock: true,
      isOutOfStock: false,
      unitCostEtb: 50,
      costSource: 'average',
      valuationEtb: 250,
    },
  ],
  pagination: { page: 1, pageSize: 20, total: 1, totalPages: 1 },
};

const MOVEMENTS_PAYLOAD = {
  summary: {
    totalMovements: 1,
    totalCostEtb: 250,
    movementsWithoutCostCount: 0,
  },
  byType: [
    { movementType: 'purchase_in', movementCount: 1, totalCostEtb: 250 },
  ],
  items: [
    {
      itemType: 'ingredient',
      itemId: '33333333-3333-4333-8333-333333333333',
      itemName: 'Flour',
      unitOfMeasure: 'kg',
      movementCount: 1,
      quantityIn: 5,
      quantityOut: 0,
      netQuantity: 5,
      totalCostEtb: 250,
    },
  ],
  rows: [
    {
      id: '55555555-5555-4555-8555-555555555555',
      itemType: 'ingredient',
      itemId: '33333333-3333-4333-8333-333333333333',
      ingredientId: '33333333-3333-4333-8333-333333333333',
      productId: null,
      itemName: 'Flour',
      unitOfMeasure: 'kg',
      departmentScope: 'shared',
      movementType: 'purchase_in',
      quantityDelta: 5,
      balanceAfter: 5,
      previousBalance: 0,
      inputQuantity: 5,
      inputUnit: 'kg',
      unitCostEtb: 50,
      totalCostEtb: 250,
      referenceType: 'stock_receipt',
      referenceId: '66666666-6666-4666-8666-666666666666',
      reason: null,
      recordedById: USER_ID,
      recordedByName: 'Demo Baker',
      relatedMovementId: null,
      createdAt: NOW,
    },
  ],
  pagination: { page: 1, pageSize: 20, total: 1, totalPages: 1 },
};

const RECEIPTS_PAYLOAD = {
  summary: {
    totalReceipts: 1,
    totalCostEtb: 250,
    receiptsWithoutCostCount: 0,
    distinctIngredients: 1,
    partialDeliveries: 0,
  },
  rows: [
    {
      id: '66666666-6666-4666-8666-666666666666',
      ingredientId: '33333333-3333-4333-8333-333333333333',
      ingredientName: 'Flour',
      departmentScope: 'shared',
      quantityReceived: 5,
      unitOfMeasure: 'kg',
      baseQuantity: 5,
      ingredientUnit: 'kg',
      supplierName: 'Supplier PLC',
      totalCostEtb: 250,
      unitCostEtb: 50,
      receivedAt: NOW,
      deliveryReference: 'DN-1',
      isPartialDelivery: false,
      notes: null,
      receivedById: USER_ID,
      receivedByName: 'Demo Cashier',
      createdAt: NOW,
    },
  ],
  pagination: { page: 1, pageSize: 20, total: 1, totalPages: 1 },
};

const PRODUCTION_PAYLOAD = {
  summary: {
    totalBatches: 1,
    completedBatches: 1,
    inProgressBatches: 0,
    draftBatches: 0,
    cancelledBatches: 0,
    plannedQuantity: 10,
    actualQuantity: 9,
    wastageQuantity: 1,
    netFinishedQuantity: 8,
  },
  products: [
    {
      productId: PRODUCT_ID,
      productName: 'Fresh Bread',
      batchCount: 1,
      actualQuantity: 9,
      wastageQuantity: 1,
      netFinishedQuantity: 8,
      lastCompletedAt: NOW,
    },
  ],
  ingredients: [
    {
      ingredientId: '33333333-3333-4333-8333-333333333333',
      ingredientName: 'Flour',
      unitOfMeasure: 'kg',
      quantityUsed: 4,
      batchCount: 1,
    },
  ],
  availability: [
    {
      productId: PRODUCT_ID,
      productName: 'Fresh Bread',
      categoryName: 'Breads',
      unitOfMeasure: 'unit',
      quantityOnHand: 8,
      lowStockThreshold: 2,
      isLowStock: false,
      isOutOfStock: false,
    },
  ],
  rows: [
    {
      id: '77777777-7777-4777-8777-777777777777',
      batchCode: 'BATCH-0001',
      productId: PRODUCT_ID,
      productName: 'Fresh Bread',
      productUnit: 'unit',
      bakerId: USER_ID,
      bakerName: 'Demo Baker',
      status: 'completed',
      plannedQuantity: 10,
      actualQuantity: 9,
      wastageQuantity: 1,
      netFinishedQuantity: 8,
      producedAt: NOW,
      startedAt: NOW,
      completedAt: NOW,
      completedById: USER_ID,
      completedByName: 'Demo Baker',
      recipeVersionId: null,
      notes: null,
      createdAt: NOW,
      updatedAt: NOW,
    },
  ],
  pagination: { page: 1, pageSize: 20, total: 1, totalPages: 1 },
};

const ACTIVITY_PAYLOAD = {
  summary: { totalEvents: 1, distinctActors: 1 },
  actions: [{ action: 'order.created', eventCount: 1, lastEventAt: NOW }],
  actors: [
    {
      actorId: WAITER_ID,
      actorName: 'Demo Waiter One',
      actorRole: 'waiter',
      eventCount: 1,
      lastEventAt: NOW,
    },
  ],
  rows: [
    {
      id: '88888888-8888-4888-8888-888888888888',
      actorId: WAITER_ID,
      actorName: 'Demo Waiter One',
      actorRole: 'waiter',
      action: 'order.created',
      entityType: 'order',
      entityId: ORDER_ID,
      metadata: { orderNumber: 'ORD-000123' },
      createdAt: NOW,
    },
  ],
  pagination: { page: 1, pageSize: 20, total: 1, totalPages: 1 },
};

const DEFAULT_RESPONSES: Record<string, unknown> = {
  report_sales: SALES_PAYLOAD,
  report_orders: ORDERS_PAYLOAD,
  report_products: PRODUCTS_PAYLOAD,
  report_waiters: WAITERS_PAYLOAD,
  report_waiter_transactions: TRANSACTIONS_PAYLOAD,
  report_inventory_levels: LEVELS_PAYLOAD,
  report_inventory_movements: MOVEMENTS_PAYLOAD,
  report_inventory_receipts: RECEIPTS_PAYLOAD,
  report_production: PRODUCTION_PAYLOAD,
  report_activity: ACTIVITY_PAYLOAD,
};

interface RpcCall {
  fn: string;
  params: Record<string, unknown>;
}

function makeService(
  overrides: Record<string, unknown> = {},
  errors: Record<string, { message: string; code?: string }> = {},
) {
  const calls: RpcCall[] = [];
  const responses = { ...DEFAULT_RESPONSES, ...overrides };
  const client = {
    rpc: async (fn: string, params: Record<string, unknown>) => {
      calls.push({ fn, params });
      if (errors[fn]) {
        return { data: null, error: errors[fn] };
      }
      return { data: responses[fn], error: null };
    },
  } as unknown as SupabaseClient;
  return { service: new SupabaseReportingService(() => client), calls };
}

const salesQuery: SalesReportQuery = {
  preset: 'previous_month',
  granularity: 'week',
  department: 'bakery',
  categoryId: '22222222-2222-4222-8222-222222222222',
  productId: PRODUCT_ID,
  waiterId: WAITER_ID,
  employeeId: USER_ID,
};

test('sales report resolves the Addis range and forwards every filter to SQL', async () => {
  const { service, calls } = makeService();
  const result = await service.getSales(actor(), salesQuery);

  assert.equal(result.summary.totalSales, 100.5);
  assert.equal(result.meta.report, 'sales');
  assert.equal(result.meta.currency, 'ETB');
  assert.equal(result.meta.timezone, REPORT_TIMEZONE);
  assert.equal(result.meta.range.timezone, REPORT_TIMEZONE);
  assert.equal(result.meta.range.preset, 'previous_month');
  assert.equal(result.meta.range.fromDate, '2026-11-01');
  assert.equal(result.meta.range.toDate, '2026-11-30');
  assert.equal(result.meta.range.from, '2026-10-31T21:00:00.000Z');
  assert.equal(result.meta.range.to, '2026-11-30T21:00:00.000Z');

  assert.equal(calls.length, 1);
  assert.equal(calls[0].fn, 'report_sales');
  assert.deepEqual(calls[0].params, {
    p_from: '2026-10-31T21:00:00.000Z',
    p_to: '2026-11-30T21:00:00.000Z',
    p_granularity: 'week',
    p_department: 'bakery',
    p_category_id: salesQuery.categoryId,
    p_product_id: PRODUCT_ID,
    p_waiter_id: WAITER_ID,
    p_employee_id: USER_ID,
  });
});

test('non-admin actors are rejected before any report query', async () => {
  const { service, calls } = makeService();
  for (const role of ['waiter', 'baker', 'bakery_cashier', 'drinks_cashier'] as UserRole[]) {
    await assert.rejects(
      service.getSales(actor(role), salesQuery),
      (error: unknown) => {
        assert.ok(error instanceof AppError);
        assert.equal(error.statusCode, 403);
        assert.equal(error.code, 'FORBIDDEN');
        return true;
      },
    );
  }
  assert.equal(calls.length, 0);
});

test('inventory levels is a current snapshot without a range in meta', async () => {
  const { service, calls } = makeService();
  const result = await service.getInventoryLevels(actor(), {
    stockStatus: 'low',
    itemType: 'ingredient',
    department: 'bakery',
    categoryId: '44444444-4444-4444-8444-444444444444',
    search: ' flour ',
    page: 2,
    pageSize: 10,
  });
  assert.equal(result.meta.range, undefined);
  assert.equal(result.meta.report, 'inventory-levels');
  assert.deepEqual(calls[0].params, {
    p_department: 'bakery',
    p_item_type: 'ingredient',
    p_stock_status: 'low',
    p_category_id: '44444444-4444-4444-8444-444444444444',
    p_search: 'flour',
    p_page: 2,
    p_page_size: 10,
  });
});

test('overview aggregates the dashboard sections in parallel', async () => {
  const { service, calls } = makeService();
  const result = await service.getOverview(actor(), { preset: 'today' });
  assert.equal(result.meta.report, 'overview');
  assert.equal(result.meta.range.preset, 'today');
  assert.equal(result.sales.summary.totalSales, 100.5);
  assert.equal(result.orders.recent[0].orderNumber, 'ORD-000123');
  assert.equal(result.waiters.top[0].outstandingBalance, 100);
  assert.equal(result.inventoryLevels.summary.totalItems, 2);
  assert.equal(result.inventoryLevels.attention[0].isLowStock, true);
  assert.equal(result.production.summary.netFinishedQuantity, 8);
  assert.equal(result.activity.rows[0].action, 'order.created');

  const fns = calls.map((call) => call.fn).sort();
  assert.deepEqual(fns, [
    'report_activity',
    'report_inventory_levels',
    'report_inventory_levels',
    'report_orders',
    'report_production',
    'report_sales',
    'report_waiters',
  ]);
  const inventoryCalls = calls.filter(
    (call) => call.fn === 'report_inventory_levels',
  );
  assert.deepEqual(
    inventoryCalls.map((call) => call.params.p_stock_status).sort(),
    ['all', 'low'],
  );
});

test('RPC errors become safe application errors', async () => {
  const validation = makeService({}, { report_activity: { message: 'Invalid report date range.', code: '22023' } });
  await assert.rejects(validation.service.getActivity(actor(), {}), (error: unknown) => {
    assert.ok(error instanceof AppError);
    assert.equal(error.statusCode, 400);
    assert.equal(error.code, 'VALIDATION_ERROR');
    return true;
  });

  const failure = makeService({}, { report_production: { message: 'connection reset', code: '08006' } });
  await assert.rejects(failure.service.getProduction(actor(), {}), (error: unknown) => {
    assert.ok(error instanceof AppError);
    assert.equal(error.statusCode, 500);
    assert.equal(error.code, 'REPORT_GENERATION_FAILED');
    return true;
  });
});

test('CSV export requests up to 5000 rows, escapes values, and adds a BOM', async () => {
  const { service, calls } = makeService();
  const query: ReportExportQuery = {
    format: 'csv',
    from: '2026-12-01',
    to: '2026-12-16',
    search: 'ORD-000123',
  };
  const result = await service.exportReport(actor(), 'orders', query);

  assert.equal(result.format, 'csv');
  assert.equal(result.contentType, 'text/csv; charset=utf-8');
  assert.match(result.filename, /^kano-lounge-orders-2026-12-01_to_2026-12-16\.csv$/);
  assert.equal(calls[0].params.p_page_size, REPORT_EXPORT_MAX_ROWS);
  assert.equal(calls[0].params.p_page, 1);

  const text = result.buffer.toString('utf8');
  assert.ok(text.startsWith('\uFEFFReport,Orders Report'));
  assert.match(text, /Filter - Search,ORD-000123/);
  assert.match(text, /"No ice, ""extra"" lemon/);
  assert.match(text, /Matching rows,1/);
  assert.match(text, /Truncated,no/);
  assert.equal(result.document.rows[0][0], 'ORD-000123');
  assert.equal(result.document.truncated, false);
});

test('exports flag truncation when the matching total exceeds exported rows', async () => {
  const { service } = makeService({
    report_orders: {
      ...ORDERS_PAYLOAD,
      pagination: { page: 1, pageSize: 5000, total: 6000, totalPages: 2 },
    },
  });
  const result = await service.exportReport(actor(), 'orders', { format: 'csv' });
  assert.equal(result.document.totalRows, 6000);
  assert.equal(result.document.truncated, true);
  const text = result.buffer.toString('utf8');
  assert.match(text, /Truncated,yes/);
  assert.match(text, /Exported rows,1/);
});

test('PDF export returns a PDF document with the same report data', async () => {
  const { service } = makeService();
  const result = await service.exportReport(actor(), 'sales', {
    format: 'pdf',
    preset: 'this_month',
    department: 'bakery',
  });
  assert.equal(result.format, 'pdf');
  assert.equal(result.contentType, 'application/pdf');
  assert.match(result.filename, /^kano-lounge-sales-\d{4}-\d{2}-\d{2}_to_\d{4}-\d{2}-\d{2}\.pdf$/);
  assert.equal(result.buffer.subarray(0, 5).toString('ascii'), '%PDF-');
  assert.ok(result.buffer.length > 1000);
  assert.equal(result.document.title, 'Sales Report');
  assert.equal(result.document.rows.length, 1);
});

test('every report exports in both formats through its corresponding RPC', async () => {
  const { service, calls } = makeService();
  const expectedRpc: Record<string, string> = {
    sales: 'report_sales',
    orders: 'report_orders',
    products: 'report_products',
    waiters: 'report_waiters',
    'waiter-transactions': 'report_waiter_transactions',
    'inventory-levels': 'report_inventory_levels',
    'inventory-movements': 'report_inventory_movements',
    'inventory-receipts': 'report_inventory_receipts',
    production: 'report_production',
    activity: 'report_activity',
  };

  for (const [report, rpc] of Object.entries(expectedRpc)) {
    for (const format of ['csv', 'pdf'] as const) {
      calls.length = 0;
      const result = await service.exportReport(
        actor(),
        report as keyof typeof expectedRpc & Parameters<typeof service.exportReport>[1],
        { format },
      );
      assert.equal(calls[0].fn, rpc, `${report} should call ${rpc}`);
      assert.ok(result.buffer.length > 0);
      assert.equal(result.document.report, report);
      assert.ok(result.document.columns.length > 0);
    }
  }
});
