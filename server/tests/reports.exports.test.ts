import assert from 'node:assert/strict';
import test from 'node:test';

import {
  ReportExportDocument,
  renderReportCsv,
  renderReportExport,
  renderReportPdf,
} from '../src/modules/reports/reporting.exports';
import {
  buildReportExportDocument,
} from '../src/modules/reports/reporting.exporters';
import { ReportDateRange } from '../src/modules/reports/reporting.dates';
import { ReportExportQuery } from '../src/modules/reports/reporting.schemas';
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
} from '../src/modules/reports/reporting.types';

const RANGE: ReportDateRange = {
  timezone: 'Africa/Addis_Ababa',
  preset: 'custom',
  fromDate: '2026-12-01',
  toDate: '2026-12-16',
  from: '2026-11-30T21:00:00.000Z',
  to: '2026-12-16T21:00:00.000Z',
};

const PAGINATION = { page: 1, pageSize: 20, total: 1, totalPages: 1 };

function sampleDocument(overrides: Partial<ReportExportDocument> = {}): ReportExportDocument {
  return {
    report: 'orders',
    title: 'Orders Report',
    generatedAt: '2026-12-16T10:00:00.000Z',
    timezone: 'Africa/Addis_Ababa',
    currency: 'ETB',
    range: RANGE,
    filters: [
      { label: 'Status', value: 'Served' },
      { label: 'Search', value: 'note, with "quotes"' },
    ],
    summary: [{ label: 'Total orders', value: '2' }],
    columns: ['Order number', 'Notes'],
    rows: [
      ['ORD-1', 'plain text'],
      ['ORD-2', 'line one\nline two, "quoted"'],
    ],
    totalRows: 2,
    truncated: false,
    notes: ['Includes all orders created in range.'],
    filenameBase: 'kano-lounge-orders-2026-12-01_to_2026-12-16',
    ...overrides,
  };
}

function pdfText(pdf: Buffer): string {
  const raw = pdf.toString('latin1');
  const parts: string[] = [];
  const pattern = /<([0-9a-fA-F]+)>/g;
  let match: RegExpExecArray | null;
  while ((match = pattern.exec(raw)) !== null) {
    parts.push(Buffer.from(match[1], 'hex').toString('latin1'));
  }
  return parts.join('');
}

test('renderReportCsv writes BOM, metadata preamble, and RFC 4180 escaped rows', () => {
  const buffer = renderReportCsv(sampleDocument());
  const text = buffer.toString('utf8');

  assert.equal(buffer[0], 0xef);
  assert.equal(buffer[1], 0xbb);
  assert.equal(buffer[2], 0xbf);
  assert.ok(text.startsWith('\uFEFFReport,Orders Report\r\n'));
  assert.ok(text.endsWith('\r\n'));
  assert.ok(text.includes('Generated at,2026-12-16 13:00:00 (EAT)\r\n'));
  assert.ok(text.includes('Timezone,Africa/Addis_Ababa\r\n'));
  assert.ok(text.includes('Currency,ETB\r\n'));
  assert.ok(text.includes('From date,2026-12-01\r\n'));
  assert.ok(text.includes('To date,2026-12-16\r\n'));
  assert.ok(text.includes('Preset,custom\r\n'));
  assert.ok(text.includes('From (UTC),2026-11-30T21:00:00.000Z\r\n'));
  assert.ok(text.includes('"To (UTC, exclusive)",2026-12-16T21:00:00.000Z\r\n'));
  assert.ok(text.includes('Filter - Status,Served\r\n'));
  assert.ok(text.includes('Filter - Search,"note, with ""quotes"""\r\n'));
  assert.ok(text.includes('Summary - Total orders,2\r\n'));
  assert.ok(text.includes('Matching rows,2\r\n'));
  assert.ok(text.includes('Exported rows,2\r\n'));
  assert.ok(text.includes('Truncated,no\r\n'));
  assert.ok(text.includes('Note,Includes all orders created in range.\r\n'));
  assert.ok(text.includes('\r\nOrder number,Notes\r\nORD-1,plain text\r\n'));
  assert.ok(text.includes('ORD-2,"line one\nline two, ""quoted"""\r\n'));
});

