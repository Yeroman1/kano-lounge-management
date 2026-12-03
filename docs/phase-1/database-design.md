# Phase 1: Database Design — Kano Lounge Management System

## 1. Design Principles (Supabase PostgreSQL)

- **Single Central Catalog:** `categories` and `products` exist once. Every module references `products.id` (`ON DELETE RESTRICT`).
- **Financial & Monetary Precision:** All prices, line totals, and ledger amounts use `NUMERIC(12, 2)`. Ingredient and stock quantities use `NUMERIC(12, 3)` (supporting both integer counts and fractional weights/volumes pending `OQ-06`).
- **Immutable History:** `order_items` snapshots product name, category, department, and unit price at order time. `waiter_ledger_entries`, `stock_movements`, and `audit_logs` are append-only.
- **Primary Keys & Timestamps:** All tables use `UUID` primary keys (`DEFAULT gen_random_uuid()`) and `TIMESTAMPTZ` timestamps (`DEFAULT now()`).
- **Foreign Key Indexing:** Every foreign key column receives a dedicated B-tree index to keep joins and RLS checks fast.

---

## 2. High-Level Entity-Relationship Diagram

```mermaid
erDiagram
    users ||--o{ orders : "creates (waiter)"
    users ||--o{ order_fulfillments : "handles (cashier)"
    users ||--o{ production_batches : "records (baker)"
    users ||--o{ waiter_ledger_entries : "waiter account"
    users ||--o{ stock_movements : "performed by"
    users ||--o{ audit_logs : "actor"

    categories ||--o{ products : "categorizes"
    products ||--o| product_stock : "finished bakery stock"
    products ||--o{ order_items : "referenced by"
    products ||--o{ production_batches : "produced item"
    products ||--o{ stock_movements : "finished stock delta"

    ingredients ||--o| ingredient_stock : "current balance"
    ingredients ||--o{ production_consumptions : "consumed in"
    ingredients ||--o{ stock_movements : "ingredient delta"

    production_batches ||--o{ production_consumptions : "uses"

    orders ||--|{ order_items : "contains"
    orders ||--|{ order_fulfillments : "split by dept"
    order_fulfillments ||--o{ order_items : "groups"
    orders ||--o{ waiter_ledger_entries : "linked order"
    order_fulfillments ||--o{ waiter_ledger_entries : "issuance debit"
```

---

## 3. Core Entities & Constraints

### 3.1 Users & Roles (`users`)
Maps 1:1 with `auth.users` in Supabase Auth.

| Column | Type | Constraints / Notes |
| --- | --- | --- |
| `id` | `UUID` | PK, FK → `auth.users(id)` |
| `full_name` | `TEXT` | `NOT NULL` |
| `email` | `TEXT` | `NOT NULL UNIQUE` |
| `role` | `TEXT` | `NOT NULL CHECK (role IN ('admin','baker','bakery_cashier','drinks_cashier','waiter'))` |
| `is_active` | `BOOLEAN` | `NOT NULL DEFAULT true` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` |

---

### 3.2 Centralized Menu (`categories`, `products`)

#### `categories`
| Column | Type | Constraints / Notes |
| --- | --- | --- |
| `id` | `UUID` | PK |
| `name` | `TEXT` | `NOT NULL UNIQUE` (e.g., Bakery, Hot Drinks, Cold Drinks) |
| `department` | `TEXT` | `NOT NULL CHECK (department IN ('bakery','drinks'))` (extensible if Admin adds new departments later) |
| `sort_order` | `INTEGER` | `NOT NULL DEFAULT 0` |
| `is_active` | `BOOLEAN` | `NOT NULL DEFAULT true` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` |

