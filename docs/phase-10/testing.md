# Phase 10 Testing and Verification

## Automated coverage added

### Backend (`server/tests`)

- `inventory.routes.test.ts`
  - Ingredient CRUD/status/receipt/adjustment endpoints.
  - Finished product stock reads/adjustments.
  - Category CRUD/status RBAC.
  - Phase 10 reporting endpoints least-privilege matrix.
  - Unified adjustment/wastage/reversal/low-stock/movement query validation and
    role restrictions.
- `inventory.schemas.test.ts`
  - Category, receipt, unified adjustment/wastage, movement/reversal/low-stock
    query schemas and idempotency key rules.
- `inventory.mappers.test.ts`
  - Unit normalization/conversion.
  - Ingredient valuation/low-stock mapping.
  - Movement balance/conversion/cost/reversal metadata mapping.
  - Receipt and low-stock mapping, Supabase relation normalization.
- `server/package.json` test scripts include the new mapper test file.

### Flutter (`client/test`)

- `inventory/inventory_screen_test.dart`
  - Existing admin ingredient management and baker read-only flows.
  - Admin inventory dashboard -> receipt recording with idempotency key.
  - Admin category creation and movement reversal with reason/idempotency key.
  - Admin finished-stock wastage adjustment with idempotency key.
- `support/phase6_fakes.dart` expanded fake repository for Phase 10 methods,
  model factories, query filtering, and captured inputs.

## Commands run

From `server/`:

```bash
npm run typecheck
npm run test:unit
```

From `client/`:

```bash
flutter analyze
flutter test
```

## Live database verification (requires environment)

```bash
# From server/, after applying migrations 0019-0021
npm run db:apply -- ../database/supabase/migrations/202612030019_phase10_inventory_management.sql
npm run db:apply -- ../database/supabase/migrations/202612030020_phase10_inventory_rls.sql
npm run db:apply -- ../database/supabase/migrations/202612030021_phase10_inventory_integrity.sql
npm run phase10:verify
```

`verify-phase10.ts` checks RPC/grant presence, receipt replay/conflict,
adjustment replay and wrong-target conflict, and reversal replay/wrong-movement
conflict inside a transaction that rolls back. It has not been executed in this
workspace because `DATABASE_URL`/application to a live database was not
available; run it in the target Supabase environment before release.
