import { getSupabaseAdminClient } from '../../config/supabase';
import { AppError } from '../../utils/appError';
import { rpcErrorToAppError } from '../../utils/rpcError';
import { writeAuditLog } from '../audit/audit.service';
import { AuthContext } from '../auth/auth.service';
import { escapeLikePattern } from '../menu/menu.visibility';
import {
  CreateIngredientBody,
  CreateInventoryCategoryBody,
  IngredientAdjustmentBody,
  IngredientPurchaseBody,
  IngredientStatusBody,
  InventoryCategoryStatusBody,
  ListAllMovementsQuery,
  ListIngredientsQuerySchema,
  ListInventoryCategoriesQuery,
  ListReceiptsQuery,
  LowStockQuery,
  ProductStockAdjustmentBody,
  RecordInventoryAdjustmentBody,
  RecordReceiptBody,
  ReverseMovementBody,
  UpdateIngredientBody,
  UpdateInventoryCategoryBody,
} from './inventory.schemas';
import {
  CategoryDto,
  firstRow,
  INGREDIENT_COLUMNS,
  IngredientDto,
  IngredientRow,
  InventoryCategoryRow,
  INVENTORY_CATEGORY_COLUMNS,
  InventorySummaryDto,
  LowStockAlertDto,
  LOW_STOCK_ALERT_COLUMNS,
  LowStockAlertRow,
  mapCategoryRow,
  mapIngredientRow,
  mapLowStockAlertRow,
  mapProductStockRow,
  mapStockMovementRow,
  mapStockReceiptRow,
  PRODUCT_STOCK_COLUMNS,
  ProductStockDto,
  ProductStockRow,
  ReceiptOperationResultDto,
  ReversalOperationResultDto,
  STOCK_MOVEMENT_COLUMNS,
  STOCK_RECEIPT_COLUMNS,
  StockMovementDto,
  StockMovementRow,
  StockOperationResultDto,
  StockReceiptDto,
  StockReceiptRow,
  StockValuationDto,
  StockValuationItemDto,
  toNullableNumber,
  toNumber,
} from './inventory.types';

interface RpcReceiptResult {
  receiptId: string;
  ingredientId: string;
  quantityOnHand: number;
  replayed: boolean;
}

interface ReceiveStockInput {
  quantity: number;
  unit?: string | null;
  supplierName?: string | null;
  totalCostEtb?: number | null;
  receivedAt?: string | null;
  deliveryReference?: string | null;
  isPartialDelivery?: boolean;
  notes?: string | null;
  idempotencyKey?: string | null;
}

interface AdjustStockInput {
  mode: 'set' | 'delta';
  movementType: 'adjustment' | 'wastage';
  quantity: number;
  unit?: string | null;
  reason: string;
  idempotencyKey?: string | null;
}

export interface ReceiptResult {
  receipt: StockReceiptDto;
  ingredient: IngredientDto;
  replayed: boolean;
}

export interface IngredientAdjustmentResult {
  ingredient: IngredientDto;
  operation: StockOperationResultDto;
}

export interface ProductStockAdjustmentResult {
  productStock: ProductStockDto;
  operation: StockOperationResultDto;
}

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

  listCategories(
    actor: AuthContext,
    query: ListInventoryCategoriesQuery,
  ): Promise<CategoryDto[]>;
  createCategory(
    input: CreateInventoryCategoryBody,
    actor: AuthContext,
  ): Promise<CategoryDto>;
  updateCategory(
    id: string,
    input: UpdateInventoryCategoryBody,
    actor: AuthContext,
  ): Promise<CategoryDto>;
  setCategoryStatus(
    id: string,
    input: InventoryCategoryStatusBody,
    actor: AuthContext,
  ): Promise<CategoryDto>;
  recordReceipt(
    id: string,
    input: RecordReceiptBody,
    actor: AuthContext,
  ): Promise<ReceiptResult>;
  listReceipts(
    actor: AuthContext,
    query: ListReceiptsQuery,
  ): Promise<StockReceiptDto[]>;
  adjustIngredient(
    id: string,
    input: RecordInventoryAdjustmentBody,
    actor: AuthContext,
  ): Promise<IngredientAdjustmentResult>;
  adjustProductStockDetailed(
    productId: string,
    input: RecordInventoryAdjustmentBody,
    actor: AuthContext,
  ): Promise<ProductStockAdjustmentResult>;
  listAllMovements(
    actor: AuthContext,
    query: ListAllMovementsQuery,
  ): Promise<StockMovementDto[]>;
  reverseMovement(
    movementId: string,
    input: ReverseMovementBody,
    actor: AuthContext,
  ): Promise<ReversalOperationResultDto>;
  listLowStock(
    actor: AuthContext,
    query: LowStockQuery,
  ): Promise<LowStockAlertDto[]>;
  getValuation(actor: AuthContext): Promise<StockValuationDto>;
  getSummary(actor: AuthContext): Promise<InventorySummaryDto>;
}

