import { SupabaseClient } from '@supabase/supabase-js';

import { getSupabaseAdminClient } from '../../config/supabase';
import { AppError } from '../../utils/appError';
import { rpcErrorToAppError } from '../../utils/rpcError';
import { AuthContext } from '../auth/auth.service';
import {
  REPORT_CURRENCY,
  REPORT_TIMEZONE,
  ReportDateRange,
  resolveReportDateRange,
} from './reporting.dates';
import { buildReportExportDocument } from './reporting.exporters';
import {
  renderReportExport,
  ReportExportDocument,
} from './reporting.exports';
import {
  ActivityReportQuery,
  InventoryLevelsReportQuery,
  InventoryMovementsReportQuery,
  InventoryReceiptsReportQuery,
  OrdersReportQuery,
  OverviewQuery,
  ProductsReportQuery,
  ProductionReportQuery,
  ReportExportFormat,
  ReportExportQuery,
  ReportKey,
  SalesReportQuery,
  WaiterTransactionsReportQuery,
  WaitersReportQuery,
} from './reporting.schemas';
import {
  ActivityReportResponse,
  InventoryLevelsReportResponse,
  InventoryMovementsReportResponse,
  InventoryReceiptsReportResponse,
  OrdersReportResponse,
  OverviewResponse,
  ProductsReportResponse,
  ProductionReportResponse,
  ReportMeta,
  ReportResponse,
  SalesReportResponse,
  WaiterTransactionsReportResponse,
  WaitersReportResponse,
} from './reporting.types';

export const REPORT_EXPORT_MAX_ROWS = 5000;

export interface ReportExportResult {
  buffer: Buffer;
  format: ReportExportFormat;
  contentType: string;
  filename: string;
  document: ReportExportDocument;
}

export interface ReportingService {
  getOverview(
    actor: AuthContext,
    query: OverviewQuery,
  ): Promise<OverviewResponse>;
  getSales(
    actor: AuthContext,
    query: SalesReportQuery,
  ): Promise<SalesReportResponse>;
  getOrders(
    actor: AuthContext,
    query: OrdersReportQuery,
  ): Promise<OrdersReportResponse>;
  getProducts(
    actor: AuthContext,
    query: ProductsReportQuery,
  ): Promise<ProductsReportResponse>;
  getWaiters(
    actor: AuthContext,
    query: WaitersReportQuery,
  ): Promise<WaitersReportResponse>;
  getWaiterTransactions(
    actor: AuthContext,
    query: WaiterTransactionsReportQuery,
  ): Promise<WaiterTransactionsReportResponse>;
  getInventoryLevels(
    actor: AuthContext,
    query: InventoryLevelsReportQuery,
  ): Promise<InventoryLevelsReportResponse>;
  getInventoryMovements(
    actor: AuthContext,
    query: InventoryMovementsReportQuery,
  ): Promise<InventoryMovementsReportResponse>;
  getInventoryReceipts(
    actor: AuthContext,
    query: InventoryReceiptsReportQuery,
  ): Promise<InventoryReceiptsReportResponse>;
  getProduction(
    actor: AuthContext,
    query: ProductionReportQuery,
  ): Promise<ProductionReportResponse>;
  getActivity(
    actor: AuthContext,
    query: ActivityReportQuery,
  ): Promise<ActivityReportResponse>;
  exportReport(
    actor: AuthContext,
    report: ReportKey,
    query: ReportExportQuery,
  ): Promise<ReportExportResult>;
}

type RpcClient = Pick<SupabaseClient, 'rpc'>;

interface JsonRecord {
  [key: string]: unknown;
}

