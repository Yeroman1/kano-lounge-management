# Phase 3: Database Schema Specification — Kano Lounge Management System

## 1. Scope & Alignment With Phase 1 and Phase 2

This specification implements the relational schema for the **Kano Lounge Management System** on **Supabase PostgreSQL** (`PostgreSQL 15+`).

### Phase 2 Structural Reconciliation
- Phase 2 initialized Supabase CLI configuration at `database/supabase/config.toml` and `database/supabase/migrations/`.
- Because Supabase CLI resolves migrations from `supabase/migrations/` relative to the project workdir (`database/`), all ordered SQL migration files live under **`database/supabase/migrations/`**, while `database/migrations/README.md` documents this canonical location so there are no duplicated migration files.

### Monetary & Quantity Types
- **Currency:** Ethiopian Birr (**ETB**), stored using exact fixed-point `NUMERIC(12, 2)` (never `FLOAT` or `DOUBLE PRECISION`) alongside an explicit `currency TEXT NOT NULL DEFAULT 'ETB'` column.
- **Quantities:** Stored as `NUMERIC(12, 3)` so both whole-unit counts (`1`, `2`) and fractional ingredient weights/volumes (`0.250 kg`, `1.500 L`) are exact (subject to `OQ-06` for menu item integer enforcement).
- **Timestamps & Keys:** All tables use `UUID` primary keys (`gen_random_uuid()`) and `TIMESTAMPTZ` columns (`DEFAULT now()`).

---

## 2. Tables Overview

| Module | Table / View | Purpose | Mutability |
| --- | --- | --- | --- |
| Identity & Roles | `public.users` | Operational staff profiles mapped 1:1 to `auth.users` | Mutable (`admin` via backend) |
| Centralized Menu | `public.categories` | Menu categories mapped to `bakery` or `drinks` fulfillment | Mutable (`admin` only) |
| Centralized Menu | `public.products` | Single source of truth for all sellable products & ETB prices | Mutable (`admin` only) |
| Customer Orders | `public.orders` | Unified customer order header | Mutable (state transitions) |
| Fulfillment | `public.order_fulfillments` | Department-split fulfillment tasks (`bakery` / `drinks`) per order | Mutable (state transitions) |
| Order Lines | `public.order_items` | Line items linking `products.id` with immutable ETB/name snapshots | Snapshots immutable; status updates |
| Inventory | `public.ingredients` | Raw bakery and drinks ingredients / supplies | Mutable (`admin` only) |
| Inventory | `public.ingredient_stock` | Current locked balance per ingredient | Transactional updates only |
| Inventory | `public.product_stock` | Current locked balance of finished bakery products (`products.id`) | Transactional updates only |
| Production | `public.production_batches` | Baker production batch headers, output, and batch wastage | Draft → Completed |
| Production | `public.production_consumptions` | Ingredients consumed per production batch | Mutable in draft; locked on complete |
| Inventory Ledger | `public.stock_movements` | Unified append-only inventory movement audit trail | **Append-only (immutable)** |
| Financial Ledger | `public.waiter_ledger_entries` | Immutable ETB debit/credit ledger for waiter accountability | **Append-only (immutable)** |
| Financial View | `public.waiter_account_balances` | Derived outstanding ETB balance per waiter (`debits - credits`) | Read-only SQL view |
| Audit | `public.audit_logs` | Security and operational audit trail | **Append-only (immutable)** |

---

## 3. Detailed Table Definitions

### 3.1 `public.users`
Separates Supabase Auth identity (`auth.users`) from operational employee metadata and role authorization.

| Column | Type | Constraints | Notes |
| --- | --- | --- | --- |
| `id` | `UUID` | `PRIMARY KEY`, `REFERENCES auth.users(id) ON DELETE RESTRICT` | Matches Supabase Auth user UUID |
| `full_name` | `TEXT` | `NOT NULL` | Display name on orders & ledgers |
| `email` | `TEXT` | `NOT NULL UNIQUE` | Operational login email |
| `phone` | `TEXT` | Nullable | Optional contact number |
| `role` | `TEXT` | `NOT NULL CHECK (role IN ('admin','baker','bakery_cashier','drinks_cashier','waiter'))` | Strict 5-role domain |
| `is_active` | `BOOLEAN` | `NOT NULL DEFAULT true` | Soft-deactivation flag |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` | |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` | Maintained by `set_updated_at` trigger |

**Indexes:** `idx_users_role_active` on `(role, is_active)`.

---

