import { firstRow, toNumber } from '../inventory/inventory.types';
import { PaginationDto, publicImageUrl } from '../menu/menu.types';

export type OrderStatus =
  | 'open'
  | 'in_progress'
  | 'ready'
  | 'collected'
  | 'served'
  | 'cancelled';

export type FulfillmentStatus =
  | 'pending'
  | 'preparing'
  | 'ready'
  | 'issued'
  | 'cancelled';

export type OrderDepartment = 'bakery' | 'drinks';

export interface OrderItemDto {
  id: string;
  fulfillmentId: string;
  productId: string;
  productName: string;
  categoryName: string;
  department: OrderDepartment;
  unitOfMeasure: string;
  unitPrice: number;
  quantity: number;
  issuedQuantity: number;
  lineTotal: number;
  imageUrl: string | null;
  status: FulfillmentStatus;
  note: string | null;
  createdAt: string;
  updatedAt: string;
}

export interface OrderFulfillmentDto {
  id: string;
  department: OrderDepartment;
  status: FulfillmentStatus;
  handledById: string | null;
  handledByName: string | null;
  issuedAt: string | null;
  createdAt: string;
  updatedAt: string;
  items: OrderItemDto[];
}

export interface OrderDto {
  id: string;
  orderNumber: string;
  waiterId: string;
  waiterName: string | null;
  tableReference: string | null;
  notes: string | null;
  status: OrderStatus;
  totalAmount: number;
  currency: 'ETB';
  createdAt: string;
  updatedAt: string;
  collectedAt: string | null;
  servedAt: string | null;
  cancelledAt: string | null;
  fulfillments: OrderFulfillmentDto[];
  items: OrderItemDto[];
}

export interface OrderPage {
  orders: OrderDto[];
  pagination: PaginationDto;
}

export interface DepartmentQueueOrderDto {
  id: string;
  orderNumber: string;
  waiterId: string;
  waiterName: string | null;
  tableReference: string | null;
  notes: string | null;
  status: OrderStatus;
  totalAmount: number;
  currency: 'ETB';
  createdAt: string;
  updatedAt: string;
}

export interface DepartmentQueueTaskDto {
  order: DepartmentQueueOrderDto;
  fulfillment: OrderFulfillmentDto;
}

export interface DepartmentQueuePage {
  tasks: DepartmentQueueTaskDto[];
  pagination: PaginationDto;
}

export type DepartmentStockItemType = 'product' | 'ingredient';

export interface DepartmentStockDto {
  itemType: DepartmentStockItemType;
  id: string;
  name: string;
  department: OrderDepartment;
  departmentScope?: 'bakery' | 'drinks' | 'shared';
  unitOfMeasure: string;
  quantityOnHand: number;
  lowStockThreshold: number;
  isLowStock: boolean;
}

export interface FulfillmentIssueItemDto {
  id: string;
  orderItemId: string;
  productId: string;
  productName: string;
  unitOfMeasure: string;
  unitPrice: number;
  quantityIssued: number;
  lineTotal: number;
}

export interface FulfillmentIssueDto {
  id: string;
  orderId: string;
  orderNumber: string;
  fulfillmentId: string;
  department: OrderDepartment;
  waiterId: string;
  waiterName: string | null;
  issuedById: string;
  issuedByName: string | null;
  totalAmount: number;
  currency: 'ETB';
  createdAt: string;
  items: FulfillmentIssueItemDto[];
}

export interface DepartmentTransactionPage {
  transactions: FulfillmentIssueDto[];
  pagination: PaginationDto;
}

export interface IssueFulfillmentResultDto {
  issueId: string;
  orderId: string;
  fulfillmentId: string;
  department: OrderDepartment;
  totalAmount: number;
  currency: 'ETB';
  fulfillmentStatus: FulfillmentStatus;
  idempotent: boolean;
  task: DepartmentQueueTaskDto;
}

interface OrderUserRow {
  full_name: string;
}

export interface OrderRow {
  id: string;
  order_number: string;
  waiter_id: string;
  table_reference: string | null;
  notes: string | null;
  status: OrderStatus;
  total_amount: number | string;
  currency: 'ETB';
  created_at: string;
  updated_at: string;
  collected_at: string | null;
  served_at: string | null;
  cancelled_at: string | null;
  waiter?: OrderUserRow | OrderUserRow[] | null;
}

interface FulfillmentUserRow {
  full_name: string;
}

export interface OrderFulfillmentRow {
  id: string;
  order_id: string;
  department: OrderDepartment;
  status: FulfillmentStatus;
  handled_by: string | null;
  issued_at: string | null;
  created_at: string;
  updated_at: string;
  handled_by_user?: FulfillmentUserRow | FulfillmentUserRow[] | null;
}

interface OrderItemProductRow {
  image_path: string | null;
}

