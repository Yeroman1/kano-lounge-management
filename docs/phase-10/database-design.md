# Phase 10 Database Design

## Migrations

| Migration | Purpose |
| --- | --- |
| `202612030019_phase10_inventory_management.sql` | Base Phase 10 schema: inventory categories, stock receipts, low-stock alerts, cost columns, category link on ingredients, Phase 10 RPC implementations |
| `202612030020_phase10_inventory_rls.sql` | RLS policies and least-privilege grants |
| `202612030021_phase10_inventory_integrity.sql` | Idempotency-conflict hardening, advisory-lock serialization, public wrapper functions, internal function revocation |

## Tables and columns

- `inventory_categories`: scoped ingredient grouping with `department_scope`,
  `description`, `sort_order`, `is_active`, actor/timestamps.
- `ingredients` additions: `category_id` reference, `latest_unit_cost_etb`,
  `average_unit_cost_etb`.
- `stock_receipts`: receipt header/detail fields including entered quantity/unit,
  converted base quantity, supplier, total/unit cost, received timestamp,
  delivery reference, partial-delivery flag, notes, and receiver.
- `low_stock_alerts`: one alert row per item/status lifecycle with item type,
  item reference, current/threshold quantities, and trigger/resolve timestamps.
- `stock_movements` already existed; Phase 10 uses additional fields such as
  previous balance, input quantity/unit, costs, related movement id, and
  movement-type metadata through the existing schema.
- Idempotency records (schema from migration 0019/0020) store key, operation,
  target type/id, and result references used by replay checks.

## RPC wrappers (migration 0021)

Public functions executable by `service_role`:

- `record_stock_receiving`
- `record_inventory_adjustment`
- `reverse_stock_movement`

Each wrapper:

1. Serializes on `pg_advisory_xact_lock(hashtextextended(idempotency_key, ...))`.
2. Checks whether the key was already used.
3. Same target/operation -> returns existing result (`replayed = true`, and
   adjustments force `changed = false`).
4. Different target/operation -> raises an `Idempotency key conflict: ...` error,
   mapped by the server to `409 IDEMPOTENCY_CONFLICT`.
5. Otherwise calls the renamed `_internal` implementation and stores/returns a
   non-replayed result.

Internal implementations are revoked from `PUBLIC`, `anon`, `authenticated`, and
`service_role`; API callers must use the wrappers.

## Rules enforced in the database/service

- Positive receipts; wastage delta must be positive; set adjustments cannot be
  negative; delta adjustments cannot be zero.
- Unit changes blocked if the ingredient has stock on hand or movement history.
- Low-stock alert threshold must be > 0 for an active warning.
- Reversal must target a reversible movement and cannot reuse a reversal key for
  another movement.
- Applying migration 0021 requires applying 0019 and 0020 first.
