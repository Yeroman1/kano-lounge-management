# Phase 6: Bakery Production Workflow

## 1. Batch Lifecycle

```text
draft -> in_progress -> completed
   |          |
   +----------+--> cancelled
```

- Bakers create their own draft batches.
- `start` moves a draft to `in_progress`.
- Completion is allowed from `draft` or `in_progress`; starting first is optional.
- Completed and cancelled batches are terminal.
- Only the owning baker can update, start, save consumption, complete, or cancel.
- Admin can read all batches and batch movements.

## 2. Create Batch

A production batch requires:

- A bakery product from the central Phase 5 catalog.
- `track_finished_stock = true` on that product.
- A positive planned quantity.
- Optional active recipe version for the same product.
- Optional notes.

If a recipe version is supplied, the API verifies that it belongs to the product
and is active. The batch stores `recipe_version_id` so later recipe changes do
not rewrite history. The API also stores `product_name_snapshot` and
`product_unit_snapshot`; the trigger from migration 0010 fills them if omitted.

## 3. Update Batch

`PATCH /production/batches/:id` lets the owning baker adjust a draft or
in-progress batch.

Accepted fields:

- `plannedQuantity`
- `actualQuantity`
- `wastageQuantity`
- `recipeVersionId` (nullable, must be active and belong to the product)
- `notes`

The API revalidates `wastage <= actual` after merging the patch with the current
row. The update is a conditional write on `id`, `baker_id`, and status
`draft`/`in_progress`. If the batch already moved on, it returns
`409 BATCH_STATE_CHANGED` instead of overwriting the newer state.

## 4. Consumption

Consumption records what was actually used:

```json
{ "ingredientId": "uuid", "quantityUsed": 5 }
```

Rules:

- Only active bakery or shared ingredients are allowed.
- Drinks ingredients are rejected.
- Each ingredient appears once per request.
- The request replaces all consumption rows for the batch.
- Consumption can be edited while the batch is draft or in progress.
- Saving consumption does **not** deduct stock.

When an active recipe exists and the batch has no consumption rows yet, the
Flutter screen prefills:

```text
quantityUsed = recipe item quantity x planned quantity
```

The baker can adjust the values before saving or completing.

## 5. Completion

Completion applies all stock changes in one transaction.

### Inputs

- `actualQuantity`: gross good + wastage output; must be greater than zero.
- `wastageQuantity`: defaults to `0`; cannot exceed `actualQuantity`.
- Optional `consumptions`: when provided, replaces existing rows before stock is
  applied.
- Optional notes.

### Stock math

```text
ingredient stock -= each consumption quantity
finished stock += actualQuantity
finished stock -= wastageQuantity

net finished increase = actualQuantity - wastageQuantity
```

Resulting finished stock must remain non-negative. Ingredient stock must be
sufficient for every consumption row.

### Stock movements

For each consumed ingredient:

- `movement_type = ingredient_consume`
- `quantity_delta = -quantityUsed`
- `reference_type = production_batch`
- `reference_id = <batch id>`

For finished goods:

- `movement_type = production_in`, `quantity_delta = actualQuantity`
- `movement_type = wastage`, `quantity_delta = -wastageQuantity` when wastage > 0

`production_in` records gross output, then the wastage movement records the
loss, so the movement history explains the final balance.

### Batch updates

On success:

- `status = completed`
- `actual_quantity`, `wastage_quantity`, and optional notes are stored.
- `started_at` is set if it was still null.
- `completed_at` and `completed_by` are set.
- A `production.batch.completed` audit row is written.

## 6. Atomicity and Idempotency

- Every step runs inside one PostgreSQL transaction.
- If any ingredient is short, the whole completion fails with
  `409 INSUFFICIENT_STOCK`; no ingredient stock, finished stock, or movements
  are changed.
- Repeating completion for an already-completed batch returns success without
  applying stock again.
- A partial unique index on production stock movements prevents duplicate
  ingredient or product movements for the same batch and movement type.
- A cancelled batch cannot be completed.

## 7. Cancellation

- The owning baker can cancel a draft or in-progress batch.
- The reason is optional; an empty reason still cancels.
- Cancellation is terminal and does not change stock.
- A `production.batch.cancelled` audit row includes the reason when supplied.

## 8. Batch Movements

`GET /production/batches/:id/movements` returns stock movements whose
`reference_type = production_batch` and `reference_id` matches the batch. This
includes ingredient consumption, finished production, and wastage rows.

## 9. Baker UI

Routes:

- `/baker` - overview dashboard.
- `/baker/production` - batch workspace.
- `/baker/production/history` - production history table.
- `/baker/ingredients` - read-only ingredient stock and movement history.

The dashboard provides:

- Today's output, products produced, pending batches, and wastage metrics.
- Low-stock ingredient warnings.
- Five most recent batches.
- Quick actions that stay visible even if the overview fails to load.

The production screen provides:

- Status filter.
- Batch cards with code, product, planned/actual/wastage, production date, baker,
  and consumption chips.
- New batch dialog filtered to tracked bakery products, with active recipe
  summary and scaled consumption prefill.
- Edit dialog for an owned draft or in-progress batch.
- Start, consumption, complete, and cancel actions for owned editable batches.
- Completion allowed from draft or in progress; the dialog validates positive
  actual output and `wastage <= actual`, and explains the net stock effect.
- Link to production history.
- Error, empty, and loading states.

The history screen shows batch, product, planned, actual, wasted, production
date, baker, and status with a status filter and horizontal scrolling.

Bakers cannot see admin purchase/adjust controls or edit another baker's batch.

## 10. Related Documentation

- [Bakery production](bakery-production.md)
- [Ingredient management](ingredient-management.md)
- [Inventory integration](inventory-integration.md)
- [Database changes](database-changes.md)
- [API endpoints](api-endpoints.md)
- [Recipe management](recipe-management.md)
- [Testing and verification](testing.md)