### 3.2 `public.categories` (Centralized Menu Categories)
| Column | Type | Constraints | Notes |
| --- | --- | --- | --- |
| `id` | `UUID` | `PRIMARY KEY DEFAULT gen_random_uuid()` | |
| `name` | `TEXT` | `NOT NULL UNIQUE` | e.g., Bakery, Hot Drinks, Cold Drinks |
| `department` | `TEXT` | `NOT NULL CHECK (department IN ('bakery','drinks'))` | Operational routing target |
| `description` | `TEXT` | Nullable | |
| `sort_order` | `INTEGER` | `NOT NULL DEFAULT 0` | Menu display order |
| `is_active` | `BOOLEAN` | `NOT NULL DEFAULT true` | |
| `created_by` | `UUID` | `NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT` | Admin who created |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` | |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` | |

**Indexes:** `idx_categories_dept_active` on `(department, is_active, sort_order)`.

---

### 3.3 `public.products` (Single Source of Truth Menu Catalog)
| Column | Type | Constraints | Notes |
| --- | --- | --- | --- |
| `id` | `UUID` | `PRIMARY KEY DEFAULT gen_random_uuid()` | Single ID referenced across all modules |
| `category_id` | `UUID` | `NOT NULL REFERENCES public.categories(id) ON DELETE RESTRICT` | Determines operational department |
| `sku` | `TEXT` | `UNIQUE` | Optional short product code |
| `name` | `TEXT` | `NOT NULL UNIQUE` | Canonical menu item name |
| `description` | `TEXT` | Nullable | |
| `unit_price` | `NUMERIC(12, 2)` | `NOT NULL CHECK (unit_price >= 0)` | Current price in ETB |
| `currency` | `TEXT` | `NOT NULL DEFAULT 'ETB' CHECK (currency = 'ETB')` | |
| `unit_of_measure` | `TEXT` | `NOT NULL DEFAULT 'unit'` | e.g., `piece`, `loaf`, `cup`, `bottle` |
| `track_finished_stock` | `BOOLEAN` | `NOT NULL DEFAULT false` | `true` for stocked bakery products |
| `low_stock_threshold` | `NUMERIC(12, 3)` | `NOT NULL DEFAULT 0 CHECK (low_stock_threshold >= 0)` | Alert threshold |
| `is_active` | `BOOLEAN` | `NOT NULL DEFAULT true` | `false` prevents new orders while keeping history |
| `created_by` | `UUID` | `NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT` | |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` | |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` | |

**Indexes:** `idx_products_category_active` on `(category_id, is_active)`, `idx_products_active_name` on `(name) WHERE is_active = true`.

---

### 3.4 `public.orders`
| Column | Type | Constraints | Notes |
| --- | --- | --- | --- |
| `id` | `UUID` | `PRIMARY KEY DEFAULT gen_random_uuid()` | |
| `order_number` | `TEXT` | `NOT NULL UNIQUE DEFAULT ('ORD-' || lpad(nextval('public.order_number_seq')::text, 6, '0'))` | Sequential human-readable ticket |
| `waiter_id` | `UUID` | `NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT` | Waiter who owns the order |
| `table_reference` | `TEXT` | Nullable | Table or lounge zone |
| `notes` | `TEXT` | Nullable | Customer/service notes |
| `status` | `TEXT` | `NOT NULL DEFAULT 'open' CHECK (status IN ('open','in_progress','ready','collected','served','cancelled'))` | Aggregated main order status |
| `total_amount` | `NUMERIC(12, 2)` | `NOT NULL DEFAULT 0 CHECK (total_amount >= 0)` | ETB total from snapshot line totals |
| `currency` | `TEXT` | `NOT NULL DEFAULT 'ETB' CHECK (currency = 'ETB')` | |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` | |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` | |
| `served_at` | `TIMESTAMPTZ` | Nullable | |
| `cancelled_at` | `TIMESTAMPTZ` | Nullable | |

**Indexes:** `idx_orders_waiter_created` on `(waiter_id, created_at DESC)`, `idx_orders_status_created` on `(status, created_at DESC)`.

---

### 3.5 `public.order_fulfillments`
Separates fulfillment per department (`bakery` vs. `drinks`) while keeping one main `orders` parent.

| Column | Type | Constraints | Notes |
| --- | --- | --- | --- |
| `id` | `UUID` | `PRIMARY KEY DEFAULT gen_random_uuid()` | |
| `order_id` | `UUID` | `NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE` | |
| `department` | `TEXT` | `NOT NULL CHECK (department IN ('bakery','drinks'))` | |
| `status` | `TEXT` | `NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','preparing','ready','issued','cancelled'))` | Independent department status |
| `handled_by` | `UUID` | Nullable `REFERENCES public.users(id) ON DELETE RESTRICT` | Cashier processing/issuing |
| `issued_at` | `TIMESTAMPTZ` | Nullable | |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` | |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` | |