function isUniqueViolation(error: { code?: string } | null): boolean {
  return error?.code === '23505';
}

function roundMoney(value: number): number {
  return Math.round((value + Number.EPSILON) * 100) / 100;
}

function asRecord(value: unknown): Record<string, unknown> {
  return value !== null && typeof value === 'object'
    ? (value as Record<string, unknown>)
    : {};
}

export class SupabaseInventoryService implements InventoryService {
  private assertVisible(row: IngredientRow, actor: AuthContext): IngredientRow {
    if (actor.role === 'admin') {
      return row;
    }

    const scope = row.department_scope;
    if (!row.is_active || (scope !== 'bakery' && scope !== 'shared')) {
      throw new AppError(404, 'INGREDIENT_NOT_FOUND', 'Ingredient not found.');
    }

    return row;
  }

  private presentIngredient(
    ingredient: IngredientDto,
    actor: AuthContext,
  ): IngredientDto {
    if (actor.role === 'admin') {
      return ingredient;
    }

    return {
      ...ingredient,
      latestUnitCostEtb: null,
      averageUnitCostEtb: null,
      stockValueEtb: null,
    };
  }

  private presentMovement(
    movement: StockMovementDto,
    actor: AuthContext,
  ): StockMovementDto {
    if (actor.role === 'admin') {
      return movement;
    }

    return {
      ...movement,
      unitCostEtb: null,
      totalCostEtb: null,
    };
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

  private async getCategoryRowById(id: string): Promise<InventoryCategoryRow> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('inventory_categories')
      .select(INVENTORY_CATEGORY_COLUMNS)
      .eq('id', id)
      .maybeSingle();

    if (error) {
      throw new AppError(
        500,
        'INVENTORY_CATEGORY_LOOKUP_FAILED',
        'Unable to load the inventory category.',
      );
    }

    if (!data) {
      throw new AppError(
        404,
        'INVENTORY_CATEGORY_NOT_FOUND',
        'Inventory category not found.',
      );
    }

    return data as InventoryCategoryRow;
  }

