import { SupabaseClient } from '@supabase/supabase-js';
import { getSupabaseAdminClient } from '../../config/supabase';
import { AppError } from '../../utils/appError';
import { rpcErrorToAppError } from '../../utils/rpcError';
import { AuditEntry, writeAuditLog } from '../audit/audit.service';
import { AuthContext, UserRole } from '../auth/auth.service';
import { firstRow, toNumber } from '../inventory/inventory.types';
import { PaginationDto } from '../menu/menu.types';
import { escapeLikePattern } from '../menu/menu.visibility';
import {
  CancelOrderBody,
  CreateOrderBody,
  DepartmentQueueQuery,
  DepartmentStockQuery,
  DepartmentTransactionsQuery,
  IssueFulfillmentBody,
  ListOrdersQuery,
  UpdateFulfillmentBody,
  UpdateItemStatusBody,
} from './orders.schemas';
import {
  DEPARTMENT_INGREDIENT_STOCK_COLUMNS,
  DEPARTMENT_PRODUCT_STOCK_COLUMNS,
  DEPARTMENT_QUEUE_COLUMNS,
  DepartmentIngredientStockRow,
  DepartmentProductStockRow,
  DepartmentQueuePage,
  DepartmentQueueRow,
  DepartmentQueueTaskDto,
  DepartmentStockDto,
  DepartmentTransactionPage,
  FULFILLMENT_ISSUE_COLUMNS,
  FulfillmentIssueRow,
  IssueFulfillmentResultDto,
  mapDepartmentQueueRow,
  mapFulfillmentIssueRow,
  mapOrderRow,
  ORDER_COLUMNS,
  ORDER_FULFILLMENT_COLUMNS,
  ORDER_ITEM_COLUMNS,
  OrderDepartment,
  OrderDto,
  OrderFulfillmentRow,
  OrderItemRow,
  OrderPage,
  OrderRow,
  OrderStatus,
} from './orders.types';

const ACTIVE_STATUSES: OrderStatus[] = [
  'open',
  'in_progress',
  'ready',
  'collected',
];
const HISTORY_STATUSES: OrderStatus[] = ['served', 'cancelled'];
const ACTIVE_FULFILLMENT_STATUSES = [
  'pending',
  'preparing',
  'ready',
  'issued',
] as const;
const FINAL_ORDER_STATUSES: OrderStatus[] = [
  'collected',
  'served',
  'cancelled',
];

/** The department a cashier role owns, or null for non-cashier roles. */
export function departmentForRole(role: UserRole): OrderDepartment | null {
  if (role === 'bakery_cashier') {
    return 'bakery';
  }
  if (role === 'drinks_cashier') {
    return 'drinks';
  }
  return null;
}

/** Cashiers may update only the department their role owns. */
export function assertDepartmentActor(
  actor: AuthContext,
  department: OrderDepartment,
): void {
  if (departmentForRole(actor.role) !== department) {
    throw new AppError(
      403,
      'FORBIDDEN',
      'You do not have permission to update this department.',
    );
  }
}

/**
 * Resolves read access to a department's operational data.
 * Cashiers are pinned to their role department; administrators must select one.
 */
export function resolveDepartmentRead(
  actor: AuthContext,
  requested: OrderDepartment | undefined,
): OrderDepartment {
  const roleDepartment = departmentForRole(actor.role);

  if (roleDepartment) {
    if (requested && requested !== roleDepartment) {
      throw new AppError(
        403,
        'FORBIDDEN',
        'You do not have permission to read this department.',
      );
    }
    return roleDepartment;
  }

  if (actor.role === 'admin') {
    if (!requested) {
      throw new AppError(
        400,
        'DEPARTMENT_REQUIRED',
        'Administrators must select a department.',
      );
    }
    return requested;
  }

  throw new AppError(
    403,
    'FORBIDDEN',
    'Only department cashiers and administrators can read department operations.',
  );
}

/** Waiters may read only their own orders; administrators may read all. */
export function assertOrderReadable(
  row: Pick<OrderRow, 'waiter_id'>,
  actor: AuthContext,
): void {
  if (actor.role === 'admin') {
    return;
  }

  if (actor.role === 'waiter' && row.waiter_id === actor.userId) {
    return;
  }

  throw new AppError(404, 'ORDER_NOT_FOUND', 'Order not found.');
}