#### `products` (Single Source of Truth)
| Column | Type | Constraints / Notes |
| --- | --- | --- |
| `id` | `UUID` | PK |
| `category_id` | `UUID` | `NOT NULL`, FK → `categories(id) ON DELETE RESTRICT` |
| `sku` | `TEXT` | `UNIQUE` (optional short code) |
| `name` | `TEXT` | `NOT NULL UNIQUE` |
| `description` | `TEXT` | Nullable |
| `unit_price` | `NUMERIC(12, 2)` | `NOT NULL CHECK (unit_price >= 0)` |
| `unit_of_measure` | `TEXT` | `NOT NULL DEFAULT 'unit'` (e.g., piece, cup, bottle) |
| `track_finished_stock` | `BOOLEAN` | `NOT NULL DEFAULT false` (`true` for stocked bakery goods) |
| `low_stock_threshold` | `NUMERIC(12, 3)` | `NOT NULL DEFAULT 0 CHECK (low_stock_threshold >= 0)` |
| `is_active` | `BOOLEAN` | `NOT NULL DEFAULT true` |
| `created_by` | `UUID` | `NOT NULL`, FK → `users(id)` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` |

**How Centralized Menu Connects Everywhere:**
- **Waiter Ordering:** Queries `products JOIN categories` where `products.is_active = true AND categories.is_active = true`.
- **Bakery Cashier & Baker:** Filter `products` via `categories.department = 'bakery'`.
- **Drinks Cashier:** Filters `products` via `categories.department = 'drinks'`.
- **Inventory:** `product_stock.product_id` and `stock_movements.product_id` reference `products.id` directly—no duplicated bakery product table exists.
- **Production:** `production_batches.product_id` references `products.id`.
- **Orders & Reports:** `order_items.product_id` references `products.id` for grouping/analytics while storing immutable snapshot fields for historical accuracy.

---

### 3.3 Orders & Department Fulfillment (`orders`, `order_fulfillments`, `order_items`)

#### `orders`
| Column | Type | Constraints / Notes |
| --- | --- | --- |
| `id` | `UUID` | PK |
| `order_number` | `TEXT` | `NOT NULL UNIQUE` (human-readable sequential ticket, e.g., `ORD-20261202-001`) |
| `waiter_id` | `UUID` | `NOT NULL`, FK → `users(id)` |
| `table_reference` | `TEXT` | Nullable (table/lounge area label) |
| `notes` | `TEXT` | Nullable |
| `status` | `TEXT` | `NOT NULL CHECK (status IN ('open','in_progress','ready','collected','served','cancelled'))` |
| `total_amount` | `NUMERIC(12, 2)` | `NOT NULL CHECK (total_amount >= 0)` (sum of `order_items.line_total`) |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` |
| `served_at` | `TIMESTAMPTZ` | Nullable |

