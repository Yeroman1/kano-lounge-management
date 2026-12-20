# Phase 9 Testing and Verification

## Backend unit coverage

| File | Coverage |
| --- | --- |
| `server/tests/ledger.schemas.test.ts` | List/query schemas, UUID params, date bounds, enum validation, pagination defaults |
| `server/tests/ledger.service.test.ts` | Account detail mapping, recent entries, filters, totals, role guards, not-found handling |
| `server/tests/ledger.routes.test.ts` | 401/403 role separation, admin/waiter endpoint access, validation, pagination, query forwarding |

Run:

```bash
cd server
npm run typecheck
npm run test:unit
```

`npm test` also includes the live integration test; it requires a configured
test database and may be skipped or unavailable in local-only runs.

## Flutter coverage

| File | Coverage |
| --- | --- |
| `client/test/ledger/ledger_models_test.dart` | DTO parsing, entry types, query parameters, equality, empty accounts |
| `client/test/ledger/waiter_account_screen_test.dart` | Balance summary, history rendering, filters, pagination reset, error state |
| `client/test/ledger/admin_waiter_accounts_test.dart` | Totals, waiter list, debounced search, detail history |

Run:

```bash
cd client
flutter analyze
flutter test
```

## Live database verification

`server/scripts/verify-phase9.ts` validates the applied migration and the ledger
behavior in one transaction:

1. Confirms source columns, views, trigger, and indexes exist.
2. Confirms authenticated cannot write ledger rows while service role can issue.
3. Creates mixed bakery/drinks orders through the order RPC.
4. Issues one department and confirms exactly one matching debit.
5. Replays the same issuance and confirms no duplicate debit.
6. Confirms bakery and drinks balances and account totals.
7. Confirms zero-total issuance creates no debit.
8. Confirms the original issue cannot be issued again.
9. Verifies reversal validation rules in rollback-only savepoints.
10. Rolls the transaction back.

Prerequisites:

- Migration `database/supabase/migrations/202612030018_phase9_ledger_accounts.sql`
  has been applied.
- `server/.env` contains a valid `DATABASE_URL`.
- Demo accounts exist (`npm run demo:provision`), including at least two active
  waiters and one active cashier per department.

Run:

```bash
cd server
npm run db:apply -- ../database/supabase/migrations/202612030018_phase9_ledger_accounts.sql
npm run phase9:verify
```

The verification script does not leave test ledger rows behind; the transaction
ends with `ROLLBACK`.

## Known gaps

- Settlement, credit, reversal, and adjustment HTTP workflows are not tested
  because they are not implemented in this read-only phase.
- `OQ-09` credit limits are not enforced.
- Live verification requires migration `0018` to be applied and `DATABASE_URL`
  to be available.