interface ProductCategoryLookupRow {
  name: string;
  department: 'bakery' | 'drinks';
  is_active: boolean;
}

interface ProductLookupRow {
  id: string;
  name: string;
  unit_price: number | string;
  unit_of_measure: string;
  is_active: boolean;
  is_available: boolean;
  category?:
    | ProductCategoryLookupRow
    | ProductCategoryLookupRow[]
    | null;
}

interface CreateOrderRpcRow {
  created_order_id: string;
  was_created: boolean;
}

export interface CreateOrderResult {
  order: OrderDto;
  created: boolean;
}

interface IssueRpcRow {
  issueId: string;
  orderId: string;
  fulfillmentId: string;
  department: OrderDepartment;
  totalAmount: number | string;
  currency: 'ETB';
  fulfillmentStatus: string;
  idempotent: boolean;
}

export interface OrderService {
  list(actor: AuthContext, query: ListOrdersQuery): Promise<OrderPage>;
  getById(id: string, actor: AuthContext): Promise<OrderDto>;
  create(input: CreateOrderBody, actor: AuthContext): Promise<CreateOrderResult>;
  collect(id: string, actor: AuthContext): Promise<OrderDto>;
  serve(id: string, actor: AuthContext): Promise<OrderDto>;
  cancel(
    id: string,
    input: CancelOrderBody,
    actor: AuthContext,
  ): Promise<OrderDto>;
  listDepartmentQueue(
    actor: AuthContext,
    query: DepartmentQueueQuery,
  ): Promise<DepartmentQueuePage>;
  updateFulfillmentStatus(
    id: string,
    department: OrderDepartment,
    input: UpdateFulfillmentBody,
    actor: AuthContext,
  ): Promise<DepartmentQueueTaskDto>;
  updateDepartmentItemStatus(
    id: string,
    department: OrderDepartment,
    itemId: string,
    input: UpdateItemStatusBody,
    actor: AuthContext,
  ): Promise<DepartmentQueueTaskDto>;
  issueDepartmentFulfillment(
    id: string,
    department: OrderDepartment,
    input: IssueFulfillmentBody,
    actor: AuthContext,
  ): Promise<IssueFulfillmentResultDto>;
  getDepartmentTask(
    id: string,
    department: OrderDepartment,
    actor: AuthContext,
  ): Promise<DepartmentQueueTaskDto>;
  listDepartmentStock(
    actor: AuthContext,
    query: DepartmentStockQuery,
  ): Promise<DepartmentStockDto[]>;
  listDepartmentTransactions(
    actor: AuthContext,
    query: DepartmentTransactionsQuery,
  ): Promise<DepartmentTransactionPage>;
}

export class SupabaseOrderService implements OrderService {
  constructor(
    private readonly getClient: () => SupabaseClient = getSupabaseAdminClient,
    private readonly audit: (entry: AuditEntry) => Promise<void> = writeAuditLog,
  ) {}

  private async getOrderRow(id: string): Promise<OrderRow> {
    const client = this.getClient();
    const { data, error } = await client
      .from('orders')
      .select(ORDER_COLUMNS)
      .eq('id', id)
      .maybeSingle();

    if (error) {
      throw new AppError(
        500,
        'ORDER_LOOKUP_FAILED',
        'Unable to load the order.',
      );
    }

    if (!data) {
      throw new AppError(404, 'ORDER_NOT_FOUND', 'Order not found.');
    }

    return data as OrderRow;
  }

  private async hydrateOrders(rows: OrderRow[]): Promise<OrderDto[]> {
    if (rows.length === 0) {
      return [];
    }

    const client = this.getClient();
    const ids = rows.map((row) => row.id);

    const [fulfillmentsResult, itemsResult] = await Promise.all([
      client
        .from('order_fulfillments')
        .select(ORDER_FULFILLMENT_COLUMNS)
        .in('order_id', ids),
      client
        .from('order_items')
        .select(ORDER_ITEM_COLUMNS)
        .in('order_id', ids),
    ]);

    if (fulfillmentsResult.error || itemsResult.error) {
      throw new AppError(
        500,
        'ORDER_LOOKUP_FAILED',
        'Unable to load the order details.',
      );
    }

    const fulfillments = (fulfillmentsResult.data ?? []) as OrderFulfillmentRow[];
    const items = (itemsResult.data ?? []) as OrderItemRow[];

    return rows.map((row) =>
      mapOrderRow(
        row,
        fulfillments.filter((fulfillment) => fulfillment.order_id === row.id),
        items.filter((item) => item.order_id === row.id),
      ),
    );
  }

