# Phase 3: Entity-Relationship Diagram — Kano Lounge Management System

## Complete Relational Schema Diagram

```mermaid
erDiagram
    users ||--o{ categories : "creates (admin)"
    users ||--o{ products : "creates (admin)"
    users ||--o{ orders : "creates (waiter)"
    users ||--o{ order_fulfillments : "handles (cashier)"
    users ||--o{ ingredients : "creates (admin)"
    users ||--o{ production_batches : "produces (baker)"
    users ||--o{ stock_movements : "records"
    users ||--o{ waiter_ledger_entries : "waiter account"
    users ||--o{ waiter_ledger_entries : "recorded by"
    users ||--o{ audit_logs : "actor"

    categories ||--o{ products : "classifies"

    products ||--o| product_stock : "finished bakery balance"
    products ||--o{ order_items : "ordered via product_id"
    products ||--o{ production_batches : "produced item"
    products ||--o{ stock_movements : "finished stock delta"

    ingredients ||--o| ingredient_stock : "current balance"
    ingredients ||--o{ production_consumptions : "consumed in"
    ingredients ||--o{ stock_movements : "ingredient delta"

    production_batches ||--o{ production_consumptions : "consumes"

    orders ||--|{ order_fulfillments : "split by department"
    orders ||--|{ order_items : "contains"
    orders ||--o{ waiter_ledger_entries : "linked order"

    order_fulfillments ||--o{ order_items : "fulfills dept items"
    order_fulfillments ||--o{ waiter_ledger_entries : "issuance debit"

    waiter_ledger_entries ||--o{ waiter_ledger_entries : "reverses (related_entry_id)"
```

---

## Module Relationship Summary

1. **Identity (`users`) → Everything:** All operational actors link back to `public.users(id)` (`ON DELETE RESTRICT`) so historical accountability is never lost.
2. **Central Menu (`categories` → `products`) → Operations:** `products.id` is the single foreign key used by `order_items`, `product_stock`, `production_batches`, and `stock_movements`.
3. **Order Splitting (`orders` → `order_fulfillments` → `order_items`):** A composite foreign key `(fulfillment_id, order_id, department_snapshot)` guarantees items only belong to their matching department task on the same parent order.
4. **Financial Accountability (`order_fulfillments` + `orders` → `waiter_ledger_entries`):** Every cashier issuance creates an immutable ETB debit tied to the waiter, order, fulfillment task, and issuing cashier (`recorded_by`).
5. **Inventory Traceability (`product_stock` / `ingredient_stock` + `stock_movements`):** Current balances are updated transactionally alongside append-only movement records linking back to batches, fulfillments, or manual adjustments.
