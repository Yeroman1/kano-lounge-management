# Waiter Ledger Accounts

## Source of truth

`public.waiter_ledger_entries` is the immutable financial history. Balances are
derived from that history by `public.waiter_account_balances`; no separate
mutable balance column is maintained.

Phase 8 already posts one debit per department issuance through
`public.issue_department_fulfillment`. Phase 9 hardens and reads that ledger; it
does not change the Phase 8 issuance workflow.

## Ledger entry types

| `entry_type` | Direction | Purpose |
| --- | --- | --- |
| `debit_issuance` | debit | Items actually issued by a cashier |
| `credit_settlement` | credit | Payment recorded against a waiter account |
| `adjustment_debit` | debit | Audited increase correction |
| `adjustment_credit` | credit | Audited decrease correction |
| `reversal` | opposite of original | Reverses one non-reversal entry |

## Phase 9 columns and indexes

Migration `202612030018_phase9_ledger_accounts.sql` adds two generated columns:

- `source_type`: `fulfillment_issue`, `settlement`, `reversal`, or `adjustment`.
- `source_reference`: source issue, order, related entry, or ledger row ID.

Generated columns avoid rewriting historical rows and keep the source metadata
consistent with `entry_type`.

Indexes:

- `idx_waiter_ledger_waiter_dept_created`
- `idx_waiter_ledger_waiter_type_created`
- `idx_waiter_ledger_created`
- `uq_waiter_ledger_reversal` - at most one reversal per original entry

## Integrity trigger

`trg_waiter_ledger_validate` runs before insert and enforces:

- The waiter exists.
- `debit_issuance` entries target a user with role `waiter`.
- Issuance debits have an `issue_id`.
- Issuance waiter, order, fulfillment, department, and amount match the source
  `fulfillment_issues` row.
- A reversal has a `related_entry_id`.
- A reversal cannot reverse another reversal.
- A reversal uses the original waiter, amount, and department.
- A reversal uses the opposite direction.
- Reversals and adjustments require a non-blank `reference_note` reason.

Existing immutability triggers still prevent updates and deletes. Corrections
must be new ledger rows.

## Account balances

`public.waiter_account_balances` keeps its original column order and adds:

| Column | Meaning |
| --- | --- |
| `bakery_debits_etb` | Bakery debit total |
| `bakery_credits_etb` | Bakery credit total |
| `bakery_outstanding_etb` | Bakery debits minus bakery credits |
| `drinks_debits_etb` | Drinks debit total |
| `drinks_credits_etb` | Drinks credit total |
| `drinks_outstanding_etb` | Drinks debits minus drinks credits |
| `entry_count` | Number of ledger entries |

The authoritative outstanding balance remains `outstanding_balance_etb`. A
credit without a department reduces the overall balance but is not attributed to
bakery or drinks.

`public.waiter_account_totals` aggregates all waiter accounts for the admin
summary:

- `total_waiters`
- `active_waiters`
- `total_outstanding_etb`
- `total_bakery_outstanding_etb`
- `total_drinks_outstanding_etb`

All monetary columns are `NUMERIC(12,2)`.

## Access control

The API uses the service-role client, but role checks still run in the backend
service. Direct Postgres/Supabase access is also restricted:

- `anon` has no ledger access.
- `authenticated` has `SELECT` on ledger and account views but no ledger writes.
- `service_role` retains full access for server-side issuance.
- Waiters can read their own entries through existing waiter policies.
- Admins can read all entries through existing admin policies.
- Cashiers can read only `debit_issuance` rows for their own department.

Cashiers never see settlements, adjustments, or reversals through RLS.

## Idempotency and zero totals

`issue_department_fulfillment` remains the only Phase 9 debit writer. Its
idempotency key prevents duplicate issuance debits. If an issuance total is zero,
no ledger debit is created. Phase 9 preserves both behaviors.

## Future write workflows

Settlement, reversal, and adjustment HTTP workflows are deliberately deferred.
The database constraints are ready, but the authority and approval rules depend
on `OQ-01` and `OQ-03`. Until those are resolved, all Phase 9 account APIs are
read-only.