  private async getOrderForActor(
    id: string,
    actor: AuthContext,
  ): Promise<OrderDto> {
    const row = await this.getOrderRow(id);
    assertOrderReadable(row, actor);
    const [order] = await this.hydrateOrders([row]);
    return order;
  }

  private async validateProducts(
    input: CreateOrderBody,
  ): Promise<Map<string, ProductLookupRow>> {
    const client = this.getClient();
    const productIds = input.items.map((item) => item.productId);

    const { data, error } = await client
      .from('products')
      .select(
        'id, name, unit_price, unit_of_measure, is_active, is_available, category:categories(name, department, is_active)',
      )
      .in('id', productIds);

    if (error) {
      throw new AppError(
        500,
        'PRODUCT_LOOKUP_FAILED',
        'Unable to validate the selected products.',
      );
    }

    const products = new Map(
      ((data ?? []) as ProductLookupRow[]).map((row) => [row.id, row]),
    );

    for (const item of input.items) {
      const product = products.get(item.productId);
      const category = product ? firstRow(product.category) : null;

      if (
        !product ||
        !product.is_active ||
        !product.is_available ||
        !category ||
        !category.is_active
      ) {
        throw new AppError(
          409,
          'ORDER_PRODUCT_UNAVAILABLE',
          'One or more selected products are no longer available.',
        );
      }
    }

    return products;
  }

  async list(actor: AuthContext, query: ListOrdersQuery): Promise<OrderPage> {
    const client = this.getClient();
    const from = (query.page - 1) * query.pageSize;
    const to = from + query.pageSize - 1;

    let request = client
      .from('orders')
      .select(ORDER_COLUMNS, { count: 'exact' });

    if (actor.role === 'waiter') {
      request = request.eq('waiter_id', actor.userId);
    }

    request = request.in(
      'status',
      query.view === 'history' ? HISTORY_STATUSES : ACTIVE_STATUSES,
    );

    if (query.status) {
      request = request.eq('status', query.status);
    }

    if (query.search && query.search.length > 0) {
      const search = escapeLikePattern(query.search).replace(/[,()]/g, ' ');
      request = request.or(
        `order_number.ilike.%${search}%,table_reference.ilike.%${search}%`,
      );
    }

    const { data, error, count } = await request
      .order('created_at', { ascending: false })
      .range(from, to);

    if (error) {
      throw new AppError(500, 'ORDER_LIST_FAILED', 'Unable to load orders.');
    }

    const orders = await this.hydrateOrders((data ?? []) as OrderRow[]);
    const total = count ?? 0;

    const pagination: PaginationDto = {
      page: query.page,
      pageSize: query.pageSize,
      total,
      totalPages: total === 0 ? 0 : Math.ceil(total / query.pageSize),
    };

    return { orders, pagination };
  }

  async getById(id: string, actor: AuthContext): Promise<OrderDto> {
    return this.getOrderForActor(id, actor);
  }

  async create(
    input: CreateOrderBody,
    actor: AuthContext,
  ): Promise<CreateOrderResult> {
    const products = await this.validateProducts(input);
    const client = this.getClient();

    const items = input.items.map((item) => {
      const product = products.get(item.productId)!;
      const category = firstRow(product.category)!;

      return {
        product_id: product.id,
        product_name: product.name,
        category_name: category.name,
        department: category.department,
        unit_of_measure: product.unit_of_measure,
        unit_price: toNumber(product.unit_price),
        quantity: item.quantity,
        item_note: item.itemNote ?? null,
      };
    });

    const { data, error } = await client.rpc('create_customer_order', {
      p_waiter_id: actor.userId,
      p_idempotency_key: input.idempotencyKey,
      p_table_reference: input.tableReference ?? null,
      p_notes: input.notes ?? null,
      p_items: items,
    });

    if (error) {
      throw rpcErrorToAppError(
        error,
        'ORDER_CREATE_FAILED',
        'Unable to create the order.',
      );
    }

    const row = firstRow(data as CreateOrderRpcRow[] | CreateOrderRpcRow | null);
    if (!row?.created_order_id) {
      throw new AppError(
        500,
        'ORDER_CREATE_FAILED',
        'Unable to create the order.',
      );
    }

    const order = await this.getOrderForActor(row.created_order_id, actor);

    if (row.was_created) {
      await this.audit({
        actorId: actor.userId,
        actorRole: actor.role,
        action: 'order.created',
        entityType: 'order',
        entityId: order.id,
        metadata: {
          orderNumber: order.orderNumber,
          tableReference: order.tableReference,
          totalAmount: order.totalAmount,
          departments: order.fulfillments.map(
            (fulfillment) => fulfillment.department,
          ),
        },
      });
    }

    return { order, created: row.was_created };
  }

