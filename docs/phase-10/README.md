# Phase 10 - Inventory Management

Phase 10 centralizes ingredient and finished-product stock management on top of
the existing Phase 6 recipes/production and Phase 8 fulfillment stock engines.
The existing stock tables, RPCs, and APIs remain the single source of truth;
this phase adds categories, receipts, cost/valuation views, unified movements,
adjustments/wastage, reversals, low-stock alerts, and role-specific interfaces.

## Delivered

- Migration `database/supabase/migrations/202612030021_phase10_inventory_integrity.sql`.
- Idempotency-integrity wrappers for receiving, adjustments, and reversals with
  advisory-lock serialization and target-conflict validation.
- Server `inventory` module expansion:
  - Category CRUD and status.
  - Ingredient category assignment, cost/valuation fields, low-stock filters.
  - Full stock receipt recording/history with idempotency keys.
  - Unified ingredient/product adjustments (`set`/`delta`) and wastage.
  - Global movement ledger and admin-only movement reversal.
  - Low-stock alerts, ingredient stock valuation, and inventory summary.
- Role-filtered cost/movement data: non-admin responses strip cost fields.
- Legacy `/api/v1/ingredients` and `/api/v1/product-stock` endpoints preserved.
- Flutter inventory dashboard, categories, receiving, movements, valuation, and
  low-stock screens; enhanced ingredient and finished-stock screens with
  idempotent actions; Bakery/Drinks recipe support; Baker/cashier low-stock
  access.
- Backend unit/route/schema/mapper tests and Flutter widget tests.
- `npm run phase10:verify` live database verification script.

## Core rules

1. Ingredient and product stock remain derived from `stock_movements` and the
   existing stock tables; Phase 10 does not duplicate stock state.
2. All stock mutations go through the Phase 10 RPC wrappers and emit a movement
   row with balance and actor metadata.
3. Receipts, adjustments/wastage, and reversals carry idempotency keys; replaying
   a key with the same target returns the existing result without changing
   stock, and reusing it for a different target returns `409 IDEMPOTENCY_CONFLICT`.
4. Units normalize to `kg`, `g`, `L`, `ml`, `piece`, `pack`, or `bottle`;
   mass/volume conversions are supported and incompatible conversions are
   rejected.
5. Wastage must use delta mode and a positive quantity. Adjustments accept `set`
   (new non-negative quantity) or non-zero `delta`.
6. Reversal creates a compensating `reversal` movement and never edits or
   deletes the original movement.
7. Low-stock alerts are deduplicated per active item and use threshold > 0 with
   quantity <= threshold.
8. Ingredient stock valuation uses weighted-average cost when present, otherwise
   latest receipt cost; finished-product valuation is out of scope for Phase 10.
9. Unit-of-measure changes are blocked when stock is on hand or movements exist.
10. Non-admin roles never receive cost fields.

## Flutter routes

| Route | Screen |
| --- | --- |
| `/admin/inventory` | Inventory dashboard |
| `/admin/inventory/categories` | Inventory categories |
| `/admin/inventory/receiving` | Stock receiving |
| `/admin/inventory/movements` | Stock movements and reversals |
| `/admin/inventory/valuation` | Ingredient stock valuation |
| `/admin/inventory/low-stock` | Low-stock alerts |
| `/admin/ingredients`, `/baker/ingredients` | Ingredient management |
| `/admin/bakery-stock` | Finished stock |
| `/baker/low-stock`, `/bakery-cashier/low-stock`, `/drinks-cashier/low-stock` | Role-filtered low-stock alerts |

The admin inventory dashboard is opened from the warehouse icon in the admin
dashboard app bar.

## Verification

```bash
# From server/
npm run typecheck
npm run test:unit
npm run phase10:verify

# From client/
flutter analyze
flutter test
```

`phase10:verify` requires migrations `0019`-`0021` applied and `DATABASE_URL`
configured in `server/.env`. It runs inside a rolling-back transaction.
