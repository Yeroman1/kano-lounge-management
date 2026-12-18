# Phase 6: Inventory Integration

## 1. Core Principle

Phase 6 reuses the existing Phase 3 inventory tables instead of introducing a
second stock system. Production touches two independent balances:

```text
ingredient_stock   -> raw materials consumed by production
product_stock      -> finished bakery products produced
stock_movements    -> append-only history for both
```

A batch reads ingredients, then at completion writes ingredient deductions and a
finished-stock increase in the same transaction. There is no separate bakery
warehouse table.

## 2. Tables

| Table | Purpose |
| --- | --- |
| `ingredients` | Raw ingredient catalog and active/scope state. |
| `ingredient_stock` | One balance row per ingredient. |
| `products` | Central Phase 5 catalog. Bakery production only uses bakery products with `track_finished_stock = true`. |
| `product_stock` | One finished balance row per tracked product. |
| `stock_movements` | Immutable movement ledger for ingredients and products. |
| `production_batches` | Batch header, lifecycle timestamps, recipe snapshot, and product snapshot. |
| `production_consumptions` | Ingredient quantities recorded for a batch. |

## 3. Completion Transaction

Completion is the only point where production changes inventory. The privileged
`complete_production_batch` RPC runs inside one transaction:

1. Validate the actor is an active baker and owns the batch.
2. Return idempotently if already completed; reject cancelled batches.
3. Validate actual quantity and `wastage <= actual`.
4. Confirm the product is bakery and tracked.
5. Optionally replace consumption rows.
6. Lock and deduct each ingredient balance in deterministic ingredient order.
7. Abort the whole transaction if any balance would go negative.
8. Add `actualQuantity` to finished stock, then subtract `wastageQuantity`.
9. Append ingredient, production, and optional wastage movements.
10. Mark the batch completed and write the completion audit row.

Because all steps share one transaction, a failure leaves ingredient stock,
product stock, movements, consumption, and batch status unchanged.

## 4. Stock Movement Reference

Production movements use:

```text
reference_type = 'production_batch'
reference_id   = <batch id>
```

Movement types:

| Movement | Item | Delta |
| --- | --- | --- |
| `ingredient_consume` | Ingredient | `-quantityUsed` |
| `production_in` | Product | `+actualQuantity` |
| `wastage` | Product | `-wastageQuantity` |

A partial unique index on
`(reference_type, reference_id, movement_type, COALESCE(product_id, ingredient_id))`
prevents duplicate production movements for a batch. Combined with the
idempotent completion check, retries are safe.

## 5. Finished Bakery Stock

`GET /product-stock` returns only bakery products with
`trackFinishedStock = true`. Admin, Baker, and Bakery Cashier may read it.
Reads for non-admin roles exclude inactive products.

Admin can set an absolute finished balance:

```json
{ "newQuantity": 12, "reason": "End-of-day count" }
```

This writes an `adjustment` movement. It does not create a production batch and
is not a substitute for completing production.

Phase 6 does not issue or sell finished stock. Bakery cashier sales are deferred
to a later phase.

## 6. RLS Integration

Migration `202612030011_phase6_rls_hardening.sql` aligns direct Supabase reads
with the API contract:

| Table | Admin | Baker | Bakery Cashier | Drinks Cashier | Waiter |
| --- | --- | --- | --- | --- | --- |
| `ingredients` | All | `bakery` / `shared` | No | No | No |
| `ingredient_stock` | All | `bakery` / `shared` | No | No | No |
| `production_batches` | All | All | No | No | No |
| `production_consumptions` | All | All | No | No | No |
| `product_stock` | All | Tracked bakery | Tracked bakery | No | No |
| `stock_movements` | All | Product + `bakery`/`shared` ingredient | Product movements only | No | No |

RLS is a defense-in-depth layer. The API remains the only write path for recipe,
production, and stock mutations, using the service-role client behind
role-checked routes.

## 7. Product and Ingredient Changes

- Production uses `products.id`; there is no duplicate bakery product catalog.
- `production_batches` stores `product_name_snapshot` and
  `product_unit_snapshot`, so renaming a product does not rewrite history.
- New recipe versions reject inactive or drinks-only ingredients.
- Ingredients referenced by recipe history cannot be hard-deleted because of
  restrictive foreign keys.
- Deactivating an ingredient or product prevents new use but preserves history.

## 8. What Phase 6 Does Not Do

- No bakery cashier sales or finished-stock issue workflow.
- No customer ordering.
- No automatic purchase suggestions or supplier management.
- No ingredient wastage endpoint; use an adjustment with a reason.
- No stock transfers between departments.
- No hard deletes for ingredients, products, batches, or movements.

## 9. Related Documentation

- [Ingredient management](ingredient-management.md)
- [Bakery production](bakery-production.md)
- [Production workflow (transaction detail)](production-workflow.md)
- [Database changes](database-changes.md)
- [API endpoints](api-endpoints.md)
