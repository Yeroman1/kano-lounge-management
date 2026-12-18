# Phase 6: Bakery Production

## 1. Purpose

Bakery production turns raw ingredients into finished bakery stock. Every batch
belongs to one bakery product from the central Phase 5 menu and is owned by the
baker who created it. Completion deducts ingredients and credits finished stock
in one transaction.

Phase 6 stops before bakery cashier sales: batches produce stock, but no UI or
API sells or issues that stock.

## 2. Lifecycle

```text
draft -> in_progress -> completed
   |          |
   +----------+--> cancelled
```

- `draft`: created by a baker, editable, no stock effect.
- `in_progress`: optional start step; baking has begun but stock is unchanged.
- `completed`: terminal; ingredient and finished-stock movements are applied.
- `cancelled`: terminal; no stock movement is written.

Completion is allowed from `draft` or `in_progress`. Because stock is only
applied at completion, a baker may record the batch after production instead of
starting it first.

Only the owning baker can update, start, save consumption, complete, or cancel a
batch. Admin can read all batches and movements. Other roles are denied by the
API and by RLS.

## 3. Creating a Batch

Required:

- A bakery product with `track_finished_stock = true`.
- A positive `plannedQuantity`.
- Optional active `recipeVersionId` for the same product.
- Optional notes.

The API verifies the product and, when supplied, that the recipe version is
active and belongs to that product. A mismatched or inactive version is rejected
before any row is written.

### Historical product snapshots

Migration `202612030010_phase6_production_snapshots.sql` adds
`product_name_snapshot` and `product_unit_snapshot` to `production_batches`.
The API stores the product name and unit at creation, and a `BEFORE INSERT`
trigger backfills them if a caller omits them.

Batch responses prefer the snapshot, so renaming a product or changing its unit
does not rewrite production history. Existing batches created before the
migration were backfilled from the live catalog.

## 4. Consumption

Consumption rows record ingredient quantities used by a batch.

```json
{ "items": [{ "ingredientId": "uuid", "quantityUsed": 5 }] }
```

- Ingredients must be active and scoped `bakery` or `shared`.
- Drinks ingredients are rejected.
- Each ingredient appears once per request.
- Saving consumption replaces all rows for the batch.
- Consumption can be saved while the batch is `draft` or `in_progress`.
- Saving consumption does **not** deduct stock.

When the batch has an active recipe and no consumption rows yet, the Flutter
screen prefills `recipe item quantity x plannedQuantity`. The baker can edit the
values before saving or completing.

## 5. Completion and Stock Math

Completion input:

- `actualQuantity`: gross good + wastage output; must be positive.
- `wastageQuantity`: defaults to `0`; cannot exceed `actualQuantity`.
- Optional `consumptions`: replaces existing rows before stock is applied.
- Optional notes.

Stock effect:

```text
ingredient stock -= each consumption quantity
finished stock += actualQuantity
finished stock -= wastageQuantity

net finished increase = actualQuantity - wastageQuantity
```

Ingredient stock must remain non-negative for every consumption row. If any
ingredient is short, the entire completion fails with
`409 INSUFFICIENT_STOCK` and no stock, movement, or batch row is changed.

### Movements written

For each ingredient:

- `movement_type = ingredient_consume`
- `quantity_delta = -quantityUsed`
- `reference_type = production_batch`
- `reference_id = <batch id>`

For finished stock:

- `production_in` with `quantity_delta = actualQuantity`
- `wastage` with `quantity_delta = -wastageQuantity` when wastage is positive

`stock_movements` stays append-only; history explains the final balance.

### Batch fields on completion

- `status = completed`
- `actual_quantity`, `wastage_quantity`, and notes are stored.
- `started_at` is set if it was still null.
- `completed_at` and `completed_by` are set.
- A `production.batch.completed` audit row is written.

## 6. Idempotency and Concurrency

- Repeating completion for an already-completed batch succeeds without applying
  stock again.
- A partial unique index on production stock movements prevents duplicate
  ingredient or product movements for the same batch and movement type.
- Cancelled batches cannot be completed.
- Batch update, start, and cancel use conditional writes. If another request
  already changed the batch state, the API returns
  `409 BATCH_STATE_CHANGED` instead of silently overwriting it.

## 7. Cancellation

- The owning baker can cancel a `draft` or `in_progress` batch.
- The reason is optional and does not block cancellation.
- Cancellation is terminal and writes no stock movement.
- A `production.batch.cancelled` audit row includes the reason when supplied.

## 8. Baker UI

Routes:

- `/baker` - production dashboard.
- `/baker/production` - batch workspace.
- `/baker/production/history` - production history table.
- `/baker/ingredients` - read-only ingredient stock.

### Dashboard

The Baker dashboard shows:

- Today's output, products produced, pending batches, and wastage.
- Low-stock ingredient warnings.
- The five most recent batches.
- Quick actions for production, history, ingredient stock, and the bakery menu.

The dashboard is read-only. It loads batches and low-stock ingredients together;
loading or failure of the overview does not hide the quick actions.

### Batch workspace

- Status filter across all four states.
- Batch cards with code, product, planned/actual/wastage, production date, baker,
  and consumption chips.
- New batch dialog limited to tracked bakery products.
- Active recipe summary and scaled consumption prefill.
- Edit dialog for an owned draft or in-progress batch.
- Start, consumption, complete, and cancel actions for owned editable batches.
- Completion validates positive actual output and `wastage <= actual`, and
  explains the net stock effect.
- Link to production history.

### History table

`/baker/production/history` shows batch, product, planned, actual, wasted,
production date, baker, and status, with a status filter and horizontal scroll.
Completed batches show actual and wastage; open batches show a dash.

Bakers cannot see admin purchase/adjust controls or edit another baker's batch.

## 9. Permissions

| Capability | Admin | Baker | Bakery Cashier | Drinks Cashier | Waiter |
| --- | --- | --- | --- | --- | --- |
| Read production batches | Yes | Yes | No | No | No |
| Create/update own batch | No | Yes | No | No | No |
| Save consumption | No | Own batch | No | No | No |
| Complete/cancel batch | No | Own batch | No | No | No |
| Read batch movements | Yes | Yes | No | No | No |
| Read finished bakery stock | Yes | Yes | Yes | No | No |

The admin role is read-only for batches; it does not create or complete
production on a baker's behalf.

## 10. Failure Cases

| Case | Result |
| --- | --- |
| Product is not bakery or not tracked | `400 PRODUCTION_REQUIRES_TRACKED_BAKERY_PRODUCT` |
| Recipe version belongs to another product | `400 RECIPE_VERSION_MISMATCH` |
| Recipe version is not active | `400 RECIPE_VERSION_NOT_ACTIVE` |
| Batch is completed or cancelled | `409 BATCH_NOT_EDITABLE` or `BATCH_STATE_CHANGED` |
| Start called on a non-draft batch | `409 BATCH_ALREADY_STARTED` |
| Wastage greater than actual | `400 WASTAGE_EXCEEDS_ACTUAL` |
| Ingredient stock insufficient | `409 INSUFFICIENT_STOCK` |
| Batch belongs to another baker | `403 FORBIDDEN` |
| Unknown batch | `404 PRODUCTION_BATCH_NOT_FOUND` |

## 11. Related Documentation

- [Ingredient management](ingredient-management.md)
- [Inventory integration](inventory-integration.md)
- [Recipe management](recipe-management.md)
- [Production workflow (API and transaction detail)](production-workflow.md)
- [API endpoints](api-endpoints.md)
- [Testing and verification](testing.md)
