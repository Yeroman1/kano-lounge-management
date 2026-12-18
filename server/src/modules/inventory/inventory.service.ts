import { getSupabaseAdminClient } from '../../config/supabase';
import { AppError } from '../../utils/appError';
import { rpcErrorToAppError } from '../../utils/rpcError';
import { writeAuditLog } from '../audit/audit.service';
import { AuthContext } from '../auth/auth.service';
import { escapeLikePattern } from '../menu/menu.visibility';
import {
  CreateIngredientBody,
  IngredientAdjustmentBody,
  IngredientPurchaseBody,
  IngredientStatusBody,
  ListIngredientsQuerySchema,
  ProductStockAdjustmentBody,
  UpdateIngredientBody,
} from './inventory.schemas';
import {
  INGREDIENT_COLUMNS,
  IngredientDto,
  IngredientRow,
  mapIngredientRow,
  mapProductStockRow,
  mapStockMovementRow,
  PRODUCT_STOCK_COLUMNS,
  ProductStockDto,
  ProductStockRow,
  STOCK_MOVEMENT_COLUMNS,
  StockMovementDto,
  StockMovementRow,
} from './inventory.types';

export interface InventoryService {
  list(
    actor: AuthContext,
    query: ListIngredientsQuerySchema,
  ): Promise<IngredientDto[]>;
  getById(id: string, actor: AuthContext): Promise<IngredientDto>;
  create(input: CreateIngredientBody, actor: AuthContext): Promise<IngredientDto>;
  update(
    id: string,
    input: UpdateIngredientBody,
    actor: AuthContext,
  ): Promise<IngredientDto>;
  setStatus(
    id: string,
    input: IngredientStatusBody,
    actor: AuthContext,
  ): Promise<IngredientDto>;
  recordPurchase(
    id: string,
    input: IngredientPurchaseBody,
    actor: AuthContext,
  ): Promise<IngredientDto>;
  adjustStock(
    id: string,
    input: IngredientAdjustmentBody,
    actor: AuthContext,
  ): Promise<IngredientDto>;
  listMovements(
    id: string,
    actor: AuthContext,
    limit: number,
  ): Promise<StockMovementDto[]>;
  listProductStock(actor: AuthContext): Promise<ProductStockDto[]>;
  adjustProductStock(
    productId: string,
    input: ProductStockAdjustmentBody,
    actor: AuthContext,
  ): Promise<ProductStockDto>;
}

function isUniqueViolation(error: { code?: string } | null): boolean {
  return error?.code === '23505';
}

export class SupabaseInventoryService implements InventoryService {
  private assertVisible(row: IngredientRow, actor: AuthContext): IngredientRow {
    if (actor.role === 'admin') {
      return row;
    }

    const scope = row.department_scope;
    if (
      !row.is_active ||
      (scope !== 'bakery' && scope !== 'shared')
    ) {
      throw new AppError(404, 'INGREDIENT_NOT_FOUND', 'Ingredient not found.');
    }

    return row;
  }

  private async getRowById(id: string): Promise<IngredientRow> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('ingredients')
      .select(INGREDIENT_COLUMNS)
      .eq('id', id)
      .maybeSingle();

    if (error) {
      throw new AppError(
        500,
        'INGREDIENT_LOOKUP_FAILED',
        'Unable to load the ingredient.',
      );
    }

    if (!data) {
      throw new AppError(404, 'INGREDIENT_NOT_FOUND', 'Ingredient not found.');
    }