test('renderReportCsv marks truncated exports and omits range when not provided', () => {
  const buffer = renderReportCsv(
    sampleDocument({
      report: 'inventory-levels',
      range: undefined,
      filters: [],
      rows: [],
      totalRows: 100,
      truncated: true,
    }),
  );
  const text = buffer.toString('utf8');

  assert.ok(!text.includes('From date'));
  assert.ok(!text.includes('Preset'));
  assert.ok(text.includes('Truncated,yes\r\n'));
  assert.ok(text.includes('Matching rows,100\r\n'));
  assert.ok(text.includes('Exported rows,0\r\n'));
  assert.ok(text.endsWith('\r\nOrder number,Notes\r\n'));
});

test('renderReportExport dispatches csv by default and pdf when requested', async () => {
  const document = sampleDocument();
  const csv = await renderReportExport(document, 'csv');
  assert.equal(csv[0], 0xef);

  const pdf = await renderReportExport(document, 'pdf');
  assert.ok(pdf.subarray(0, 5).toString('ascii') === '%PDF-');
  assert.ok(pdf.toString('latin1').includes('%%EOF'));
});

test('renderReportPdf renders metadata, empty states, and paginates long reports', async () => {
  const pdf = await renderReportPdf(sampleDocument());
  const raw = pdf.toString('latin1');
  const text = pdfText(pdf);
  assert.ok(raw.startsWith('%PDF-'));
  assert.ok(text.includes('Orders Report'));
  assert.ok(text.includes('Africa/Addis_Ababa'));
  assert.ok(text.includes('Includes all orders created in range.'));
  assert.ok(/\/Type\s*\/Page\b/.test(raw));
  assert.ok(pdf.length > 1500);

  const empty = await renderReportPdf(
    sampleDocument({ rows: [], totalRows: 0, filters: [], summary: [], notes: [] }),
  );
  const emptyRaw = empty.toString('latin1');
  assert.ok(emptyRaw.startsWith('%PDF-'));
  assert.ok(pdfText(empty).includes('No matching records'));

  const longRows = Array.from({ length: 150 }, (_, index) => [
    `ORD-${index + 1}`,
    `Row ${index + 1} with enough text to wrap cleanly in the exported table cells.`,
  ]);
  const multiPage = await renderReportPdf(
    sampleDocument({ rows: longRows, totalRows: 150, truncated: true }),
  );
  const multiRaw = multiPage.toString('latin1');
  const pageMatches = multiRaw.match(/\/Type\s*\/Page\b/g) ?? [];
  assert.ok(pageMatches.length > 2, 'long exports span multiple PDF pages');
  assert.ok(pdfText(multiPage).includes('Only the first 150 rows are included'));
  assert.ok(multiPage.length > pdf.length);
});

test('buildReportExportDocument builds sales export from payload and labels filters', () => {
  const payload: SalesReportResponse = {
    meta: {
      report: 'sales',
      generatedAt: '2026-12-16T10:00:00.000Z',
      currency: 'ETB',
      timezone: 'Africa/Addis_Ababa',
      range: RANGE,
    },
    summary: {
      totalSales: 100,
      bakerySales: 100,
      drinksSales: 0,
      totalQuantityIssued: 2,
      issueCount: 1,
      lineCount: 1,
    },
    series: [
      { bucket: '2026-12-01', sales: 100, bakerySales: 100, drinksSales: 0, quantityIssued: 2 },
    ],
    departments: [{ department: 'bakery', sales: 100, quantityIssued: 2, issueCount: 1 }],
    categories: [{ categoryName: 'Bakery', sales: 100, quantityIssued: 2, issueCount: 1 }],
    products: [
      {
        productId: 'p1',
        productName: 'Bread',
        categoryName: 'Bakery',
        department: 'bakery',
        sales: 100,
        quantityIssued: 2,
        issueCount: 1,
      },
    ],
  };
  const query: ReportExportQuery = {
    format: 'csv',
    from: '2026-12-01',
    to: '2026-12-16',
    granularity: 'day',
    department: 'bakery',
    status: 'served',
    includeInactive: true,
  };

  const document = buildReportExportDocument(
    'sales',
    payload,
    query,
    '2026-12-16T10:00:00.000Z',
  );

  assert.equal(document.title, 'Sales Report');
  assert.equal(document.filenameBase, 'kano-lounge-sales-2026-12-01_to_2026-12-16');
  assert.deepEqual(document.filters, [
    { label: 'Department', value: 'bakery' },
    { label: 'Status', value: 'Served' },
    { label: 'Granularity', value: 'day' },
    { label: 'Include inactive', value: 'Yes' },
  ]);
  assert.deepEqual(document.summary[0], {
    label: 'Total sales (issued value)',
    value: '100.00 ETB',
  });
  assert.deepEqual(document.rows[0], ['Bread', 'Bakery', 'bakery', '2', '100.00', '1']);
  assert.equal(document.totalRows, 1);
  assert.equal(document.truncated, false);
  assert.equal(document.columns.length, 6);
});

