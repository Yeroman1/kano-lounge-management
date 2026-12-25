import assert from 'node:assert/strict';
import test from 'node:test';
import express, { Express, NextFunction, Request, RequestHandler, Response } from 'express';

import { errorHandler } from '../src/middleware/errorHandler';
import { AuthContext, UserRole } from '../src/modules/auth/auth.service';
import { ReportExportDocument } from '../src/modules/reports/reporting.exports';
import { createReportingRouter } from '../src/modules/reports/reporting.routes';
import { ReportingService } from '../src/modules/reports/reporting.service';
import {
  ActivityReportQuery,
  InventoryLevelsReportQuery,
  InventoryMovementsReportQuery,
  InventoryReceiptsReportQuery,
  OrdersReportQuery,
  OverviewQuery,
  ProductsReportQuery,
  ProductionReportQuery,
  ReportExportQuery,
  ReportKey,
  SalesReportQuery,
  WaiterTransactionsReportQuery,
  WaitersReportQuery,
} from '../src/modules/reports/reporting.schemas';
import { makeProfile, withServer } from './support/server';

const ACTOR_ID = '11111111-1111-4111-8111-111111111111';

interface Call {
  method: string;
  actor: AuthContext;
  args: unknown[];
}

class FakeReportingService implements ReportingService {
  readonly calls: Call[] = [];
  exportResult: Awaited<ReturnType<ReportingService['exportReport']>> | null = null;

  private record<T>(method: string, actor: AuthContext, ...args: unknown[]): T {
    this.calls.push({ method, actor, args });
    return { marker: method } as unknown as T;
  }

  async getOverview(actor: AuthContext, query: OverviewQuery) {
    return this.record<Awaited<ReturnType<ReportingService['getOverview']>>>(
      'overview', actor, query,
    );
  }
  async getSales(actor: AuthContext, query: SalesReportQuery) {
    return this.record<Awaited<ReturnType<ReportingService['getSales']>>>(
      'sales', actor, query,
    );
  }
  async getOrders(actor: AuthContext, query: OrdersReportQuery) {
    return this.record<Awaited<ReturnType<ReportingService['getOrders']>>>(
      'orders', actor, query,
    );
  }
  async getProducts(actor: AuthContext, query: ProductsReportQuery) {
    return this.record<Awaited<ReturnType<ReportingService['getProducts']>>>(
      'products', actor, query,
    );
  }
  async getWaiters(actor: AuthContext, query: WaitersReportQuery) {
    return this.record<Awaited<ReturnType<ReportingService['getWaiters']>>>(
      'waiters', actor, query,
    );
  }
  async getWaiterTransactions(
    actor: AuthContext,
    query: WaiterTransactionsReportQuery,
  ) {
    return this.record<
      Awaited<ReturnType<ReportingService['getWaiterTransactions']>>
    >('waiter-transactions', actor, query);
  }
  async getInventoryLevels(
    actor: AuthContext,
    query: InventoryLevelsReportQuery,
  ) {
    return this.record<
      Awaited<ReturnType<ReportingService['getInventoryLevels']>>
    >('inventory-levels', actor, query);
  }
  async getInventoryMovements(
    actor: AuthContext,
    query: InventoryMovementsReportQuery,
  ) {
    return this.record<
      Awaited<ReturnType<ReportingService['getInventoryMovements']>>
    >('inventory-movements', actor, query);
  }
  async getInventoryReceipts(
    actor: AuthContext,
    query: InventoryReceiptsReportQuery,
  ) {
    return this.record<
      Awaited<ReturnType<ReportingService['getInventoryReceipts']>>
    >('inventory-receipts', actor, query);
  }
  async getProduction(actor: AuthContext, query: ProductionReportQuery) {
    return this.record<Awaited<ReturnType<ReportingService['getProduction']>>>(
      'production', actor, query,
    );
  }
  async getActivity(actor: AuthContext, query: ActivityReportQuery) {
    return this.record<Awaited<ReturnType<ReportingService['getActivity']>>>(
      'activity', actor, query,
    );
  }
  async exportReport(
    actor: AuthContext,
    report: ReportKey,
    query: ReportExportQuery,
  ) {
    this.calls.push({ method: 'export', actor, args: [report, query] });
    if (this.exportResult) {
      return this.exportResult;
    }
    const format = query.format ?? 'csv';
    const document: ReportExportDocument = {
      report,
      title: 'Orders Report',
      generatedAt: '2026-12-16T10:00:00.000Z',
      timezone: 'Africa/Addis_Ababa',
      currency: 'ETB',
      filters: [],
      summary: [],
      columns: ['Order number'],
      rows: [['ORD-000123']],
      totalRows: 1,
      truncated: false,
      notes: [],
      filenameBase: 'kano-lounge-orders-2026-12-01_to_2026-12-16',
    };
    return {
      buffer: Buffer.from(format === 'pdf' ? '%PDF-1.3 fake' : 'Report\nOrders Report'),
      format,
      contentType: format === 'pdf' ? 'application/pdf' : 'text/csv; charset=utf-8',
      filename: `${document.filenameBase}.${format}`,
      document,
    };
  }
}

