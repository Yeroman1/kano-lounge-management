import { PaginationDto } from '../menu/menu.types';
import {
  REPORT_CURRENCY,
  REPORT_TIMEZONE,
  ReportDateRange,
} from './reporting.dates';
import { ReportKey } from './reporting.schemas';

export interface ReportMeta {
  report: ReportKey | 'overview';
  generatedAt: string;
  currency: typeof REPORT_CURRENCY;
  timezone: typeof REPORT_TIMEZONE;
  range?: ReportDateRange;
}

export interface ReportListSection {
  rows: unknown[];
  pagination: PaginationDto;
}

export interface SalesSummary {
  totalSales: number;
  bakerySales: number;
  drinksSales: number;
  totalQuantityIssued: number;
  issueCount: number;
  lineCount: number;
}

export interface SalesSeriesPoint {
  bucket: string;
  sales: number;
  bakerySales: number;
  drinksSales: number;
  quantityIssued: number;
}

export interface SalesDepartmentRow {
  department: 'bakery' | 'drinks';
  sales: number;
  quantityIssued: number;
  issueCount: number;
}

export interface SalesCategoryRow {
  categoryName: string;
  sales: number;
  quantityIssued: number;
  issueCount: number;
}

export interface SalesProductRow {
  productId: string;
  productName: string;
  categoryName: string;
  department: 'bakery' | 'drinks';
  sales: number;
  quantityIssued: number;
  issueCount: number;
}

export interface SalesReportPayload {
  summary: SalesSummary;
  series: SalesSeriesPoint[];
  departments: SalesDepartmentRow[];
  categories: SalesCategoryRow[];
  products: SalesProductRow[];
}

export interface SalesReportResponse extends SalesReportPayload {
  meta: ReportMeta & { range: ReportDateRange };
}

export interface OrdersSummary {
  totalOrders: number;
  completedOrders: number;
  collectedOrders: number;
  fulfilledOrders: number;
  pendingOrders: number;
  cancelledOrders: number;
  orderedValue: number;
  cancelledOrderValue: number;
  issuedValue: number;
  completionRate: number;
}

export interface OrderStatusRow {
  status: string;
  orderCount: number;
  orderedValue: number;
}

export interface OrdersDepartmentRow {
  department: 'bakery' | 'drinks';
  orderCount: number;
  orderedValue: number;
  quantityOrdered: number;
}

export interface OrdersWaiterRow {
  waiterId: string;
  waiterName: string;
  orderCount: number;
  completedOrders: number;
  pendingOrders: number;
  cancelledOrders: number;
  orderedValue: number;
}

export interface OrdersRow {
  id: string;
  orderNumber: string;
  waiterId: string;
  waiterName: string;
  tableReference: string | null;
  notes: string | null;
  status: string;
  totalAmount: number;
  issuedAmount: number;
  currency: string;
  createdAt: string;
  updatedAt: string;
  collectedAt: string | null;
  servedAt: string | null;
  cancelledAt: string | null;
  fulfillments: {
    department: string;
    status: string;
    handledById: string | null;
    issuedAt: string | null;
  }[];
}

export interface OrdersReportPayload {
  summary: OrdersSummary;
  statusDistribution: OrderStatusRow[];
  departments: OrdersDepartmentRow[];
  waiters: OrdersWaiterRow[];
  rows: OrdersRow[];
  pagination: PaginationDto;
}

export interface OrdersReportResponse extends OrdersReportPayload {
  meta: ReportMeta & { range: ReportDateRange };
}

export interface ProductsSummary {
  totalProducts: number;
  productsWithSales: number;
  totalSales: number;
  totalQuantityIssued: number;
}

export interface ProductsCategoryRow {
  categoryName: string;
  sales: number;
  quantityIssued: number;
  issueCount: number;
}

export interface ProductsRow {
  productId: string;
  productName: string;
  currentProductName: string;
  categoryId: string;
  categoryName: string;
  currentCategoryName: string;
  department: 'bakery' | 'drinks';
  sales: number;
  quantityIssued: number;
  issueCount: number;
  orderCount: number;
  lastIssuedAt: string | null;
  isActive: boolean;
  isAvailable: boolean;
}

export interface ProductsReportPayload {
  summary: ProductsSummary;
  categories: ProductsCategoryRow[];
  rows: ProductsRow[];
  pagination: PaginationDto;
}

export interface ProductsReportResponse extends ProductsReportPayload {
  meta: ReportMeta & { range: ReportDateRange };
}

export interface WaitersSummary {
  totalWaiters: number;
  activeWaiters: number;
  outstandingWaiters: number;
  totalDebits: number;
  totalCredits: number;
  totalOutstanding: number;
  totalBakeryOutstanding: number;
  totalDrinksOutstanding: number;
  periodDebits: number;
  periodCredits: number;
  paymentsReceived: number;
}

