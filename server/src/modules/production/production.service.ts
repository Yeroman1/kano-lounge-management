import { getSupabaseAdminClient } from '../../config/supabase';
import { AppError } from '../../utils/appError';
import { rpcErrorToAppError } from '../../utils/rpcError';
import { writeAuditLog } from '../audit/audit.service';
import { AuthContext } from '../auth/auth.service';
import {
  firstRow,
  mapStockMovementRow,
  STOCK_MOVEMENT_COLUMNS,
  StockMovementDto,
  StockMovementRow,
} from '../inventory/inventory.types';
import { PaginationDto } from '../menu/menu.types';
import {
  CancelBatchBody,
  CompleteBatchBody,
  CreateBatchBody,
  ListBatchesQuery,
  SaveConsumptionsBody,
  UpdateBatchBody,
} from './production.schemas';
import {
  mapProductionBatchRow,
  PRODUCTION_BATCH_COLUMNS,
  ProductionBatchDto,
  ProductionBatchRow,
} from './production.types';

export interface ListBatchesResult {
  batches: ProductionBatchDto[];
  pagination: PaginationDto;
}

export interface ProductionService {
  list(actor: AuthContext, query: ListBatchesQuery): Promise<ListBatchesResult>;
  getById(id: string, actor: AuthContext): Promise<ProductionBatchDto>;
  create(input: CreateBatchBody, actor: AuthContext): Promise<ProductionBatchDto>;
  update(
    id: string,
    input: UpdateBatchBody,
    actor: AuthContext,
  ): Promise<ProductionBatchDto>;
  start(id: string, actor: AuthContext): Promise<ProductionBatchDto>;
  saveConsumptions(
    id: string,
    input: SaveConsumptionsBody,
    actor: AuthContext,
  ): Promise<ProductionBatchDto>;
  complete(
    id: string,
    input: CompleteBatchBody,
    actor: AuthContext,
  ): Promise<ProductionBatchDto>;
  cancel(
    id: string,
    input: CancelBatchBody,
    actor: AuthContext,
  ): Promise<ProductionBatchDto>;
  listMovements(
    id: string,
    actor: AuthContext,
  ): Promise<StockMovementDto[]>;
}

interface ProductLookupRow {
  id: string;
  name: string;
  unit_of_measure: string;
  track_finished_stock: boolean;
  category?:
    | { department: string }
    | Array<{ department: string }>
    | null;
}

interface RecipeVersionLookupRow {
  id: string;
  status: string;
  recipe?:
    | { product_id: string }
    | Array<{ product_id: string }>
    | null;
}

export class SupabaseProductionService implements ProductionService {
  private async getRowById(id: string): Promise<ProductionBatchRow> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('production_batches')
      .select(PRODUCTION_BATCH_COLUMNS)
      .eq('id', id)
      .maybeSingle();

    if (error) {
      throw new AppError(
        500,
        'PRODUCTION_BATCH_LOOKUP_FAILED',
        'Unable to load the production batch.',
      );
    }

    if (!data) {
      throw new AppError(
        404,
        'PRODUCTION_BATCH_NOT_FOUND',
        'Production batch not found.',
      );
    }