function fakeAuth(role: UserRole): RequestHandler {
  return (req: Request, _res: Response, next: NextFunction) => {
    const profile = makeProfile({ id: ACTOR_ID, role });
    req.auth = {
      userId: profile.id,
      email: profile.email,
      role: profile.role,
      profile,
    };
    next();
  };
}

function buildApp(
  service: FakeReportingService,
  auth: RequestHandler = fakeAuth('admin'),
): Express {
  const app = express();
  app.use(express.json());
  app.use('/api/v1/reports', createReportingRouter(service, auth));
  app.use(errorHandler);
  return app;
}

const ENDPOINTS: { path: string; method: string; query?: string }[] = [
  { path: '/overview', method: 'overview' },
  { path: '/sales', method: 'sales', query: '?granularity=week&department=bakery' },
  { path: '/orders', method: 'orders', query: '?status=served&page=2&pageSize=10' },
  { path: '/products', method: 'products', query: '?sort=quantity_desc&search=Bread' },
  { path: '/waiters', method: 'waiters', query: '?includeInactive=false' },
  { path: '/waiters/transactions', method: 'waiter-transactions', query: '?entryType=reversal' },
  { path: '/inventory/levels', method: 'inventory-levels', query: '?stockStatus=low&department=bakery' },
  { path: '/inventory/movements', method: 'inventory-movements', query: '?movementType=wastage' },
  { path: '/inventory/receipts', method: 'inventory-receipts', query: '?search=Flour' },
  { path: '/production', method: 'production', query: '?status=completed' },
  { path: '/activity', method: 'activity', query: '?action=order.created&page=1&pageSize=5' },
];

test('admin can call every report endpoint and filters are validated', async () => {
  const service = new FakeReportingService();
  await withServer(buildApp(service), async (baseUrl) => {
    for (const endpoint of ENDPOINTS) {
      const response = await fetch(
        `${baseUrl}/api/v1/reports${endpoint.path}${endpoint.query ?? ''}`,
      );
      assert.equal(response.status, 200, endpoint.path);
      const body = (await response.json()) as { marker: string };
      assert.equal(body.marker, endpoint.method);
    }
  });

  assert.equal(service.calls.length, ENDPOINTS.length);
  assert.equal(service.calls[0].actor.role, 'admin');
  assert.deepEqual(service.calls[0].actor.userId, ACTOR_ID);

  const sales = service.calls.find((call) => call.method === 'sales');
  assert.equal((sales?.args[0] as SalesReportQuery).granularity, 'week');
  assert.equal((sales?.args[0] as SalesReportQuery).department, 'bakery');

  const waiters = service.calls.find((call) => call.method === 'waiters');
  assert.equal((waiters?.args[0] as WaitersReportQuery).includeInactive, false);

  const transactions = service.calls.find(
    (call) => call.method === 'waiter-transactions',
  );
  assert.equal(
    (transactions?.args[0] as WaiterTransactionsReportQuery).entryType,
    'reversal',
  );

  const orders = service.calls.find((call) => call.method === 'orders');
  assert.equal((orders?.args[0] as OrdersReportQuery).page, 2);
  assert.equal((orders?.args[0] as OrdersReportQuery).pageSize, 10);
});

test('non-admin roles receive 403 on every report endpoint and export', async () => {
  for (const role of [
    'waiter',
    'baker',
    'bakery_cashier',
    'drinks_cashier',
  ] as UserRole[]) {
    const service = new FakeReportingService();
    await withServer(buildApp(service, fakeAuth(role)), async (baseUrl) => {
      for (const endpoint of ENDPOINTS) {
        const response = await fetch(
          `${baseUrl}/api/v1/reports${endpoint.path}${endpoint.query ?? ''}`,
        );
        assert.equal(response.status, 403, `${role} ${endpoint.path}`);
      }
      const exportResponse = await fetch(
        `${baseUrl}/api/v1/reports/orders/export?format=csv`,
      );
      assert.equal(exportResponse.status, 403, `${role} export`);
    });
    assert.equal(service.calls.length, 0);
  }
});

