# Phase 9 - Waiter Financial Accounts and Ledger

Phase 9 turns the Phase 8 issuance ledger into an auditable per-waiter financial
account and exposes read-only account and transaction views to waiters and
administrators.

> **Current scope:** read-only. Settlement, credit, reversal, and adjustment
> HTTP workflows are intentionally not implemented until `OQ-01` and `OQ-03` are
> confirmed. The database validation added in Phase 9 is ready for those future
> audited writes.

## Delivered

- Migration `database/supabase/migrations/202612030018_phase9_ledger_accounts.sql`.
- Generated ledger `source_type` and `source_reference` metadata.
- Ledger query indexes and a single-reversal unique index.
- `validate_waiter_ledger_entry()` trigger for issuance, reversal, and
  adjustment integrity.
- Expanded `public.waiter_account_balances` view with bakery, drinks, credit,
  and entry-count fields.
- New `public.waiter_account_totals` aggregate view.
- Least-privilege ledger/view grants and department cashier RLS.
- Read-only backend module at `/api/v1/waiter-accounts`.
- Flutter waiter account, admin account list, and admin account detail screens.
- Waiter dashboard balance summary and recent account activity.
- Backend, Flutter model, repository-fake, and widget tests.
- `npm run phase9:verify` live database verification script.

## Core financial rules

1. A waiter is debited only when a cashier actually issues items.
2. Submitting an order does not create debt.
3. Each waiter has an independent account.
4. Bakery and drinks balances are reported separately; the overall outstanding
   balance is authoritative.
5. Every debit carries a source issuance reference.
6. Credits reduce the outstanding balance.
7. Ledger history is immutable; corrections must use reversal or adjustment
   entries with a reason.
8. An idempotent issuance replay must not create a duplicate debit.
9. A zero-total issuance creates no ledger debit.
10. Monetary values remain PostgreSQL `NUMERIC(12,2)`; the API and client only
    format server-provided amounts.

## Read-only API

| Method | Path | Role |
| --- | --- | --- |
| `GET` | `/api/v1/waiter-accounts/me` | waiter |
| `GET` | `/api/v1/waiter-accounts/me/transactions` | waiter |
| `GET` | `/api/v1/waiter-accounts` | admin |
| `GET` | `/api/v1/waiter-accounts/:waiterId` | admin |
| `GET` | `/api/v1/waiter-accounts/:waiterId/transactions` | admin |

There are no Phase 9 `POST`, `PATCH`, `PUT`, or `DELETE` account endpoints.

## Flutter routes

| Route | Screen |
| --- | --- |
| `/waiter/account` | `WaiterAccountScreen` |
| `/admin/waiter-accounts` | `AdminWaiterAccountsScreen` |
| `/admin/waiter-accounts/:waiterId` | `AdminWaiterAccountDetailScreen` |

## Verification

```bash
# From server/
npm run typecheck
npm run test:unit
npm run phase9:verify

# From client/
flutter analyze
flutter test
```

`phase9:verify` requires migration `0018` to be applied and `DATABASE_URL` to be
configured in `server/.env`. It runs inside a transaction and rolls back its
temporary ledger rows.

## Open business decisions

- **OQ-01:** Who may record settlements, and which role is authoritative?
- **OQ-03:** Who may record reversals and adjustments?
- **OQ-09:** Credit limits are not enforced in Phase 9.

See [open-questions.md](../phase-1/open-questions.md).

## Related documents

- [ledger-accounts.md](./ledger-accounts.md) - schema, rules, RLS, and balances.
- [api-endpoints.md](./api-endpoints.md) - request and response contracts.
- [mobile.md](./mobile.md) - Flutter screens, providers, and navigation.
- [testing.md](./testing.md) - test coverage and verification workflow.