    return data as ProductionBatchRow;
  }

  private async assertBakeryProduct(productId: string): Promise<ProductLookupRow> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('products')
      .select(
        'id, name, unit_of_measure, track_finished_stock, category:categories(department)',
      )
      .eq('id', productId)
      .maybeSingle();

    if (error) {
      throw new AppError(
        500,
        'PRODUCT_LOOKUP_FAILED',
        'Unable to load the product.',
      );
    }

    if (!data) {
      throw new AppError(404, 'PRODUCT_NOT_FOUND', 'Product not found.');
    }

    const product = data as ProductLookupRow;
    const category = firstRow(product.category);

    if (
      !category ||
      category.department !== 'bakery' ||
      !product.track_finished_stock
    ) {
      throw new AppError(
        400,
        'PRODUCTION_REQUIRES_TRACKED_BAKERY_PRODUCT',
        'Production batches require a tracked bakery product.',
      );
    }

    return product;
  }

  private async assertActiveRecipeVersion(
    versionId: string,
    productId: string,
  ): Promise<void> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('recipe_versions')
      .select('id, status, recipe:recipes(product_id)')
      .eq('id', versionId)
      .maybeSingle();

    if (error) {
      throw new AppError(
        500,
        'RECIPE_VERSION_LOOKUP_FAILED',
        'Unable to load the recipe version.',
      );
    }

    if (!data) {
      throw new AppError(
        400,
        'RECIPE_VERSION_NOT_FOUND',
        'The selected recipe version does not exist.',
      );
    }

    const row = data as RecipeVersionLookupRow;
    const recipe = firstRow(row.recipe);

    if (!recipe || recipe.product_id !== productId) {
      throw new AppError(
        400,
        'RECIPE_VERSION_MISMATCH',
        'The selected recipe version does not belong to this product.',
      );
    }

    if (row.status !== 'active') {
      throw new AppError(
        400,
        'RECIPE_VERSION_NOT_ACTIVE',
        'Only an active recipe version can be used for a new batch.',
      );
    }
  }

  private assertOwnedEditable(
    batch: ProductionBatchRow,
    actor: AuthContext,
  ): void {
    if (batch.baker_id !== actor.userId) {
      throw new AppError(
        403,
        'FORBIDDEN',
        'You can only change your own production batches.',
      );
    }

    if (batch.status !== 'draft' && batch.status !== 'in_progress') {
      throw new AppError(
        409,
        'BATCH_NOT_EDITABLE',
        'This production batch can no longer be edited.',
      );
    }
  }

  async list(
    _actor: AuthContext,
    query: ListBatchesQuery,
  ): Promise<ListBatchesResult> {
    const client = getSupabaseAdminClient();
    let request = client
      .from('production_batches')
      .select(PRODUCTION_BATCH_COLUMNS, { count: 'exact' });

    if (query.status) {
      request = request.eq('status', query.status);
    }
    if (query.productId) {
      request = request.eq('product_id', query.productId);
    }
    if (query.bakerId) {
      request = request.eq('baker_id', query.bakerId);
    }
    if (query.from) {
      request = request.gte('produced_at', query.from.toISOString());
    }
    if (query.to) {
      request = request.lte('produced_at', query.to.toISOString());
    }

    request = request
      .order('produced_at', { ascending: false })
      .order('created_at', { ascending: false })
      .range(
        (query.page - 1) * query.pageSize,
        query.page * query.pageSize - 1,
      );

    const { data, error, count } = await request;

    if (error) {
      throw new AppError(
        500,
        'PRODUCTION_BATCH_LIST_FAILED',
        'Unable to load production batches.',
      );
    }

    const total = count ?? 0;

    return {
      batches: ((data ?? []) as ProductionBatchRow[]).map(
        mapProductionBatchRow,
      ),
      pagination: {
        page: query.page,
        pageSize: query.pageSize,
        total,
        totalPages: total === 0 ? 0 : Math.ceil(total / query.pageSize),
      },
    };
  }

  async getById(id: string, _actor: AuthContext): Promise<ProductionBatchDto> {
    return mapProductionBatchRow(await this.getRowById(id));
  }

  async create(
    input: CreateBatchBody,
    actor: AuthContext,
  ): Promise<ProductionBatchDto> {
    const product = await this.assertBakeryProduct(input.productId);

    if (input.recipeVersionId) {
      await this.assertActiveRecipeVersion(
        input.recipeVersionId,
        input.productId,
      );
    }

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('production_batches')
      .insert({
        product_id: input.productId,
        baker_id: actor.userId,
        planned_quantity: input.plannedQuantity,
        recipe_version_id: input.recipeVersionId ?? null,
        product_name_snapshot: product.name,
        product_unit_snapshot: product.unit_of_measure,
        notes: input.notes ?? null,
        status: 'draft',
      })
      .select('id')
      .single();

    if (error || !data) {
      throw new AppError(
        500,
        'PRODUCTION_BATCH_CREATE_FAILED',
        'Unable to create the production batch.',
      );
    }

    const batchId = (data as { id: string }).id;
    const batch = mapProductionBatchRow(await this.getRowById(batchId));

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'production.batch.created',
      entityType: 'production_batch',
      entityId: batchId,
      metadata: {
        batchCode: batch.batchCode,
        productId: batch.productId,
        plannedQuantity: batch.plannedQuantity,
        recipeVersionId: batch.recipeVersionId,
      },
    });

    return batch;
  }

  async update(
    id: string,
    input: UpdateBatchBody,
    actor: AuthContext,
  ): Promise<ProductionBatchDto> {
    const before = await this.getRowById(id);
    this.assertOwnedEditable(before, actor);

    if (input.recipeVersionId !== undefined && input.recipeVersionId !== null) {
      await this.assertActiveRecipeVersion(input.recipeVersionId, before.product_id);
    }

    const effectiveActual =
      input.actualQuantity ?? Number(before.actual_quantity);
    const effectiveWastage =
      input.wastageQuantity ?? Number(before.wastage_quantity);

    if (effectiveWastage > effectiveActual) {
      throw new AppError(
        400,
        'WASTAGE_EXCEEDS_ACTUAL',
        'Wastage quantity cannot exceed the actual produced quantity.',
      );
    }

    const updates: Record<string, unknown> = {};
    if (input.plannedQuantity !== undefined) {
      updates.planned_quantity = input.plannedQuantity;
    }
    if (input.actualQuantity !== undefined) {
      updates.actual_quantity = input.actualQuantity;
    }
    if (input.wastageQuantity !== undefined) {
      updates.wastage_quantity = input.wastageQuantity;
    }
    if (input.recipeVersionId !== undefined) {
      updates.recipe_version_id = input.recipeVersionId;
    }
    if (input.notes !== undefined) {
      updates.notes = input.notes;
    }

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('production_batches')
      .update(updates)
      .eq('id', id)
      .eq('baker_id', actor.userId)
      .in('status', ['draft', 'in_progress'])
      .select('id');

    if (error) {
      throw new AppError(
        500,
        'PRODUCTION_BATCH_UPDATE_FAILED',
        'Unable to update the production batch.',
      );
    }

    if (!data || data.length === 0) {
      throw new AppError(
        409,
        'BATCH_STATE_CHANGED',
        'The batch changed before the update could be applied. Refresh and try again.',
      );
    }

    const batch = mapProductionBatchRow(await this.getRowById(id));

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'production.batch.updated',
      entityType: 'production_batch',
      entityId: id,
      metadata: { updates },
    });

    return batch;
  }

  async start(id: string, actor: AuthContext): Promise<ProductionBatchDto> {
    const batch = await this.getRowById(id);
    this.assertOwnedEditable(batch, actor);

    if (batch.status !== 'draft') {
      throw new AppError(
        409,
        'BATCH_ALREADY_STARTED',
        'This production batch is already in progress.',
      );
    }

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('production_batches')
      .update({ status: 'in_progress', started_at: new Date().toISOString() })
      .eq('id', id)
      .eq('baker_id', actor.userId)
      .eq('status', 'draft')
      .select('id');

    if (error) {
      throw new AppError(
        500,
        'PRODUCTION_BATCH_START_FAILED',
        'Unable to start the production batch.',
      );
    }

    if (!data || data.length === 0) {
      throw new AppError(
        409,
        'BATCH_STATE_CHANGED',
        'The batch changed before it could be started. Refresh and try again.',
      );
    }

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'production.batch.started',
      entityType: 'production_batch',
      entityId: id,
      metadata: { batchCode: batch.batch_code },
    });

    return mapProductionBatchRow(await this.getRowById(id));
  }

  async saveConsumptions(
    id: string,
    input: SaveConsumptionsBody,
    actor: AuthContext,
  ): Promise<ProductionBatchDto> {
    const batch = await this.getRowById(id);
    this.assertOwnedEditable(batch, actor);

    const client = getSupabaseAdminClient();
    const { error } = await client.rpc('save_production_batch_consumptions', {
      p_batch_id: id,
      p_actor_id: actor.userId,
      p_items: input.items.map((item) => ({
        ingredientId: item.ingredientId,
        quantityUsed: item.quantityUsed,
      })),
    });

    if (error) {
      throw rpcErrorToAppError(
        error,
        'PRODUCTION_CONSUMPTION_SAVE_FAILED',
        'Unable to save production consumption.',
      );
    }

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'production.batch.consumptions.saved',
      entityType: 'production_batch',
      entityId: id,
      metadata: { itemCount: input.items.length },
    });

    return mapProductionBatchRow(await this.getRowById(id));
  }

  async complete(
    id: string,
    input: CompleteBatchBody,
    actor: AuthContext,
  ): Promise<ProductionBatchDto> {
    const client = getSupabaseAdminClient();
    const { error } = await client.rpc('complete_production_batch', {
      p_batch_id: id,
      p_actor_id: actor.userId,
      p_actual_quantity: input.actualQuantity,
      p_wastage_quantity: input.wastageQuantity ?? 0,
      p_consumptions: input.consumptions
        ? input.consumptions.map((item) => ({
            ingredientId: item.ingredientId,
            quantityUsed: item.quantityUsed,
          }))
        : null,
      p_notes: input.notes ?? null,
    });

    if (error) {
      throw rpcErrorToAppError(
        error,
        'PRODUCTION_BATCH_COMPLETE_FAILED',
        'Unable to complete the production batch.',
      );
    }

    return mapProductionBatchRow(await this.getRowById(id));
  }

  async cancel(
    id: string,
    input: CancelBatchBody,
    actor: AuthContext,
  ): Promise<ProductionBatchDto> {
    const batch = await this.getRowById(id);
    this.assertOwnedEditable(batch, actor);

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('production_batches')
      .update({ status: 'cancelled' })
      .eq('id', id)
      .eq('baker_id', actor.userId)
      .in('status', ['draft', 'in_progress'])
      .select('id');

    if (error) {
      throw new AppError(
        500,
        'PRODUCTION_BATCH_CANCEL_FAILED',
        'Unable to cancel the production batch.',
      );
    }

    if (!data || data.length === 0) {
      throw new AppError(
        409,
        'BATCH_STATE_CHANGED',
        'The batch changed before it could be cancelled. Refresh and try again.',
      );
    }

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'production.batch.cancelled',
      entityType: 'production_batch',
      entityId: id,
      metadata: {
        batchCode: batch.batch_code,
        reason: input.reason ?? null,
      },
    });

    return mapProductionBatchRow(await this.getRowById(id));
  }

  async listMovements(
    id: string,
    _actor: AuthContext,
  ): Promise<StockMovementDto[]> {
    await this.getRowById(id);

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('stock_movements')
      .select(STOCK_MOVEMENT_COLUMNS)
      .eq('reference_type', 'production_batch')
      .eq('reference_id', id)
      .order('created_at', { ascending: false });

    if (error) {
      throw new AppError(
        500,
        'PRODUCTION_MOVEMENT_LIST_FAILED',
        'Unable to load production stock movements.',
      );
    }

    return ((data ?? []) as StockMovementRow[]).map(mapStockMovementRow);
  }
}

export const productionService = new SupabaseProductionService();
