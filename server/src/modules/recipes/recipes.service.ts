import { getSupabaseAdminClient } from '../../config/supabase';
import { AppError } from '../../utils/appError';
import { rpcErrorToAppError } from '../../utils/rpcError';
import { writeAuditLog } from '../audit/audit.service';
import { AuthContext } from '../auth/auth.service';
import { firstRow } from '../inventory/inventory.types';
import {
  CreateRecipeBody,
  CreateRecipeVersionBody,
  UpdateRecipeBody,
  UpdateRecipeVersionBody,
} from './recipes.schemas';
import {
  mapRecipeRow,
  mapRecipeVersionRow,
  RECIPE_COLUMNS,
  RECIPE_VERSION_COLUMNS,
  RecipeDto,
  RecipeRow,
  RecipeVersionDto,
  RecipeVersionRow,
} from './recipes.types';

interface ProductLookupRow {
  id: string;
  name: string;
  category?:
    | { department: string }
    | Array<{ department: string }>
    | null;
}

export interface RecipeService {
  getByProduct(productId: string, actor: AuthContext): Promise<RecipeDto | null>;
  create(input: CreateRecipeBody, actor: AuthContext): Promise<RecipeDto>;
  update(
    id: string,
    input: UpdateRecipeBody,
    actor: AuthContext,
  ): Promise<RecipeDto>;
  listVersions(
    recipeId: string,
    actor: AuthContext,
  ): Promise<RecipeVersionDto[]>;
  getVersion(versionId: string, actor: AuthContext): Promise<RecipeVersionDto>;
  createVersion(
    recipeId: string,
    input: CreateRecipeVersionBody,
    actor: AuthContext,
  ): Promise<RecipeVersionDto>;
  updateVersion(
    versionId: string,
    input: UpdateRecipeVersionBody,
    actor: AuthContext,
  ): Promise<RecipeVersionDto>;
  activateVersion(
    versionId: string,
    actor: AuthContext,
  ): Promise<RecipeVersionDto>;
}

function toRpcItems(
  items: Array<{ ingredientId: string; quantity: number }>,
): Array<{ ingredientId: string; quantity: number }> {
  return items.map((item) => ({
    ingredientId: item.ingredientId,
    quantity: item.quantity,
  }));
}

