import { env } from '../../config/env';
import { getSupabaseAdminClient } from '../../config/supabase';

export type Department = 'bakery' | 'drinks';

export interface CategoryDto {
  id: string;
  name: string;
  description: string | null;
  department: Department;
  sortOrder: number;
  isActive: boolean;
  productCount?: number;
  createdAt: string;
  updatedAt: string;
}

export interface ProductCategoryDto {
  id: string;
  name: string;
  department: Department;
  isActive: boolean;
}

export interface ProductDto {
  id: string;
  name: string;
  description: string | null;
  sku: string | null;
  unitPrice: number;
  currency: 'ETB';
  unitOfMeasure: string;
  trackFinishedStock: boolean;
  lowStockThreshold: number;
  isActive: boolean;
  isAvailable: boolean;
  imageUrl: string | null;
  category: ProductCategoryDto | null;
  createdAt: string;
  updatedAt: string;
}

export interface PaginationDto {
  page: number;
  pageSize: number;
  total: number;
  totalPages: number;
}

export interface ListProductsResult {
  products: ProductDto[];
  pagination: PaginationDto;
}

export interface ProductCategoryRow {
  id: string;
  name: string;
  department: Department;
  is_active: boolean;
}

export interface ProductRow {
  id: string;
  name: string;
  description: string | null;
  sku: string | null;
  unit_price: number | string;
  currency: 'ETB';
  unit_of_measure: string;
  track_finished_stock: boolean;
  low_stock_threshold: number | string;
  is_active: boolean;
  is_available: boolean;
  image_path: string | null;
  category?: ProductCategoryRow | ProductCategoryRow[] | null;
  created_at: string;
  updated_at: string;
}

export interface CategoryRow {
  id: string;
  name: string;
  description: string | null;
  department: Department;
  sort_order: number;
  is_active: boolean;
  created_at: string;
  updated_at: string;
  products?: Array<{ count: number }>;
}

export const PRODUCT_COLUMNS =
  'id, name, description, sku, unit_price, currency, unit_of_measure, track_finished_stock, low_stock_threshold, is_active, is_available, image_path, created_at, updated_at, category:categories(id, name, department, is_active)';

export const CATEGORY_COLUMNS =
  'id, name, description, department, sort_order, is_active, created_at, updated_at';

function normalizeCategory(
  category: ProductRow['category'],
): ProductCategoryDto | null {
  const value = Array.isArray(category) ? category[0] : category;
  if (!value) {
    return null;
  }

  return {
    id: value.id,
    name: value.name,
    department: value.department,
    isActive: value.is_active,
  };
}

export function publicImageUrl(imagePath: string | null): string | null {
  if (!imagePath) {
    return null;
  }

  const { data } = getSupabaseAdminClient()
    .storage.from(env.PRODUCT_IMAGE_BUCKET)
    .getPublicUrl(imagePath);

  return data.publicUrl ?? null;
}

export function mapProductRow(row: ProductRow): ProductDto {
  return {
    id: row.id,
    name: row.name,
    description: row.description,
    sku: row.sku,
    unitPrice: Number(row.unit_price),
    currency: row.currency,
    unitOfMeasure: row.unit_of_measure,
    trackFinishedStock: row.track_finished_stock,
    lowStockThreshold: Number(row.low_stock_threshold),
    isActive: row.is_active,
    isAvailable: row.is_available,
    imageUrl: publicImageUrl(row.image_path),
    category: normalizeCategory(row.category),
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

export function mapCategoryRow(
  row: CategoryRow,
  includeProductCount = false,
): CategoryDto {
  return {
    id: row.id,
    name: row.name,
    description: row.description,
    department: row.department,
    sortOrder: row.sort_order,
    isActive: row.is_active,
    ...(includeProductCount
      ? { productCount: row.products?.[0]?.count ?? 0 }
      : {}),
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}