const REPORT_TITLES: Record<ReportKey, string> = {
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

function assertAdmin(actor: AuthContext): void {
  if (actor.role !== 'admin') {
    throw new AppError(
      403,
      'FORBIDDEN',
      'Only administrators can view reports and dashboard analytics.',
    );
  }
}

function nullable(value: string | undefined | null): string | null {
  if (value === undefined || value === null) {
    return null;
  }
  const trimmed = value.trim();
  return trimmed === '' ? null : trimmed;
}

function metaFor(
  report: ReportMeta['report'],
  generatedAt: string,
  range?: ReportDateRange,
): ReportMeta {
  return {
    report,
    generatedAt,
    currency: REPORT_CURRENCY,
    timezone: REPORT_TIMEZONE,
    ...(range ? { range } : {}),
  };
}

export class SupabaseReportingService implements ReportingService {
  constructor(
    private readonly getClient: () => SupabaseClient = getSupabaseAdminClient,
  ) {}

  private async rpc<T>(
    client: RpcClient,
    fn: string,
    params: Record<string, unknown>,
  ): Promise<T> {
    const { data, error } = await client.rpc(fn, params);
    if (error) {
      if (error.code === '22023') {
        throw new AppError(
          400,
          'VALIDATION_ERROR',
          error.message || 'One or more report parameters are invalid.',
        );
      }
      throw rpcErrorToAppError(
        error,
        'REPORT_GENERATION_FAILED',
        'Unable to generate the requested report.',
      );
    }
    if (data === null || typeof data !== 'object') {
      throw new AppError(
        500,
        'REPORT_GENERATION_FAILED',
        'The report did not return a valid payload.',
      );
    }
    return data as T;
  }

  async getOverview(
    actor: AuthContext,
    query: OverviewQuery,
  ): Promise<OverviewResponse> {
    assertAdmin(actor);
    const range = resolveReportDateRange(query);
    const generatedAt = new Date().toISOString();
    const client = this.getClient();

    const [
      sales,
      orders,
      waiters,
      inventoryAll,
      inventoryAttention,
      production,
      activity,
    ] = await Promise.all([
      this.rpc<JsonRecord>(client, 'report_sales', {
        p_from: range.from,
        p_to: range.to,
        p_granularity: 'day',
        p_department: null,
        p_category_id: null,
        p_product_id: null,
        p_waiter_id: null,
        p_employee_id: null,
      }),
      this.rpc<JsonRecord>(client, 'report_orders', {
        p_from: range.from,
        p_to: range.to,
        p_status: null,
        p_department: null,
        p_waiter_id: null,
        p_employee_id: null,
        p_search: null,
        p_page: 1,
        p_page_size: 5,
      }),
      this.rpc<JsonRecord>(client, 'report_waiters', {
        p_from: range.from,
        p_to: range.to,
        p_department: null,
        p_search: null,
        p_include_inactive: true,
        p_page: 1,
        p_page_size: 5,
      }),
      this.rpc<JsonRecord>(client, 'report_inventory_levels', {
        p_department: null,
        p_item_type: null,
        p_stock_status: 'all',
        p_category_id: null,
        p_search: null,
        p_page: 1,
        p_page_size: 1,
      }),
      this.rpc<JsonRecord>(client, 'report_inventory_levels', {
        p_department: null,
        p_item_type: null,
        p_stock_status: 'low',
        p_category_id: null,
        p_search: null,
        p_page: 1,
        p_page_size: 8,
      }),
      this.rpc<JsonRecord>(client, 'report_production', {
        p_from: range.from,
        p_to: range.to,
        p_product_id: null,
        p_baker_id: null,
        p_status: null,
        p_search: null,
        p_page: 1,
        p_page_size: 5,
      }),
      this.rpc<JsonRecord>(client, 'report_activity', {
        p_from: range.from,
        p_to: range.to,
        p_actor_id: null,
        p_action: null,
        p_entity_type: null,
        p_search: null,
        p_page: 1,
        p_page_size: 8,
      }),
    ]);

    const salesPayload = sales as unknown as {
      summary: unknown;
      series: unknown;
      departments: unknown;
      products: unknown;
    };
    const ordersPayload = orders as unknown as {
      summary: unknown;
      statusDistribution: unknown;
      departments: unknown;
      waiters: unknown;
      rows: unknown;
    };
    const waitersPayload = waiters as unknown as {
      summary: unknown;
      rows: unknown;
    };
    const inventorySummary = (inventoryAll.summary ?? {}) as unknown;
    const inventoryAttentionRows = (inventoryAttention.rows ?? []) as unknown;
    const productionPayload = production as unknown as {
      summary: unknown;
      products: unknown;
      availability: unknown;
    };
    const activityPayload = activity as unknown as {
      summary: unknown;
      rows: unknown;
    };

    return {
      meta: { ...metaFor('overview', generatedAt), range, report: 'overview' },
      sales: {
        summary: salesPayload.summary as OverviewResponse['sales']['summary'],
        series: salesPayload.series as OverviewResponse['sales']['series'],
        departments: salesPayload.departments as OverviewResponse['sales']['departments'],
        products: salesPayload.products as OverviewResponse['sales']['products'],
      },
      orders: {
        summary: ordersPayload.summary as OverviewResponse['orders']['summary'],
        statusDistribution:
          ordersPayload.statusDistribution as OverviewResponse['orders']['statusDistribution'],
        departments: ordersPayload.departments as OverviewResponse['orders']['departments'],
        waiters: ordersPayload.waiters as OverviewResponse['orders']['waiters'],
        recent: ordersPayload.rows as OverviewResponse['orders']['recent'],
      },
      waiters: {
        summary: waitersPayload.summary as OverviewResponse['waiters']['summary'],
        top: waitersPayload.rows as OverviewResponse['waiters']['top'],
      },
      inventoryLevels: {
        summary: inventorySummary as OverviewResponse['inventoryLevels']['summary'],
        attention: inventoryAttentionRows as OverviewResponse['inventoryLevels']['attention'],
      },
      production: {
        summary: productionPayload.summary as OverviewResponse['production']['summary'],
        products: productionPayload.products as OverviewResponse['production']['products'],
        availability:
          productionPayload.availability as OverviewResponse['production']['availability'],
      },
      activity: {
        summary: activityPayload.summary as OverviewResponse['activity']['summary'],
        rows: activityPayload.rows as OverviewResponse['activity']['rows'],
      },
    };
  }

  async getSales(
    actor: AuthContext,
    query: SalesReportQuery,
  ): Promise<SalesReportResponse> {
    assertAdmin(actor);
    const range = resolveReportDateRange(query);
    const generatedAt = new Date().toISOString();
    const payload = await this.rpc<JsonRecord>(this.getClient(), 'report_sales', {
      p_from: range.from,
      p_to: range.to,
      p_granularity: query.granularity,
      p_department: nullable(query.department),
      p_category_id: nullable(query.categoryId),
      p_product_id: nullable(query.productId),
      p_waiter_id: nullable(query.waiterId),
      p_employee_id: nullable(query.employeeId),
    });
    return {
      ...(payload as unknown as Omit<SalesReportResponse, 'meta'>),
      meta: { ...metaFor('sales', generatedAt, range), range },
    };
  }

  async getOrders(
    actor: AuthContext,
    query: OrdersReportQuery,
  ): Promise<OrdersReportResponse> {
    assertAdmin(actor);
    const range = resolveReportDateRange(query);
    const generatedAt = new Date().toISOString();
    const payload = await this.rpc<JsonRecord>(this.getClient(), 'report_orders', {
      p_from: range.from,
      p_to: range.to,
      p_status: nullable(query.status),
      p_department: nullable(query.department),
      p_waiter_id: nullable(query.waiterId),
      p_employee_id: nullable(query.employeeId),
      p_search: nullable(query.search),
      p_page: query.page,
      p_page_size: query.pageSize,
    });
    return {
      ...(payload as unknown as Omit<OrdersReportResponse, 'meta'>),
      meta: { ...metaFor('orders', generatedAt, range), range },
    };
  }

  async getProducts(
    actor: AuthContext,
    query: ProductsReportQuery,
  ): Promise<ProductsReportResponse> {
    assertAdmin(actor);
    const range = resolveReportDateRange(query);
    const generatedAt = new Date().toISOString();
    const payload = await this.rpc<JsonRecord>(this.getClient(), 'report_products', {
      p_from: range.from,
      p_to: range.to,
      p_department: nullable(query.department),
      p_category_id: nullable(query.categoryId),
      p_product_id: nullable(query.productId),
      p_waiter_id: nullable(query.waiterId),
      p_employee_id: nullable(query.employeeId),
      p_search: nullable(query.search),
      p_sort: query.sort,
      p_page: query.page,
      p_page_size: query.pageSize,
    });
    return {
      ...(payload as unknown as Omit<ProductsReportResponse, 'meta'>),
      meta: { ...metaFor('products', generatedAt, range), range },
    };
  }

  async getWaiters(
    actor: AuthContext,
    query: WaitersReportQuery,
  ): Promise<WaitersReportResponse> {
    assertAdmin(actor);
    const range = resolveReportDateRange(query);
    const generatedAt = new Date().toISOString();
    const payload = await this.rpc<JsonRecord>(this.getClient(), 'report_waiters', {
      p_from: range.from,
      p_to: range.to,
      p_department: nullable(query.department),
      p_search: nullable(query.search),
      p_include_inactive: query.includeInactive,
      p_page: query.page,
      p_page_size: query.pageSize,
    });
    return {
      ...(payload as unknown as Omit<WaitersReportResponse, 'meta'>),
      meta: { ...metaFor('waiters', generatedAt, range), range },
    };
  }

  async getWaiterTransactions(
    actor: AuthContext,
    query: WaiterTransactionsReportQuery,
  ): Promise<WaiterTransactionsReportResponse> {
    assertAdmin(actor);
    const range = resolveReportDateRange(query);
    const generatedAt = new Date().toISOString();
    const payload = await this.rpc<JsonRecord>(
      this.getClient(),
      'report_waiter_transactions',
      {
        p_from: range.from,
        p_to: range.to,
        p_waiter_id: nullable(query.waiterId),
        p_department: nullable(query.department),
        p_entry_type: nullable(query.entryType),
        p_employee_id: nullable(query.employeeId),
        p_page: query.page,
        p_page_size: query.pageSize,
      },
    );
    return {
      ...(payload as unknown as Omit<WaiterTransactionsReportResponse, 'meta'>),
      meta: { ...metaFor('waiter-transactions', generatedAt, range), range },
    };
  }

  async getInventoryLevels(
    actor: AuthContext,
    query: InventoryLevelsReportQuery,
  ): Promise<InventoryLevelsReportResponse> {
    assertAdmin(actor);
    const generatedAt = new Date().toISOString();
    const payload = await this.rpc<JsonRecord>(
      this.getClient(),
      'report_inventory_levels',
      {
        p_department: nullable(query.department),
        p_item_type: nullable(query.itemType),
        p_stock_status: query.stockStatus,
        p_category_id: nullable(query.categoryId),
        p_search: nullable(query.search),
        p_page: query.page,
        p_page_size: query.pageSize,
      },
    );
    return {
      ...(payload as unknown as Omit<InventoryLevelsReportResponse, 'meta'>),
      meta: metaFor('inventory-levels', generatedAt),
    };
  }

  async getInventoryMovements(
    actor: AuthContext,
    query: InventoryMovementsReportQuery,
  ): Promise<InventoryMovementsReportResponse> {
    assertAdmin(actor);
    const range = resolveReportDateRange(query);
    const generatedAt = new Date().toISOString();
    const payload = await this.rpc<JsonRecord>(
      this.getClient(),
      'report_inventory_movements',
      {
        p_from: range.from,
        p_to: range.to,
        p_department: nullable(query.department),
        p_item_type: nullable(query.itemType),
        p_movement_type: nullable(query.movementType),
        p_ingredient_id: nullable(query.ingredientId),
        p_product_id: nullable(query.productId),
        p_employee_id: nullable(query.employeeId),
        p_search: nullable(query.search),
        p_page: query.page,
        p_page_size: query.pageSize,
      },
    );
    return {
      ...(payload as unknown as Omit<InventoryMovementsReportResponse, 'meta'>),
      meta: { ...metaFor('inventory-movements', generatedAt, range), range },
    };
  }

  async getInventoryReceipts(
    actor: AuthContext,
    query: InventoryReceiptsReportQuery,
  ): Promise<InventoryReceiptsReportResponse> {
    assertAdmin(actor);
    const range = resolveReportDateRange(query);
    const generatedAt = new Date().toISOString();
    const payload = await this.rpc<JsonRecord>(
      this.getClient(),
      'report_inventory_receipts',
      {
        p_from: range.from,
        p_to: range.to,
        p_department: nullable(query.department),
        p_ingredient_id: nullable(query.ingredientId),
        p_employee_id: nullable(query.employeeId),
        p_search: nullable(query.search),
        p_page: query.page,
        p_page_size: query.pageSize,
      },
    );
    return {
      ...(payload as unknown as Omit<InventoryReceiptsReportResponse, 'meta'>),
      meta: { ...metaFor('inventory-receipts', generatedAt, range), range },
    };
  }

  async getProduction(
    actor: AuthContext,
    query: ProductionReportQuery,
  ): Promise<ProductionReportResponse> {
    assertAdmin(actor);
    const range = resolveReportDateRange(query);
    const generatedAt = new Date().toISOString();
    const payload = await this.rpc<JsonRecord>(this.getClient(), 'report_production', {
      p_from: range.from,
      p_to: range.to,
      p_product_id: nullable(query.productId),
      p_baker_id: nullable(query.bakerId),
      p_status: nullable(query.status),
      p_search: nullable(query.search),
      p_page: query.page,
      p_page_size: query.pageSize,
    });
    return {
      ...(payload as unknown as Omit<ProductionReportResponse, 'meta'>),
      meta: { ...metaFor('production', generatedAt, range), range },
    };
  }

  async getActivity(
    actor: AuthContext,
    query: ActivityReportQuery,
  ): Promise<ActivityReportResponse> {
    assertAdmin(actor);
    const range = resolveReportDateRange(query);
    const generatedAt = new Date().toISOString();
    const payload = await this.rpc<JsonRecord>(this.getClient(), 'report_activity', {
      p_from: range.from,
      p_to: range.to,
      p_actor_id: nullable(query.actorId),
      p_action: nullable(query.action),
      p_entity_type: nullable(query.entityType),
      p_search: nullable(query.search),
      p_page: query.page,
      p_page_size: query.pageSize,
    });
    return {
      ...(payload as unknown as Omit<ActivityReportResponse, 'meta'>),
      meta: { ...metaFor('activity', generatedAt, range), range },
    };
  }

  private async loadForExport(
    actor: AuthContext,
    report: ReportKey,
    query: ReportExportQuery,
  ): Promise<ReportResponse> {
    const page = 1;
    const pageSize = REPORT_EXPORT_MAX_ROWS;
    const includeInactive = query.includeInactive ?? true;

    switch (report) {
      case 'sales':
        return this.getSales(actor, {
          preset: query.preset,
          from: query.from,
          to: query.to,
          granularity: query.granularity ?? 'day',
          department: query.department,
          categoryId: query.categoryId,
          productId: query.productId,
          waiterId: query.waiterId,
          employeeId: query.employeeId,
        });
      case 'orders':
        return this.getOrders(actor, {
          preset: query.preset,
          from: query.from,
          to: query.to,
          status: query.status as OrdersReportQuery['status'],
          department: query.department,
          waiterId: query.waiterId,
          employeeId: query.employeeId,
          search: query.search,
          page,
          pageSize,
        });
      case 'products':
        return this.getProducts(actor, {
          preset: query.preset,
          from: query.from,
          to: query.to,
          department: query.department,
          categoryId: query.categoryId,
          productId: query.productId,
          waiterId: query.waiterId,
          employeeId: query.employeeId,
          search: query.search,
          sort: query.sort ?? 'sales_desc',
          page,
          pageSize,
        });
      case 'waiters':
        return this.getWaiters(actor, {
          preset: query.preset,
          from: query.from,
          to: query.to,
          department: query.department,
          search: query.search,
          includeInactive,
          page,
          pageSize,
        });
      case 'waiter-transactions':
        return this.getWaiterTransactions(actor, {
          preset: query.preset,
          from: query.from,
          to: query.to,
          waiterId: query.waiterId,
          department: query.department,
          entryType: query.entryType,
          employeeId: query.employeeId,
          page,
          pageSize,
        });
      case 'inventory-levels':
        return this.getInventoryLevels(actor, {
          department: query.department,
          itemType: query.itemType,
          stockStatus: query.stockStatus ?? 'all',
          categoryId: query.categoryId,
          search: query.search,
          page,
          pageSize,
        });
      case 'inventory-movements':
        return this.getInventoryMovements(actor, {
          preset: query.preset,
          from: query.from,
          to: query.to,
          department: query.department,
          itemType: query.itemType,
          movementType: query.movementType,
          ingredientId: query.ingredientId,
          productId: query.productId,
          employeeId: query.employeeId,
          search: query.search,
          page,
          pageSize,
        });
      case 'inventory-receipts':
        return this.getInventoryReceipts(actor, {
          preset: query.preset,
          from: query.from,
          to: query.to,
          department: query.department,
          ingredientId: query.ingredientId,
          employeeId: query.employeeId,
          search: query.search,
          page,
          pageSize,
        });
      case 'production':
        return this.getProduction(actor, {
          preset: query.preset,
          from: query.from,
          to: query.to,
          productId: query.productId,
          bakerId: query.bakerId,
          status: query.status as ProductionReportQuery['status'],
          search: query.search,
          page,
          pageSize,
        });
      case 'activity':
        return this.getActivity(actor, {
          preset: query.preset,
          from: query.from,
          to: query.to,
          actorId: query.actorId,
          action: query.action,
          entityType: query.entityType,
          search: query.search,
          page,
          pageSize,
        });
    }
  }

  async exportReport(
    actor: AuthContext,
    report: ReportKey,
    query: ReportExportQuery,
  ): Promise<ReportExportResult> {
    assertAdmin(actor);
    const format: ReportExportFormat = query.format ?? 'csv';
    const payload = await this.loadForExport(actor, report, query);
    const generatedAt = payload.meta.generatedAt;
    const document = buildReportExportDocument(report, payload, query, generatedAt);
    const safeDocument: ReportExportDocument = {
      ...document,
      title: REPORT_TITLES[report],
      filenameBase: document.filenameBase || `kano-lounge-${report}`,
    };
    const buffer = await renderReportExport(safeDocument, format);
    return {
      buffer,
      format,
      contentType:
        format === 'pdf'
          ? 'application/pdf'
          : 'text/csv; charset=utf-8',
      filename: `${safeDocument.filenameBase}.${format}`,
      document: safeDocument,
    };
  }
}

export const reportingService = new SupabaseReportingService();