test('unauthenticated requests receive 401 for reports and exports', async () => {
  const service = new FakeReportingService();
  const app = buildApp(service, (_req, _res, next) => next());
  await withServer(app, async (baseUrl) => {
    for (const endpoint of ENDPOINTS) {
      const response = await fetch(
        `${baseUrl}/api/v1/reports${endpoint.path}`,
      );
      assert.equal(response.status, 401, endpoint.path);
    }
    const exportResponse = await fetch(
      `${baseUrl}/api/v1/reports/sales/export`,
    );
    assert.equal(exportResponse.status, 401);
  });
  assert.equal(service.calls.length, 0);
});

test('admin can export CSV and PDF as attachments with no-store caching', async () => {
  const service = new FakeReportingService();
  await withServer(buildApp(service), async (baseUrl) => {
    const csv = await fetch(
      `${baseUrl}/api/v1/reports/orders/export?format=csv&from=2026-12-01&to=2026-12-16&search=ORD`,
    );
    assert.equal(csv.status, 200);
    assert.equal(csv.headers.get('content-type'), 'text/csv; charset=utf-8');
    assert.equal(
      csv.headers.get('content-disposition'),
      'attachment; filename="kano-lounge-orders-2026-12-01_to_2026-12-16.csv"',
    );
    assert.equal(csv.headers.get('cache-control'), 'no-store');
    assert.equal(csv.headers.get('x-report-format'), 'csv');
    assert.equal(csv.headers.get('x-report-row-count'), '1');
    assert.equal(csv.headers.get('x-report-truncated'), 'false');
    assert.equal(await csv.text(), 'Report\nOrders Report');

    const pdf = await fetch(`${baseUrl}/api/v1/reports/sales/export?format=pdf`);
    assert.equal(pdf.status, 200);
    assert.equal(pdf.headers.get('content-type'), 'application/pdf');
    assert.match(
      pdf.headers.get('content-disposition') ?? '',
      /^attachment; filename="kano-lounge-orders-.*\.pdf"$/,
    );
    assert.equal(pdf.headers.get('x-report-format'), 'pdf');
    assert.equal(await pdf.text(), '%PDF-1.3 fake');
  });

  const exportCalls = service.calls.filter((call) => call.method === 'export');
  assert.equal(exportCalls.length, 2);
  assert.equal(exportCalls[0].args[0], 'orders');
  assert.equal((exportCalls[0].args[1] as ReportExportQuery).format, 'csv');
  assert.equal((exportCalls[0].args[1] as ReportExportQuery).search, 'ORD');
  assert.equal(exportCalls[1].args[0], 'sales');
  assert.equal((exportCalls[1].args[1] as ReportExportQuery).format, 'pdf');
});

test('invalid filters, date ranges, and export report keys return 400', async () => {
  const service = new FakeReportingService();
  await withServer(buildApp(service), async (baseUrl) => {
    const badPaths = [
      '/orders?page=0',
      '/orders?pageSize=101',
      '/orders?status=unknown',
      '/orders?from=2026-12-01',
      '/orders?from=2026-12-02&to=2026-12-01',
      '/orders?from=2026-01-01&to=2027-01-02',
      '/orders?preset=today&from=2026-12-01&to=2026-12-01',
      '/orders?from=2026-02-30&to=2026-03-01',
      '/orders?unknown=value',
      '/products?sort=random',
      '/products?categoryId=not-a-uuid',
      '/waiters?includeInactive=maybe',
      '/inventory/levels?preset=today',
      '/inventory/movements?movementType=payment',
      '/activity?actorId=not-a-uuid',
      '/sales?granularity=hour',
      '/sales/export?format=xlsx',
      '/unknown-report/export',
      '/orders/export?page=2',
    ];
    for (const path of badPaths) {
      const response = await fetch(`${baseUrl}/api/v1/reports${path}`);
      assert.equal(response.status, 400, path);
    }
  });
  assert.equal(service.calls.length, 0);
});

test('export query preserves every shared filter while defaulting format', async () => {
  const service = new FakeReportingService();
  await withServer(buildApp(service), async (baseUrl) => {
    const response = await fetch(
      `${baseUrl}/api/v1/reports/inventory-movements/export?preset=this_month&department=drinks&itemType=ingredient&movementType=waste&search=Juice`,
    );
    assert.equal(response.status, 400);

    const valid = await fetch(
      `${baseUrl}/api/v1/reports/inventory-movements/export?preset=this_month&department=drinks&itemType=ingredient&movementType=wastage&search=Juice`,
    );
    assert.equal(valid.status, 200);
    const call = service.calls[service.calls.length - 1];
    const query = call.args[1] as ReportExportQuery;
    assert.equal(call.args[0], 'inventory-movements');
    assert.equal(query.format, 'csv');
    assert.equal(query.preset, 'this_month');
    assert.equal(query.department, 'drinks');
    assert.equal(query.movementType, 'wastage');
    assert.equal(query.search, 'Juice');
  });
});