test('buildReportExportDocument builds orders, products, and waiters documents', () => {
  const generatedAt = '2026-12-16T10:00:00.000Z';
  const ordersPayload: OrdersReportResponse = {
    meta: {
      report: 'orders',
      generatedAt,
      currency: 'ETB',
      timezone: 'Africa/Addis_Ababa',
      range: RANGE,
    },
    summary: {
      totalOrders: 1,
      completedOrders: 1,
      collectedOrders: 0,
      fulfilledOrders: 1,
      pendingOrders: 0,
      cancelledOrders: 0,
      orderedValue: 150,
      cancelledOrderValue: 0,
      issuedValue: 100,
      completionRate: 1,
    },
    statusDistribution: [{ status: 'served', orderCount: 1, orderedValue: 150 }],
    departments: [{ department: 'bakery', orderCount: 1, orderedValue: 150, quantityOrdered: 3 }],
    waiters: [
      {
        waiterId: 'w1',
        waiterName: 'Demo Waiter One',
        orderCount: 1,
        completedOrders: 1,
        pendingOrders: 0,
        cancelledOrders: 0,
        orderedValue: 150,
      },
    ],
    rows: [
      {
        id: 'o1',
        orderNumber: 'ORD-1',
        waiterId: 'w1',
        waiterName: 'Demo Waiter One',
        tableReference: 'T1',
        notes: null,
        status: 'served',
        totalAmount: 150,
        issuedAmount: 100,
        currency: 'ETB',
        createdAt: '2026-12-16T09:00:00.000Z',
        updatedAt: '2026-12-16T10:00:00.000Z',
        collectedAt: null,
        servedAt: '2026-12-16T10:00:00.000Z',
        cancelledAt: null,
        fulfillments: [
          { department: 'bakery', status: 'served', handledById: 'u1', issuedAt: null },
        ],
      },
    ],
    pagination: { ...PAGINATION, total: 5 },
  };

  const orders = buildReportExportDocument('orders', ordersPayload, { format: 'csv' }, generatedAt);
  assert.equal(orders.title, 'Orders Report');
  assert.equal(orders.filenameBase, 'kano-lounge-orders-2026-12-01_to_2026-12-16');
  assert.equal(orders.truncated, true);
  assert.equal(orders.totalRows, 5);
  assert.equal(orders.rows.length, 1);
  assert.deepEqual(orders.rows[0].slice(0, 7), [
    'ORD-1',
    'Served',
    'Demo Waiter One',
    'T1',
    'bakery:served',
    '150.00',
    '100.00',
  ]);
  assert.deepEqual(orders.rows[0][9], '2026-12-16 13:00:00 (EAT)');
  assert.ok(orders.notes.some((note) => note.includes('Completion rate')));

  const productsPayload: ProductsReportResponse = {
    meta: {
      report: 'products',
      generatedAt,
      currency: 'ETB',
      timezone: 'Africa/Addis_Ababa',
      range: RANGE,
    },
    summary: { totalProducts: 1, productsWithSales: 1, totalSales: 100, totalQuantityIssued: 2 },
    categories: [{ categoryName: 'Bakery', sales: 100, quantityIssued: 2, issueCount: 1 }],
    rows: [
      {
        productId: 'p1',
        productName: 'Bread Snapshot',
        currentProductName: 'Bread Current',
        categoryId: 'c1',
        categoryName: 'Bakery Snapshot',
        currentCategoryName: 'Bakery',
        department: 'bakery',
        sales: 100,
        quantityIssued: 2,
        issueCount: 1,
        orderCount: 1,
        lastIssuedAt: '2026-12-16T09:00:00.000Z',
        isActive: true,
        isAvailable: false,
      },
    ],
    pagination: PAGINATION,
  };
  const products = buildReportExportDocument(
    'products',
    productsPayload,
    { format: 'csv' },
    generatedAt,
  );
  assert.equal(products.title, 'Product Performance Report');
  assert.deepEqual(products.rows[0].slice(0, 4), [
    'Bread Snapshot',
    'Bread Current',
    'Bakery Snapshot',
    'bakery',
  ]);
  assert.deepEqual(products.rows[0].slice(4, 9), ['Yes', 'No', '2', '100.00', '1']);
  assert.equal(products.rows[0][10], '2026-12-16 12:00:00 (EAT)');

  const waitersPayload: WaitersReportResponse = {
    meta: {
      report: 'waiters',
      generatedAt,
      currency: 'ETB',
      timezone: 'Africa/Addis_Ababa',
      range: RANGE,
    },
    summary: {
      totalWaiters: 2,
      activeWaiters: 2,
      outstandingWaiters: 1,
      totalDebits: 100,
      totalCredits: 30,
      totalOutstanding: 70,
      totalBakeryOutstanding: 40,
      totalDrinksOutstanding: 30,
      periodDebits: 100,
      periodCredits: 30,
      paymentsReceived: 30,
    },
    rows: [
      {
        waiterId: 'w1',
        waiterName: 'Demo Waiter One',
        isActive: true,
        outstandingBalance: 70,
        totalDebits: 100,
        totalCredits: 30,
        overallOutstandingBalance: 70,
        bakeryDebits: 70,
        bakeryCredits: 30,
        bakeryOutstanding: 40,
        drinksDebits: 30,
        drinksCredits: 0,
        drinksOutstanding: 30,
        entryCount: 2,
        lastEntryAt: '2026-12-16T09:00:00.000Z',
        periodDebits: 100,
        periodCredits: 30,
        paymentsReceived: 30,
        periodEntryCount: 2,
      },
    ],
    pagination: PAGINATION,
  };
  const waiters = buildReportExportDocument(
    'waiters',
    waitersPayload,
    { format: 'csv', department: 'bakery' },
    generatedAt,
  );
  assert.equal(waiters.title, 'Waiter Accounts Report');
  assert.deepEqual(waiters.summary[2], {
    label: 'Waiters with outstanding balance',
    value: '1',
  });
  assert.equal(waiters.rows[0][0], 'Demo Waiter One');
  assert.equal(waiters.rows[0][2], '70.00');
  assert.equal(waiters.rows[0][10], '30.00');
});