#### `order_fulfillments` (One Row per Participating Department per Order)
| Column | Type | Constraints / Notes |
| --- | --- | --- |
| `id` | `UUID` | PK |
| `order_id` | `UUID` | `NOT NULL`, FK → `orders(id) ON DELETE CASCADE` |
| `department` | `TEXT` | `NOT NULL CHECK (department IN ('bakery','drinks'))` |
| `status` | `TEXT` | `NOT NULL CHECK (status IN ('pending','preparing','ready','issued','cancelled'))` |
| `handled_by` | `UUID` | Nullable, FK → `users(id)` (Cashier who processed/issued) |
| `issued_at` | `TIMESTAMPTZ` | Nullable |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` |
| **Constraint** | | `UNIQUE (order_id, department)` — guarantees at most one Bakery task and one Drinks task per order |

#### `order_items` (With Historical Snapshots)
| Column | Type | Constraints / Notes |
| --- | --- | --- |
| `id` | `UUID` | PK |
| `order_id` | `UUID` | `NOT NULL`, FK → `orders(id) ON DELETE CASCADE` |
| `fulfillment_id` | `UUID` | `NOT NULL`, FK → `order_fulfillments(id)` |
| `product_id` | `UUID` | `NOT NULL`, FK → `products(id) ON DELETE RESTRICT` |
| `product_name_snapshot` | `TEXT` | `NOT NULL` |
| `category_name_snapshot` | `TEXT` | `NOT NULL` |
| `department_snapshot` | `TEXT` | `NOT NULL CHECK (department_snapshot IN ('bakery','drinks'))` |
| `unit_price_snapshot` | `NUMERIC(12, 2)` | `NOT NULL CHECK (unit_price_snapshot >= 0)` |
| `quantity` | `NUMERIC(12, 3)` | `NOT NULL CHECK (quantity > 0)` |
| `line_total` | `NUMERIC(12, 2)` | `NOT NULL CHECK (line_total >= 0)` |
| `item_status` | `TEXT` | `NOT NULL CHECK (item_status IN ('pending','preparing','ready','issued','cancelled'))` |

> **Why snapshots:** If Admin renames a product or changes its price from `10.00` to `12.50` tomorrow, `order_items` retains the original name and `10.00` price for all past orders, waiter debits, and historical revenue reports.

---

### 3.4 Inventory & Bakery Production (`ingredients`, `ingredient_stock`, `product_stock`, `production_batches`, `production_consumptions`, `stock_movements`)

#### `ingredients`
| Column | Type | Constraints / Notes |
| --- | --- | --- |
| `id` | `UUID` | PK |
| `name` | `TEXT` | `NOT NULL UNIQUE` (e.g., Bread Flour, Sugar, Coffee Beans, Whole Milk) |
| `department_scope` | `TEXT` | `NOT NULL CHECK (department_scope IN ('bakery','drinks','shared'))` |
| `unit_of_measure` | `TEXT` | `NOT NULL` (e.g., `kg`, `g`, `L`, `pcs`) |
| `low_stock_threshold` | `NUMERIC(12, 3)` | `NOT NULL DEFAULT 0 CHECK (low_stock_threshold >= 0)` |
| `is_active` | `BOOLEAN` | `NOT NULL DEFAULT true` |

#### `ingredient_stock` & `product_stock` (Current Balances Locked During Transactions)
- `ingredient_stock`: `ingredient_id` (PK, FK → `ingredients.id`), `quantity_on_hand` (`NUMERIC(12, 3) NOT NULL DEFAULT 0 CHECK (quantity_on_hand >= 0)`), `updated_at`.
- `product_stock`: `product_id` (PK, FK → `products.id`), `quantity_on_hand` (`NUMERIC(12, 3) NOT NULL DEFAULT 0`), `updated_at`. *(Whether `CHECK (quantity_on_hand >= 0)` is strict or overridable depends on `OQ-06`.)*

#### `production_batches` & `production_consumptions`
- `production_batches`:
  - `id` (`UUID` PK), `product_id` (FK → `products.id`), `baker_id` (FK → `users.id`), `planned_quantity` (`NUMERIC(12, 3)`), `actual_quantity` (`NUMERIC(12, 3)`), `wastage_quantity` (`NUMERIC(12, 3) DEFAULT 0`), `status` (`draft` | `completed`), `notes`, `produced_at`.
- `production_consumptions`:
  - `id` (`UUID` PK), `batch_id` (FK → `production_batches.id`), `ingredient_id` (FK → `ingredients.id`), `quantity_used` (`NUMERIC(12, 3) CHECK (quantity_used > 0)`).

#### `stock_movements` (Append-Only Inventory Ledger)
| Column | Type | Constraints / Notes |
| --- | --- | --- |
| `id` | `UUID` | PK |
| `product_id` | `UUID` | Nullable, FK → `products(id)` |
| `ingredient_id` | `UUID` | Nullable, FK → `ingredients(id)` |
| `movement_type` | `TEXT` | `NOT NULL CHECK (movement_type IN ('purchase_in','production_in','ingredient_consume','sale_issue','wastage','adjustment'))` |
| `quantity_delta` | `NUMERIC(12, 3)` | `NOT NULL CHECK (quantity_delta <> 0)` (positive = in, negative = out) |
| `reference_type` | `TEXT` | Nullable (e.g., `production_batch`, `order_fulfillment`, `manual_adjustment`) |
| `reference_id` | `UUID` | Nullable |
| `reason` | `TEXT` | Nullable (mandatory for `wastage` and `adjustment`) |
| `recorded_by` | `UUID` | `NOT NULL`, FK → `users(id)` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` |
| **Constraint** | | `CHECK ((product_id IS NOT NULL AND ingredient_id IS NULL) OR (product_id IS NULL AND ingredient_id IS NOT NULL))` |

