import { getSupabaseAdminClient } from '../../config/supabase';
import { AppError } from '../../utils/appError';
import { writeAuditLog } from '../audit/audit.service';
import { AuthContext } from '../auth/auth.service';
import {
  CreateProductBody,
  ListProductsQuery,
  ProductAvailabilityBody,
  ProductStatusBody,
  UpdateProductBody,
} from './products.schemas';
import {
  Department,
  ListProductsResult,
  mapProductRow,
  PRODUCT_COLUMNS,
  ProductDto,
  ProductRow,
} from './menu.types';
import {
  escapeLikePattern,
  productVisibilityForRole,
} from './menu.visibility';
import {
  deleteProductImageObject,
  uploadProductImageObject,
  validateImageBuffer,
} from './images.service';

const SORT_COLUMNS: Record<string, string> = {
  name: 'name',
  price: 'unit_price',
  createdAt: 'created_at',
  updatedAt: 'updated_at',
  availability: 'is_available',
  active: 'is_active',
};

interface CategoryLookupRow {
  id: string;
  name: string;
  department: Department;
  is_active: boolean;
}

export interface ProductService {
  list(actor: AuthContext, query: ListProductsQuery): Promise<ListProductsResult>;
  getById(id: string, actor: AuthContext): Promise<ProductDto>;
  create(input: CreateProductBody, actor: AuthContext): Promise<ProductDto>;
  update(id: string, input: UpdateProductBody, actor: AuthContext): Promise<ProductDto>;
  setStatus(
    id: string,
    input: ProductStatusBody,
    actor: AuthContext,
  ): Promise<ProductDto>;
  setAvailability(
    id: string,
    input: ProductAvailabilityBody,
    actor: AuthContext,
  ): Promise<ProductDto>;
  uploadImage(
    id: string,
    buffer: unknown,
    contentType: string | undefined,
    actor: AuthContext,
  ): Promise<ProductDto>;
  removeImage(id: string, actor: AuthContext): Promise<ProductDto>;
  history(id: string): Promise<Array<Record<string, unknown>>>;
}

function isUniqueViolation(error: { code?: string } | null): boolean {
  return error?.code === '23505';
}

function emptyResult(query: ListProductsQuery): ListProductsResult {
  return {
    products: [],
    pagination: {
      page: query.page,
      pageSize: query.pageSize,
      total: 0,
      totalPages: 0,
    },
  };
}

export class SupabaseProductService implements ProductService {
  private async getRowById(id: string): Promise<ProductRow> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('products')
      .select(PRODUCT_COLUMNS)
      .eq('id', id)
      .maybeSingle();

    if (error) {
      throw new AppError(500, 'PRODUCT_LOOKUP_FAILED', 'Unable to load product.');
    }

    if (!data) {
      throw new AppError(404, 'PRODUCT_NOT_FOUND', 'Product not found.');
    }