export interface OrderItemRow {
  id: string;
  order_id: string;
  fulfillment_id: string;
  product_id: string;
  product_name_snapshot: string;
  category_name_snapshot: string;
  department_snapshot: OrderDepartment;
  unit_of_measure_snapshot: string;
  unit_price_snapshot: number | string;
  quantity: number | string;
  issued_quantity: number | string;
  line_total: number | string;
  item_status: FulfillmentStatus;
  item_note: string | null;
  created_at: string;
  updated_at: string;
  product?: OrderItemProductRow | OrderItemProductRow[] | null;
}

export interface DepartmentQueueOrderRow {
  id: string;
  order_number: string;
  waiter_id: string;
  table_reference: string | null;
  notes: string | null;
  status: OrderStatus;
  total_amount: number | string;
  currency: 'ETB';
  created_at: string;
  updated_at: string;
  waiter?: OrderUserRow | OrderUserRow[] | null;
}

export interface DepartmentQueueRow extends OrderFulfillmentRow {
  order: DepartmentQueueOrderRow | DepartmentQueueOrderRow[];
  items?: OrderItemRow[] | null;
}

interface DepartmentIssueOrderRow {
  order_number: string;
  waiter?: OrderUserRow | OrderUserRow[] | null;
}

export interface FulfillmentIssueItemRow {
  id: string;
  issue_id: string;
  order_item_id: string;
  product_id: string;
  product_name_snapshot: string;
  unit_of_measure_snapshot: string;
  unit_price_snapshot: number | string;
  quantity_issued: number | string;
  line_total: number | string;
  created_at: string;
}

export interface FulfillmentIssueRow {
  id: string;
  order_id: string;
  fulfillment_id: string;
  department: OrderDepartment;
  waiter_id: string;
  issued_by: string;
  idempotency_key: string;
  total_amount: number | string;
  currency: 'ETB';
  created_at: string;
  order?: DepartmentIssueOrderRow | DepartmentIssueOrderRow[] | null;
  waiter?: OrderUserRow | OrderUserRow[] | null;
  issued_by_user?: OrderUserRow | OrderUserRow[] | null;
  items?: FulfillmentIssueItemRow[] | null;
}

interface DepartmentStockInner {
  quantity_on_hand: number | string;
  updated_at: string;
}

export interface DepartmentProductStockRow {
  id: string;
  name: string;
  unit_of_measure: string;
  low_stock_threshold: number | string;
  is_active: boolean;
  product_stock?: DepartmentStockInner | DepartmentStockInner[] | null;
}

export interface DepartmentIngredientStockRow {
  id: string;
  name: string;
  department_scope: 'bakery' | 'drinks' | 'shared';
  unit_of_measure: string;
  low_stock_threshold: number | string;
  is_active: boolean;
  ingredient_stock?: DepartmentStockInner | DepartmentStockInner[] | null;
}

export const ORDER_COLUMNS =
  'id, order_number, waiter_id, table_reference, notes, status, total_amount, currency, created_at, updated_at, collected_at, served_at, cancelled_at, waiter:users!orders_waiter_id_fkey(full_name)';

export const ORDER_FULFILLMENT_COLUMNS =
  'id, order_id, department, status, handled_by, issued_at, created_at, updated_at, handled_by_user:users!order_fulfillments_handled_by_fkey(full_name)';

export const ORDER_ITEM_COLUMNS =
  'id, order_id, fulfillment_id, product_id, product_name_snapshot, category_name_snapshot, department_snapshot, unit_of_measure_snapshot, unit_price_snapshot, quantity, issued_quantity, line_total, item_status, item_note, created_at, updated_at, product:products!order_items_product_id_fkey(image_path)';

export const DEPARTMENT_QUEUE_COLUMNS =
  'id, order_id, department, status, handled_by, issued_at, created_at, updated_at, handled_by_user:users!order_fulfillments_handled_by_fkey(full_name), order:orders!order_fulfillments_order_id_fkey(id, order_number, waiter_id, table_reference, notes, status, total_amount, currency, created_at, updated_at, waiter:users!orders_waiter_id_fkey(full_name)), items:order_items(id, order_id, fulfillment_id, product_id, product_name_snapshot, category_name_snapshot, department_snapshot, unit_of_measure_snapshot, unit_price_snapshot, quantity, issued_quantity, line_total, item_status, item_note, created_at, updated_at, product:products!order_items_product_id_fkey(image_path))';

export const FULFILLMENT_ISSUE_COLUMNS =
  'id, order_id, fulfillment_id, department, waiter_id, issued_by, idempotency_key, total_amount, currency, created_at, order:orders!fulfillment_issues_order_id_fkey(order_number, waiter:users!orders_waiter_id_fkey(full_name)), waiter:users!fulfillment_issues_waiter_id_fkey(full_name), issued_by_user:users!fulfillment_issues_issued_by_fkey(full_name), items:fulfillment_issue_items(id, issue_id, order_item_id, product_id, product_name_snapshot, unit_of_measure_snapshot, unit_price_snapshot, quantity_issued, line_total, created_at)';

