# Phase 1: Business Workflows — Kano Lounge Management System

This document details all core operational workflows, participating actors, state transitions, and how the centralized Admin-managed menu feeds every workflow.

---

## 1. Centralized Menu Data Flow

The central `products` and `categories` tables are the **single source of truth** across Kano:

```mermaid
flowchart LR
    Admin["Admin"] -->|"Creates / Updates / Activates / Deactivates"| Menu["Central Menu (categories + products)"]
    Menu -->|"Filtered: all active"| Waiter["Waiter Ordering"]
    Menu -->|"Filtered: bakery dept"| Baker["Baker Production"]
    Menu -->|"Filtered: bakery dept"| BakeryCashier["Bakery Cashier"]
    Menu -->|"Filtered: drinks dept"| DrinksCashier["Drinks Cashier"]
    Menu -->|"Snapshots name, dept & unit price"| OrderItems["Order Items & Waiter Ledger"]
    Menu -->|"Product ID linkage"| Stock["Finished Stock & Movements"]
    Menu -->|"Aggregated via product_id + snapshots"| Reports["Admin Reports"]
```

- **Why snapshots matter:** Operational queries (catalog dropdowns, production targets, stock screens) read current `products` metadata (`name`, `price`, `is_active`). Financial and historical records (`order_items`, `waiter_ledger_entries`, sales reports) preserve the `product_name_snapshot` and `unit_price_snapshot` captured when the order was created.

---

## 2. Workflow A: Menu Management

**Actor:** `admin`

1. Admin creates or updates a category in `categories` (e.g., `Pastries`, `Bread`, `Hot Drinks`, `Cold Drinks`) and maps it to a department (`bakery` or `drinks`).
2. Admin creates or edits a product in `products`:
   - Assigns `category_id`, `name`, `unit_price`, `unit_of_measure`, `track_finished_stock` (true for bakery goods), and `is_active`.
3. Backend validates uniqueness, non-negative pricing, and records an audit log entry (`menu_product_created` / `menu_product_updated`).
4. Immediately upon commit:
   - **Waiter** sees newly active items in the order builder.
   - **Bakery Cashier** and **Baker** see newly active `bakery` items.
   - **Drinks Cashier** sees newly active `drinks` items.
5. If Admin deactivates a product (`is_active = false`), it disappears from new-order pickers while remaining intact in existing open/historical orders and reports.

---

## 3. Workflow B: Bakery Production

**Actors:** `admin` (oversight/targets — see `OQ-04`), `baker`

1. **View Production Requirements:** Baker opens the Bakery Production dashboard and reviews daily targets or low-stock bakery products (`OQ-04`).
2. **Start / Record Production Batch:** Baker selects a bakery product from the central `products` table (filtered to `department = 'bakery'`) and enters:
   - `planned_quantity` and `actual_quantity` produced
   - Ingredients consumed from `ingredients` (e.g., flour, sugar, butter — manual vs. recipe-assisted pending `OQ-05`)
   - Production wastage (`wastage_quantity` and reason, if any)
3. **Commit Production Batch (Transactional):**
   - Backend verifies ingredient quantities and wraps the commit in a database transaction:
     - Saves `production_batches` and `production_consumptions`.
     - Deducts consumed ingredients from `ingredient_stock` and writes `stock_movements` (`ingredient_consume`).
     - Adds good finished units to `product_stock` for that central `product_id` and writes `stock_movements` (`production_in`).
     - Records any production wastage on the batch and in `stock_movements` (`wastage`).
4. **Result:** Finished bakery stock increases immediately and becomes visible to the `bakery_cashier` and `admin`.

---

## 4. Workflow C: Customer Ordering & Department Splitting

**Actors:** `waiter` (initiator), Backend API (splitter), `bakery_cashier` & `drinks_cashier` (recipients)

```mermaid
flowchart TD
    W["Waiter creates 1 Order (Bakery + Drinks items)"] --> API["Express.js Order Service"]
    API --> Val{"Validate active products & snapshot prices"}
    Val -->|"Invalid / inactive product"| Err["Reject with validation error"]
    Val -->|"Valid"| Tx["DB Transaction"]
    Tx --> O["Insert 1 row in orders (status: open)"]
    Tx --> OI["Insert order_items with name & price snapshots"]
    Tx --> Split{"Group items by category.department"}
    Split -->|"Has bakery items"| BF["Insert order_fulfillments (dept: bakery, status: pending)"]
    Split -->|"Has drinks items"| DF["Insert order_fulfillments (dept: drinks, status: pending)"]
    BF --> RT["Supabase Realtime notifies Bakery Cashier"]
    DF --> RT2["Supabase Realtime notifies Drinks Cashier"]
```

1. Waiter selects active items from the central menu (mixing bakery items and hot/cold drinks in a single customer cart) and adds optional table/customer notes.
2. Express.js validates every `product_id` (`is_active = true`), computes line totals from current central `products.price`, and writes:
   - 1 `orders` record (`status = 'open'`)
   - N `order_items` records (with snapshot fields)
   - Up to 2 `order_fulfillments` records (`bakery` and/or `drinks`, each starting at `status = 'pending'`)
3. Supabase Realtime pushes the new fulfillment cards to the relevant Cashier dashboards.

---

## 5. Workflow D: Bakery Fulfillment

**Actors:** `bakery_cashier`, `waiter` (collector)