test('buildReportExportDocument builds ledger, inventory, production, and activity documents', () => {
  const generatedAt = '2026-12-16T21:30:00.000Z';
  const range = {
    ...RANGE,
    from: '2026-12-01T21:00:00.000Z',
    to: '2026-12-16T21:00:00.000Z',
  };

  const transactionsPayload: WaiterTransactionsReportResponse = {
    meta: {
      report: 'waiter-transactions',
      generatedAt,
      currency: 'ETB',
      timezone: 'Africa/Addis_Ababa',
      range,
    },
    summary: {
      totalEntries: 1,
      totalDebits: 130,
      totalCredits: 0,
      netChange: 130,
      paymentsReceived: 0,
    },
    rows: [
      {
        id: 'e1',
        waiterId: 'w1',
        waiterName: 'Demo Waiter One',
        entryType: 'debit_issuance',
        direction: 'debit',
        amount: 130,
        currency: 'ETB',
        department: 'bakery',
        orderId: 'o1',
        orderNumber: 'ORD-1',
        fulfillmentId: 'f1',
        issueId: 'i1',
        relatedEntryId: null,
        referenceNote: 'Issued bakery items',
        sourceType: 'fulfillment_issue',
        sourceReference: 'i1',
        recordedById: 'u1',
        recordedByName: 'Demo Bakery Cashier',
        createdAt: '2026-12-16T09:00:00.000Z',
      },
    ],
    pagination: PAGINATION,
  };
  const transactions = buildReportExportDocument(
    'waiter-transactions',
    transactionsPayload,
    { format: 'csv', entryType: 'debit_issuance' },
    generatedAt,
  );
  assert.equal(transactions.title, 'Waiter Transaction History');
  assert.deepEqual(transactions.filters, [{ label: 'Entry type', value: 'Issued items (debit)' }]);
  assert.deepEqual(transactions.rows[0].slice(0, 9), [
    '2026-12-16 12:00:00 (EAT)',
    'Demo Waiter One',
    'Issued items (debit)',
    'debit',
    'bakery',
    '130.00',
    'ORD-1',
    'Issued bakery items',
    'Demo Bakery Cashier',
  ]);

  const levelsPayload: InventoryLevelsReportResponse = {
    meta: {
      report: 'inventory-levels',
      generatedAt,
      currency: 'ETB',
      timezone: 'Africa/Addis_Ababa',
    },
    summary: {
      totalItems: 2,
      ingredientCount: 1,
      productCount: 1,
      lowStockCount: 1,
      outOfStockCount: 0,
      inStockCount: 1,
      totalIngredientValueEtb: 100,
      ingredientsWithoutCostCount: 0,
    },
    rows: [
      {
        itemId: 'i1',
        itemType: 'ingredient',
        name: 'Flour',
        departmentScope: 'bakery',
        department: null,
        categoryId: 'c1',
        categoryName: 'Dry goods',
        unitOfMeasure: 'kg',
        quantityOnHand: 2,
        lowStockThreshold: 5,
        isLowStock: true,
        isOutOfStock: false,
        unitCostEtb: 50,
        costSource: 'average',
        valuationEtb: 100,
      },
      {
        itemId: 'p1',
        itemType: 'product',
        name: 'Bread',
        departmentScope: null,
        department: 'bakery',
        categoryId: 'c2',
        categoryName: 'Bakery',
        unitOfMeasure: 'unit',
        quantityOnHand: 7,
        lowStockThreshold: 3,
        isLowStock: false,
        isOutOfStock: false,
        unitCostEtb: null,
        costSource: 'none',
        valuationEtb: null,
      },
    ],
    pagination: { ...PAGINATION, total: 3 },
  };
  const levels = buildReportExportDocument(
    'inventory-levels',
    levelsPayload,
    { format: 'csv', itemType: 'ingredient', stockStatus: 'low', status: 'served' },
    generatedAt,
  );
  assert.equal(levels.title, 'Inventory Levels Report');
  assert.equal(levels.filenameBase, 'kano-lounge-inventory-levels-2026-12-17');
  assert.equal(levels.range, undefined);
  assert.deepEqual(levels.filters, [
    { label: 'Status', value: 'Served' },
    { label: 'Item type', value: 'ingredient' },
    { label: 'Stock status', value: 'low' },
  ]);
  assert.equal(levels.totalRows, 3);
  assert.equal(levels.truncated, true);
  assert.deepEqual(levels.rows[0], [
    'ingredient',
    'Flour',
    'bakery',
    'Dry goods',
    'kg',
    '2',
    '5',
    'Low stock',
    '50.00',
    '100.00',
    'average',
  ]);
  assert.deepEqual(levels.rows[1].slice(1, 10), [
    'Bread',
    'bakery',
    'Bakery',
    'unit',
    '7',
    '3',
    'In stock',
    '',
    '',
  ]);

  const movementsPayload: InventoryMovementsReportResponse = {
    meta: {
      report: 'inventory-movements',
      generatedAt,
      currency: 'ETB',
      timezone: 'Africa/Addis_Ababa',
      range,
    },
    summary: {
      totalMovements: 1,
      totalCostEtb: 25,
      movementsWithoutCostCount: 0,
    },
    byType: [{ movementType: 'wastage', movementCount: 1, totalCostEtb: 25 }],
    items: [
      {
        itemType: 'ingredient',
        itemId: 'i1',
        itemName: 'Flour',
        unitOfMeasure: 'kg',
        movementCount: 1,
        quantityIn: 0,
        quantityOut: 0.5,
        netQuantity: -0.5,
        totalCostEtb: 25,
      },
    ],
    rows: [
      {
        id: 'm1',
        itemType: 'ingredient',
        itemId: 'i1',
        ingredientId: 'i1',
        productId: null,
        itemName: 'Flour',
        unitOfMeasure: 'kg',
        departmentScope: 'bakery',
        movementType: 'wastage',
        quantityDelta: -0.5,
        balanceAfter: 6.5,
        previousBalance: 7,
        inputQuantity: 0.5,
        inputUnit: 'kg',
        unitCostEtb: 50,
        totalCostEtb: 25,
        referenceType: null,
        referenceId: null,
        reason: 'Spill during prep',
        recordedById: 'u2',
        recordedByName: 'Demo Baker',
        relatedMovementId: null,
        createdAt: '2026-12-16T09:00:00.000Z',
      },
    ],
    pagination: PAGINATION,
  };
  const movements = buildReportExportDocument(
    'inventory-movements',
    movementsPayload,
    { format: 'csv', movementType: 'wastage' },
    generatedAt,
  );
  assert.equal(movements.title, 'Inventory Movements Report');
  assert.ok(movements.summary.some((row) => row.label === 'Movements - Wastage'));
  assert.deepEqual(movements.rows[0].slice(0, 6), [
    '2026-12-16 12:00:00 (EAT)',
    'ingredient',
    'Flour',
    'bakery',
    'Wastage',
    '-0.5',
  ]);
  assert.equal(movements.rows[0][10], '50.00');
  assert.equal(movements.rows[0][11], '25.00');
  assert.equal(movements.rows[0][14], 'Spill during prep');

  const receiptsPayload: InventoryReceiptsReportResponse = {
    meta: {
      report: 'inventory-receipts',
      generatedAt,
      currency: 'ETB',
      timezone: 'Africa/Addis_Ababa',
      range,
    },
    summary: {
      totalReceipts: 1,
      totalCostEtb: 200,
      receiptsWithoutCostCount: 0,
      distinctIngredients: 1,
      partialDeliveries: 0,
    },
    rows: [
      {
        id: 'r1',
        ingredientId: 'i1',
        ingredientName: 'Flour',
        departmentScope: 'bakery',
        quantityReceived: 5,
        unitOfMeasure: 'kg',
        baseQuantity: 5,
        ingredientUnit: 'kg',
        supplierName: 'Supplier A',
        totalCostEtb: 200,
        unitCostEtb: 40,
        receivedAt: '2026-12-16T08:30:00.000Z',
        deliveryReference: 'DN-1',
        isPartialDelivery: false,
        notes: null,
        receivedById: 'u3',
        receivedByName: 'Demo Administrator',
        createdAt: '2026-12-16T08:30:00.000Z',
      },
    ],
    pagination: PAGINATION,
  };
  const receipts = buildReportExportDocument(
    'inventory-receipts',
    receiptsPayload,
    { format: 'csv', department: 'bakery', search: 'Flour' },
    generatedAt,
  );
  assert.equal(receipts.title, 'Inventory Receipts Report');
  assert.deepEqual(receipts.rows[0].slice(0, 14), [
    '2026-12-16 11:30:00 (EAT)',
    'Flour',
    'bakery',
    '5',
    'kg',
    '5',
    'kg',
    'Supplier A',
    '200.00',
    '40.00',
    'DN-1',
    'No',
    'Demo Administrator',
    '',
  ]);

  const productionPayload: ProductionReportResponse = {
    meta: {
      report: 'production',
      generatedAt,
      currency: 'ETB',
      timezone: 'Africa/Addis_Ababa',
      range,
    },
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
        productId: 'p1',
        productName: 'Bread',
        batchCount: 1,
        actualQuantity: 9,
        wastageQuantity: 1,
        netFinishedQuantity: 8,
        lastCompletedAt: '2026-12-16T08:00:00.000Z',
      },
    ],
    ingredients: [
      {
        ingredientId: 'i1',
        ingredientName: 'Flour',
        unitOfMeasure: 'kg',
        quantityUsed: 2,
        batchCount: 1,
      },
    ],
    availability: [],
    rows: [
      {
        id: 'b1',
        batchCode: 'PB-1',
        productId: 'p1',
        productName: 'Bread',
        productUnit: 'unit',
        bakerId: 'u2',
        bakerName: 'Demo Baker',
        status: 'completed',
        plannedQuantity: 10,
        actualQuantity: 9,
        wastageQuantity: 1,
        netFinishedQuantity: 8,
        producedAt: '2026-12-16T07:00:00.000Z',
        startedAt: '2026-12-16T07:00:00.000Z',
        completedAt: '2026-12-16T08:00:00.000Z',
        completedById: 'u2',
        completedByName: 'Demo Baker',
        recipeVersionId: null,
        notes: 'Batch note',
        createdAt: '2026-12-16T07:00:00.000Z',
        updatedAt: '2026-12-16T08:00:00.000Z',
      },
    ],
    pagination: PAGINATION,
  };
  const production = buildReportExportDocument(
    'production',
    productionPayload,
    { format: 'csv', status: 'completed', bakerId: 'u2' },
    generatedAt,
  );
  assert.equal(production.title, 'Production Report');
  assert.deepEqual(production.summary[5], {
    label: 'Planned quantity (excluding cancelled)',
    value: '10',
  });
  assert.deepEqual(production.rows[0].slice(0, 11), [
    'PB-1',
    'Bread',
    'unit',
    'Demo Baker',
    'completed',
    '10',
    '9',
    '1',
    '8',
    '2026-12-16 10:00:00 (EAT)',
    '2026-12-16 11:00:00 (EAT)',
  ]);
  assert.equal(production.rows[0][11], 'Demo Baker');
  assert.equal(production.rows[0][12], 'Batch note');

  const activityPayload: ActivityReportResponse = {
    meta: {
      report: 'activity',
      generatedAt,
      currency: 'ETB',
      timezone: 'Africa/Addis_Ababa',
      range,
    },
    summary: { totalEvents: 1, distinctActors: 1 },
    actions: [
      {
        action: 'verify_create',
        eventCount: 1,
        lastEventAt: '2026-12-16T09:00:00.000Z',
      },
    ],
    actors: [
      {
        actorId: 'u3',
        actorName: 'Demo Administrator',
        actorRole: 'admin',
        eventCount: 1,
        lastEventAt: '2026-12-16T09:00:00.000Z',
      },
    ],
    rows: [
      {
        id: 'a1',
        actorId: 'u3',
        actorName: 'Demo Administrator',
        actorRole: 'admin',
        action: 'verify_create',
        entityType: 'verify_entity',
        entityId: 'e1',
        metadata: { step: 1, note: 'created' },
        createdAt: '2026-12-16T09:00:00.000Z',
      },
    ],
    pagination: PAGINATION,
  };
  const activity = buildReportExportDocument(
    'activity',
    activityPayload,
    { format: 'csv', action: 'verify_create', entityType: 'verify_entity' },
    generatedAt,
  );
  assert.equal(activity.title, 'Employee Activity Report');
  assert.ok(
    activity.summary.some(
      (row) => row.label === 'Action - verify_create' && row.value.startsWith('1 (last '),
    ),
  );
  assert.deepEqual(activity.rows[0].slice(0, 6), [
    '2026-12-16 12:00:00 (EAT)',
    'Demo Administrator',
    'admin',
    'verify_create',
    'verify_entity',
    'e1',
  ]);
  assert.equal(activity.rows[0][6], '{"step":1,"note":"created"}');
});

