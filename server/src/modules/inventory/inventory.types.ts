export type IngredientScope = 'bakery' | 'drinks' | 'shared';

export type StockMovementType =
  | 'purchase_in'
  | 'production_in'
  | 'ingredient_consume'
  | 'sale_issue'
  | 'wastage'
  | 'adjustment'
  | 'reversal';

export interface CategoryDto {
  id: string;
  name: string;
  departmentScope: IngredientScope;
  description: string | null;
  sortOrder: number;
  isActive: boolean;
  itemCount: number;
  createdAt: string;
  updatedAt: string;
}

export interface IngredientDto {
  id: string;
  name: string;
  departmentScope: IngredientScope;
  categoryId: string | null;
  categoryName: string | null;
  unitOfMeasure: string;
  lowStockThreshold: number;
  isActive: boolean;
  quantityOnHand: number;
  isLowStock: boolean;
  latestUnitCostEtb: number | null;
  averageUnitCostEtb: number | null;
  stockValueEtb: number | null;
  createdAt: string;
  updatedAt: string;
}

export interface StockMovementDto {
  id: string;
  itemType: 'ingredient' | 'product';
  itemId: string;
  itemName: string;
  unitOfMeasure: string | null;
  movementType: StockMovementType;
  quantityDelta: number;
  previousBalance: number;
  balanceAfter: number;
  inputQuantity: number;
  inputUnit: string | null;
  unitCostEtb: number | null;
  totalCostEtb: number | null;
  referenceType: string | null;
  referenceId: string | null;
  relatedMovementId: string | null;
  reason: string | null;
  recordedByName: string | null;
  isReversible: boolean;
  createdAt: string;
}

export interface StockReceiptDto {
  id: string;
  ingredientId: string;
  ingredientName: string;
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
  receivedByName: string | null;
  createdAt: string;
}

export interface LowStockAlertDto {
  id: string;
  itemType: 'ingredient' | 'product';
  itemId: string;
  itemName: string;
  unitOfMeasure: string | null;
  status: 'active' | 'resolved';
  currentQuantity: number;
  thresholdQuantity: number;
  triggeredAt: string;
  resolvedAt: string | null;
  updatedAt: string;
}

export interface StockValuationItemDto {
  itemType: 'ingredient';
  itemId: string;
  name: string;
  unitOfMeasure: string;
  quantityOnHand: number;
  unitCostEtb: number | null;
  valueEtb: number | null;
  costSource: 'average' | 'latest' | 'none';
}

export interface StockValuationDto {
  totalItems: number;
  itemsWithCost: number;
  itemsMissingCost: number;
  totalValueEtb: number;
  items: StockValuationItemDto[];
}

export interface InventorySummaryDto {
  totalIngredients: number;
  activeIngredients: number;
  totalFinishedProducts: number;
  lowStockIngredients: number;
  lowStockProducts: number;
  activeAlerts: number;
  totalCategories: number;
  totalValuationEtb: number;
  recentMovements: StockMovementDto[];
}

export interface StockOperationResultDto {
  movementId: string | null;
  targetType: 'ingredient' | 'product';
  targetId: string;
  quantityOnHand: number;
  changed: boolean;
  replayed: boolean;
}

export interface ReceiptOperationResultDto {
  receipt: StockReceiptDto;
  ingredient: IngredientDto;
  replayed: boolean;
}

export interface ReversalOperationResultDto {
  movementId: string;
  reversedMovementId: string;
  targetType: 'ingredient' | 'product';
  targetId: string;
  quantityOnHand: number;
  replayed: boolean;
}

export interface ProductStockDto {
  productId: string;
  name: string;
  categoryName: string | null;
  unitOfMeasure: string;
  quantityOnHand: number;
  lowStockThreshold: number;
  isLowStock: boolean;
  isActive: boolean;
  updatedAt: string | null;
}

interface IngredientStockRow {
  quantity_on_hand: number | string;
  updated_at: string;
}

interface InventoryCategoryRowInner {
  id: string;
  name: string;
}

