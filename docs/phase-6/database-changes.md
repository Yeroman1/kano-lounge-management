# Phase 6: Database Changes

Migrations, in apply order:

1. `database/supabase/migrations/202612030009_phase6_recipes_and_production.sql`
   - base Phase 6 schema and RPCs.
2. `database/supabase/migrations/202612030010_phase6_production_snapshots.sql`
   - historical product identity columns and trigger.
3. `database/supabase/migrations/202612030011_phase6_rls_hardening.sql`
   - direct Supabase read policies aligned with the API contract.

Migration 0009 is additive but **not idempotent**. Migrations 0010 and 0011 use
guarded `IF NOT EXISTS` / `DROP POLICY IF EXISTS` patterns and are safe to rerun.
All three have been applied to the development Supabase database.

## 1. Production Batch Lifecycle Columns

`public.production_batches` gains:

| Column | Type | Notes |
| --- | --- | --- |
| `started_at` | `TIMESTAMPTZ` | Set when a batch starts or on completion if never started. |
| `completed_at` | `TIMESTAMPTZ` | Set by the completion transaction. |
| `completed_by` | `UUID` | References `users(id)` with `ON DELETE RESTRICT`. |
| `recipe_version_id` | `UUID` | References `recipe_versions(id)` with `ON DELETE RESTRICT`. |
| `product_name_snapshot` | `TEXT` | Product name captured at batch creation (migration 0010). |
| `product_unit_snapshot` | `TEXT` | Product unit captured at batch creation (migration 0010). |

New indexes:

- `idx_production_batches_recipe_version` on `recipe_version_id` where not null.
- `idx_production_batches_completed_by` on `completed_by` where not null.

Status constraint is replaced with:

```text
draft | in_progress | completed | cancelled
```

A check constraint enforces `wastage_quantity <= actual_quantity`.

### Production snapshots (migration 0010)

- Existing batches are backfilled from `products.name` and
  `products.unit_of_measure`.
- `set_production_batch_snapshots()` runs `BEFORE INSERT` and fills either
  snapshot when a caller omits it.
- The API also writes both snapshots explicitly on create.
- Batch reads prefer the snapshot, so catalog renames and unit changes do not
  rewrite production history.

## 2. Versioned Recipe Tables

### `recipes`

- One row per product: `product_id` is `UNIQUE` and references `products(id)`
  with `ON DELETE RESTRICT`.
- Stores `name`, `is_active`, `created_by`, timestamps.
- `updated_at` is maintained by `set_updated_at()`.

### `recipe_versions`

- Belongs to a recipe with `ON DELETE CASCADE`.
- `version_number` is unique per recipe and must be positive.
- Status is `draft`, `active`, or `archived`.
- A partial unique index (`uq_recipe_versions_one_active`) allows at most one
  active version per recipe.
- Stores optional `notes`, `created_by`, `created_at`, `updated_at`, and
  `activated_at`.

### `recipe_items`

- Belongs to a recipe version with `ON DELETE CASCADE`.
- References an ingredient with `ON DELETE RESTRICT`.
- `quantity NUMERIC(12, 3)` must be greater than zero.
- Each ingredient may appear only once per version.

## 3. Ingredient Stock Bootstrap

- Existing `ingredients` rows are backfilled into `ingredient_stock`.
- `trg_ingredients_create_stock` inserts a stock row after each new ingredient.
- This keeps stock reads valid even before the first purchase.

## 4. RLS and Grants for Recipes

RLS is enabled on `recipes`, `recipe_versions`, and `recipe_items`.

- `anon` has no access.
- `authenticated` gets `SELECT` only.
- `service_role` gets full access.
- Select policies allow only `admin` and `baker`, using
  `private.current_active_role()`.

All recipe writes go through the API and privileged RPCs; clients cannot write
directly.

### Phase 6 RLS hardening (migration 0011)

Direct Supabase reads are no broader than the API contract:

| Table | Allowed authenticated reads |
| --- | --- |
| `ingredients` | `admin`; `baker` for `bakery`/`shared` |
| `ingredient_stock` | `admin`; `baker` for `bakery`/`shared` |
| `production_batches` | `admin`, `baker` |
| `production_consumptions` | `admin`, `baker` |
| `stock_movements` | `admin` all; `baker` product plus `bakery`/`shared` ingredient; `bakery_cashier` product only |

Bakery cashiers keep finished-product stock and product movement reads, but lose
raw ingredient and production-batch access. Drinks cashiers and waiters have no
Phase 6 ingredient or production reads.

## 5. Production Idempotency

`uq_stock_movements_production_reference` is a partial unique index on:

```text
(reference_type, reference_id, movement_type, COALESCE(product_id, ingredient_id))
WHERE reference_type = 'production_batch' AND reference_id IS NOT NULL
```

This prevents duplicate ingredient-consumption or finished-stock movements for
the same batch and item. The completion function also returns early when the
batch is already completed, so retries are safe.

## 6. Privileged Functions

All functions are `SECURITY DEFINER`, set `search_path = public`, and are
revoked from `PUBLIC`, `anon`, and `authenticated`. Only `service_role` may
execute them.

| Function | Purpose |
| --- | --- |
| `record_ingredient_purchase` | Admin purchase; increments stock and writes movement/audit. |
| `record_stock_adjustment` | Admin ingredient adjustment; sets absolute quantity and writes movement/audit. |
| `record_product_stock_adjustment` | Admin finished-stock adjustment for tracked bakery products. |
| `create_recipe_version` | Admin creates a draft version and its items. |
| `update_recipe_version` | Admin edits a draft version only. |
| `activate_recipe_version` | Atomically archives the previous active version and activates the target. |
| `save_production_batch_consumptions` | Baker replaces consumption rows on an owned draft/in-progress batch. |
| `complete_production_batch` | Baker completes an owned batch atomically. |

## 7. Completion Transaction Behavior

`complete_production_batch` runs in a single transaction:

1. Validates the actor is an active baker and owns the batch.
2. Returns idempotently if the batch is already completed; rejects cancelled.
3. Validates actual quantity, wastage, and `wastage <= actual`.
4. Confirms the product is bakery and `track_finished_stock = true`.
5. Optionally replaces consumption rows.
6. Locks and deducts each ingredient balance in ingredient order.
7. Aborts if any ingredient balance is insufficient.
8. Increases finished stock by `actual`, then subtracts `wastage`.
9. Writes `ingredient_consume`, `production_in`, and optional `wastage`
   movements.
10. Marks the batch completed and writes a completion audit row.

If any step fails, all stock and batch changes roll back.

## 8. Historical Data Protection

- `stock_movements` and `audit_logs` remain append-only.
- Recipe versions cannot be edited after activation; the RPC rejects non-draft
  versions.
- Activating a version archives the previous active version instead of deleting
  it.
- No hard-delete endpoints exist for ingredients, recipes, versions, batches, or
  movements.
- `completed_by` and recipe references use restrictive foreign keys.

## 9. Existing Constraints Reused

Phase 6 relies on the Phase 3/5 schema for:

- Exactly one of `product_id` or `ingredient_id` on `stock_movements`.
- Non-negative `NUMERIC(12, 3)` stock balances.
- `production_batches.baker_id` ownership.
- Product/category department and `track_finished_stock`.
