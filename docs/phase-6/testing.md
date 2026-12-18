# Phase 6: Testing and Verification

## 1. Prerequisites

- `server/.env` contains `SUPABASE_URL`, `SUPABASE_ANON_KEY`,
  `SUPABASE_SERVICE_ROLE_KEY`, and `DATABASE_URL`.
- Migrations `202612030009_phase6_recipes_and_production.sql`,
  `202612030010_phase6_production_snapshots.sql`, and
  `202612030011_phase6_rls_hardening.sql` are applied.
- Demo accounts are provisioned (`npm run demo:provision`).
- At least one active bakery product with `trackFinishedStock = true` exists for
  manual production testing.

The migration is **not idempotent** and has already been applied. Do not re-run
it unless the schema is known to be missing.

## 2. Automated Server Checks

From `server/`:

```powershell
npm run typecheck
npm run test:unit
npm test
npm run phase6:verify
```

Coverage includes:

- Ingredient schema defaults, strict fields, quantity precision, and enum values.
- Purchase/adjustment validation and reason requirements.
- Inventory route authorization: admin/baker reads, admin-only writes.
- Bakery cashier finished-stock read; non-admin adjustment rejection.
- Recipe schema validation, duplicate item rejection, and quantity precision.
- Recipe route authorization and product/version lookup paths.
- Production schema validation, including `wastage <= actual`.
- Production route authorization, ownership enforcement, batch update, and RPC
  error mapping.
- Live Supabase checks for Phase 6 tables, production lifecycle columns, and
  product snapshot columns.
- RLS policy introspection: bakery cashiers cannot read raw ingredients or
  production batches, but retain finished product movement access; drinks
  cashiers and waiters have no Phase 6 ingredient access.
- Transactional verification of recipe activation, batch lifecycle, stock math,
  idempotency, insufficient stock, wastage rejection, snapshots after a product
  rename, cancelled-batch stock safety, append-only behavior, and audit writes.

`phase6:verify` creates temporary data and rolls everything back. It leaves no
business rows behind.

## 3. Automated Flutter Checks

From `client/`:

```powershell
flutter analyze
flutter test
```

Phase 6 widget coverage:

- Admin opens ingredient management, sees stock, views movement history, and
  creates an ingredient.
- Baker sees ingredient stock read-only: no add, purchase, adjust, or edit
  controls.
- Admin creates a recipe for a tracked bakery product.
- Admin opens recipe versions and activates an archived version.
- Baker dashboard shows metrics, warnings, recent activity, and quick actions,
  including when the overview fails.
- Baker starts a batch, sees recipe-scaled consumption prefill, saves it, and
  completes the batch.
- Baker creates a batch and the active recipe prefills
  `quantity x plannedQuantity`.
- Baker edits a draft batch planned quantity.
- Production history renders batch fields and supports status filtering.

## 4. Verification Script Behavior

`npm run phase6:verify`:

1. Confirms migrations 0009, 0010, and 0011 are applied, including snapshot
   columns and RLS policy shape.
2. Creates a temporary ingredient, tracked bakery product, and recipe.
3. Creates and activates a recipe version; confirms activation archives the
   previous version.
4. Confirms non-draft versions cannot be edited.
5. Runs a draft -> in-progress -> completed batch lifecycle and checks that the
   batch captured the product name and unit snapshots.
6. Confirms ingredient stock decreases and finished stock increases by
   `actual - wastage`.
7. Repeats completion to confirm idempotency.
8. Confirms wastage greater than actual is rejected.
9. Confirms completion fails atomically when ingredient stock is insufficient.
10. Renames the product and confirms the existing batch snapshot is unchanged.
11. Cancels a batch and confirms it cannot be completed and writes no movements.
12. Confirms stock movements and audit rows were appended.
13. Rolls back the transaction.

## 5. Manual Smoke Test

1. Sign in at `http://localhost:3001` as an admin.
2. Open **Manage ingredients** and create a bakery ingredient.
3. Record a purchase and confirm the balance and movement history update.
4. Open **Manage recipes**, select a tracked bakery product, create a recipe,
   add a draft version, and activate it.
5. Sign out and sign in as a baker.
6. Confirm the dashboard shows today's metrics, low-stock warnings, recent
   activity, and working quick actions.
7. Open **Production batches**, create a batch for that product, and confirm the
   active recipe prefills scaled consumption.
8. Edit the draft planned quantity, then edit consumption, save it, start the
   batch, and complete it with wastage.
9. Open **Production history** and confirm the completed batch shows actual,
   wastage, production date, baker, and status; test the status filter.
10. Confirm the completed batch's stock movement history contains ingredient,
    production, and wastage rows.
11. Attempt to complete a batch whose consumption exceeds ingredient stock and
    confirm the operation is rejected without partial stock changes.
12. Rename the product in Menu management and confirm the historical batch still
    shows the original product name.
13. Open **Ingredient stock** as the baker and confirm it is read-only.

Use disposable records during manual testing, or deactivate them afterward.
Phase 6 exposes no hard-delete endpoints.

## 6. Expected Ports

- API: `http://localhost:4000`
- Flutter web: `http://localhost:3001` when port 3000 is occupied by PostgreSQL
- `server/.env` `CORS_ORIGIN` must include the Flutter origin.

## 7. Related Documentation

- [Database changes](database-changes.md)
- [API endpoints](api-endpoints.md)
- [Recipe management](recipe-management.md)
- [Production workflow](production-workflow.md)
- [Completion report](completion-report.md)