**Unique Constraints:**
- `uq_fulfillments_order_dept`: `UNIQUE (order_id, department)` (at most one bakery and one drinks fulfillment per order).
- `uq_fulfillments_id_order_dept`: `UNIQUE (id, order_id, department)` (enables composite FK from `order_items`).

**Indexes:** `idx_fulfillments_dept_status_created` on `(department, status, created_at)`, `idx_fulfillments_handled_by` on `(handled_by)`.

---

### 3.6 `public.order_items`
| Column | Type | Constraints | Notes |
| --- | --- | --- | --- |
| `id` | `UUID` | `PRIMARY KEY DEFAULT gen_random_uuid()` | |
| `order_id` | `UUID` | `NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE` | |
| `fulfillment_id` | `UUID` | `NOT NULL` | Part of composite FK |
| `product_id` | `UUID` | `NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT` | Links to central menu |
| `product_name_snapshot` | `TEXT` | `NOT NULL` | Preserved name at order time |
| `category_name_snapshot` | `TEXT` | `NOT NULL` | Preserved category at order time |
| `department_snapshot` | `TEXT` | `NOT NULL CHECK (department_snapshot IN ('bakery','drinks'))` | Preserved department |
| `unit_of_measure_snapshot` | `TEXT` | `NOT NULL` | Preserved unit |
| `unit_price_snapshot` | `NUMERIC(12, 2)` | `NOT NULL CHECK (unit_price_snapshot >= 0)` | Preserved ETB price |
| `quantity` | `NUMERIC(12, 3)` | `NOT NULL CHECK (quantity > 0)` | |
| `line_total` | `NUMERIC(12, 2)` | `NOT NULL CHECK (line_total = ROUND(unit_price_snapshot * quantity, 2))` | Exact ETB line total |
| `item_status` | `TEXT` | `NOT NULL DEFAULT 'pending' CHECK (item_status IN ('pending','preparing','ready','issued','cancelled'))` | Item-level independent status |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` | |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` | |

**Composite FK:** `FOREIGN KEY (fulfillment_id, order_id, department_snapshot) REFERENCES public.order_fulfillments(id, order_id, department) ON DELETE CASCADE`.

**Indexes:** `idx_order_items_order_id`, `idx_order_items_fulfillment_id`, `idx_order_items_product_id`.

---

### 3.7 Inventory & Production Tables

#### `public.ingredients`
Tracks bakery ingredients, drinks ingredients, and shared lounge consumables.
- `id` (`UUID` PK), `name` (`TEXT NOT NULL UNIQUE`), `department_scope` (`TEXT NOT NULL CHECK (department_scope IN ('bakery','drinks','shared'))`), `unit_of_measure` (`TEXT NOT NULL`), `low_stock_threshold` (`NUMERIC(12,3) NOT NULL DEFAULT 0 CHECK (>= 0)`), `is_active` (`BOOLEAN NOT NULL DEFAULT true`), `created_by` (`UUID NOT NULL REFERENCES users(id)`), `created_at`, `updated_at`.

#### `public.ingredient_stock` & `public.product_stock`
- `public.ingredient_stock`: `ingredient_id` (`UUID PK REFERENCES ingredients(id) ON DELETE RESTRICT`), `quantity_on_hand` (`NUMERIC(12,3) NOT NULL DEFAULT 0 CHECK (>= 0)`), `updated_at`.
- `public.product_stock`: `product_id` (`UUID PK REFERENCES products(id) ON DELETE RESTRICT`), `quantity_on_hand` (`NUMERIC(12,3) NOT NULL DEFAULT 0 CHECK (>= 0)`), `updated_at`. *(Note `OQ-06`: if temporary negative finished bakery stock override is approved later, this single `CHECK` constraint can be adjusted in a follow-up migration.)*

#### `public.production_batches` & `public.production_consumptions`
- `public.production_batches`: `id` (`UUID` PK), `batch_code` (`TEXT NOT NULL UNIQUE DEFAULT ...`), `product_id` (`UUID NOT NULL REFERENCES products(id) ON DELETE RESTRICT`), `baker_id` (`UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT`), `planned_quantity` (`NUMERIC(12,3) NOT NULL CHECK (planned_quantity >= 0)`), `actual_quantity` (`NUMERIC(12,3) NOT NULL CHECK (actual_quantity >= 0)`), `wastage_quantity` (`NUMERIC(12,3) NOT NULL DEFAULT 0 CHECK (wastage_quantity >= 0)`), `status` (`TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','completed','cancelled'))`), `notes` (`TEXT`), `produced_at` (`TIMESTAMPTZ NOT NULL DEFAULT now()`), `created_at`, `updated_at`.
- `public.production_consumptions`: `id` (`UUID` PK), `batch_id` (`UUID NOT NULL REFERENCES production_batches(id) ON DELETE CASCADE`), `ingredient_id` (`UUID NOT NULL REFERENCES ingredients(id) ON DELETE RESTRICT`), `quantity_used` (`NUMERIC(12,3) NOT NULL CHECK (quantity_used > 0)`), `created_at`, `UNIQUE (batch_id, ingredient_id)`.