export interface WaitersRow {
  waiterId: string;
  waiterName: string;
  isActive: boolean;
  outstandingBalance: number;
  totalDebits: number;
  totalCredits: number;
  overallOutstandingBalance: number;
  bakeryDebits: number;
  bakeryCredits: number;
  bakeryOutstanding: number;
  drinksDebits: number;
  drinksCredits: number;
  drinksOutstanding: number;
  entryCount: number;
  lastEntryAt: string | null;
  periodDebits: number;
  periodCredits: number;
  paymentsReceived: number;
  periodEntryCount: number;
}

export interface WaitersReportPayload {
  summary: WaitersSummary;
  rows: WaitersRow[];
  pagination: PaginationDto;
}

export interface WaitersReportResponse extends WaitersReportPayload {
  meta: ReportMeta & { range: ReportDateRange };
}

export interface WaiterTransactionsSummary {
  totalEntries: number;
  totalDebits: number;
  totalCredits: number;
  netChange: number;
  paymentsReceived: number;
}

export interface WaiterTransactionRow {
  id: string;
  waiterId: string;
  waiterName: string;
  entryType: string;
  direction: 'debit' | 'credit';
  amount: number;
  currency: string;
  department: 'bakery' | 'drinks';
  orderId: string | null;
  orderNumber: string | null;
  fulfillmentId: string | null;
  issueId: string | null;
  relatedEntryId: string | null;
  referenceNote: string | null;
  sourceType: string;
  sourceReference: string | null;
  recordedById: string;
  recordedByName: string;
  createdAt: string;
}

export interface WaiterTransactionsReportPayload {
  summary: WaiterTransactionsSummary;
  rows: WaiterTransactionRow[];
  pagination: PaginationDto;
}

export interface WaiterTransactionsReportResponse
  extends WaiterTransactionsReportPayload {
  meta: ReportMeta & { range: ReportDateRange };
}

export interface InventoryLevelsSummary {
  totalItems: number;
  ingredientCount: number;
  productCount: number;
  lowStockCount: number;
  outOfStockCount: number;
  inStockCount: number;
  totalIngredientValueEtb: number;
  ingredientsWithoutCostCount: number;
}

export interface InventoryLevelRow {
  itemId: string;
  itemType: 'ingredient' | 'product';
  name: string;
  departmentScope: string | null;
  department: 'bakery' | 'drinks' | null;
  categoryId: string | null;
  categoryName: string | null;
  unitOfMeasure: string;
  quantityOnHand: number;
  lowStockThreshold: number;
  isLowStock: boolean;
  isOutOfStock: boolean;
  unitCostEtb: number | null;
  costSource: 'average' | 'latest' | 'none';
  valuationEtb: number | null;
}

export interface InventoryLevelsReportPayload {
  summary: InventoryLevelsSummary;
  rows: InventoryLevelRow[];
  pagination: PaginationDto;
}

export interface InventoryLevelsReportResponse extends InventoryLevelsReportPayload {
  meta: ReportMeta;
}

export interface InventoryMovementsSummary {
  totalMovements: number;
  totalCostEtb: number;
  movementsWithoutCostCount: number;
}

export interface InventoryMovementTypeRow {
  movementType: string;
  movementCount: number;
  totalCostEtb: number;
}

export interface InventoryMovementItemRow {
  itemType: 'ingredient' | 'product';
  itemId: string;
  itemName: string;
  unitOfMeasure: string;
  movementCount: number;
  quantityIn: number;
  quantityOut: number;
  netQuantity: number;
  totalCostEtb: number;
}

export interface InventoryMovementRow {
  id: string;
  itemType: 'ingredient' | 'product';
  itemId: string;
  ingredientId: string | null;
  productId: string | null;
  itemName: string;
  unitOfMeasure: string;
  departmentScope: string | null;
  movementType: string;
  quantityDelta: number;
  balanceAfter: number;
  previousBalance: number;
  inputQuantity: number;
  inputUnit: string;
  unitCostEtb: number | null;
  totalCostEtb: number | null;
  referenceType: string | null;
  referenceId: string | null;
  reason: string | null;
  recordedById: string;
  recordedByName: string;
  relatedMovementId: string | null;
  createdAt: string;
}

export interface InventoryMovementsReportPayload {
  summary: InventoryMovementsSummary;
  byType: InventoryMovementTypeRow[];
  items: InventoryMovementItemRow[];
  rows: InventoryMovementRow[];
  pagination: PaginationDto;
}

export interface InventoryMovementsReportResponse
  extends InventoryMovementsReportPayload {
  meta: ReportMeta & { range: ReportDateRange };
}

export interface InventoryReceiptsSummary {
  totalReceipts: number;
  totalCostEtb: number;
  receiptsWithoutCostCount: number;
  distinctIngredients: number;
  partialDeliveries: number;
}

export interface InventoryReceiptRow {
  id: string;
  ingredientId: string;
  ingredientName: string;
  departmentScope: string;
  quantityReceived: number;
  unitOfMeasure: string;
  baseQuantity: number;
  ingredientUnit: string;
  supplierName: string | null;
  totalCostEtb: number | null;
  unitCostEtb: number | null;
  receivedAt: string;
  deliveryReference: string | null;
  isPartialDelivery: boolean;
  notes: string | null;
  receivedById: string;
  receivedByName: string;
  createdAt: string;
}