  async collect(id: string, actor: AuthContext): Promise<OrderDto> {
    const client = this.getClient();
    const { error } = await client.rpc('collect_customer_order', {
      p_order_id: id,
      p_waiter_id: actor.userId,
    });

    if (error) {
      throw rpcErrorToAppError(
        error,
        'ORDER_COLLECT_FAILED',
        'Unable to mark the order collected.',
      );
    }

    const order = await this.getOrderForActor(id, actor);

    await this.audit({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'order.collected',
      entityType: 'order',
      entityId: order.id,
      metadata: { orderNumber: order.orderNumber },
    });

    return order;
  }

  async serve(id: string, actor: AuthContext): Promise<OrderDto> {
    const client = this.getClient();
    const { error } = await client.rpc('serve_customer_order', {
      p_order_id: id,
      p_waiter_id: actor.userId,
    });

    if (error) {
      throw rpcErrorToAppError(
        error,
        'ORDER_SERVE_FAILED',
        'Unable to mark the order served.',
      );
    }

    const order = await this.getOrderForActor(id, actor);

    await this.audit({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'order.served',
      entityType: 'order',
      entityId: order.id,
      metadata: { orderNumber: order.orderNumber },
    });

    return order;
  }

  async cancel(
    id: string,
    input: CancelOrderBody,
    actor: AuthContext,
  ): Promise<OrderDto> {
    const client = this.getClient();
    const { error } = await client.rpc('cancel_customer_order', {
      p_order_id: id,
      p_waiter_id: actor.userId,
      p_reason: input.reason ?? null,
    });

    if (error) {
      throw rpcErrorToAppError(
        error,
        'ORDER_CANCEL_FAILED',
        'Unable to cancel the order.',
      );
    }

    const order = await this.getOrderForActor(id, actor);

    await this.audit({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'order.cancelled',
      entityType: 'order',
      entityId: order.id,
      metadata: {
        orderNumber: order.orderNumber,
        reason: input.reason ?? null,
      },
    });

    return order;
  }

  async listDepartmentQueue(
    actor: AuthContext,
    query: DepartmentQueueQuery,
  ): Promise<DepartmentQueuePage> {
    const department = resolveDepartmentRead(actor, query.department);

    const client = this.getClient();
    const from = (query.page - 1) * query.pageSize;
    const to = from + query.pageSize - 1;

    let request = client
      .from('order_fulfillments')
      .select(DEPARTMENT_QUEUE_COLUMNS, { count: 'exact' })
      .eq('department', department);

    request = query.status
      ? request.eq('status', query.status)
      : request.in('status', [...ACTIVE_FULFILLMENT_STATUSES]);

    const { data, error, count } = await request
      .order('created_at', { ascending: true })
      .range(from, to);

    if (error) {
      throw new AppError(
        500,
        'ORDER_QUEUE_FAILED',
        'Unable to load the department queue.',
      );
    }

    const tasks = ((data ?? []) as DepartmentQueueRow[])
      .map(mapDepartmentQueueRow)
      .filter((task) => !FINAL_ORDER_STATUSES.includes(task.order.status));

    const total = count ?? 0;

    return {
      tasks,
      pagination: {
        page: query.page,
        pageSize: query.pageSize,
        total,
        totalPages: total === 0 ? 0 : Math.ceil(total / query.pageSize),
      },
    };
  }

  async updateFulfillmentStatus(
    id: string,
    department: OrderDepartment,
    input: UpdateFulfillmentBody,
    actor: AuthContext,
  ): Promise<DepartmentQueueTaskDto> {
    assertDepartmentActor(actor, department);

    const client = this.getClient();
    const { error } = await client.rpc('advance_department_fulfillment', {
      p_order_id: id,
      p_department: department,
      p_actor_id: actor.userId,
      p_next_status: input.status,
    });

    if (error) {
      throw rpcErrorToAppError(
        error,
        'FULFILLMENT_UPDATE_FAILED',
        'Unable to update the department fulfillment.',
      );
    }

    const task = await this.loadDepartmentTask(id, department);

    await this.audit({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'order.fulfillment_status_changed',
      entityType: 'order_fulfillment',
      entityId: task.fulfillment.id,
      metadata: {
        orderId: task.order.id,
        orderNumber: task.order.orderNumber,
        department,
        status: input.status,
      },
    });

    return task;
  }