#### `public.stock_movements` (Append-Only)
- `id` (`UUID` PK), `product_id` (`UUID REFERENCES products(id) ON DELETE RESTRICT`), `ingredient_id` (`UUID REFERENCES ingredients(id) ON DELETE RESTRICT`), `movement_type` (`TEXT NOT NULL CHECK (movement_type IN ('purchase_in','production_in','ingredient_consume','sale_issue','wastage','adjustment'))`), `quantity_delta` (`NUMERIC(12,3) NOT NULL CHECK (quantity_delta <> 0)`), `balance_after` (`NUMERIC(12,3) NOT NULL CHECK (balance_after >= 0)`), `reference_type` (`TEXT`), `reference_id` (`UUID`), `reason` (`TEXT`), `recorded_by` (`UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT`), `created_at` (`TIMESTAMPTZ NOT NULL DEFAULT now()`).
- **Constraint:** `CHECK ((product_id IS NOT NULL AND ingredient_id IS NULL) OR (product_id IS NULL AND ingredient_id IS NOT NULL))`.

---

### 3.8 `public.waiter_ledger_entries` & `public.waiter_account_balances`

#### `public.waiter_ledger_entries` (Append-Only)
| Column | Type | Constraints | Notes |
| --- | --- | --- | --- |
| `id` | `UUID` | `PRIMARY KEY DEFAULT gen_random_uuid()` | |
| `waiter_id` | `UUID` | `NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT` | Account owner |
| `entry_type` | `TEXT` | `NOT NULL CHECK (entry_type IN ('debit_issuance','credit_settlement','adjustment_debit','adjustment_credit','reversal'))` | |
| `direction` | `TEXT` | `NOT NULL CHECK (direction IN ('debit','credit'))` | Enforced consistent with `entry_type` |
| `amount` | `NUMERIC(12, 2)` | `NOT NULL CHECK (amount > 0)` | Always positive ETB amount |
| `currency` | `TEXT` | `NOT NULL DEFAULT 'ETB' CHECK (currency = 'ETB')` | |
| `department` | `TEXT` | Nullable `CHECK (department IN ('bakery','drinks'))` | Set on issuance; nullable on settlements pending `OQ-01` |
| `order_id` | `UUID` | Nullable `REFERENCES public.orders(id) ON DELETE RESTRICT` | |
| `fulfillment_id` | `UUID` | Nullable `REFERENCES public.order_fulfillments(id) ON DELETE RESTRICT` | Identifies issuing dept task |
| `related_entry_id` | `UUID` | Nullable `REFERENCES public.waiter_ledger_entries(id) ON DELETE RESTRICT` | For reversals/corrections |
| `reference_note` | `TEXT` | Nullable | Settlement ref or adjustment reason |
| `recorded_by` | `UUID` | `NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT` | Cashier or authorized settler |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` | |

**Consistency Check:**
- `debit_issuance` / `adjustment_debit` must have `direction = 'debit'`.
- `credit_settlement` / `adjustment_credit` must have `direction = 'credit'`.
- `reversal` may be `'debit'` or `'credit'` and requires `related_entry_id IS NOT NULL`.

#### `public.waiter_account_balances` (SQL View, `security_invoker = true`)
Aggregates `waiter_ledger_entries` joined with `public.users` (`role = 'waiter'`) to expose `total_debits_etb`, `total_credits_etb`, `outstanding_balance_etb`, and `last_entry_at`.

---

### 3.9 `public.audit_logs` (Append-Only)
| Column | Type | Constraints | Notes |
| --- | --- | --- | --- |
| `id` | `UUID` | `PRIMARY KEY DEFAULT gen_random_uuid()` | |
| `actor_id` | `UUID` | `NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT` | Responsible user |
| `actor_role` | `TEXT` | `NOT NULL CHECK (actor_role IN ('admin','baker','bakery_cashier','drinks_cashier','waiter'))` | Role snapshot at event time |
| `action` | `TEXT` | `NOT NULL` | e.g., `menu.product.updated`, `order.status.changed`, `ledger.settlement.recorded` |
| `entity_type` | `TEXT` | `NOT NULL` | Target table/module |
| `entity_id` | `UUID` | `NOT NULL` | Target record UUID |
| `metadata` | `JSONB` | `NOT NULL DEFAULT '{}'::jsonb` | Before/after state, reason, context |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` | |