  private async assertCategoryNameAvailable(
    name: string,
    excludeId?: string,
  ): Promise<void> {
    const client = getSupabaseAdminClient();
    let query = client
      .from('inventory_categories')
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
        'INVENTORY_CATEGORY_NAME_CHECK_FAILED',
        'Unable to validate the inventory category name.',
      );
    }

    if ((data ?? []).length > 0) {
      throw new AppError(
        409,
        'DUPLICATE_INVENTORY_CATEGORY_NAME',
        'An inventory category with this name already exists.',
      );
    }
  }

  private async assertCategoryCompatible(
    categoryId: string,
    ingredientScope: CreateIngredientBody['departmentScope'],
  ): Promise<void> {
    const category = await this.getCategoryRowById(categoryId);
    if (!category.is_active) {
      throw new AppError(
        409,
        'INVENTORY_CATEGORY_INACTIVE',
        'The selected inventory category is inactive.',
      );
    }

    if (
      category.department_scope !== 'shared' &&
      category.department_scope !== ingredientScope
    ) {
      throw new AppError(
        409,
        'INVENTORY_CATEGORY_SCOPE_MISMATCH',
        'The selected inventory category is not compatible with this ingredient scope.',
      );
    }
  }

  private async assertUnitChangeAllowed(
    id: string,
    before: IngredientRow,
  ): Promise<void> {
    const stock = firstRow(before.ingredient_stock);
    if (toNumber(stock?.quantity_on_hand) > 0) {
      throw new AppError(
        409,
        'INGREDIENT_UNIT_CHANGE_BLOCKED',
        'Unit of measure cannot be changed while stock is on hand.',
      );
    }

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('stock_movements')
      .select('id')
      .eq('ingredient_id', id)
      .limit(1);

    if (error) {
      throw new AppError(
        500,
        'STOCK_HISTORY_CHECK_FAILED',
        'Unable to validate the ingredient stock history.',
      );
    }

    if ((data ?? []).length > 0) {
      throw new AppError(
        409,
        'INGREDIENT_UNIT_CHANGE_BLOCKED',
        'Unit of measure cannot be changed after stock movements have been recorded.',
      );
    }
  }

  private async callReceiveStock(
    id: string,
    input: ReceiveStockInput,
    actor: AuthContext,
  ): Promise<RpcReceiptResult> {
    await this.getRowById(id);

    const client = getSupabaseAdminClient();
    const { data, error } = await client.rpc('record_stock_receiving', {
      p_ingredient_id: id,
      p_quantity: input.quantity,
      p_unit: input.unit ?? null,
      p_supplier_name: input.supplierName ?? null,
      p_total_cost_etb: input.totalCostEtb ?? null,
      p_received_at: input.receivedAt ?? null,
      p_delivery_reference: input.deliveryReference ?? null,
      p_is_partial_delivery: input.isPartialDelivery ?? false,
      p_notes: input.notes ?? null,
      p_idempotency_key: input.idempotencyKey ?? null,
      p_actor_id: actor.userId,
    });

    if (error) {
      throw rpcErrorToAppError(
        error,
        'STOCK_RECEIVING_FAILED',
        'Unable to record the stock receipt.',
      );
    }

    const result = asRecord(data);
    if (typeof result.receiptId !== 'string') {
      throw new AppError(
        500,
        'STOCK_RECEIVING_FAILED',
        'Unable to read the stock receipt result.',
      );
    }

    return {
      receiptId: result.receiptId,
      ingredientId:
        typeof result.ingredientId === 'string' ? result.ingredientId : id,
      quantityOnHand: toNumber(result.quantityOnHand as number | string),
      replayed: result.replayed === true,
    };
  }

  private async callAdjustStock(
    targetType: 'ingredient' | 'product',
    targetId: string,
    input: AdjustStockInput,
    actor: AuthContext,
  ): Promise<StockOperationResultDto> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client.rpc('record_inventory_adjustment', {
      p_target_type: targetType,
      p_target_id: targetId,
      p_mode: input.mode,
      p_movement_type: input.movementType,
      p_quantity: input.quantity,
      p_unit: input.unit ?? null,
      p_reason: input.reason,
      p_idempotency_key: input.idempotencyKey ?? null,
      p_actor_id: actor.userId,
    });

    if (error) {
      throw rpcErrorToAppError(
        error,
        'INVENTORY_ADJUSTMENT_FAILED',
        'Unable to record the inventory adjustment.',
      );
    }

    const result = asRecord(data);
    const movementId =
      typeof result.movementId === 'string' ? result.movementId : null;
    const resultTargetType =
      result.targetType === 'product' ? 'product' : targetType;

    return {
      movementId,
      targetType: resultTargetType,
      targetId:
        typeof result.targetId === 'string' ? result.targetId : targetId,
      quantityOnHand: toNumber(result.quantityOnHand as number | string),
      changed: result.changed === true,
      replayed: result.replayed === true,
    };
  }

  private async getReceiptById(id: string): Promise<StockReceiptDto> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('stock_receipts')
      .select(STOCK_RECEIPT_COLUMNS)
      .eq('id', id)
      .maybeSingle();

    if (error) {
      throw new AppError(
        500,
        'STOCK_RECEIPT_LOOKUP_FAILED',
        'Unable to load the stock receipt.',
      );
    }

    if (!data) {
      throw new AppError(404, 'STOCK_RECEIPT_NOT_FOUND', 'Stock receipt not found.');
    }

    return mapStockReceiptRow(data as StockReceiptRow);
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

    if (query.categoryId) {
      request = request.eq('category_id', query.categoryId);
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

    let ingredients = ((data ?? []) as IngredientRow[])
      .map(mapIngredientRow)
      .map((ingredient) => this.presentIngredient(ingredient, actor));

    if (query.lowStock) {
      ingredients = ingredients.filter((ingredient) => ingredient.isLowStock);
    }

    return ingredients;
  }

  async getById(id: string, actor: AuthContext): Promise<IngredientDto> {
    const row = this.assertVisible(await this.getRowById(id), actor);
    return this.presentIngredient(mapIngredientRow(row), actor);
  }

  async create(
    input: CreateIngredientBody,
    actor: AuthContext,
  ): Promise<IngredientDto> {
    await this.assertNameAvailable(input.name);

    if (input.categoryId) {
      await this.assertCategoryCompatible(input.categoryId, input.departmentScope);
    }

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('ingredients')
      .insert({
        name: input.name,
        department_scope: input.departmentScope,
        category_id: input.categoryId ?? null,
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
        categoryId: ingredient.categoryId,
        unitOfMeasure: ingredient.unitOfMeasure,
        lowStockThreshold: ingredient.lowStockThreshold,
      },
    });

    return this.presentIngredient(ingredient, actor);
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

    const nextScope = input.departmentScope ?? before.department_scope;

    if (
      input.categoryId !== undefined &&
      input.categoryId !== null &&
      input.categoryId !== before.category_id
    ) {
      await this.assertCategoryCompatible(input.categoryId, nextScope);
    } else if (
      input.departmentScope !== undefined &&
      input.departmentScope !== before.department_scope &&
      before.category_id
    ) {
      await this.assertCategoryCompatible(before.category_id, input.departmentScope);
    }

    if (
      input.unitOfMeasure !== undefined &&
      input.unitOfMeasure !== before.unit_of_measure
    ) {
      await this.assertUnitChangeAllowed(id, before);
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
    if (input.categoryId !== undefined) {
      updates.category_id = input.categoryId;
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
          categoryId: before.category_id,
          unitOfMeasure: before.unit_of_measure,
          lowStockThreshold: before.low_stock_threshold,
        },
        after: {
          name: ingredient.name,
          departmentScope: ingredient.departmentScope,
          categoryId: ingredient.categoryId,
          unitOfMeasure: ingredient.unitOfMeasure,
          lowStockThreshold: ingredient.lowStockThreshold,
        },
      },
    });

    return this.presentIngredient(ingredient, actor);
  }

  async setStatus(
    id: string,
    input: IngredientStatusBody,
    actor: AuthContext,
  ): Promise<IngredientDto> {
    const before = await this.getRowById(id);
    if (before.is_active === input.isActive) {
      return this.presentIngredient(mapIngredientRow(before), actor);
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

    return this.presentIngredient(
      mapIngredientRow(await this.getRowById(id)),
      actor,
    );
  }

  async recordPurchase(
    id: string,
    input: IngredientPurchaseBody,
    actor: AuthContext,
  ): Promise<IngredientDto> {
    await this.callReceiveStock(
      id,
      {
        quantity: input.quantity,
        unit: input.unit ?? null,
        supplierName: input.supplierName ?? null,
        totalCostEtb: input.totalCostEtb ?? null,
        receivedAt: input.receivedAt ?? null,
        deliveryReference: input.deliveryReference ?? null,
        isPartialDelivery: input.isPartialDelivery ?? false,
        notes: input.notes ?? input.reason ?? null,
        idempotencyKey: input.idempotencyKey ?? null,
      },
      actor,
    );

    return this.presentIngredient(mapIngredientRow(await this.getRowById(id)), actor);
  }

  async adjustStock(
    id: string,
    input: IngredientAdjustmentBody,
    actor: AuthContext,
  ): Promise<IngredientDto> {
    await this.getRowById(id);

    await this.callAdjustStock(
      'ingredient',
      id,
      {
        mode: 'set',
        movementType: 'adjustment',
        quantity: input.newQuantity,
        unit: input.unit ?? null,
        reason: input.reason,
        idempotencyKey: input.idempotencyKey ?? null,
      },
      actor,
    );

    return this.presentIngredient(mapIngredientRow(await this.getRowById(id)), actor);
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

    return ((data ?? []) as StockMovementRow[])
      .map(mapStockMovementRow)
      .map((movement) => this.presentMovement(movement, actor));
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

    await this.callAdjustStock(
      'product',
      productId,
      {
        mode: 'set',
        movementType: 'adjustment',
        quantity: input.newQuantity,
        unit: input.unit ?? null,
        reason: input.reason,
        idempotencyKey: input.idempotencyKey ?? null,
      },
      actor,
    );

    return this.getProductStockById(productId);
  }

  // -------------------------------------------------------------------------
  // Phase 10: inventory categories
  // -------------------------------------------------------------------------

  async listCategories(
    actor: AuthContext,
    query: ListInventoryCategoriesQuery,
  ): Promise<CategoryDto[]> {
    const client = getSupabaseAdminClient();
    let request = client
      .from('inventory_categories')
      .select(INVENTORY_CATEGORY_COLUMNS);

    if (actor.role === 'admin') {
      if (query.scope) {
        request = request.eq('department_scope', query.scope);
      }
      if (query.isActive !== undefined) {
        request = request.eq('is_active', query.isActive);
      }
    } else {
      if (query.isActive === false) {
        return [];
      }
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

    const { data, error } = await request
      .order('sort_order', { ascending: true })
      .order('name', { ascending: true });

    if (error) {
      throw new AppError(
        500,
        'INVENTORY_CATEGORY_LIST_FAILED',
        'Unable to load inventory categories.',
      );
    }

    const { data: itemRows, error: itemError } = await client
      .from('ingredients')
      .select('category_id')
      .not('category_id', 'is', null);

    if (itemError) {
      throw new AppError(
        500,
        'INVENTORY_CATEGORY_COUNT_FAILED',
        'Unable to count inventory category items.',
      );
    }

    const counts = new Map<string, number>();
    for (const row of (itemRows ?? []) as Array<{ category_id: string }>) {
      counts.set(row.category_id, (counts.get(row.category_id) ?? 0) + 1);
    }

    return ((data ?? []) as InventoryCategoryRow[]).map((row) =>
      mapCategoryRow(row, counts.get(row.id) ?? 0),
    );
  }

  async createCategory(
    input: CreateInventoryCategoryBody,
    actor: AuthContext,
  ): Promise<CategoryDto> {
    await this.assertCategoryNameAvailable(input.name);

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('inventory_categories')
      .insert({
        name: input.name,
        department_scope: input.departmentScope,
        description: input.description ?? null,
        sort_order: input.sortOrder ?? 0,
        is_active: input.isActive ?? true,
        created_by: actor.userId,
      })
      .select('id')
      .single();

    if (error || !data) {
      if (isUniqueViolation(error)) {
        throw new AppError(
          409,
          'DUPLICATE_INVENTORY_CATEGORY_NAME',
          'An inventory category with this name already exists.',
        );
      }
      throw new AppError(
        500,
        'INVENTORY_CATEGORY_CREATE_FAILED',
        'Unable to create the inventory category.',
      );
    }

    const category = mapCategoryRow(
      await this.getCategoryRowById((data as { id: string }).id),
      0,
    );

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'inventory.category.created',
      entityType: 'inventory_category',
      entityId: category.id,
      metadata: {
        name: category.name,
        departmentScope: category.departmentScope,
        isActive: category.isActive,
      },
    });

    return category;
  }

  async updateCategory(
    id: string,
    input: UpdateInventoryCategoryBody,
    actor: AuthContext,
  ): Promise<CategoryDto> {
    const before = await this.getCategoryRowById(id);

    if (input.name !== undefined && input.name !== before.name) {
      await this.assertCategoryNameAvailable(input.name, id);
    }

    const client = getSupabaseAdminClient();

    if (
      input.departmentScope !== undefined &&
      input.departmentScope !== before.department_scope &&
      input.departmentScope !== 'shared'
    ) {
      const { data, error } = await client
        .from('ingredients')
        .select('department_scope')
        .eq('category_id', id);

      if (error) {
        throw new AppError(
          500,
          'INVENTORY_CATEGORY_SCOPE_CHECK_FAILED',
          'Unable to validate inventory category items.',
        );
      }

      const hasIncompatible = ((data ?? []) as Array<{
        department_scope: string;
      }>).some((row) => row.department_scope !== input.departmentScope);

      if (hasIncompatible) {
        throw new AppError(
          409,
          'INVENTORY_CATEGORY_SCOPE_CONFLICT',
          'The category contains items that are incompatible with the new scope.',
        );
      }
    }

    const updates: Record<string, unknown> = {};
    if (input.name !== undefined) {
      updates.name = input.name;
    }
    if (input.departmentScope !== undefined) {
      updates.department_scope = input.departmentScope;
    }
    if (input.description !== undefined) {
      updates.description = input.description;
    }
    if (input.sortOrder !== undefined) {
      updates.sort_order = input.sortOrder;
    }

    const { error } = await client
      .from('inventory_categories')
      .update(updates)
      .eq('id', id);

    if (error) {
      if (isUniqueViolation(error)) {
        throw new AppError(
          409,
          'DUPLICATE_INVENTORY_CATEGORY_NAME',
          'An inventory category with this name already exists.',
        );
      }
      throw new AppError(
        500,
        'INVENTORY_CATEGORY_UPDATE_FAILED',
        'Unable to update the inventory category.',
      );
    }

    const { count, error: countError } = await client
      .from('ingredients')
      .select('id', { count: 'exact', head: true })
      .eq('category_id', id);

    if (countError) {
      throw new AppError(
        500,
        'INVENTORY_CATEGORY_COUNT_FAILED',
        'Unable to count inventory category items.',
      );
    }

    const category = mapCategoryRow(await this.getCategoryRowById(id), count ?? 0);

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'inventory.category.updated',
      entityType: 'inventory_category',
      entityId: id,
      metadata: {
        before: {
          name: before.name,
          departmentScope: before.department_scope,
          description: before.description,
          sortOrder: before.sort_order,
        },
        after: {
          name: category.name,
          departmentScope: category.departmentScope,
          description: category.description,
          sortOrder: category.sortOrder,
        },
      },
    });

    return category;
  }

  async setCategoryStatus(
    id: string,
    input: InventoryCategoryStatusBody,
    actor: AuthContext,
  ): Promise<CategoryDto> {
    const before = await this.getCategoryRowById(id);
    if (before.is_active === input.isActive) {
      const { count, error } = await getSupabaseAdminClient()
        .from('ingredients')
        .select('id', { count: 'exact', head: true })
        .eq('category_id', id);
      if (error) {
        throw new AppError(
          500,
          'INVENTORY_CATEGORY_COUNT_FAILED',
          'Unable to count inventory category items.',
        );
      }
      return mapCategoryRow(before, count ?? 0);
    }

    const client = getSupabaseAdminClient();
    const { error } = await client
      .from('inventory_categories')
      .update({ is_active: input.isActive })
      .eq('id', id);

    if (error) {
      throw new AppError(
        500,
        'INVENTORY_CATEGORY_STATUS_FAILED',
        'Unable to update the inventory category status.',
      );
    }

    const { count, error: countError } = await client
      .from('ingredients')
      .select('id', { count: 'exact', head: true })
      .eq('category_id', id);

    if (countError) {
      throw new AppError(
        500,
        'INVENTORY_CATEGORY_COUNT_FAILED',
        'Unable to count inventory category items.',
      );
    }

    const category = mapCategoryRow(await this.getCategoryRowById(id), count ?? 0);

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'inventory.category.status.changed',
      entityType: 'inventory_category',
      entityId: id,
      metadata: { before: before.is_active, after: input.isActive },
    });

    return category;
  }

  // -------------------------------------------------------------------------
  // Phase 10: receiving and receipts
  // -------------------------------------------------------------------------

  async recordReceipt(
    id: string,
    input: RecordReceiptBody,
    actor: AuthContext,
  ): Promise<ReceiptResult> {
    const rpc = await this.callReceiveStock(
      id,
      {
        quantity: input.quantity,
        unit: input.unit ?? null,
        supplierName: input.supplierName ?? null,
        totalCostEtb: input.totalCostEtb ?? null,
        receivedAt: input.receivedAt ?? null,
        deliveryReference: input.deliveryReference ?? null,
        isPartialDelivery: input.isPartialDelivery ?? false,
        notes: input.notes ?? null,
        idempotencyKey: input.idempotencyKey,
      },
      actor,
    );

    const [receipt, row] = await Promise.all([
      this.getReceiptById(rpc.receiptId),
      this.getRowById(id),
    ]);

    return {
      receipt,
      ingredient: this.presentIngredient(mapIngredientRow(row), actor),
      replayed: rpc.replayed,
    };
  }

  async listReceipts(
    _actor: AuthContext,
    query: ListReceiptsQuery,
  ): Promise<StockReceiptDto[]> {
    const client = getSupabaseAdminClient();
    let request = client.from('stock_receipts').select(STOCK_RECEIPT_COLUMNS);

    if (query.ingredientId) {
      request = request.eq('ingredient_id', query.ingredientId);
    }

    const { data, error } = await request
      .order('received_at', { ascending: false })
      .limit(query.limit);

    if (error) {
      throw new AppError(
        500,
        'STOCK_RECEIPT_LIST_FAILED',
        'Unable to load stock receipts.',
      );
    }

    return ((data ?? []) as StockReceiptRow[]).map(mapStockReceiptRow);
  }

  // -------------------------------------------------------------------------
  // Phase 10: adjustments and wastage
  // -------------------------------------------------------------------------

  async adjustIngredient(
    id: string,
    input: RecordInventoryAdjustmentBody,
    actor: AuthContext,
  ): Promise<IngredientAdjustmentResult> {
    await this.getRowById(id);

    const operation = await this.callAdjustStock(
      'ingredient',
      id,
      {
        mode: input.mode,
        movementType: input.movementType,
        quantity: input.quantity,
        unit: input.unit ?? null,
        reason: input.reason,
        idempotencyKey: input.idempotencyKey,
      },
      actor,
    );

    const ingredient = this.presentIngredient(
      mapIngredientRow(await this.getRowById(id)),
      actor,
    );

    return { ingredient, operation };
  }

  async adjustProductStockDetailed(
    productId: string,
    input: RecordInventoryAdjustmentBody,
    actor: AuthContext,
  ): Promise<ProductStockAdjustmentResult> {
    await this.getProductStockById(productId);

    const operation = await this.callAdjustStock(
      'product',
      productId,
      {
        mode: input.mode,
        movementType: input.movementType,
        quantity: input.quantity,
        unit: input.unit ?? null,
        reason: input.reason,
        idempotencyKey: input.idempotencyKey,
      },
      actor,
    );

    const productStock = await this.getProductStockById(productId);
    return { productStock, operation };
  }

  // -------------------------------------------------------------------------
  // Phase 10: movement history and reversals
  // -------------------------------------------------------------------------

  async listAllMovements(
    actor: AuthContext,
    query: ListAllMovementsQuery,
  ): Promise<StockMovementDto[]> {
    const client = getSupabaseAdminClient();
    let request = client.from('stock_movements').select(STOCK_MOVEMENT_COLUMNS);

    if (actor.role !== 'admin') {
      const { data: ingredientRows, error: ingredientError } = await client
        .from('ingredients')
        .select('id')
        .eq('is_active', true)
        .in('department_scope', ['bakery', 'shared']);

      if (ingredientError) {
        throw new AppError(
          500,
          'STOCK_MOVEMENT_LIST_FAILED',
          'Unable to resolve visible stock movements.',
        );
      }

      const ingredientIds = ((ingredientRows ?? []) as Array<{ id: string }>).map(
        (row) => row.id,
      );
      const categoryIds = await this.bakeryCategoryIds();
      const productIds: string[] = [];

      if (categoryIds.length > 0) {
        const { data: productRows, error: productError } = await client
          .from('products')
          .select('id')
          .in('category_id', categoryIds);

        if (productError) {
          throw new AppError(
            500,
            'STOCK_MOVEMENT_LIST_FAILED',
            'Unable to resolve visible stock movements.',
          );
        }

        productIds.push(
          ...((productRows ?? []) as Array<{ id: string }>).map((row) => row.id),
        );
      }

      if (ingredientIds.length === 0 && productIds.length === 0) {
        return [];
      }

      if (ingredientIds.length > 0 && productIds.length > 0) {
        request = request.or(
          `ingredient_id.in.(${ingredientIds.join(',')}),product_id.in.(${productIds.join(',')})`,
        );
      } else if (ingredientIds.length > 0) {
        request = request.in('ingredient_id', ingredientIds);
      } else {
        request = request.in('product_id', productIds);
      }
    }

    if (query.itemType === 'ingredient') {
      request = request.not('ingredient_id', 'is', null);
    } else if (query.itemType === 'product') {
      request = request.not('product_id', 'is', null);
    }

    if (query.itemId) {
      if (query.itemType === 'ingredient') {
        request = request.eq('ingredient_id', query.itemId);
      } else if (query.itemType === 'product') {
        request = request.eq('product_id', query.itemId);
      } else {
        request = request.or(
          `ingredient_id.eq.${query.itemId},product_id.eq.${query.itemId}`,
        );
      }
    }

    if (query.movementType) {
      request = request.eq('movement_type', query.movementType);
    }

    const { data, error } = await request
      .order('created_at', { ascending: false })
      .limit(query.limit);

    if (error) {
      throw new AppError(
        500,
        'STOCK_MOVEMENT_LIST_FAILED',
        'Unable to load stock movements.',
      );
    }

    return ((data ?? []) as StockMovementRow[])
      .map(mapStockMovementRow)
      .map((movement) => this.presentMovement(movement, actor));
  }

  async reverseMovement(
    movementId: string,
    input: ReverseMovementBody,
    actor: AuthContext,
  ): Promise<ReversalOperationResultDto> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client.rpc('reverse_stock_movement', {
      p_movement_id: movementId,
      p_reason: input.reason,
      p_idempotency_key: input.idempotencyKey,
      p_actor_id: actor.userId,
    });

    if (error) {
      throw rpcErrorToAppError(
        error,
        'MOVEMENT_REVERSAL_FAILED',
        'Unable to reverse the stock movement.',
      );
    }

    const result = asRecord(data);
    if (
      typeof result.movementId !== 'string' ||
      typeof result.reversedMovementId !== 'string'
    ) {
      throw new AppError(
        500,
        'MOVEMENT_REVERSAL_FAILED',
        'Unable to read the movement reversal result.',
      );
    }

    return {
      movementId: result.movementId,
      reversedMovementId: result.reversedMovementId,
      targetType: result.targetType === 'product' ? 'product' : 'ingredient',
      targetId: typeof result.targetId === 'string' ? result.targetId : '',
      quantityOnHand: toNumber(result.quantityOnHand as number | string),
      replayed: result.replayed === true,
    };
  }

  // -------------------------------------------------------------------------
  // Phase 10: low stock, valuation, summary
  // -------------------------------------------------------------------------

  async listLowStock(
    actor: AuthContext,
    query: LowStockQuery,
  ): Promise<LowStockAlertDto[]> {
    if (
      actor.role !== 'admin' &&
      actor.role !== 'baker' &&
      actor.role !== 'bakery_cashier' &&
      actor.role !== 'drinks_cashier'
    ) {
      return [];
    }

    const client = getSupabaseAdminClient();
    let request = client
      .from('low_stock_alerts')
      .select(LOW_STOCK_ALERT_COLUMNS)
      .eq('status', query.status);

    if (query.itemType) {
      request = request.eq('item_type', query.itemType);
    }

    if (actor.role === 'bakery_cashier') {
      request = request.eq('item_type', 'product');
    } else if (actor.role === 'drinks_cashier') {
      request = request.eq('item_type', 'ingredient');
    }

    const needsPostFilter =
      actor.role === 'baker' || actor.role === 'drinks_cashier';
    const fetchLimit = needsPostFilter ? 500 : query.limit;

    const { data, error } = await request
      .order('triggered_at', { ascending: false })
      .limit(fetchLimit);

    if (error) {
      throw new AppError(
        500,
        'LOW_STOCK_ALERT_LIST_FAILED',
        'Unable to load low-stock alerts.',
      );
    }

    let rows = (data ?? []) as LowStockAlertRow[];

    if (actor.role === 'baker') {
      rows = rows.filter((row) => {
        if (row.item_type === 'product') {
          return true;
        }
        const scope = firstRow(row.ingredient)?.department_scope;
        return scope === 'bakery' || scope === 'shared';
      });
    } else if (actor.role === 'drinks_cashier') {
      rows = rows.filter((row) => {
        const scope = firstRow(row.ingredient)?.department_scope;
        return scope === 'drinks' || scope === 'shared';
      });
    }

    return rows.slice(0, query.limit).map(mapLowStockAlertRow);
  }

  async getValuation(_actor: AuthContext): Promise<StockValuationDto> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('ingredients')
      .select(INGREDIENT_COLUMNS)
      .order('name', { ascending: true });

    if (error) {
      throw new AppError(
        500,
        'STOCK_VALUATION_FAILED',
        'Unable to calculate stock valuation.',
      );
    }

    const ingredients = ((data ?? []) as IngredientRow[])
      .map(mapIngredientRow)
      .filter((item) => item.isActive || item.quantityOnHand > 0);

    const items: StockValuationItemDto[] = ingredients.map((item) => {
      const averageCost = item.averageUnitCostEtb;
      const latestCost = item.latestUnitCostEtb;
      const unitCost = averageCost ?? latestCost;
      const costSource =
        averageCost !== null
          ? 'average'
          : latestCost !== null
            ? 'latest'
            : 'none';

      return {
        itemType: 'ingredient',
        itemId: item.id,
        name: item.name,
        unitOfMeasure: item.unitOfMeasure,
        quantityOnHand: item.quantityOnHand,
        unitCostEtb: unitCost,
        valueEtb:
          unitCost === null ? null : roundMoney(item.quantityOnHand * unitCost),
        costSource,
      };
    });

    const itemsWithCost = items.filter((item) => item.unitCostEtb !== null).length;
    const totalValueEtb = roundMoney(
      items.reduce((total, item) => total + (item.valueEtb ?? 0), 0),
    );

    return {
      totalItems: items.length,
      itemsWithCost,
      itemsMissingCost: items.length - itemsWithCost,
      totalValueEtb,
      items,
    };
  }

  async getSummary(actor: AuthContext): Promise<InventorySummaryDto> {
    const client = getSupabaseAdminClient();

    const [ingredients, productStock, categories, alertsResult, valuation, recentMovements] =
      await Promise.all([
        this.list(actor, {}),
        this.listProductStock(actor),
        this.listCategories(actor, {}),
        client
          .from('low_stock_alerts')
          .select('id', { count: 'exact', head: true })
          .eq('status', 'active'),
        this.getValuation(actor),
        this.listAllMovements(actor, { limit: 8 }),
      ]);

    if (alertsResult.error) {
      throw new AppError(
        500,
        'INVENTORY_SUMMARY_FAILED',
        'Unable to load the inventory summary.',
      );
    }

    return {
      totalIngredients: ingredients.length,
      activeIngredients: ingredients.filter((item) => item.isActive).length,
      totalFinishedProducts: productStock.length,
      lowStockIngredients: ingredients.filter(
        (item) => item.isActive && item.isLowStock,
      ).length,
      lowStockProducts: productStock.filter(
        (item) => item.isActive && item.isLowStock,
      ).length,
      activeAlerts: alertsResult.count ?? 0,
      totalCategories: categories.length,
      totalValuationEtb: valuation.totalValueEtb,
      recentMovements,
    };
  }
}

export const inventoryService = new SupabaseInventoryService();