1. Bakery Cashier sees the incoming `bakery` fulfillment card (`order_number`, `waiter_name`, items, quantities) alongside current finished stock for those central `product_id`s.
2. *(Optional preparation step if needed)* Bakery Cashier can mark the fulfillment `preparing` or `ready`.
3. **Stock Verification & Issuance:**
   - When the Waiter comes to collect (or when Bakery Cashier prepares & hands over), Bakery Cashier taps **Issue Items**.
   - Backend runs a single ACID transaction with row-level locks (`SELECT ... FOR UPDATE` on `product_stock`):
     - Verifies sufficient finished bakery stock (`OQ-06` governs strict block vs. override).
     - Deducts issued quantity from `product_stock` and inserts `stock_movements` (`sale_issue`).
     - Updates `order_fulfillments` (`bakery`) to `status = 'issued'`, `handled_by = bakery_cashier.id`, `issued_at = now()`.
     - Recomputes parent `orders.status` (`in_progress` if drinks are still pending/ready, or `ready`/`collected` if all departments are complete).
     - Inserts a `debit_issuance` row in `waiter_ledger_entries` for the exact snapshot sum of the issued bakery items (`OQ-02`).

---

## 6. Workflow E: Drinks Fulfillment

**Actors:** `drinks_cashier`, `waiter` (collector)

1. Drinks Cashier receives the incoming `drinks` fulfillment card (`status = 'pending'`).
2. Drinks Cashier begins preparation and updates status to **`preparing`**.
3. Once drinks are ready at the bar, Drinks Cashier updates status to **`ready`**, triggering a live Realtime update on the Waiter's order tracker.
4. When the Waiter collects the drinks, Drinks Cashier taps **Issue Drinks**:
   - Backend atomically:
     - Updates `order_fulfillments` (`drinks`) to `status = 'issued'`, `handled_by = drinks_cashier.id`, `issued_at = now()`.
     - Recomputes parent `orders.status`.
     - Inserts a `debit_issuance` row in `waiter_ledger_entries` for the exact snapshot sum of the issued drinks.
     - *(Pending `OQ-07`: optionally deducts drink ingredients/bottled stock.)*

---

## 7. Workflow F: Waiter Collection & Serving

**Actor:** `waiter`

```mermaid
stateDiagram-v2
    [*] --> open: Order submitted
    open --> in_progress: At least one dept preparing/ready/issued
    in_progress --> ready: All depts ready or issued
    ready --> collected: Waiter confirms collection
    in_progress --> collected: Partial/full items issued & collected
    collected --> served: Waiter delivers to customer
    open --> cancelled: Cancelled before preparation (OQ-03)
    served --> [*]
    cancelled --> [*]
```

1. Waiter monitors the unified order screen showing separate live badges for **Bakery** (`pending` / `ready` / `issued`) and **Drinks** (`pending` / `preparing` / `ready` / `issued`).
2. Waiter collects Bakery items from the Bakery Cashier and Drinks from the Drinks Cashier (either together or as each department finishes).
3. Once all required items are collected and delivered to the customer's table, Waiter marks the main order **`served`**.

---

## 8. Workflow G: Waiter Financial Account & Settlement

**Actors:** `waiter`, `bakery_cashier`, `drinks_cashier`, Settlement Recorder (`OQ-01`: `admin` / designated role)

1. **Issuance Debits:** Every time a Cashier issues bakery items or drinks against a waiter's order, the backend appends an immutable `debit_issuance` entry to `waiter_ledger_entries` tied to `waiter_id`, `order_id`, and `fulfillment_id`.
2. **Viewing Balance:** Waiter views their own real-time running statement:
   - Total issued value (debits)
   - Total settled value (credits)
   - Current outstanding balance (`debits - credits`)
3. **Settlement Recording:** When the Waiter hands over collected customer payments:
   - An authorized user (`OQ-01`) records a `credit_settlement` entry specifying `waiter_id`, `amount`, payment method/reference note, and timestamp.
   - Backend validates `amount > 0` (and whether partial/over-settlement is allowed) inside a transaction and writes an audit log entry.
4. **Adjustments / Errors:** If a mistake occurred (e.g., returned item or miskeyed settlement), an authorized user (`OQ-03`) posts a linked `reversal` or `adjustment_credit`/`adjustment_debit` entry with a mandatory reason—never modifying historical rows.

---

## 9. Workflow H: Inventory & Wastage Management

**Actors:** `admin`, `baker`, `bakery_cashier` (and `drinks_cashier` if `OQ-07` enables drinks stock)

1. **Stock Purchases / Restocking (`purchase_in`):** Admin records incoming raw ingredients (e.g., flour, coffee beans, milk) or restocked items, increasing `ingredient_stock` and writing a `stock_movements` row.
2. **Production Usage & Output:** Baker production batches automatically emit `ingredient_consume` (negative) and `production_in` (positive) rows.
3. **Counter Sales Issuance:** Bakery Cashier issuances emit `sale_issue` (negative) rows on finished bakery stock.
4. **Wastage (`wastage`):** Spoiled, expired, or damaged ingredients or finished bakery products are logged with quantity, item/product ID, reason, and actor—reducing stock and creating a `stock_movements` (`wastage`) entry.
5. **Physical Count / Stock Adjustment (`adjustment`):** Admin reconciles physical counts against system stock via audited adjustment movements (positive or negative) with a mandatory reason.

---

## 10. Workflow I: Administration & Reporting

**Actor:** `admin`

1. Admin accesses consolidated dashboards powered by PostgreSQL aggregation views/queries over:
   - `orders`, `order_items`, and `order_fulfillments` (sales revenue using snapshot prices, department split, top products, waiter performance).
   - `production_batches` and `stock_movements` (`wastage` entries) (planned vs. actual yield, ingredient cost/usage, wastage rate).
   - `ingredient_stock`, `product_stock`, and `stock_movements` (current stock on hand, low-stock alerts, shrinkage/adjustments).
   - `waiter_ledger_entries` (outstanding balances per waiter, settlements collected, aging/overdue flags).
   - `audit_logs` (who changed menu prices, posted adjustments, deactivated accounts, or recorded settlements).
