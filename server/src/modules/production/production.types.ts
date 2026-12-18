import { firstRow, toNumber } from '../inventory/inventory.types';

export type ProductionBatchStatus =
  | 'draft'
  | 'in_progress'
  | 'completed'
  | 'cancelled';

export interface BatchConsumptionDto {
  id: string;
  ingredientId: string;
  ingredientName: string;
  unitOfMeasure: string;
  quantityUsed: number;
}

export interface ProductionBatchDto {
  id: string;
  batchCode: string;
  productId: string;
  productName: string;
  productUnitOfMeasure: string;
  bakerId: string;
  bakerName: string | null;
  plannedQuantity: number;
  actualQuantity: number;
  wastageQuantity: number;
  status: ProductionBatchStatus;
  notes: string | null;
  producedAt: string;
  startedAt: string | null;
  completedAt: string | null;
  completedByName: string | null;
  recipeVersionId: string | null;
  consumptions: BatchConsumptionDto[];
  createdAt: string;
  updatedAt: string;
}

interface ProductionProductCategoryRow {
  name: string;
  department: string;
}

interface ProductionProductRow {
  id: string;
  name: string;
  unit_of_measure: string;
  category?: ProductionProductCategoryRow | ProductionProductCategoryRow[] | null;
}

interface ProductionUserRow {
  id: string;
  full_name: string;
}

interface ProductionIngredientRow {
  name: string;
  unit_of_measure: string;
}

interface ProductionConsumptionRow {
  id: string;
  ingredient_id: string;
  quantity_used: number | string;
  ingredient?: ProductionIngredientRow | ProductionIngredientRow[] | null;
}

export interface ProductionBatchRow {
  id: string;
  batch_code: string;
  product_id: string;
  baker_id: string;
  planned_quantity: number | string;
  actual_quantity: number | string;
  wastage_quantity: number | string;
  status: ProductionBatchStatus;
  notes: string | null;
  produced_at: string;
  started_at: string | null;
  completed_at: string | null;
  completed_by: string | null;
  recipe_version_id: string | null;
  product_name_snapshot: string | null;
  product_unit_snapshot: string | null;
  created_at: string;
  updated_at: string;
  product?: ProductionProductRow | ProductionProductRow[] | null;
  baker?: ProductionUserRow | ProductionUserRow[] | null;
  completed_by_user?: ProductionUserRow | ProductionUserRow[] | null;
  consumptions?: ProductionConsumptionRow[] | null;
}

export const PRODUCTION_BATCH_COLUMNS =
  'id, batch_code, product_id, baker_id, planned_quantity, actual_quantity, wastage_quantity, status, notes, produced_at, started_at, completed_at, completed_by, recipe_version_id, product_name_snapshot, product_unit_snapshot, created_at, updated_at, product:products(id, name, unit_of_measure, category:categories(name, department)), baker:users!production_batches_baker_id_fkey(id, full_name), completed_by_user:users!production_batches_completed_by_fkey(id, full_name), consumptions:production_consumptions(id, ingredient_id, quantity_used, ingredient:ingredients(name, unit_of_measure))';

export function mapBatchConsumptionRow(
  row: ProductionConsumptionRow,
): BatchConsumptionDto {
  const ingredient = firstRow(row.ingredient);
  return {
    id: row.id,
    ingredientId: row.ingredient_id,
    ingredientName: ingredient?.name ?? 'Unknown ingredient',
    unitOfMeasure: ingredient?.unit_of_measure ?? 'unit',
    quantityUsed: toNumber(row.quantity_used),
  };
}

export function mapProductionBatchRow(
  row: ProductionBatchRow,
): ProductionBatchDto {
  const product = firstRow(row.product);
  const baker = firstRow(row.baker);
  const completedBy = firstRow(row.completed_by_user);

  return {
    id: row.id,
    batchCode: row.batch_code,
    productId: row.product_id,
    productName:
      row.product_name_snapshot ?? product?.name ?? 'Unknown product',
    productUnitOfMeasure:
      row.product_unit_snapshot ?? product?.unit_of_measure ?? 'unit',
    bakerId: row.baker_id,
    bakerName: baker?.full_name ?? null,
    plannedQuantity: toNumber(row.planned_quantity),
    actualQuantity: toNumber(row.actual_quantity),
    wastageQuantity: toNumber(row.wastage_quantity),
    status: row.status,
    notes: row.notes,
    producedAt: row.produced_at,
    startedAt: row.started_at,
    completedAt: row.completed_at,
    completedByName: completedBy?.full_name ?? null,
    recipeVersionId: row.recipe_version_id,
    consumptions: (row.consumptions ?? [])
      .map(mapBatchConsumptionRow)
      .sort((a, b) => a.ingredientName.localeCompare(b.ingredientName)),
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}