export const DEPARTMENT_PRODUCT_STOCK_COLUMNS =
  'id, name, unit_of_measure, low_stock_threshold, is_active, product_stock(quantity_on_hand, updated_at)';

export const DEPARTMENT_INGREDIENT_STOCK_COLUMNS =
  'id, name, department_scope, unit_of_measure, low_stock_threshold, is_active, ingredient_stock(quantity_on_hand, updated_at)';

const DEPARTMENT_ORDER: Record<OrderDepartment, number> = {
  bakery: 0,
  drinks: 1,
};

export function mapOrderItemRow(row: OrderItemRow): OrderItemDto {
  const product = firstRow(row.product);

  return {
    id: row.id,
    fulfillmentId: row.fulfillment_id,
    productId: row.product_id,
    productName: row.product_name_snapshot,
    categoryName: row.category_name_snapshot,
    department: row.department_snapshot,
    unitOfMeasure: row.unit_of_measure_snapshot,
    unitPrice: toNumber(row.unit_price_snapshot),
    quantity: toNumber(row.quantity),
    issuedQuantity: toNumber(row.issued_quantity),
    lineTotal: toNumber(row.line_total),
    imageUrl: publicImageUrl(product?.image_path ?? null),
    status: row.item_status,
    note: row.item_note,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

export function mapOrderFulfillmentRow(
  row: OrderFulfillmentRow,
  items: OrderItemDto[],
): OrderFulfillmentDto {
  const handledBy = firstRow(row.handled_by_user);

  return {
    id: row.id,
    department: row.department,
    status: row.status,
    handledById: row.handled_by,
    handledByName: handledBy?.full_name ?? null,
    issuedAt: row.issued_at,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
    items: items.filter((item) => item.fulfillmentId === row.id),
  };
}

export function mapOrderRow(
  row: OrderRow,
  fulfillments: OrderFulfillmentRow[],
  items: OrderItemRow[],
): OrderDto {
  const waiter = firstRow(row.waiter);
  const mappedItems = items
    .map(mapOrderItemRow)
    .sort(
      (a, b) =>
        a.createdAt.localeCompare(b.createdAt) ||
        a.productName.localeCompare(b.productName),
    );

  const mappedFulfillments = fulfillments
    .map((fulfillment) => mapOrderFulfillmentRow(fulfillment, mappedItems))
    .sort(
      (a, b) =>
        DEPARTMENT_ORDER[a.department] - DEPARTMENT_ORDER[b.department],
    );

  return {
    id: row.id,
    orderNumber: row.order_number,
    waiterId: row.waiter_id,
    waiterName: waiter?.full_name ?? null,
    tableReference: row.table_reference,
    notes: row.notes,
    status: row.status,
    totalAmount: toNumber(row.total_amount),
    currency: row.currency,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
    collectedAt: row.collected_at,
    servedAt: row.served_at,
    cancelledAt: row.cancelled_at,
    fulfillments: mappedFulfillments,
    items: mappedItems,
  };
}

export function mapDepartmentQueueRow(
  row: DepartmentQueueRow,
): DepartmentQueueTaskDto {
  const order = firstRow(row.order);
  const waiter = firstRow(order?.waiter);

  if (!order) {
    throw new Error('Department queue row is missing its order.');
  }

  const items = (row.items ?? []).map(mapOrderItemRow);

  return {
    order: {
      id: order.id,
      orderNumber: order.order_number,
      waiterId: order.waiter_id,
      waiterName: waiter?.full_name ?? null,
      tableReference: order.table_reference,
      notes: order.notes,
      status: order.status,
      totalAmount: toNumber(order.total_amount),
      currency: order.currency,
      createdAt: order.created_at,
      updatedAt: order.updated_at,
    },
    fulfillment: mapOrderFulfillmentRow(row, items),
  };
}

export function mapFulfillmentIssueRow(
  row: FulfillmentIssueRow,
): FulfillmentIssueDto {
  const order = firstRow(row.order);
  const waiter = firstRow(row.waiter) ?? firstRow(order?.waiter);
  const issuedBy = firstRow(row.issued_by_user);

  const items = (row.items ?? [])
    .map((item) => ({
      id: item.id,
      orderItemId: item.order_item_id,
      productId: item.product_id,
      productName: item.product_name_snapshot,
      unitOfMeasure: item.unit_of_measure_snapshot,
      unitPrice: toNumber(item.unit_price_snapshot),
      quantityIssued: toNumber(item.quantity_issued),
      lineTotal: toNumber(item.line_total),
    }))
    .sort((a, b) => a.productName.localeCompare(b.productName));

  return {
    id: row.id,
    orderId: row.order_id,
    orderNumber: order?.order_number ?? '',
    fulfillmentId: row.fulfillment_id,
    department: row.department,
    waiterId: row.waiter_id,
    waiterName: waiter?.full_name ?? null,
    issuedById: row.issued_by,
    issuedByName: issuedBy?.full_name ?? null,
    totalAmount: toNumber(row.total_amount),
    currency: row.currency,
    createdAt: row.created_at,
    items,
  };
}