export interface IngredientRow {
  id: string;
  name: string;
  department_scope: IngredientScope;
  category_id: string | null;
  unit_of_measure: string;
  low_stock_threshold: number | string;
  latest_unit_cost_etb: number | string | null;
  average_unit_cost_etb: number | string | null;
  is_active: boolean;
  created_by: string;
  created_at: string;
  updated_at: string;
  category?: InventoryCategoryRowInner | InventoryCategoryRowInner[] | null;
  ingredient_stock?: IngredientStockRow | IngredientStockRow[] | null;
}

export interface InventoryCategoryRow {
  id: string;
  name: string;
  department_scope: IngredientScope;
  description: string | null;
  sort_order: number | string;
  is_active: boolean;
  created_by: string;
  created_at: string;
  updated_at: string;
}

interface StockMovementUserRow {
  full_name: string;
}

interface StockMovementIngredientRow {
  name: string;
  unit_of_measure: string;
}

interface StockMovementProductRow {
  name: string;
  unit_of_measure: string;
}

export interface StockMovementRow {
  id: string;
  product_id: string | null;
  ingredient_id: string | null;
  movement_type: StockMovementType;
  quantity_delta: number | string;
  previous_balance: number | string | null;
  balance_after: number | string;
  unit_of_measure: string | null;
  input_quantity: number | string | null;
  input_unit: string | null;
  unit_cost_etb: number | string | null;
  total_cost_etb: number | string | null;
  reference_type: string | null;
  reference_id: string | null;
  related_movement_id: string | null;
  reason: string | null;
  recorded_by: string;
  created_at: string;
  recorded_by_user?: StockMovementUserRow | StockMovementUserRow[] | null;
  ingredient?: StockMovementIngredientRow | StockMovementIngredientRow[] | null;
  product?: StockMovementProductRow | StockMovementProductRow[] | null;
}

interface StockReceiptIngredientRow {
  name: string;
  unit_of_measure: string;
}

interface StockReceiptUserRow {
  full_name: string;
}

export interface StockReceiptRow {
  id: string;
  ingredient_id: string;
  quantity_received: number | string;
  unit_of_measure: string;
  base_quantity: number | string;
  ingredient_unit: string;
  supplier_name: string | null;
  total_cost_etb: number | string | null;
  unit_cost_etb: number | string | null;
  received_at: string;
  delivery_reference: string | null;
  is_partial_delivery: boolean;
  notes: string | null;
  received_by: string;
  created_at: string;
  ingredient?: StockReceiptIngredientRow | StockReceiptIngredientRow[] | null;
  received_by_user?: StockReceiptUserRow | StockReceiptUserRow[] | null;
}

interface LowStockIngredientRow {
  name: string;
  unit_of_measure: string;
  department_scope: IngredientScope;
}

interface LowStockProductRow {
  name: string;
  unit_of_measure: string;
}

export interface LowStockAlertRow {
  id: string;
  item_type: 'ingredient' | 'product';
  ingredient_id: string | null;
  product_id: string | null;
  status: 'active' | 'resolved';
  current_quantity: number | string;
  threshold_quantity: number | string;
  triggered_at: string;
  resolved_at: string | null;
  updated_at: string;
  ingredient?: LowStockIngredientRow | LowStockIngredientRow[] | null;
  product?: LowStockProductRow | LowStockProductRow[] | null;
}

interface ProductStockRowInner {
  quantity_on_hand: number | string;
  updated_at: string;
}

interface ProductCategoryRow {
  name: string;
}

export interface ProductStockRow {
  id: string;
  name: string;
  unit_of_measure: string;
  low_stock_threshold: number | string;
  is_active: boolean;
  category?: ProductCategoryRow | ProductCategoryRow[] | null;
  product_stock?: ProductStockRowInner | ProductStockRowInner[] | null;
}

export const INGREDIENT_COLUMNS =
  'id, name, department_scope, category_id, unit_of_measure, low_stock_threshold, latest_unit_cost_etb, average_unit_cost_etb, is_active, created_by, created_at, updated_at, category:inventory_categories(id, name), ingredient_stock(quantity_on_hand, updated_at)';

