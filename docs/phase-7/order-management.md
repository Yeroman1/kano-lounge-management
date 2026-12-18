# Phase 7: Customer Order Management Overview

## 1. Purpose

Phase 7 implements **unified customer order management** for the Kano Lounge Management System. A waiter creates a single customer order (`public.orders`) from the Admin-managed central menu (`public.products` + `public.categories`), and the system automatically splits and routes order items to the appropriate fulfillment departments (`bakery` and `drinks`) while preserving one unified order for tracking, collection, and serving.

---

## 2. Database & Migration Summary

Phase 7 builds on `202612030004_orders_and_department_fulfillment.sql` with two additive migrations:

| Migration | Additions |
| --- | --- |
| `202612030012_phase7_order_management.sql` | `orders.idempotency_key` (unique per waiter), `orders.collected_at`, `order_items.item_note`, `sync_order_status_from_fulfillments()` trigger, `create_customer_order()`, `collect_customer_order()`, and `serve_customer_order()` RPCs (`service_role` only). |
| `202612030013_phase7_department_fulfillment.sql` | `validate_order_item_snapshot()` trigger (authoritative product/category/price guard), `sync_order_item_status_from_fulfillment()` trigger, `advance_department_fulfillment()` RPC, and `cancel_customer_order()` RPC (`service_role` only). |

---

## 3. Core Rules Enforced

1. **Single Main Customer Order:** Mixed bakery + drinks orders create **1** `public.orders` record, **1** `public.order_fulfillments` task per participating department (`UNIQUE (order_id, department)`), and **N** `public.order_items` rows linked via composite foreign key `(fulfillment_id, order_id, department_snapshot)`.
2. **Centralized Menu Integration:** Products are read directly from `public.products` joined with `public.categories`. Inactive (`is_active = false`), unavailable (`is_available = false`), or inactive-category products are rejected by both Express validation and the `validate_order_item_snapshot()` database trigger.
3. **Authoritative ETB Price Snapshots:** Client-submitted prices are never accepted. Express fetches authoritative `unit_price` (ETB), `name`, `unit_of_measure`, and category `department` from PostgreSQL, and `order_items` persists immutable snapshots plus `line_total = ROUND(unit_price_snapshot * quantity, 2)`.
4. **Idempotent Submission:** Every `POST /api/v1/orders` carries an `idempotencyKey` (8–128 chars), serialized per `(waiter_id, idempotency_key)` with `pg_advisory_xact_lock` and backed by partial unique index `idx_orders_waiter_idempotency`.
5. **No Premature Debt or Stock Deduction:** Phase 7 order creation, collection, and serving never write `waiter_ledger_entries` or `stock_movements`. Financial ledger debits and stock issuance deductions belong to Phase 8 Cashier issuance.
6. **Customer & Table Model:** Orders record optional `table_reference` (e.g. `Table 03`), `notes`, and `waiter_id` without requiring registered customer accounts, allowing multiple orders per table over time.