    return data as ProductRow;
  }

  private assertVisible(row: ProductRow, actor: AuthContext): ProductRow {
    const visibility = productVisibilityForRole(actor.role);

    if (visibility.requireActive && !row.is_active) {
      throw new AppError(404, 'PRODUCT_NOT_FOUND', 'Product not found.');
    }

    if (visibility.requireAvailable && !row.is_available) {
      throw new AppError(404, 'PRODUCT_NOT_FOUND', 'Product not found.');
    }

    const category = Array.isArray(row.category) ? row.category[0] : row.category;
    if (!category) {
      throw new AppError(404, 'PRODUCT_NOT_FOUND', 'Product not found.');
    }

    if (visibility.requireActive && !category.is_active) {
      throw new AppError(404, 'PRODUCT_NOT_FOUND', 'Product not found.');
    }

    if (
      visibility.departments &&
      !visibility.departments.includes(category.department)
    ) {
      throw new AppError(404, 'PRODUCT_NOT_FOUND', 'Product not found.');
    }

    return row;
  }

  private async assertCategory(categoryId: string): Promise<CategoryLookupRow> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('categories')
      .select('id, name, department, is_active')
      .eq('id', categoryId)
      .maybeSingle();

    if (error) {
      throw new AppError(
        500,
        'CATEGORY_LOOKUP_FAILED',
        'Unable to validate the product category.',
      );
    }

    if (!data) {
      throw new AppError(400, 'CATEGORY_NOT_FOUND', 'The selected category does not exist.');
    }

    if (!(data as CategoryLookupRow).is_active) {
      throw new AppError(
        400,
        'CATEGORY_INACTIVE',
        'Products can only be assigned to an active category.',
      );
    }

    return data as CategoryLookupRow;
  }

  private async assertNameAvailable(name: string, excludeId?: string): Promise<void> {
    const client = getSupabaseAdminClient();
    let query = client
      .from('products')
      .select('id')
      .ilike('name', escapeLikePattern(name))
      .limit(1);

    if (excludeId) {
      query = query.neq('id', excludeId);
    }

    const { data, error } = await query;

    if (error) {
      throw new AppError(
        500,
        'PRODUCT_NAME_CHECK_FAILED',
        'Unable to validate the product name.',
      );
    }

    if ((data ?? []).length > 0) {
      throw new AppError(
        409,
        'DUPLICATE_PRODUCT_NAME',
        'A product with this name already exists.',
      );
    }
  }

  private async assertSkuAvailable(
    sku: string | null | undefined,
    excludeId?: string,
  ): Promise<void> {
    if (!sku) {
      return;
    }

    const client = getSupabaseAdminClient();
    let query = client.from('products').select('id').eq('sku', sku).limit(1);

    if (excludeId) {
      query = query.neq('id', excludeId);
    }

    const { data, error } = await query;

    if (error) {
      throw new AppError(
        500,
        'PRODUCT_SKU_CHECK_FAILED',
        'Unable to validate the product SKU.',
      );
    }

    if ((data ?? []).length > 0) {
      throw new AppError(
        409,
        'DUPLICATE_SKU',
        'A product with this SKU already exists.',
      );
    }
  }

  private async visibleCategoryIds(
    actor: AuthContext,
    query: ListProductsQuery,
  ): Promise<string[] | null> {
    const visibility = productVisibilityForRole(actor.role);

    let departments: Department[] | null = null;
    if (visibility.departments) {
      if (query.department && !visibility.departments.includes(query.department)) {
        return [];
      }
      departments = query.department ? [query.department] : visibility.departments;
    } else if (query.department) {
      departments = [query.department];
    }

    const needsCategoryFilter = Boolean(
      visibility.requireActive || departments || query.categoryId,
    );

    if (!needsCategoryFilter) {
      return null;
    }

    const client = getSupabaseAdminClient();
    let request = client.from('categories').select('id');

    if (visibility.requireActive) {
      request = request.eq('is_active', true);
    }
    if (departments) {
      request = request.in('department', departments);
    }
    if (query.categoryId) {
      request = request.eq('id', query.categoryId);
    }

    const { data, error } = await request;

    if (error) {
      throw new AppError(
        500,
        'CATEGORY_FILTER_FAILED',
        'Unable to resolve menu categories.',
      );
    }

    return ((data ?? []) as Array<{ id: string }>).map((row) => row.id);
  }

  async list(
    actor: AuthContext,
    query: ListProductsQuery,
  ): Promise<ListProductsResult> {
    const categoryIds = await this.visibleCategoryIds(actor, query);
    if (categoryIds && categoryIds.length === 0) {
      return emptyResult(query);
    }

    const client = getSupabaseAdminClient();
    const visibility = productVisibilityForRole(actor.role);

    let request = client
      .from('products')
      .select(PRODUCT_COLUMNS, { count: 'exact' });

    if (visibility.requireActive) {
      request = request.eq('is_active', true);
    } else if (query.isActive !== undefined) {
      request = request.eq('is_active', query.isActive);
    }

    if (visibility.requireAvailable) {
      request = request.eq('is_available', true);
    } else if (query.isAvailable !== undefined) {
      request = request.eq('is_available', query.isAvailable);
    }

    if (categoryIds) {
      request = request.in('category_id', categoryIds);
    }

    if (query.search && query.search.length > 0) {
      request = request.ilike(
        'name',
        `%${escapeLikePattern(query.search)}%`,
      );
    }

    const sortColumn = SORT_COLUMNS[query.sortBy] ?? 'name';
    request = request
      .order(sortColumn, { ascending: query.sortDir === 'asc' })
      .order('name', { ascending: true })
      .range(
        (query.page - 1) * query.pageSize,
        query.page * query.pageSize - 1,
      );

    const { data, error, count } = await request;

    if (error) {
      throw new AppError(500, 'PRODUCT_LIST_FAILED', 'Unable to load products.');
    }

    const total = count ?? 0;

    return {
      products: ((data ?? []) as ProductRow[]).map(mapProductRow),
      pagination: {
        page: query.page,
        pageSize: query.pageSize,
        total,
        totalPages: total === 0 ? 0 : Math.ceil(total / query.pageSize),
      },
    };
  }

  async getById(id: string, actor: AuthContext): Promise<ProductDto> {
    const row = await this.getRowById(id);
    return mapProductRow(this.assertVisible(row, actor));
  }

  async create(
    input: CreateProductBody,
    actor: AuthContext,
  ): Promise<ProductDto> {
    await this.assertCategory(input.categoryId);
    await this.assertNameAvailable(input.name);
    await this.assertSkuAvailable(input.sku);

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('products')
      .insert({
        category_id: input.categoryId,
        name: input.name,
        description: input.description ?? null,
        sku: input.sku ?? null,
        unit_price: input.unitPrice,
        unit_of_measure: input.unitOfMeasure ?? 'unit',
        track_finished_stock: input.trackFinishedStock ?? false,
        low_stock_threshold: input.lowStockThreshold ?? 0,
        is_active: input.isActive ?? true,
        is_available: input.isAvailable ?? true,
        created_by: actor.userId,
      })
      .select(PRODUCT_COLUMNS)
      .single();

    if (error || !data) {
      if (isUniqueViolation(error)) {
        throw new AppError(
          409,
          'DUPLICATE_PRODUCT',
          'A product with this name or SKU already exists.',
        );
      }
      throw new AppError(500, 'PRODUCT_CREATE_FAILED', 'Unable to create product.');
    }

    const product = mapProductRow(data as ProductRow);

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'menu.product.created',
      entityType: 'product',
      entityId: product.id,
      metadata: {
        name: product.name,
        categoryId: input.categoryId,
        unitPrice: product.unitPrice,
        isActive: product.isActive,
        isAvailable: product.isAvailable,
      },
    });

    return product;
  }

  async update(
    id: string,
    input: UpdateProductBody,
    actor: AuthContext,
  ): Promise<ProductDto> {
    const before = await this.getRowById(id);

    if (
      input.categoryId !== undefined &&
      input.categoryId !== mapProductRow(before).category?.id
    ) {
      await this.assertCategory(input.categoryId);
    }

    if (input.name !== undefined && input.name !== before.name) {
      await this.assertNameAvailable(input.name, id);
    }

    if (input.sku !== undefined && input.sku !== before.sku) {
      await this.assertSkuAvailable(input.sku, id);
    }

    const updates: Record<string, unknown> = {};
    if (input.name !== undefined) {
      updates.name = input.name;
    }
    if (input.description !== undefined) {
      updates.description = input.description;
    }
    if (input.categoryId !== undefined) {
      updates.category_id = input.categoryId;
    }
    if (input.sku !== undefined) {
      updates.sku = input.sku;
    }
    if (input.unitPrice !== undefined) {
      updates.unit_price = input.unitPrice;
    }
    if (input.unitOfMeasure !== undefined) {
      updates.unit_of_measure = input.unitOfMeasure;
    }
    if (input.trackFinishedStock !== undefined) {
      updates.track_finished_stock = input.trackFinishedStock;
    }
    if (input.lowStockThreshold !== undefined) {
      updates.low_stock_threshold = input.lowStockThreshold;
    }
    if (input.isAvailable !== undefined) {
      updates.is_available = input.isAvailable;
    }

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('products')
      .update(updates)
      .eq('id', id)
      .select(PRODUCT_COLUMNS)
      .single();

    if (error || !data) {
      if (isUniqueViolation(error)) {
        throw new AppError(
          409,
          'DUPLICATE_PRODUCT',
          'A product with this name or SKU already exists.',
        );
      }
      throw new AppError(500, 'PRODUCT_UPDATE_FAILED', 'Unable to update product.');
    }

    const product = mapProductRow(data as ProductRow);
    const beforeDto = mapProductRow(before);

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'menu.product.updated',
      entityType: 'product',
      entityId: product.id,
      metadata: {
        priceChanged: beforeDto.unitPrice !== product.unitPrice,
        before: {
          name: beforeDto.name,
          categoryId: beforeDto.category?.id ?? null,
          sku: beforeDto.sku,
          unitPrice: beforeDto.unitPrice,
          unitOfMeasure: beforeDto.unitOfMeasure,
          trackFinishedStock: beforeDto.trackFinishedStock,
          lowStockThreshold: beforeDto.lowStockThreshold,
          isAvailable: beforeDto.isAvailable,
        },
        after: {
          name: product.name,
          categoryId: product.category?.id ?? null,
          sku: product.sku,
          unitPrice: product.unitPrice,
          unitOfMeasure: product.unitOfMeasure,
          trackFinishedStock: product.trackFinishedStock,
          lowStockThreshold: product.lowStockThreshold,
          isAvailable: product.isAvailable,
        },
      },
    });

    return product;
  }

  async setStatus(
    id: string,
    input: ProductStatusBody,
    actor: AuthContext,
  ): Promise<ProductDto> {
    const before = await this.getRowById(id);
    if (before.is_active === input.isActive) {
      return mapProductRow(before);
    }

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('products')
      .update({ is_active: input.isActive })
      .eq('id', id)
      .select(PRODUCT_COLUMNS)
      .single();

    if (error || !data) {
      throw new AppError(500, 'PRODUCT_STATUS_FAILED', 'Unable to update product status.');
    }

    const product = mapProductRow(data as ProductRow);

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'menu.product.status.changed',
      entityType: 'product',
      entityId: product.id,
      metadata: { before: before.is_active, after: product.isActive },
    });

    return product;
  }

  async setAvailability(
    id: string,
    input: ProductAvailabilityBody,
    actor: AuthContext,
  ): Promise<ProductDto> {
    const before = await this.getRowById(id);
    if (before.is_available === input.isAvailable) {
      return mapProductRow(before);
    }

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('products')
      .update({ is_available: input.isAvailable })
      .eq('id', id)
      .select(PRODUCT_COLUMNS)
      .single();

    if (error || !data) {
      throw new AppError(
        500,
        'PRODUCT_AVAILABILITY_FAILED',
        'Unable to update product availability.',
      );
    }

    const product = mapProductRow(data as ProductRow);

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'menu.product.availability.changed',
      entityType: 'product',
      entityId: product.id,
      metadata: { before: before.is_available, after: product.isAvailable },
    });

    return product;
  }

  async uploadImage(
    id: string,
    buffer: unknown,
    contentType: string | undefined,
    actor: AuthContext,
  ): Promise<ProductDto> {
    const before = await this.getRowById(id);
    const image = validateImageBuffer(buffer, contentType);
    const uploaded = await uploadProductImageObject(id, buffer as Buffer, image);

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('products')
      .update({ image_path: uploaded.path })
      .eq('id', id)
      .select(PRODUCT_COLUMNS)
      .single();

    if (error || !data) {
      await deleteProductImageObject(uploaded.path);
      throw new AppError(500, 'IMAGE_UPLOAD_FAILED', 'Unable to save the product image.');
    }

    if (before.image_path) {
      await deleteProductImageObject(before.image_path);
    }

    const product = mapProductRow(data as ProductRow);

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'menu.product.image.updated',
      entityType: 'product',
      entityId: product.id,
      metadata: { imagePath: uploaded.path },
    });

    return product;
  }

  async removeImage(id: string, actor: AuthContext): Promise<ProductDto> {
    const before = await this.getRowById(id);
    if (!before.image_path) {
      return mapProductRow(before);
    }

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('products')
      .update({ image_path: null })
      .eq('id', id)
      .select(PRODUCT_COLUMNS)
      .single();

    if (error || !data) {
      throw new AppError(500, 'IMAGE_REMOVE_FAILED', 'Unable to remove the product image.');
    }

    await deleteProductImageObject(before.image_path);
    const product = mapProductRow(data as ProductRow);

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'menu.product.image.removed',
      entityType: 'product',
      entityId: product.id,
      metadata: { imagePath: before.image_path },
    });

    return product;
  }

  async history(id: string): Promise<Array<Record<string, unknown>>> {
    await this.getRowById(id);

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('audit_logs')
      .select(
        'id, actor_id, actor_role, action, metadata, created_at, actor:users(full_name, email)',
      )
      .eq('entity_type', 'product')
      .eq('entity_id', id)
      .order('created_at', { ascending: false })
      .limit(100);

    if (error) {
      throw new AppError(
        500,
        'PRODUCT_HISTORY_FAILED',
        'Unable to load product history.',
      );
    }

    return ((data ?? []) as Array<Record<string, any>>).map((row) => {
      const actor = Array.isArray(row.actor) ? row.actor[0] : row.actor;
      return {
        id: row.id as string,
        actorId: row.actor_id as string,
        actorRole: row.actor_role as string,
        action: row.action as string,
        metadata: (row.metadata ?? {}) as Record<string, unknown>,
        createdAt: row.created_at as string,
        actor: actor
          ? {
              fullName: actor.full_name as string,
              email: actor.email as string,
            }
          : null,
      };
    });
  }
}

export const productService = new SupabaseProductService();