export const INVENTORY_CATEGORY_COLUMNS =
  'id, name, department_scope, description, sort_order, is_active, created_by, created_at, updated_at';

export const STOCK_MOVEMENT_COLUMNS =
  'id, product_id, ingredient_id, movement_type, quantity_delta, previous_balance, balance_after, unit_of_measure, input_quantity, input_unit, unit_cost_etb, total_cost_etb, reference_type, reference_id, related_movement_id, reason, recorded_by, created_at, recorded_by_user:users!stock_movements_recorded_by_fkey(full_name), ingredient:ingredients(name, unit_of_measure), product:products(name, unit_of_measure)';

export const STOCK_RECEIPT_COLUMNS =
  'id, ingredient_id, quantity_received, unit_of_measure, base_quantity, ingredient_unit, supplier_name, total_cost_etb, unit_cost_etb, received_at, delivery_reference, is_partial_delivery, notes, received_by, created_at, ingredient:ingredients(name, unit_of_measure), received_by_user:users!stock_receipts_received_by_fkey(full_name)';

export const LOW_STOCK_ALERT_COLUMNS =
  'id, item_type, ingredient_id, product_id, status, current_quantity, threshold_quantity, triggered_at, resolved_at, updated_at, ingredient:ingredients(name, unit_of_measure, department_scope), product:products(name, unit_of_measure)';

export const PRODUCT_STOCK_COLUMNS =
  'id, name, unit_of_measure, low_stock_threshold, is_active, category:categories(name), product_stock(quantity_on_hand, updated_at)';

const REVERSIBLE_MOVEMENT_TYPES: readonly StockMovementType[] = [
  'purchase_in',
  'wastage',
  'adjustment',
];

export function firstRow<T>(value: T | T[] | null | undefined): T | null {
  if (Array.isArray(value)) {
    return value.length > 0 ? value[0] : null;
  }
  return value ?? null;
}

export function toNumber(value: number | string | null | undefined): number {
  if (value === null || value === undefined) {
    return 0;
  }
  const parsed = typeof value === 'number' ? value : Number(value);
  return Number.isFinite(parsed) ? parsed : 0;
}

export function toNullableNumber(
  value: number | string | null | undefined,
): number | null {
  if (value === null || value === undefined) {
    return null;
  }
  const parsed = typeof value === 'number' ? value : Number(value);
  return Number.isFinite(parsed) ? parsed : null;
}

function roundMoney(value: number): number {
  return Math.round((value + Number.EPSILON) * 100) / 100;
}

