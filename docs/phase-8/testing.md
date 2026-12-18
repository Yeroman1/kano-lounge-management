# Phase 8: Verification and Test Results

## Commands executed

Server (`server/`):

```powershell
npm run typecheck
npm test
npm run db:apply -- ../database/supabase/migrations/202612030014_phase8_department_operations.sql
npm run db:apply -- ../database/supabase/migrations/202612030015_phase8_rls_updates.sql
npm run db:apply -- ../database/supabase/migrations/202612030016_phase8_item_level_drinks.sql
npm run db:apply -- ../database/supabase/migrations/202612030017_phase8_repair_issued_quantity.sql
npm run phase8:verify
```

Flutter (`client/`):

```powershell
flutter analyze
flutter test
```

Proxy variables were cleared and `NO_PROXY=127.0.0.1,localhost` was set for the
Flutter test runner.

## Observed results

| Suite | Scope | Result |
| --- | --- | --- |
| `npm run typecheck` | TypeScript compilation | Passed |
| `npm test` | Backend unit, schema, route, service, and live Supabase tests | 123 passed, 0 failed |
| `npm run phase8:verify` | Transactional live PostgreSQL verification, rolled back | Passed |
| `flutter analyze` | Static analysis | No issues found |
| `flutter test` | Full Flutter widget and model suite | 51 passed, 0 failed |

## Phase 8 verification coverage

`phase8:verify` confirms:

- Item-level drinks statuses derive the department status.
- The wrong cashier role cannot update drink items.
- Invalid backward item transitions are rejected.
- Ingredients are consumed once, only when all active drinks items are ready.
- The active recipe quantity is used for consumption.
- Every item status transition is audited and repeated updates are idempotent.
- Bakery readiness and issuance continue to use grouped status.
- Full drinks issuance marks items `issued` and the fulfillment `issued`.
- Issuance updates item quantities, stock, and ledger entries.
- Drinks issuance does not deduct finished product stock.
- Idempotent issuance replay does not duplicate financial rows.
- Cancellation cascades to drinks item statuses.
- All verification data is rolled back.

## Backend test coverage

- `orders.schemas.test.ts`: department query, item params, item status body,
  and stock query validation.
- `orders.routes.test.ts`: drinks item PATCH, admin read-only access, role
  enforcement, and issuance routes.
- `orders.service.test.ts`: cashier department pinning, admin department
  selection, RPC payload for item status, and existing order behavior.

## Client test coverage

- `test/cashier/cashier_dashboard_test.dart`: bakery readiness and issuance,
  drinks item progression, queue/stock/transactions tabs, and dialog flow.
- `test/orders/order_models_test.dart`: issued quantity and image URL parsing.
- `test/orders/waiter_orders_test.dart`: waiter order flows remain intact.

## Environment repair note

The connected database had an early Phase 8 draft: no issuance tables, an
`issue_department_fulfillment` function with a `p_consumptions` parameter, and a
nullable `issued_quantity`. Migration 0014 now drops that legacy function before
creation, and migration 0017 repairs the nullable column. The live
`phase8:verify` run passed after applying 0014, 0015, 0016, and 0017 in order.