  async updateDepartmentItemStatus(
    id: string,
    department: OrderDepartment,
    itemId: string,
    input: UpdateItemStatusBody,
    actor: AuthContext,
  ): Promise<DepartmentQueueTaskDto> {
    assertDepartmentActor(actor, department);

    if (department !== 'drinks') {
      throw new AppError(
        400,
        'ITEM_STATUS_UNSUPPORTED',
        'Item-level preparation is only available for drinks.',
      );
    }

    const client = this.getClient();
    const { error } = await client.rpc('update_department_item_status', {
      p_order_id: id,
      p_department: department,
      p_order_item_id: itemId,
      p_actor_id: actor.userId,
      p_next_status: input.status,
    });

    if (error) {
      throw rpcErrorToAppError(
        error,
        'ITEM_STATUS_UPDATE_FAILED',
        'Unable to update the drink item status.',
      );
    }

    const task = await this.loadDepartmentTask(id, department);

    await this.audit({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'order.item_status_changed',
      entityType: 'order_item',
      entityId: itemId,
      metadata: {
        orderId: task.order.id,
        orderNumber: task.order.orderNumber,
        department,
        status: input.status,
      },
    });

    return task;
  }

  async getDepartmentTask(
    id: string,
    department: OrderDepartment,
    actor: AuthContext,
  ): Promise<DepartmentQueueTaskDto> {
    if (actor.role !== 'admin') {
      assertDepartmentActor(actor, department);
    }
    return this.loadDepartmentTask(id, department);
  }

  async issueDepartmentFulfillment(
    id: string,
    department: OrderDepartment,
    input: IssueFulfillmentBody,
    actor: AuthContext,
  ): Promise<IssueFulfillmentResultDto> {
    assertDepartmentActor(actor, department);

    const client = this.getClient();
    const { data, error } = await client.rpc('issue_department_fulfillment', {
      p_order_id: id,
      p_department: department,
      p_actor_id: actor.userId,
      p_idempotency_key: input.idempotencyKey,
      p_items: input.items.map((item) => ({
        orderItemId: item.orderItemId,
        quantity: item.quantity,
      })),
    });

    if (error) {
      throw rpcErrorToAppError(
        error,
        'FULFILLMENT_ISSUE_FAILED',
        'Unable to issue the department items.',
      );
    }

    const result = firstRow(
      data as IssueRpcRow[] | IssueRpcRow | null,
    );

    if (!result?.issueId) {
      throw new AppError(
        500,
        'FULFILLMENT_ISSUE_FAILED',
        'Unable to issue the department items.',
      );
    }

    const task = await this.loadDepartmentTask(id, department);

    if (!result.idempotent) {
      await this.audit({
        actorId: actor.userId,
        actorRole: actor.role,
        action: 'fulfillment.issued',
        entityType: 'fulfillment_issue',
        entityId: result.issueId,
        metadata: {
          orderId: id,
          orderNumber: task.order.orderNumber,
          fulfillmentId: task.fulfillment.id,
          department,
          totalAmount: toNumber(result.totalAmount),
          itemCount: input.items.length,
          fulfillmentStatus: result.fulfillmentStatus,
        },
      });
    }

    return {
      issueId: result.issueId,
      orderId: result.orderId,
      fulfillmentId: result.fulfillmentId,
      department: result.department,
      totalAmount: toNumber(result.totalAmount),
      currency: result.currency,
      fulfillmentStatus: result.fulfillmentStatus as DepartmentQueueTaskDto['fulfillment']['status'],
      idempotent: result.idempotent,
      task,
    };
  }

