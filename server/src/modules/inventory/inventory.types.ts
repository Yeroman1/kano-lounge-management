export type IngredientScope = 'bakery' | 'drinks' | 'shared';

export type StockMovementType =
  | 'purchase_in'
  | 'production_in'
  | 'ingredient_consume'
  | 'sale_issue'
  | 'wastage'
  | 'adjustment';

export interface IngredientDto {
  id: string;
  name: string;
  departmentScope: IngredientScope;
  unitOfMeasure: string;
  lowStockThreshold: number;
  isActive: boolean;
  quantityOnHand: number;
  isLowStock: boolean;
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
  balanceAfter: number;
  referenceType: string | null;
  referenceId: string | null;
  reason: string | null;
  recordedByName: string | null;
  createdAt: string;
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

export interface IngredientRow {
  id: string;
  name: string;
  department_scope: IngredientScope;
  unit_of_measure: string;
  low_stock_threshold: number | string;
  is_active: boolean;
  created_by: string;
  created_at: string;
  updated_at: string;
  ingredient_stock?: IngredientStockRow | IngredientStockRow[] | null;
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
  balance_after: number | string;
  reference_type: string | null;
  reference_id: string | null;
  reason: string | null;
  recorded_by: string;
  created_at: string;
  recorded_by_user?: StockMovementUserRow | StockMovementUserRow[] | null;
  ingredient?: StockMovementIngredientRow | StockMovementIngredientRow[] | null;
  product?: StockMovementProductRow | StockMovementProductRow[] | null;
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
  'id, name, department_scope, unit_of_measure, low_stock_threshold, is_active, created_by, created_at, updated_at, ingredient_stock(quantity_on_hand, updated_at)';

export const STOCK_MOVEMENT_COLUMNS =
  'id, product_id, ingredient_id, movement_type, quantity_delta, balance_after, reference_type, reference_id, reason, recorded_by, created_at, recorded_by_user:users!stock_movements_recorded_by_fkey(full_name), ingredient:ingredients(name, unit_of_measure), product:products(name, unit_of_measure)';

export const PRODUCT_STOCK_COLUMNS =
  'id, name, unit_of_measure, low_stock_threshold, is_active, category:categories(name), product_stock(quantity_on_hand, updated_at)';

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

export function mapIngredientRow(row: IngredientRow): IngredientDto {
  const stock = firstRow(row.ingredient_stock);
  const quantityOnHand = toNumber(stock?.quantity_on_hand);
  const threshold = toNumber(row.low_stock_threshold);

  return {
    id: row.id,
    name: row.name,
    departmentScope: row.department_scope,
    unitOfMeasure: row.unit_of_measure,
    lowStockThreshold: threshold,
    isActive: row.is_active,
    quantityOnHand,
    isLowStock: threshold > 0 && quantityOnHand <= threshold,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

export function mapStockMovementRow(row: StockMovementRow): StockMovementDto {
  const actor = firstRow(row.recorded_by_user);
  const ingredient = firstRow(row.ingredient);
  const product = firstRow(row.product);
  const item = row.ingredient_id ? ingredient : product;

  return {
    id: row.id,
    itemType: row.ingredient_id ? 'ingredient' : 'product',
    itemId: (row.ingredient_id ?? row.product_id) as string,
    itemName: item?.name ?? 'Unknown item',
    unitOfMeasure: item?.unit_of_measure ?? null,
    movementType: row.movement_type,
    quantityDelta: toNumber(row.quantity_delta),
    balanceAfter: toNumber(row.balance_after),
    referenceType: row.reference_type,
    referenceId: row.reference_id,
    reason: row.reason,
    recordedByName: actor?.full_name ?? null,
    createdAt: row.created_at,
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
