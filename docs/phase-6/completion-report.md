# Phase 6: Completion Report

## 1. Scope Delivered

Phase 6 adds the bakery operational layer on top of the Phase 5 central catalog:

- Raw ingredient catalog, stock balances, purchases, and audited adjustments.
- Versioned, immutable recipes with administrator-managed activation.
- Baker-owned production batches with lifecycle, consumption, wastage,
  cancellation, and transactional completion.
- Finished bakery stock updates through the existing `product_stock` and
  `stock_movements` tables.
- Baker dashboard, batch workspace, production history, and read-only ingredient
  stock UI.
- RLS hardening and historical product snapshots.

Phase 6 deliberately stops before customer ordering, bakery cashier sales,
drinks production, and reporting.

## 2. Delivered by Area

### Database

| Migration | Purpose | Status |
| --- | --- | --- |
| `202612030009_phase6_recipes_and_production.sql` | Recipes, versions, items, batch lifecycle, privileged RPCs, production movements | Applied |
| `202612030010_phase6_production_snapshots.sql` | `product_name_snapshot`, `product_unit_snapshot`, backfill, insert trigger | Applied |
| `202612030011_phase6_rls_hardening.sql` | Admin/baker ingredient reads, admin/baker production reads, bakery cashier product-only movements | Applied |

Key database behavior:

- Completion deducts ingredients and credits finished stock net of wastage.
- Completion is idempotent and protected by a partial unique movement index.
- Insufficient stock and invalid wastage abort atomically.
- `stock_movements` and `audit_logs` remain append-only.
- Product snapshots keep historical batches stable after catalog renames.

### Server

- `modules/inventory`: ingredient CRUD, status, purchases, adjustments, product
  stock, movement history.
- `modules/recipes`: recipe creation, version drafts, activation, version reads.
- `modules/production`: batch create/read/update/start/consumptions/complete/
  cancel/movements.
- Role checks: admin/baker reads; admin inventory/recipe writes; baker-owned
  production writes.
- Conditional writes return `409 BATCH_STATE_CHANGED` when a batch state changes
  underneath a request.
- `rpcError` maps malformed input to `400` and constraint/state failures to
  `409`.

### Flutter

- Admin ingredient management, recipe management, and finished stock views.
- Baker dashboard with today's output, product count, pending batches, wastage,
  low-stock warnings, and recent activity.
- Baker production workspace with create, edit, start, consumption, complete,
  cancel, status filter, recipe prefill, and history navigation.
- Production history table at `/baker/production/history`.
- Read-only baker ingredient stock screen.

## 3. Requirement Traceability

| Requirement | Implementation | Verification |
| --- | --- | --- |
| Ingredient catalog and stock | Inventory module, migration 0009 | Schema, route, widget tests |
| Purchases and audited adjustments | Privileged RPCs + admin UI | Route and schema tests |
| Low-stock warnings | `isLowStock`, dashboard and API filter | Widget and API tests |
| Versioned recipes | Recipes module, active-version index | Live and schema tests |
| Immutable active recipes | RPC rejects non-draft edits | `phase6:verify` |
| Baker production lifecycle | Production module and UI | Route, widget, and live tests |
| Recipe-scaled prefill | Baker create flow | Widget test |
| Transactional completion | `complete_production_batch` | `phase6:verify` |
| Wastage net stock math | Completion transaction | `phase6:verify` |
| Idempotent completion | Early return + unique movement index | `phase6:verify` |
| Insufficient-stock atomicity | Transaction rollback | `phase6:verify` |
| Finished bakery stock | `product_stock` integration | Live schema and route tests |
| Role enforcement | API guards + RLS | Authorization matrix and policy checks |
| Historical product identity | Snapshot columns + trigger | `phase6:verify` |
| Baker read-only ingredients | Role-aware UI | Widget test |

## 4. Verification Results

Commands run from the repository:

```powershell
# server/
npm run typecheck
npm run test:unit
npm test
npm run phase6:verify

# client/
flutter analyze
flutter test
```

Results:

- `npm run typecheck`: passed.
- `npm run test:unit`: 90 tests passed.
- `npm test` (includes live Supabase checks): 96 tests passed.
- `npm run phase6:verify`: passed; all temporary data rolled back.
- `flutter analyze`: no issues found.
- `flutter test`: 37 tests passed.

`phase6:verify` confirms:

- Recipe versions are created, activated, and immutable once active.
- Draft -> in-progress -> completed lifecycle works.
- Completion deducts ingredients and credits finished stock net of wastage.
- Repeat completion is idempotent with no duplicate movements.
- Wastage greater than actual and insufficient stock are rejected atomically.
- Product snapshots survive a product rename.
- Cancelled batches never create movements.
- Stock movements remain append-only.

## 5. Decisions

| Decision | Resolution |
| --- | --- |
| Recipe ownership | Recipes and versions are administrator-managed; bakers read active recipes and use them for batch prefill. |
| Batch ownership | Bakers create and progress only their own batches; admin reads all batches. |
| Wastage math | `actual_quantity` is gross output; finished stock increases by `actual - wastage`. |
| Ingredient deduction | Applied only at completion; insufficient stock aborts the entire transaction. |
| Historical rename behavior | Batches snapshot product name and unit at creation. |
| Direct Supabase exposure | RLS is no broader than the API contract; cashiers cannot read raw ingredients or production batches. |
| Recipe quantity basis | Recipe item quantities are per finished unit because Phase 6 has no recipe yield field. |

### Open question

The confirmed project decision is that recipes are administrator-managed. If the
business later decides bakers should create or tune recipes, the role matrix,
API guards, RLS policies, and UI would need a coordinated change. This is a
product ownership question, not a missing technical capability.

## 6. Known Limitations

- No recipe yield or standard batch-size field; quantities are per finished unit.
- No hard-delete endpoints for ingredients, recipes, batches, or movements.
- No production planning/target tables; bakers self-plan through batches.
- No bakery cashier sales or finished-stock issue workflow.
- No ingredient wastage endpoint; use an adjustment with a reason.
- No customer ordering, drinks production, or reporting.
- `phase6:verify` requires migrations 0009, 0010, and 0011 to be applied first.

## 7. Phase Boundary

Phase 6 is complete for its defined scope. No Phase 7 work was started. Customer
ordering, bakery counter sales, drinks preparation, and admin reporting remain
future work.

## 8. Documentation Index

- [Phase overview](README.md)
- [Database changes](database-changes.md)
- [API endpoints](api-endpoints.md)
- [Ingredient management](ingredient-management.md)
- [Recipe management](recipe-management.md)
- [Bakery production](bakery-production.md)
- [Production workflow](production-workflow.md)
- [Inventory integration](inventory-integration.md)
- [Testing and verification](testing.md)