  async listDepartmentStock(
    actor: AuthContext,
    query: DepartmentStockQuery,
  ): Promise<DepartmentStockDto[]> {
    const department = resolveDepartmentRead(actor, query.department);

    const client = this.getClient();

    if (department === 'bakery') {
      const { data: categoryData, error: categoryError } = await client
        .from('categories')
        .select('id')
        .eq('department', 'bakery');

      if (categoryError) {
        throw new AppError(
          500,
          'DEPARTMENT_STOCK_FAILED',
          'Unable to load department stock.',
        );
      }

      const categoryIds = ((categoryData ?? []) as Array<{ id: string }>).map(
        (row) => row.id,
      );

      if (categoryIds.length === 0) {
        return [];
      }

      const { data, error } = await client
        .from('products')
        .select(DEPARTMENT_PRODUCT_STOCK_COLUMNS)
        .in('category_id', categoryIds)
        .eq('track_finished_stock', true)
        .eq('is_active', true)
        .order('name', { ascending: true });

      if (error) {
        throw new AppError(
          500,
          'DEPARTMENT_STOCK_FAILED',
          'Unable to load department stock.',
        );
      }

      return ((data ?? []) as DepartmentProductStockRow[]).map((row) => {
        const stock = firstRow(row.product_stock);
        const quantityOnHand = toNumber(stock?.quantity_on_hand);
        const threshold = toNumber(row.low_stock_threshold);

        return {
          itemType: 'product',
          id: row.id,
          name: row.name,
          department,
          unitOfMeasure: row.unit_of_measure,
          quantityOnHand,
          lowStockThreshold: threshold,
          isLowStock: threshold > 0 && quantityOnHand <= threshold,
        };
      });
    }

    const { data, error } = await client
      .from('ingredients')
      .select(DEPARTMENT_INGREDIENT_STOCK_COLUMNS)
      .eq('is_active', true)
      .in('department_scope', ['drinks', 'shared'])
      .order('name', { ascending: true });

    if (error) {
      throw new AppError(
        500,
        'DEPARTMENT_STOCK_FAILED',
        'Unable to load department stock.',
      );
    }

    return ((data ?? []) as DepartmentIngredientStockRow[]).map((row) => {
      const stock = firstRow(row.ingredient_stock);
      const quantityOnHand = toNumber(stock?.quantity_on_hand);
      const threshold = toNumber(row.low_stock_threshold);

      return {
        itemType: 'ingredient',
        id: row.id,
        name: row.name,
        department,
        departmentScope: row.department_scope,
        unitOfMeasure: row.unit_of_measure,
        quantityOnHand,
        lowStockThreshold: threshold,
        isLowStock: threshold > 0 && quantityOnHand <= threshold,
      };
    });
  }

  async listDepartmentTransactions(
    actor: AuthContext,
    query: DepartmentTransactionsQuery,
  ): Promise<DepartmentTransactionPage> {
    const department = resolveDepartmentRead(actor, query.department);

    const client = this.getClient();
    const from = (query.page - 1) * query.pageSize;
    const to = from + query.pageSize - 1;

    let request = client
      .from('fulfillment_issues')
      .select(FULFILLMENT_ISSUE_COLUMNS, { count: 'exact' })
      .eq('department', department);

    if (query.orderId) {
      request = request.eq('order_id', query.orderId);
    }

    const { data, error, count } = await request
      .order('created_at', { ascending: false })
      .range(from, to);

    if (error) {
      throw new AppError(
        500,
        'DEPARTMENT_TRANSACTIONS_FAILED',
        'Unable to load department transactions.',
      );
    }

    const total = count ?? 0;

    return {
      transactions: ((data ?? []) as FulfillmentIssueRow[]).map(
        mapFulfillmentIssueRow,
      ),
      pagination: {
        page: query.page,
        pageSize: query.pageSize,
        total,
        totalPages: total === 0 ? 0 : Math.ceil(total / query.pageSize),
      },
    };
  }

  private async loadDepartmentTask(
    orderId: string,
    department: OrderDepartment,
  ): Promise<DepartmentQueueTaskDto> {
    const client = this.getClient();
    const { data, error } = await client
      .from('order_fulfillments')
      .select(DEPARTMENT_QUEUE_COLUMNS)
      .eq('order_id', orderId)
      .eq('department', department)
      .maybeSingle();

    if (error) {
      throw new AppError(
        500,
        'ORDER_QUEUE_FAILED',
        'Unable to load the department fulfillment.',
      );
    }

    if (!data) {
      throw new AppError(
        404,
        'FULFILLMENT_NOT_FOUND',
        'Department fulfillment not found.',
      );
    }

    return mapDepartmentQueueRow(data as DepartmentQueueRow);
  }
}

export const orderService = new SupabaseOrderService();