export function mapCategoryRow(
  row: InventoryCategoryRow,
  itemCount = 0,
): CategoryDto {
  return {
    id: row.id,
    name: row.name,
    departmentScope: row.department_scope,
    description: row.description,
    sortOrder: toNumber(row.sort_order),
    isActive: row.is_active,
    itemCount,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

export function mapIngredientRow(row: IngredientRow): IngredientDto {
  const stock = firstRow(row.ingredient_stock);
  const category = firstRow(row.category);
  const quantityOnHand = toNumber(stock?.quantity_on_hand);
  const threshold = toNumber(row.low_stock_threshold);
  const latestCost = toNullableNumber(row.latest_unit_cost_etb);
  const averageCost = toNullableNumber(row.average_unit_cost_etb);
  const costForValue = averageCost ?? latestCost;

  return {
    id: row.id,
    name: row.name,
    departmentScope: row.department_scope,
    categoryId: row.category_id,
    categoryName: category?.name ?? null,
    unitOfMeasure: row.unit_of_measure,
    lowStockThreshold: threshold,
    isActive: row.is_active,
    quantityOnHand,
    isLowStock: threshold > 0 && quantityOnHand <= threshold,
    latestUnitCostEtb: latestCost,
    averageUnitCostEtb: averageCost,
    stockValueEtb:
      costForValue === null ? null : roundMoney(quantityOnHand * costForValue),
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

export function mapStockMovementRow(row: StockMovementRow): StockMovementDto {
  const actor = firstRow(row.recorded_by_user);
  const ingredient = firstRow(row.ingredient);
  const product = firstRow(row.product);
  const item = row.ingredient_id ? ingredient : product;
  const quantityDelta = toNumber(row.quantity_delta);
  const balanceAfter = toNumber(row.balance_after);

  return {
    id: row.id,
    itemType: row.ingredient_id ? 'ingredient' : 'product',
    itemId: (row.ingredient_id ?? row.product_id) as string,
    itemName: item?.name ?? 'Unknown item',
    unitOfMeasure: row.unit_of_measure ?? item?.unit_of_measure ?? null,
    movementType: row.movement_type,
    quantityDelta,
    previousBalance:
      toNullableNumber(row.previous_balance) ??
      Math.round((balanceAfter - quantityDelta + Number.EPSILON) * 1000) / 1000,
    balanceAfter,
    inputQuantity: toNullableNumber(row.input_quantity) ?? quantityDelta,
    inputUnit: row.input_unit ?? row.unit_of_measure ?? item?.unit_of_measure ?? null,
    unitCostEtb: toNullableNumber(row.unit_cost_etb),
    totalCostEtb: toNullableNumber(row.total_cost_etb),
    referenceType: row.reference_type,
    referenceId: row.reference_id,
    relatedMovementId: row.related_movement_id,
    reason: row.reason,
    recordedByName: actor?.full_name ?? null,
    isReversible: REVERSIBLE_MOVEMENT_TYPES.includes(row.movement_type),
    createdAt: row.created_at,
  };
}

export function mapStockReceiptRow(row: StockReceiptRow): StockReceiptDto {
  const ingredient = firstRow(row.ingredient);
  const actor = firstRow(row.received_by_user);

  return {
    id: row.id,
    ingredientId: row.ingredient_id,
    ingredientName: ingredient?.name ?? 'Unknown ingredient',
    quantityReceived: toNumber(row.quantity_received),
    unitOfMeasure: row.unit_of_measure,
    baseQuantity: toNumber(row.base_quantity),
    ingredientUnit: row.ingredient_unit,
    supplierName: row.supplier_name,
    totalCostEtb: toNullableNumber(row.total_cost_etb),
    unitCostEtb: toNullableNumber(row.unit_cost_etb),
    receivedAt: row.received_at,
    deliveryReference: row.delivery_reference,
    isPartialDelivery: row.is_partial_delivery,
    notes: row.notes,
    receivedByName: actor?.full_name ?? null,
    createdAt: row.created_at,
  };
}

export function mapLowStockAlertRow(row: LowStockAlertRow): LowStockAlertDto {
  const ingredient = firstRow(row.ingredient);
  const product = firstRow(row.product);
  const item = row.item_type === 'ingredient' ? ingredient : product;
  const itemId = (row.ingredient_id ?? row.product_id) as string;

  return {
    id: row.id,
    itemType: row.item_type,
    itemId,
    itemName: item?.name ?? 'Unknown item',
    unitOfMeasure: item?.unit_of_measure ?? null,
    status: row.status,
    currentQuantity: toNumber(row.current_quantity),
    thresholdQuantity: toNumber(row.threshold_quantity),
    triggeredAt: row.triggered_at,
    resolvedAt: row.resolved_at,
    updatedAt: row.updated_at,
  };
}

export function mapProductStockRow(row: ProductStockRow): ProductStockDto {
  const stock = firstRow(row.product_stock);
  const category = firstRow(row.category);
  const quantityOnHand = toNumber(stock?.quantity_on_hand);
  const threshold = toNumber(row.low_stock_threshold);

  return {
    productId: row.id,
    name: row.name,
    categoryName: category?.name ?? null,
    unitOfMeasure: row.unit_of_measure,
    quantityOnHand,
    lowStockThreshold: threshold,
    isLowStock: threshold > 0 && quantityOnHand <= threshold,
    isActive: row.is_active,
    updatedAt: stock?.updated_at ?? null,
  };
}
