# Phase 8: Department Operations

Phase 8 turns the bakery and drinks cashier roles into fully operational
counters. Each department receives an isolated queue, stock view, issuance
workflow, and transaction history. Orders remain a single waiter-owned record
with one fulfillment per department.

## Documents

- [Department operations](./department-operations.md)
- [Cashier workflows](./cashier-workflows.md)
- [Item-level drinks preparation](./item-level-drinks.md)
- [API endpoints](./api-endpoints.md)
- [Stock, issuance, and ledger](./stock-and-ledger.md)
- [Realtime and access control](./realtime-and-rbac.md)
- [Testing and verification](./testing.md)

## Scope

Included:

- Bakery readiness, issuance, finished-stock deduction, and ledger debits.
- Drinks item-level `pending -> preparing -> ready` preparation.
- Drinks ingredient consumption when all active drinks items are ready.
- Department stock and issuance history.
- Admin read-only access to department operations through an explicit
  `department` filter.
- Realtime refresh for cashier queue, stock, and transactions.

Excluded:

- Settlement and payment collection.
- Issuance reversals or refunds.
- Admin department reporting UI.
- Waiter credit limits and settlement reports.

## Migrations

Apply in order:

1. `202612030014_phase8_department_operations.sql`
2. `202612030015_phase8_rls_updates.sql`
3. `202612030016_phase8_item_level_drinks.sql`
4. `202612030017_phase8_repair_issued_quantity.sql`

Migration 0016 is additive and replaces only the Phase 7 item synchronization
trigger and department advancement function. It does not rewrite migrations
0014 or 0015.

Migration 0017 repairs environments where an early 0014 draft created a
nullable `order_items.issued_quantity` without a default. It normalizes existing
rows and restores the default, nullability, and check constraint.

## Core rules

- The server authenticates the actor and derives the department from the role.
- Cashiers cannot update another department.
- Issuance and status updates are refused after an order is collected, served,
  or cancelled.
- Waiter ledger entries and stock movements are written inside the database
  transaction. Flutter never posts stock or ledger data directly.
- Issuance is idempotent per fulfillment and idempotency key.