export interface InventoryReceiptsReportPayload {
  summary: InventoryReceiptsSummary;
  rows: InventoryReceiptRow[];
  pagination: PaginationDto;
}

export interface InventoryReceiptsReportResponse
  extends InventoryReceiptsReportPayload {
  meta: ReportMeta & { range: ReportDateRange };
}

export interface ProductionSummary {
  totalBatches: number;
  completedBatches: number;
  inProgressBatches: number;
  draftBatches: number;
  cancelledBatches: number;
  plannedQuantity: number;
  actualQuantity: number;
  wastageQuantity: number;
  netFinishedQuantity: number;
}

export interface ProductionProductRow {
  productId: string;
  productName: string;
  batchCount: number;
  actualQuantity: number;
  wastageQuantity: number;
  netFinishedQuantity: number;
  lastCompletedAt: string | null;
}

export interface ProductionIngredientRow {
  ingredientId: string;
  ingredientName: string;
  unitOfMeasure: string;
  quantityUsed: number;
  batchCount: number;
}

export interface ProductionAvailabilityRow {
  productId: string;
  productName: string;
  categoryName: string;
  unitOfMeasure: string;
  quantityOnHand: number;
  lowStockThreshold: number;
  isLowStock: boolean;
  isOutOfStock: boolean;
}

export interface ProductionRow {
  id: string;
  batchCode: string;
  productId: string;
  productName: string;
  productUnit: string;
  bakerId: string;
  bakerName: string;
  status: string;
  plannedQuantity: number;
  actualQuantity: number;
  wastageQuantity: number;
  netFinishedQuantity: number;
  producedAt: string;
  startedAt: string | null;
  completedAt: string | null;
  completedById: string | null;
  completedByName: string | null;
  recipeVersionId: string | null;
  notes: string | null;
  createdAt: string;
  updatedAt: string;
}

export interface ProductionReportPayload {
  summary: ProductionSummary;
  products: ProductionProductRow[];
  ingredients: ProductionIngredientRow[];
  availability: ProductionAvailabilityRow[];
  rows: ProductionRow[];
  pagination: PaginationDto;
}

export interface ProductionReportResponse extends ProductionReportPayload {
  meta: ReportMeta & { range: ReportDateRange };
}

export interface ActivitySummary {
  totalEvents: number;
  distinctActors: number;
}

export interface ActivityActionRow {
  action: string;
  eventCount: number;
  lastEventAt: string;
}

export interface ActivityActorRow {
  actorId: string;
  actorName: string;
  actorRole: string;
  eventCount: number;
  lastEventAt: string;
}

export interface ActivityRow {
  id: string;
  actorId: string;
  actorName: string;
  actorRole: string;
  action: string;
  entityType: string;
  entityId: string | null;
  metadata: Record<string, unknown>;
  createdAt: string;
}

export interface ActivityReportPayload {
  summary: ActivitySummary;
  actions: ActivityActionRow[];
  actors: ActivityActorRow[];
  rows: ActivityRow[];
  pagination: PaginationDto;
}

export interface ActivityReportResponse extends ActivityReportPayload {
  meta: ReportMeta & { range: ReportDateRange };
}

export interface OverviewResponse {
  meta: ReportMeta & { range: ReportDateRange };
  sales: Pick<SalesReportPayload, 'summary' | 'series' | 'departments' | 'products'>;
  orders: Pick<
    OrdersReportPayload,
    'summary' | 'statusDistribution' | 'departments' | 'waiters'
  > & { recent: OrdersRow[] };
  waiters: Pick<WaitersReportPayload, 'summary'> & { top: WaitersRow[] };
  inventoryLevels: Pick<
    InventoryLevelsReportPayload,
    'summary'
  > & { attention: InventoryLevelRow[] };
  production: Pick<ProductionReportPayload, 'summary' | 'products'> & {
    availability: ProductionAvailabilityRow[];
  };
  activity: Pick<ActivityReportPayload, 'summary' | 'rows'>;
}

export type ReportResponse =
  | SalesReportResponse
  | OrdersReportResponse
  | ProductsReportResponse
  | WaitersReportResponse
  | WaiterTransactionsReportResponse
  | InventoryLevelsReportResponse
  | InventoryMovementsReportResponse
  | InventoryReceiptsReportResponse
  | ProductionReportResponse
  | ActivityReportResponse;

export interface ExportableReport<T = unknown> {
  report: ReportKey;
  title: string;
  meta: ReportMeta & { range?: ReportDateRange };
  filters: Record<string, string | number | boolean | null | undefined>;
  summary: { label: string; value: string }[];
  columns: string[];
  rows: unknown[][];
  notes: string[];
  truncated: boolean;
  totalRows: number;
  exportRowCount: number;
  filenameBase: string;
  t?: T;
}
