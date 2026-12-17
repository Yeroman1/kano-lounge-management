import { getSupabaseAdminClient } from '../../config/supabase';
import { AppError } from '../../utils/appError';
import { writeAuditLog } from '../audit/audit.service';
import { AuthContext } from '../auth/auth.service';
import {
  CategoryStatusBody,
  CreateCategoryBody,
  ListCategoriesQuery,
  UpdateCategoryBody,
} from './categories.schemas';
import {
  CATEGORY_COLUMNS,
  CategoryDto,
  CategoryRow,
  Department,
  mapCategoryRow,
} from './menu.types';
import { categoryVisibilityForRole, escapeLikePattern } from './menu.visibility';

export interface CategoryService {
  list(actor: AuthContext, query: ListCategoriesQuery): Promise<CategoryDto[]>;
  create(input: CreateCategoryBody, actor: AuthContext): Promise<CategoryDto>;
  update(id: string, input: UpdateCategoryBody, actor: AuthContext): Promise<CategoryDto>;
  setStatus(
    id: string,
    input: CategoryStatusBody,
    actor: AuthContext,
  ): Promise<CategoryDto>;
}

function isUniqueViolation(error: { code?: string } | null): boolean {
  return error?.code === '23505';
}

export class SupabaseCategoryService implements CategoryService {
  private async getById(id: string): Promise<CategoryRow> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('categories')
      .select(CATEGORY_COLUMNS)
      .eq('id', id)
      .maybeSingle();

    if (error) {
      throw new AppError(500, 'CATEGORY_LOOKUP_FAILED', 'Unable to load category.');
    }

    if (!data) {
      throw new AppError(404, 'CATEGORY_NOT_FOUND', 'Category not found.');
    }

    return data as CategoryRow;
  }

  private async assertNameAvailable(name: string, excludeId?: string): Promise<void> {
    const client = getSupabaseAdminClient();
    let query = client
      .from('categories')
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
        'CATEGORY_NAME_CHECK_FAILED',
        'Unable to validate the category name.',
      );
    }

    if ((data ?? []).length > 0) {
      throw new AppError(
        409,
        'DUPLICATE_CATEGORY_NAME',
        'A category with this name already exists.',
      );
    }
  }

  async list(
    actor: AuthContext,
    query: ListCategoriesQuery,
  ): Promise<CategoryDto[]> {
    const client = getSupabaseAdminClient();
    const visibility = categoryVisibilityForRole(actor.role);
    const includeCount = actor.role === 'admin';

    let departments: Department[] | null = null;
    if (visibility.departments) {
      if (query.department && !visibility.departments.includes(query.department)) {
        return [];
      }
      departments = query.department ? [query.department] : visibility.departments;
    } else if (query.department) {
      departments = [query.department];
    }

    let request = client
      .from('categories')
      .select(
        includeCount ? `${CATEGORY_COLUMNS}, products(count)` : CATEGORY_COLUMNS,
      )
      .order('sort_order', { ascending: true })
      .order('name', { ascending: true });

    if (departments) {
      request = request.in('department', departments);
    }

    if (visibility.requireActive) {
      request = request.eq('is_active', true);
    } else if (query.isActive !== undefined) {
      request = request.eq('is_active', query.isActive);
    }

    const { data, error } = await request;

    if (error) {
      throw new AppError(500, 'CATEGORY_LIST_FAILED', 'Unable to load categories.');
    }

    return ((data ?? []) as unknown as CategoryRow[]).map((row) =>
      mapCategoryRow(row, includeCount),
    );
  }

  async create(
    input: CreateCategoryBody,
    actor: AuthContext,
  ): Promise<CategoryDto> {
    await this.assertNameAvailable(input.name);

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('categories')
      .insert({
        name: input.name,
        department: input.department,
        description: input.description ?? null,
        sort_order: input.sortOrder ?? 0,
        is_active: input.isActive ?? true,
        created_by: actor.userId,
      })
      .select(CATEGORY_COLUMNS)
      .single();

    if (error || !data) {
      if (isUniqueViolation(error)) {
        throw new AppError(
          409,
          'DUPLICATE_CATEGORY_NAME',
          'A category with this name already exists.',
        );
      }
      throw new AppError(500, 'CATEGORY_CREATE_FAILED', 'Unable to create category.');
    }

    const category = mapCategoryRow(data as CategoryRow, true);

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'menu.category.created',
      entityType: 'category',
      entityId: category.id,
      metadata: {
        name: category.name,
        department: category.department,
        isActive: category.isActive,
      },
    });

    return category;
  }

  async update(
    id: string,
    input: UpdateCategoryBody,
    actor: AuthContext,
  ): Promise<CategoryDto> {
    const before = await this.getById(id);

    if (input.name !== undefined && input.name !== before.name) {
      await this.assertNameAvailable(input.name, id);
    }

    const updates: Record<string, unknown> = {};
    if (input.name !== undefined) {
      updates.name = input.name;
    }
    if (input.department !== undefined) {
      updates.department = input.department;
    }
    if (input.description !== undefined) {
      updates.description = input.description;
    }
    if (input.sortOrder !== undefined) {
      updates.sort_order = input.sortOrder;
    }

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('categories')
      .update(updates)
      .eq('id', id)
      .select(CATEGORY_COLUMNS)
      .single();

    if (error || !data) {
      if (isUniqueViolation(error)) {
        throw new AppError(
          409,
          'DUPLICATE_CATEGORY_NAME',
          'A category with this name already exists.',
        );
      }
      throw new AppError(500, 'CATEGORY_UPDATE_FAILED', 'Unable to update category.');
    }

    const category = mapCategoryRow(data as CategoryRow);

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'menu.category.updated',
      entityType: 'category',
      entityId: category.id,
      metadata: {
        before: {
          name: before.name,
          department: before.department,
          description: before.description,
          sortOrder: before.sort_order,
        },
        after: {
          name: category.name,
          department: category.department,
          description: category.description,
          sortOrder: category.sortOrder,
        },
      },
    });

    return category;
  }

  async setStatus(
    id: string,
    input: CategoryStatusBody,
    actor: AuthContext,
  ): Promise<CategoryDto> {
    const before = await this.getById(id);

    if (before.is_active === input.isActive) {
      return mapCategoryRow(before);
    }

    if (!input.isActive) {
      const client = getSupabaseAdminClient();
      const { count, error } = await client
        .from('products')
        .select('id', { count: 'exact', head: true })
        .eq('category_id', id)
        .eq('is_active', true);

      if (error) {
        throw new AppError(
          500,
          'CATEGORY_PRODUCT_CHECK_FAILED',
          'Unable to validate category products.',
        );
      }

      if ((count ?? 0) > 0) {
        throw new AppError(
          409,
          'CATEGORY_HAS_ACTIVE_PRODUCTS',
          'Deactivate or move the active products in this category first.',
        );
      }
    }

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('categories')
      .update({ is_active: input.isActive })
      .eq('id', id)
      .select(CATEGORY_COLUMNS)
      .single();

    if (error || !data) {
      throw new AppError(500, 'CATEGORY_STATUS_FAILED', 'Unable to update category status.');
    }

    const category = mapCategoryRow(data as CategoryRow);

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'menu.category.status.changed',
      entityType: 'category',
      entityId: category.id,
      metadata: { before: before.is_active, after: category.isActive },
    });

    return category;
  }
}

export const categoryService = new SupabaseCategoryService();
