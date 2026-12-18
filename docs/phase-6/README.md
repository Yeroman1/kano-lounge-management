# Phase 6: Ingredients, Recipes, and Bakery Production

## 1. Purpose

Phase 6 adds the operational bakery layer on top of the Phase 5 central product
catalog:

- Raw ingredient catalog, stock balances, purchases, and audited adjustments.
- Versioned, immutable recipe versions for bakery products.
- Baker-owned production batches with consumption, completion, wastage, and
  cancellation.
- Finished bakery stock updates through the existing `product_stock` and
  `stock_movements` tables.
- Historical product snapshots so renames do not rewrite production history.
- Admin and Baker Flutter screens backed by role-checked APIs.

Phase 6 stops before customer ordering, bakery cashier sales, drinks
preparation, and reporting. No separate bakery product catalog was introduced;
recipes and batches reference `products.id` from Phase 5.

## 2. Confirmed Business Decisions

| Decision | Resolution |
| --- | --- |
| Who manages recipes? | Admin creates recipes and versions, and activates versions. Bakers read active recipes and use them to prefill batch consumption. |
| Who creates batches? | Bakers create, start, update, complete, and cancel their own batches. Admin can read all batches. |
| Wastage math | `actual_quantity` is gross output. Finished stock increases by `actual - wastage`. `wastage_quantity <= actual_quantity` is enforced in validation, PostgreSQL, and the completion transaction. |
| Ingredient deduction | Consumption is recorded per batch and deducted from ingredient stock at completion. Insufficient stock aborts the whole completion transaction. |
| Recipe prefill | When an active recipe exists, consumption quantities prefill as `recipe item quantity x planned quantity`, and the baker can edit them before completion. |
| UI scope | Admin: ingredients, recipes, and finished bakery stock. Baker: production and read-only ingredient stock. |

### Recipe quantity assumption

Phase 6 has no recipe `yield` or batch-size field. Recipe item quantities are
therefore treated as **per finished unit** for prefill scaling. For example, a
recipe item of `0.5 kg` with a planned quantity of `10` prefills `5 kg`. This
assumption must be revisited if a future phase adds a recipe yield.

## 3. How It Fits Together

```text
products (Phase 5, bakery, track_finished_stock = true)
   |
   +-- recipes (one per product)
         +-- recipe_versions (draft -> active -> archived)
               +-- recipe_items -> ingredients
   |
   +-- production_batches
         +-- production_consumptions -> ingredients
         +-- completion -> ingredient_stock / product_stock / stock_movements
```

- Ingredient stock is stored in `ingredient_stock`.
- Finished bakery stock is stored in the existing `product_stock` table.
- Every stock change appends a row to `stock_movements`; updates and deletes are
  not used for history.
- Completion, recipe writes, and stock mutations run through privileged
  transactional RPCs called only by the API's service-role client.

## 4. Role Summary

| Capability | Admin | Baker | Bakery Cashier | Drinks Cashier | Waiter |
| --- | --- | --- | --- | --- | --- |
| Ingredient list and movements | Read | Read | — | — | — |
| Create/update/deactivate ingredients | Manage | — | — | — | — |
| Record purchases / adjust ingredient stock | Manage | — | — | — | — |
| Read finished bakery stock | Read | Read | Read | — | — |
| Adjust finished bakery stock | Manage | — | — | — | — |
| Recipes and versions | Manage | Read | — | — | — |
| Production batches | Read all | Create/update own | — | — | — |

Route checks are enforced server-side. Client-side hiding is only a usability
layer.

## 5. Phase Boundaries

- No customer ordering or order-item creation.
- No bakery cashier sales or finished-stock issue workflow.
- No drinks recipe or drinks production workflow.
- No hard deletes for ingredients, recipes, batches, or stock history.
- No production planning/target tables; bakers self-plan through batches.
- No recipe yield field; see the per-unit assumption above.
- No Phase 7 work has been started.

## 6. Documentation

- [Database changes](database-changes.md)
- [API endpoints](api-endpoints.md)
- [Ingredient management](ingredient-management.md)
- [Recipe management](recipe-management.md)
- [Bakery production](bakery-production.md)
- [Production workflow](production-workflow.md)
- [Inventory integration](inventory-integration.md)
- [Testing and verification](testing.md)
- [Completion report](completion-report.md)