    return data as IngredientRow;
  }

  private async assertNameAvailable(
    name: string,
    excludeId?: string,
  ): Promise<void> {
    const client = getSupabaseAdminClient();
    let query = client
      .from('ingredients')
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
        'INGREDIENT_NAME_CHECK_FAILED',
        'Unable to validate the ingredient name.',
      );
    }

    if ((data ?? []).length > 0) {
      throw new AppError(
        409,
        'DUPLICATE_INGREDIENT_NAME',
        'An ingredient with this name already exists.',
      );
    }
  }

  async list(
    actor: AuthContext,
    query: ListIngredientsQuerySchema,
  ): Promise<IngredientDto[]> {
    const client = getSupabaseAdminClient();
    let request = client.from('ingredients').select(INGREDIENT_COLUMNS);

    if (actor.role === 'admin') {
      if (query.isActive !== undefined) {
        request = request.eq('is_active', query.isActive);
      }
      if (query.scope) {
        request = request.eq('department_scope', query.scope);
      }
    } else {
      request = request
        .eq('is_active', true)
        .in('department_scope', ['bakery', 'shared']);

      if (query.scope && query.scope !== 'bakery' && query.scope !== 'shared') {
        return [];
      }
      if (query.scope) {
        request = request.eq('department_scope', query.scope);
      }
    }

    if (query.search && query.search.length > 0) {
      request = request.ilike(
        'name',
        `%${escapeLikePattern(query.search)}%`,
      );
    }

    const { data, error } = await request.order('name', { ascending: true });

    if (error) {
      throw new AppError(
        500,
        'INGREDIENT_LIST_FAILED',
        'Unable to load ingredients.',
      );
    }

    let ingredients = ((data ?? []) as IngredientRow[]).map(mapIngredientRow);

    if (query.lowStock) {
      ingredients = ingredients.filter((ingredient) => ingredient.isLowStock);
    }

    return ingredients;
  }

  async getById(id: string, actor: AuthContext): Promise<IngredientDto> {
    const row = this.assertVisible(await this.getRowById(id), actor);
    return mapIngredientRow(row);
  }

  async create(
    input: CreateIngredientBody,
    actor: AuthContext,
  ): Promise<IngredientDto> {
    await this.assertNameAvailable(input.name);

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('ingredients')
      .insert({
        name: input.name,
        department_scope: input.departmentScope,
        unit_of_measure: input.unitOfMeasure,
        low_stock_threshold: input.lowStockThreshold ?? 0,
        is_active: input.isActive ?? true,
        created_by: actor.userId,
      })
      .select('id')
      .single();

    if (error || !data) {
      if (isUniqueViolation(error)) {
        throw new AppError(
          409,
          'DUPLICATE_INGREDIENT_NAME',
          'An ingredient with this name already exists.',
        );
      }
      throw new AppError(
        500,
        'INGREDIENT_CREATE_FAILED',
        'Unable to create the ingredient.',
      );
    }

    const ingredient = mapIngredientRow(
      await this.getRowById((data as { id: string }).id),
    );

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'inventory.ingredient.created',
      entityType: 'ingredient',
      entityId: ingredient.id,
      metadata: {
        name: ingredient.name,
        departmentScope: ingredient.departmentScope,
        unitOfMeasure: ingredient.unitOfMeasure,
        lowStockThreshold: ingredient.lowStockThreshold,
      },
    });

    return ingredient;
  }

  async update(
    id: string,
    input: UpdateIngredientBody,
    actor: AuthContext,
  ): Promise<IngredientDto> {
    const before = await this.getRowById(id);

    if (input.name !== undefined && input.name !== before.name) {
      await this.assertNameAvailable(input.name, id);
    }

    const updates: Record<string, unknown> = {};
    if (input.name !== undefined) {
      updates.name = input.name;
    }
    if (input.departmentScope !== undefined) {
      updates.department_scope = input.departmentScope;
    }
    if (input.unitOfMeasure !== undefined) {
      updates.unit_of_measure = input.unitOfMeasure;
    }
    if (input.lowStockThreshold !== undefined) {
      updates.low_stock_threshold = input.lowStockThreshold;
    }

    const client = getSupabaseAdminClient();
    const { error } = await client.from('ingredients').update(updates).eq('id', id);

    if (error) {
      if (isUniqueViolation(error)) {
        throw new AppError(
          409,
          'DUPLICATE_INGREDIENT_NAME',
          'An ingredient with this name already exists.',
        );
      }
      throw new AppError(
        500,
        'INGREDIENT_UPDATE_FAILED',
        'Unable to update the ingredient.',
      );
    }

    const ingredient = mapIngredientRow(await this.getRowById(id));

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'inventory.ingredient.updated',
      entityType: 'ingredient',
      entityId: id,
      metadata: {
        before: {
          name: before.name,
          departmentScope: before.department_scope,
          unitOfMeasure: before.unit_of_measure,
          lowStockThreshold: before.low_stock_threshold,
        },
        after: {
          name: ingredient.name,
          departmentScope: ingredient.departmentScope,
          unitOfMeasure: ingredient.unitOfMeasure,
          lowStockThreshold: ingredient.lowStockThreshold,
        },
      },
    });

    return ingredient;
  }

  async setStatus(
    id: string,
    input: IngredientStatusBody,
    actor: AuthContext,
  ): Promise<IngredientDto> {
    const before = await this.getRowById(id);
    if (before.is_active === input.isActive) {
      return mapIngredientRow(before);
    }

    const client = getSupabaseAdminClient();
    const { error } = await client
      .from('ingredients')
      .update({ is_active: input.isActive })
      .eq('id', id);

    if (error) {
      throw new AppError(
        500,
        'INGREDIENT_STATUS_FAILED',
        'Unable to update the ingredient status.',
      );
    }

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'inventory.ingredient.status.changed',
      entityType: 'ingredient',
      entityId: id,
      metadata: { before: before.is_active, after: input.isActive },
    });

    return mapIngredientRow(await this.getRowById(id));
  }

  async recordPurchase(
    id: string,
    input: IngredientPurchaseBody,
    actor: AuthContext,
  ): Promise<IngredientDto> {
    await this.getRowById(id);

    const client = getSupabaseAdminClient();
    const { error } = await client.rpc('record_ingredient_purchase', {
      p_ingredient_id: id,
      p_quantity: input.quantity,
      p_reason: input.reason ?? null,
      p_actor_id: actor.userId,
    });

    if (error) {
      throw rpcErrorToAppError(
        error,
        'INGREDIENT_PURCHASE_FAILED',
        'Unable to record the ingredient purchase.',
      );
    }

    return mapIngredientRow(await this.getRowById(id));
  }

  async adjustStock(
    id: string,
    input: IngredientAdjustmentBody,
    actor: AuthContext,
  ): Promise<IngredientDto> {
    await this.getRowById(id);

    const client = getSupabaseAdminClient();
    const { error } = await client.rpc('record_stock_adjustment', {
      p_ingredient_id: id,
      p_new_quantity: input.newQuantity,
      p_reason: input.reason,
      p_actor_id: actor.userId,
    });

    if (error) {
      throw rpcErrorToAppError(
        error,
        'INGREDIENT_ADJUSTMENT_FAILED',
        'Unable to adjust the ingredient stock.',
      );
    }

    return mapIngredientRow(await this.getRowById(id));
  }

  async listMovements(
    id: string,
    actor: AuthContext,
    limit: number,
  ): Promise<StockMovementDto[]> {
    this.assertVisible(await this.getRowById(id), actor);

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('stock_movements')
      .select(STOCK_MOVEMENT_COLUMNS)
      .eq('ingredient_id', id)
      .order('created_at', { ascending: false })
      .limit(limit);

    if (error) {
      throw new AppError(
        500,
        'STOCK_MOVEMENT_LIST_FAILED',
        'Unable to load stock movements.',
      );
    }

    return ((data ?? []) as StockMovementRow[]).map(mapStockMovementRow);
  }

  private async bakeryCategoryIds(): Promise<string[]> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('categories')
      .select('id')
      .eq('department', 'bakery');

    if (error) {
      throw new AppError(
        500,
        'CATEGORY_FILTER_FAILED',
        'Unable to resolve bakery categories.',
      );
    }

    return ((data ?? []) as Array<{ id: string }>).map((row) => row.id);
  }

  async listProductStock(actor: AuthContext): Promise<ProductStockDto[]> {
    const categoryIds = await this.bakeryCategoryIds();
    if (categoryIds.length === 0) {
      return [];
    }

    const client = getSupabaseAdminClient();
    let request = client
      .from('products')
      .select(PRODUCT_STOCK_COLUMNS)
      .in('category_id', categoryIds)
      .eq('track_finished_stock', true);

    if (actor.role !== 'admin') {
      request = request.eq('is_active', true);
    }

    const { data, error } = await request.order('name', { ascending: true });

    if (error) {
      throw new AppError(
        500,
        'PRODUCT_STOCK_LIST_FAILED',
        'Unable to load finished bakery stock.',
      );
    }

    return ((data ?? []) as ProductStockRow[]).map(mapProductStockRow);
  }

  private async getProductStockById(productId: string): Promise<ProductStockDto> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('products')
      .select(PRODUCT_STOCK_COLUMNS)
      .eq('id', productId)
      .maybeSingle();

    if (error) {
      throw new AppError(
        500,
        'PRODUCT_STOCK_LOOKUP_FAILED',
        'Unable to load finished bakery stock.',
      );
    }

    if (!data) {
      throw new AppError(404, 'PRODUCT_NOT_FOUND', 'Product not found.');
    }

    return mapProductStockRow(data as ProductStockRow);
  }

  async adjustProductStock(
    productId: string,
    input: ProductStockAdjustmentBody,
    actor: AuthContext,
  ): Promise<ProductStockDto> {
    await this.getProductStockById(productId);

    const client = getSupabaseAdminClient();
    const { error } = await client.rpc('record_product_stock_adjustment', {
      p_product_id: productId,
      p_new_quantity: input.newQuantity,
      p_reason: input.reason,
      p_actor_id: actor.userId,
    });

    if (error) {
      throw rpcErrorToAppError(
        error,
        'PRODUCT_ADJUSTMENT_FAILED',
        'Unable to adjust finished bakery stock.',
      );
    }

    return this.getProductStockById(productId);
  }
}

export const inventoryService = new SupabaseInventoryService();