test('buildReportExportDocument supports every report key with stable filenames and metadata', () => {
  const generatedAt = '2026-12-16T10:00:00.000Z';
  const responseMap: Record<string, ReportResponse> = {
    sales: {
      meta: {
        report: 'sales', generatedAt, currency: 'ETB', timezone: 'Africa/Addis_Ababa', range: RANGE,
      },
      summary: {
        totalSales: 0, bakerySales: 0, drinksSales: 0, totalQuantityIssued: 0, issueCount: 0, lineCount: 0,
      },
      series: [], departments: [], categories: [], products: [],
    },
    orders: {
      meta: {
        report: 'orders', generatedAt, currency: 'ETB', timezone: 'Africa/Addis_Ababa', range: RANGE,
      },
      summary: {
        totalOrders: 0, completedOrders: 0, collectedOrders: 0, fulfilledOrders: 0,
        pendingOrders: 0, cancelledOrders: 0, orderedValue: 0, cancelledOrderValue: 0,
        issuedValue: 0, completionRate: 0,
      },
      statusDistribution: [], departments: [], waiters: [], rows: [],
      pagination: { page: 1, pageSize: 20, total: 0, totalPages: 0 },
    },
    products: {
      meta: {
        report: 'products', generatedAt, currency: 'ETB', timezone: 'Africa/Addis_Ababa', range: RANGE,
      },
      summary: { totalProducts: 0, productsWithSales: 0, totalSales: 0, totalQuantityIssued: 0 },
      categories: [], rows: [],
      pagination: { page: 1, pageSize: 20, total: 0, totalPages: 0 },
    },
    waiters: {
      meta: {
        report: 'waiters', generatedAt, currency: 'ETB', timezone: 'Africa/Addis_Ababa', range: RANGE,
      },
      summary: {
        totalWaiters: 0, activeWaiters: 0, outstandingWaiters: 0, totalDebits: 0,
        totalCredits: 0, totalOutstanding: 0, totalBakeryOutstanding: 0,
        totalDrinksOutstanding: 0, periodDebits: 0, periodCredits: 0, paymentsReceived: 0,
      },
      rows: [],
      pagination: { page: 1, pageSize: 20, total: 0, totalPages: 0 },
    },
    'waiter-transactions': {
      meta: {
        report: 'waiter-transactions', generatedAt, currency: 'ETB',
        timezone: 'Africa/Addis_Ababa', range: RANGE,
      },
      summary: { totalEntries: 0, totalDebits: 0, totalCredits: 0, netChange: 0, paymentsReceived: 0 },
      rows: [],
      pagination: { page: 1, pageSize: 20, total: 0, totalPages: 0 },
    },
    'inventory-levels': {
      meta: { report: 'inventory-levels', generatedAt, currency: 'ETB', timezone: 'Africa/Addis_Ababa' },
      summary: {
        totalItems: 0, ingredientCount: 0, productCount: 0, lowStockCount: 0,
        outOfStockCount: 0, inStockCount: 0, totalIngredientValueEtb: 0,
        ingredientsWithoutCostCount: 0,
      },
      rows: [],
      pagination: { page: 1, pageSize: 20, total: 0, totalPages: 0 },
    },
    'inventory-movements': {
      meta: {
        report: 'inventory-movements', generatedAt, currency: 'ETB',
        timezone: 'Africa/Addis_Ababa', range: RANGE,
      },
      summary: { totalMovements: 0, totalCostEtb: 0, movementsWithoutCostCount: 0 },
      byType: [], items: [], rows: [],
      pagination: { page: 1, pageSize: 20, total: 0, totalPages: 0 },
    },
    'inventory-receipts': {
      meta: {
        report: 'inventory-receipts', generatedAt, currency: 'ETB',
        timezone: 'Africa/Addis_Ababa', range: RANGE,
      },
      summary: {
        totalReceipts: 0, totalCostEtb: 0, receiptsWithoutCostCount: 0,
        distinctIngredients: 0, partialDeliveries: 0,
      },
      rows: [],
      pagination: { page: 1, pageSize: 20, total: 0, totalPages: 0 },
    },
    production: {
      meta: {
        report: 'production', generatedAt, currency: 'ETB', timezone: 'Africa/Addis_Ababa', range: RANGE,
      },
      summary: {
        totalBatches: 0, completedBatches: 0, inProgressBatches: 0, draftBatches: 0,
        cancelledBatches: 0, plannedQuantity: 0, actualQuantity: 0, wastageQuantity: 0,
        netFinishedQuantity: 0,
      },
      products: [], ingredients: [], availability: [], rows: [],
      pagination: { page: 1, pageSize: 20, total: 0, totalPages: 0 },
    },
    activity: {
      meta: {
        report: 'activity', generatedAt, currency: 'ETB', timezone: 'Africa/Addis_Ababa', range: RANGE,
      },
      summary: { totalEvents: 0, distinctActors: 0 },
      actions: [], actors: [], rows: [],
      pagination: { page: 1, pageSize: 20, total: 0, totalPages: 0 },
    },
  };

  const expectedTitles: Record<string, string> = {
    sales: 'Sales Report',
    orders: 'Orders Report',
    products: 'Product Performance Report',
    waiters: 'Waiter Accounts Report',
    'waiter-transactions': 'Waiter Transaction History',
    'inventory-levels': 'Inventory Levels Report',
    'inventory-movements': 'Inventory Movements Report',
    'inventory-receipts': 'Inventory Receipts Report',
    production: 'Production Report',
    activity: 'Employee Activity Report',
  };

  for (const [report, payload] of Object.entries(responseMap)) {
    const document = buildReportExportDocument(
      report as keyof typeof expectedTitles,
      payload,
      { format: 'csv' },
      generatedAt,
    );
    assert.equal(document.report, report);
    assert.equal(document.title, expectedTitles[report]);
    assert.equal(document.currency, 'ETB');
    assert.equal(document.timezone, 'Africa/Addis_Ababa');
    assert.equal(document.generatedAt, generatedAt);
    assert.equal(document.rows.length, 0);
    assert.equal(document.totalRows, 0);
    assert.equal(document.truncated, false);
    assert.ok(document.columns.length > 0);
    assert.ok(document.notes.length > 0);
    if (report === 'inventory-levels') {
      assert.equal(document.filenameBase, 'kano-lounge-inventory-levels-2026-12-16');
      assert.equal(document.range, undefined);
    } else {
      assert.equal(document.filenameBase, `kano-lounge-${report}-2026-12-01_to_2026-12-16`);
      assert.equal(document.range?.fromDate, '2026-12-01');
      assert.equal(document.range?.toDate, '2026-12-16');
    }
    const csv = renderReportCsv(document);
    assert.equal(csv[0], 0xef);
  }
});
