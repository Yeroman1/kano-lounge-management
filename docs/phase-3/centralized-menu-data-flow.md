# Phase 3: Centralized Menu Data Flow — Kano Lounge Management System

## 1. Single Source of Truth Principle

The Kano Lounge Management System enforces **one Admin-owned product catalog** (`public.categories` + `public.products`).

- No separate `bakery_products`, `drinks_products`, `waiter_menu`, or `inventory_products` tables exist.
- Operational visibility is implemented through **category department classification** (`categories.department IN ('bakery', 'drinks')`) and role-scoped queries/views, never by duplicating rows.

---

## 2. How the Central Menu Connects to Every Module

```mermaid
flowchart LR
    Admin["Admin (Owner of Menu)"] -->|"INSERT / UPDATE / Deactivate"| Cat["public.categories (department: bakery | drinks)"]
    Cat --> Prod["public.products (id, name, unit_price ETB, track_finished_stock, is_active)"]

    Prod -->|"is_active = true"| Waiter["Waiter Order Builder"]
    Prod -->|"dept = 'bakery'"| Baker["Baker Production Batches (production_batches.product_id)"]
    Prod -->|"dept = 'bakery' + track_finished_stock"| BakeryStock["Finished Bakery Stock (product_stock.product_id)"]
    Prod -->|"dept = 'bakery'"| BakeryQueue["Bakery Cashier Fulfillment"]
    Prod -->|"dept = 'drinks'"| DrinksQueue["Drinks Cashier Fulfillment"]
    Prod -->|"Snapshots name, dept, unit, price"| OrderItems["order_items (historical records)"]
    OrderItems -->|"Issued value"| Ledger["waiter_ledger_entries (ETB)"]
    OrderItems -->|"product_id + snapshots"| Reports["Sales & Performance Reports"]
```

### Module-by-Module Connection

1. **Waiter Ordering:** Reads active products (`products.is_active = true AND categories.is_active = true`) to build a single customer order mixing bakery and drink items.
2. **Department Routing (Order Splitting):** When an order is submitted, the backend looks up `categories.department` for each `product_id`, groups items by department, and generates `order_fulfillments` (`bakery` and/or `drinks`).
3. **Bakery Production:** `production_batches.product_id` references `products.id` directly (restricted to bakery items in application validation). Completing a batch credits `product_stock` for that exact `product_id`.
4. **Inventory (`product_stock` & `stock_movements`):** Finished bakery stock is keyed 1:1 by `product_stock.product_id`. When `bakery_cashier` issues a bakery order item, stock is deducted from `product_stock` for `order_items.product_id`.
5. **Drinks Operations:** `drinks_cashier` views items belonging to `categories.department = 'drinks'` and fulfills incoming `order_fulfillments` without maintaining a separate drinks catalog.
6. **Reporting:** Revenue reports aggregate `order_items.line_total` (captured in ETB at order time) while optionally grouping by `products.id` or `categories.id`.

---

## 3. Historical Price & Name Snapshot Preservation

When a Waiter submits an order, the Express.js backend reads the current authoritative record from `public.products` joined with `public.categories` inside the order-creation transaction and copies these immutable values into `public.order_items`:

- `product_id` (foreign key `ON DELETE RESTRICT` — prevents hard deletion of referenced products)
- `product_name_snapshot`
- `category_name_snapshot`
- `department_snapshot`
- `unit_of_measure_snapshot`
- `unit_price_snapshot` (`NUMERIC(12, 2)` ETB)
- `line_total` (`ROUND(unit_price_snapshot * quantity, 2)`)

### Behavior on Menu Edits & Deactivation
- **Price Change (e.g., 80.00 ETB → 95.00 ETB):** Only `products.unit_price` updates. All existing `order_items`, `orders.total_amount`, `waiter_ledger_entries`, and historical reports retain `80.00 ETB`.
- **Rename:** Existing receipts/orders display `product_name_snapshot`, while `products.id` preserves product-level analytics continuity.
- **Deactivation (`is_active = false`):** Blocks new `order_items` from being created for that product, while all historical orders, production batches, and stock movements remain fully queryable.