---

### 3.5 Waiter Financial Ledger (`waiter_ledger_entries` & Balance View)

#### `waiter_ledger_entries` (Append-Only)
| Column | Type | Constraints / Notes |
| --- | --- | --- |
| `id` | `UUID` | PK |
| `waiter_id` | `UUID` | `NOT NULL`, FK → `users(id)` |
| `entry_type` | `TEXT` | `NOT NULL CHECK (entry_type IN ('debit_issuance','credit_settlement','adjustment_debit','adjustment_credit','reversal'))` |
| `amount` | `NUMERIC(12, 2)` | `NOT NULL CHECK (amount > 0)` |
| `direction` | `TEXT` | `NOT NULL CHECK (direction IN ('debit','credit'))` (consistent with `entry_type`) |
| `order_id` | `UUID` | Nullable, FK → `orders(id)` |
| `fulfillment_id` | `UUID` | Nullable, FK → `order_fulfillments(id)` |
| `related_entry_id` | `UUID` | Nullable, FK → `waiter_ledger_entries(id)` (used for reversals) |
| `reference_note` | `TEXT` | Nullable (settlement note / adjustment justification) |
| `recorded_by` | `UUID` | `NOT NULL`, FK → `users(id)` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` |

**Derived Balance View (`waiter_account_balances`):**
Computes per waiter:
- `total_debits = SUM(amount) FILTER (WHERE direction = 'debit')`
- `total_credits = SUM(amount) FILTER (WHERE direction = 'credit')`
- `outstanding_balance = COALESCE(total_debits, 0) - COALESCE(total_credits, 0)`

> **Note (`OQ-01`):** Whether a waiter has one unified balance across both departments or department-tagged settlements can be supported cleanly using `fulfillment_id` (and an optional `department` tag if `OQ-01` requires separate Bakery vs. Drinks settlements).

---

### 3.6 System Audit Log (`audit_logs`)
| Column | Type | Constraints / Notes |
| --- | --- | --- |
| `id` | `UUID` | PK |
| `actor_id` | `UUID` | `NOT NULL`, FK → `users(id)` |
| `action` | `TEXT` | `NOT NULL` (e.g., `menu.product.updated`, `ledger.settlement.recorded`, `stock.adjusted`) |
| `entity_type` | `TEXT` | `NOT NULL` |
| `entity_id` | `UUID` | `NOT NULL` |
| `metadata` | `JSONB` | `NOT NULL DEFAULT '{}'::jsonb` (before/after diffs, IP/context, reason) |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` |

---

## 4. Key Indexes

- `idx_products_category_active` on `products (category_id, is_active)`
- `idx_orders_waiter_created` on `orders (waiter_id, created_at DESC)`
- `idx_fulfillments_dept_status` on `order_fulfillments (department, status, created_at)` (fast live queues for Cashiers)
- `idx_order_items_order_id` and `idx_order_items_product_id` on `order_items`
- `idx_stock_movements_product_created` and `idx_stock_movements_ingredient_created` on `stock_movements`
- `idx_ledger_waiter_created` on `waiter_ledger_entries (waiter_id, created_at DESC)`
- `idx_audit_logs_entity` on `audit_logs (entity_type, entity_id, created_at DESC)`