export class SupabaseRecipeService implements RecipeService {
  private async assertRecipeProduct(productId: string): Promise<ProductLookupRow> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('products')
      .select('id, name, category:categories(department)')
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
      (category.department !== 'bakery' && category.department !== 'drinks')
    ) {
      throw new AppError(
        400,
        'RECIPE_REQUIRES_SUPPORTED_DEPARTMENT',
        'Recipes can only be assigned to bakery or drinks products.',
      );
    }

    return product;
  }

  private async getRecipeRowByProduct(
    productId: string,
  ): Promise<RecipeRow | null> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('recipes')
      .select(RECIPE_COLUMNS)
      .eq('product_id', productId)
      .maybeSingle();

    if (error) {
      throw new AppError(
        500,
        'RECIPE_LOOKUP_FAILED',
        'Unable to load the recipe.',
      );
    }

    return (data as RecipeRow | null) ?? null;
  }

  private async getRecipeRow(id: string): Promise<RecipeRow> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('recipes')
      .select(RECIPE_COLUMNS)
      .eq('id', id)
      .maybeSingle();

    if (error) {
      throw new AppError(
        500,
        'RECIPE_LOOKUP_FAILED',
        'Unable to load the recipe.',
      );
    }

    if (!data) {
      throw new AppError(404, 'RECIPE_NOT_FOUND', 'Recipe not found.');
    }

    return data as RecipeRow;
  }

  private async activeVersionRow(
    recipeId: string,
  ): Promise<RecipeVersionRow | null> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('recipe_versions')
      .select(RECIPE_VERSION_COLUMNS)
      .eq('recipe_id', recipeId)
      .eq('status', 'active')
      .maybeSingle();

    if (error) {
      throw new AppError(
        500,
        'RECIPE_VERSION_LOOKUP_FAILED',
        'Unable to load the recipe version.',
      );
    }

    return (data as RecipeVersionRow | null) ?? null;
  }

  private async getVersionRow(versionId: string): Promise<RecipeVersionRow> {
    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('recipe_versions')
      .select(RECIPE_VERSION_COLUMNS)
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
        404,
        'RECIPE_VERSION_NOT_FOUND',
        'Recipe version not found.',
      );
    }

    return data as RecipeVersionRow;
  }

  async getByProduct(
    productId: string,
    _actor: AuthContext,
  ): Promise<RecipeDto | null> {
    await this.assertRecipeProduct(productId);
    const row = await this.getRecipeRowByProduct(productId);
    if (!row) {
      return null;
    }

    return mapRecipeRow(row, await this.activeVersionRow(row.id));
  }

  async create(
    input: CreateRecipeBody,
    actor: AuthContext,
  ): Promise<RecipeDto> {
    const product = await this.assertRecipeProduct(input.productId);

    const existing = await this.getRecipeRowByProduct(input.productId);
    if (existing) {
      throw new AppError(
        409,
        'RECIPE_ALREADY_EXISTS',
        'This product already has a recipe.',
      );
    }

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('recipes')
      .insert({
        product_id: input.productId,
        name: input.name ?? `${product.name} Recipe`,
        created_by: actor.userId,
      })
      .select('id')
      .single();

    if (error || !data) {
      if (error?.code === '23505') {
        throw new AppError(
          409,
          'RECIPE_ALREADY_EXISTS',
          'This product already has a recipe.',
        );
      }
      throw new AppError(
        500,
        'RECIPE_CREATE_FAILED',
        'Unable to create the recipe.',
      );
    }

    const recipeId = (data as { id: string }).id;

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'recipe.created',
      entityType: 'recipe',
      entityId: recipeId,
      metadata: {
        productId: input.productId,
        name: input.name ?? `${product.name} Recipe`,
      },
    });

    const row = await this.getRecipeRow(recipeId);
    return mapRecipeRow(row, null);
  }

  async update(
    id: string,
    input: UpdateRecipeBody,
    actor: AuthContext,
  ): Promise<RecipeDto> {
    await this.getRecipeRow(id);

    const updates: Record<string, unknown> = {};
    if (input.name !== undefined) {
      updates.name = input.name;
    }
    if (input.isActive !== undefined) {
      updates.is_active = input.isActive;
    }

    const client = getSupabaseAdminClient();
    const { error } = await client.from('recipes').update(updates).eq('id', id);

    if (error) {
      throw new AppError(
        500,
        'RECIPE_UPDATE_FAILED',
        'Unable to update the recipe.',
      );
    }

    await writeAuditLog({
      actorId: actor.userId,
      actorRole: actor.role,
      action: 'recipe.updated',
      entityType: 'recipe',
      entityId: id,
      metadata: updates,
    });

    const row = await this.getRecipeRow(id);
    return mapRecipeRow(row, await this.activeVersionRow(id));
  }

  async listVersions(
    recipeId: string,
    _actor: AuthContext,
  ): Promise<RecipeVersionDto[]> {
    await this.getRecipeRow(recipeId);

    const client = getSupabaseAdminClient();
    const { data, error } = await client
      .from('recipe_versions')
      .select(RECIPE_VERSION_COLUMNS)
      .eq('recipe_id', recipeId)
      .order('version_number', { ascending: false });

    if (error) {
      throw new AppError(
        500,
        'RECIPE_VERSION_LIST_FAILED',
        'Unable to load recipe versions.',
      );
    }

    return ((data ?? []) as RecipeVersionRow[]).map(mapRecipeVersionRow);
  }

  async getVersion(
    versionId: string,
    _actor: AuthContext,
  ): Promise<RecipeVersionDto> {
    return mapRecipeVersionRow(await this.getVersionRow(versionId));
  }

  async createVersion(
    recipeId: string,
    input: CreateRecipeVersionBody,
    actor: AuthContext,
  ): Promise<RecipeVersionDto> {
    await this.getRecipeRow(recipeId);

    const client = getSupabaseAdminClient();
    const { data, error } = await client.rpc('create_recipe_version', {
      p_recipe_id: recipeId,
      p_notes: input.notes ?? null,
      p_items: toRpcItems(input.items),
      p_actor_id: actor.userId,
    });

    if (error) {
      throw rpcErrorToAppError(
        error,
        'RECIPE_VERSION_CREATE_FAILED',
        'Unable to create the recipe version.',
      );
    }

    const versionId = data as string | null;
    if (!versionId) {
      throw new AppError(
        500,
        'RECIPE_VERSION_CREATE_FAILED',
        'Unable to create the recipe version.',
      );
    }

    return this.getVersion(versionId, actor);
  }

  async updateVersion(
    versionId: string,
    input: UpdateRecipeVersionBody,
    actor: AuthContext,
  ): Promise<RecipeVersionDto> {
    const client = getSupabaseAdminClient();
    const { error } = await client.rpc('update_recipe_version', {
      p_version_id: versionId,
      p_notes: input.notes ?? null,
      p_items: toRpcItems(input.items),
      p_actor_id: actor.userId,
    });

    if (error) {
      throw rpcErrorToAppError(
        error,
        'RECIPE_VERSION_UPDATE_FAILED',
        'Unable to update the recipe version.',
      );
    }

    return this.getVersion(versionId, actor);
  }

  async activateVersion(
    versionId: string,
    actor: AuthContext,
  ): Promise<RecipeVersionDto> {
    const client = getSupabaseAdminClient();
    const { error } = await client.rpc('activate_recipe_version', {
      p_version_id: versionId,
      p_actor_id: actor.userId,
    });

    if (error) {
      throw rpcErrorToAppError(
        error,
        'RECIPE_VERSION_ACTIVATE_FAILED',
        'Unable to activate the recipe version.',
      );
    }

    return this.getVersion(versionId, actor);
  }
}

export const recipeService = new SupabaseRecipeService();
