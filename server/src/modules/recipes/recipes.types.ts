import { firstRow, toNumber } from '../inventory/inventory.types';

export type RecipeVersionStatus = 'draft' | 'active' | 'archived';

export interface RecipeItemDto {
  id: string;
  ingredientId: string;
  ingredientName: string;
  unitOfMeasure: string;
  quantity: number;
}

export interface RecipeVersionDto {
  id: string;
  recipeId: string;
  versionNumber: number;
  status: RecipeVersionStatus;
  notes: string | null;
  createdByName: string | null;
  createdAt: string;
  activatedAt: string | null;
  items: RecipeItemDto[];
}

export interface RecipeDto {
  id: string;
  productId: string;
  productName: string;
  name: string;
  isActive: boolean;
  activeVersion: RecipeVersionDto | null;
  createdAt: string;
  updatedAt: string;
}

interface RecipeProductCategoryRow {
  name: string;
  department: string;
}

interface RecipeProductRow {
  id: string;
  name: string;
  unit_of_measure: string;
  category?: RecipeProductCategoryRow | RecipeProductCategoryRow[] | null;
}

export interface RecipeRow {
  id: string;
  product_id: string;
  name: string;
  is_active: boolean;
  created_by: string;
  created_at: string;
  updated_at: string;
  product?: RecipeProductRow | RecipeProductRow[] | null;
}

interface RecipeVersionUserRow {
  full_name: string;
}

interface RecipeIngredientRow {
  name: string;
  unit_of_measure: string;
}

export interface RecipeItemRow {
  id: string;
  ingredient_id: string;
  quantity: number | string;
  ingredient?: RecipeIngredientRow | RecipeIngredientRow[] | null;
}

export interface RecipeVersionRow {
  id: string;
  recipe_id: string;
  version_number: number;
  status: RecipeVersionStatus;
  notes: string | null;
  created_by: string;
  created_at: string;
  updated_at: string;
  activated_at: string | null;
  created_by_user?: RecipeVersionUserRow | RecipeVersionUserRow[] | null;
  recipe_items?: RecipeItemRow[] | null;
}

export const RECIPE_COLUMNS =
  'id, product_id, name, is_active, created_by, created_at, updated_at, product:products(id, name, unit_of_measure, category:categories(name, department))';

export const RECIPE_VERSION_COLUMNS =
  'id, recipe_id, version_number, status, notes, created_by, created_at, updated_at, activated_at, created_by_user:users!recipe_versions_created_by_fkey(full_name), recipe_items(id, ingredient_id, quantity, ingredient:ingredients(name, unit_of_measure))';

export function mapRecipeItemRow(row: RecipeItemRow): RecipeItemDto {
  const ingredient = firstRow(row.ingredient);
  return {
    id: row.id,
    ingredientId: row.ingredient_id,
    ingredientName: ingredient?.name ?? 'Unknown ingredient',
    unitOfMeasure: ingredient?.unit_of_measure ?? 'unit',
    quantity: toNumber(row.quantity),
  };
}

export function mapRecipeVersionRow(row: RecipeVersionRow): RecipeVersionDto {
  const creator = firstRow(row.created_by_user);
  const items = (row.recipe_items ?? [])
    .map(mapRecipeItemRow)
    .sort((a, b) => a.ingredientName.localeCompare(b.ingredientName));

  return {
    id: row.id,
    recipeId: row.recipe_id,
    versionNumber: row.version_number,
    status: row.status,
    notes: row.notes,
    createdByName: creator?.full_name ?? null,
    createdAt: row.created_at,
    activatedAt: row.activated_at,
    items,
  };
}

export function mapRecipeRow(
  row: RecipeRow,
  activeVersion: RecipeVersionRow | null,
): RecipeDto {
  const product = firstRow(row.product);

  return {
    id: row.id,
    productId: row.product_id,
    productName: product?.name ?? 'Unknown product',
    name: row.name,
    isActive: row.is_active,
    activeVersion: activeVersion ? mapRecipeVersionRow(activeVersion) : null,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}
