# Phase 1: Requirements Specification — Kano Lounge Management System

## 1. Purpose & Scope

The **Kano Lounge Management System** is an operational and financial coordination platform for a lounge combining:
- In-house **bakery production** (ingredients, production batches, wastage, finished bakery stock).
- **Bakery counter sales** (issuing finished bakery goods to waiters).
- **Drinks bar operations** (preparing and issuing hot and cold drinks to waiters).
- **Waiter service & order tracking** (creating unified customer orders, collecting items across departments, serving customers, and tracking outstanding waiter balances).
- **Centralized administration & reporting** (single source of truth for users, menu catalog, pricing, inventory oversight, and financial reporting).

This document defines the Phase 1 functional requirements, non-functional requirements, user roles, and core business rules. It contains no implementation code and deliberately flags unresolved business decisions in [open-questions.md](./open-questions.md) (`OQ-01`–`OQ-11`).

---

## 2. Technology Baseline

| Layer | Technology | Role in System |
| --- | --- | --- |
| Frontend | Flutter (Dart) | Single multi-role mobile/tablet/desktop application with role-based dashboards |
| Backend API | Node.js + Express.js | Modular monolith handling business rules, authorization, transactions, and reporting |
| Database | Supabase PostgreSQL | Central relational data store with ACID transactions, constraints, and RLS |
| Authentication | Supabase Auth | Identity management, JWT issuance, session lifecycle |
| Live Updates | Supabase Realtime | Push updates for orders, department fulfillment queues, stock alerts, and ledger changes |

---

## 3. User Roles Overview

All users authenticate via Supabase Auth and map to one operational role in the central `users` (profile) table. See [permissions-matrix.md](./permissions-matrix.md) for the full action matrix.

1. **Admin (`admin`)**
   - Sole authority over employee account lifecycle and role assignment.
   - Sole authority over the centralized menu (categories, products, pricing, availability).
   - Monitors production, stock, orders, sales, waiter ledgers, and business performance reports.
2. **Baker (`baker`)**
   - Views bakery production requirements/targets.
   - Records bakery production batches, ingredient consumption, finished product output, and production wastage.
   - Updates bakery production records (subject to edit/audit rules).
3. **Bakery Cashier (`bakery_cashier`)**
   - Views active bakery products from the central menu (read-only catalog).
   - Monitors and manages finished bakery stock available for sale (including counter wastage/adjustments if permitted).
   - Receives bakery fulfillment tasks from customer orders, issues finished products to waiters, and records issued quantities and collections.
4. **Drinks Cashier (`drinks_cashier`)**
   - Views active hot and cold drink products from the central menu (read-only catalog).
   - Receives drink fulfillment tasks from customer orders.
   - Updates preparation status (`pending` → `preparing` → `ready`) and records issued drinks and collections.
5. **Waiter (`waiter`)**
   - Views active orderable products across bakery and drinks from the central menu.
   - Creates unified customer orders containing bakery items, drinks, or both.
   - Tracks department preparation and collection status in real time.
   - Collects issued items, marks orders as served, and views their own financial ledger and outstanding balance.

---

## 4. Functional Requirements

### FR-1: Authentication & User Management
- **FR-1.1:** Users must authenticate using Supabase Auth credentials before accessing any operational screen or API endpoint.
- **FR-1.2:** Only `admin` may create employee accounts, assign or change roles, and activate or deactivate accounts.
- **FR-1.3:** Deactivating an employee account must immediately revoke operational access while preserving all historical orders, production logs, and ledger records linked to that user.
- **FR-1.4:** Upon login, the Flutter client must load the user's active profile and route them exclusively to their role-appropriate workspace.

### FR-2: Centralized Menu & Category Management
- **FR-2.1:** `admin` is the **only** role allowed to create, edit, categorize, price, activate, or deactivate products in the central `products` catalog.
- **FR-2.2:** Each category in `categories` must link to an operational fulfillment department (`bakery`, `drinks`, or future Admin-defined departments) so products route automatically to the correct department queue.
- **FR-2.3:** Every module (Waiter ordering, Bakery Cashier issuance, Drinks Cashier queue, Baker production, Inventory, and Reports) must reference the exact same `product_id` from `products`.
- **FR-2.4:** Operational roles (`baker`, `bakery_cashier`, `drinks_cashier`, `waiter`) must never be able to create, duplicate, rename, or re-price menu products.
- **FR-2.5:** Deactivating a product (`is_active = false`) must prevent it from being added to new orders while keeping it readable in historical orders, production batches, and reports.
- **FR-2.6:** Updating a product's name or price must take effect only for new orders and must never mutate existing `order_items` snapshots.

### FR-3: Bakery Production Management
- **FR-3.1:** The system must allow recording bakery production plans/requirements (`production_plans` or targets — pending `OQ-04`).
- **FR-3.2:** `baker` must be able to create and update production batch records (`production_batches`) specifying the target bakery `product_id`, planned vs. actual produced quantity, batch timestamp, and notes.
- **FR-3.3:** Each production batch must record raw ingredients consumed (`production_consumptions`) and any production wastage (`wastage_quantity` on the batch and a `wastage` entry in `stock_movements`).
- **FR-3.4:** Completing/posting a production batch must atomically deduct consumed ingredients and add the finished product quantity to finished bakery stock in a single database transaction.

### FR-4: Unified Customer Ordering & Department Splitting
- **FR-4.1:** `waiter` must be able to create a single customer order (`orders`) containing bakery items, drinks, or a combination of both.
- **FR-4.2:** At order submission, the backend must validate that every requested `product_id` exists and is active, and copy `product_name`, `category_name`, `department`, and `unit_price` into immutable `order_items` snapshot fields.
- **FR-4.3:** The backend must automatically split the order's line items by department into `order_fulfillments` records (e.g., one `bakery` fulfillment task and/or one `drinks` fulfillment task) under the same parent `order_id`.
- **FR-4.4:** Each department fulfillment task and its items must progress independently while the parent `orders` record reflects aggregated progress (`open`, `in_progress`, `ready`, `collected`, `served`, `cancelled`).

### FR-5: Bakery Fulfillment
- **FR-5.1:** `bakery_cashier` must view incoming `bakery` fulfillment tasks in real time, showing order reference, waiter name, item snapshots, and quantities.
- **FR-5.2:** Before issuing bakery items, the system must verify finished bakery stock availability (negative-stock policy subject to `OQ-06`).
- **FR-5.3:** When `bakery_cashier` confirms issuance, the backend must atomically:
  1. Deduct issued quantities from finished bakery stock and log `stock_movements`.
  2. Mark the bakery fulfillment task (and items) as `issued` with `handled_by` and `issued_at`.
  3. Record a debit entry in the waiter's financial ledger for the exact snapshot value of the issued bakery items.

### FR-6: Drinks Fulfillment
- **FR-6.1:** `drinks_cashier` must view incoming `drinks` fulfillment tasks in real time.
- **FR-6.2:** `drinks_cashier` must be able to update preparation status (`pending` → `preparing` → `ready`) so waiters know when drinks are ready for pickup.
- **FR-6.3:** When `drinks_cashier` issues prepared drinks to the waiter, the backend must atomically mark the drinks fulfillment task as `issued` and record a debit entry in the waiter's financial ledger for the exact snapshot value of the issued drinks (ingredient deduction for drinks pending `OQ-07`).

### FR-7: Waiter Collection & Serving
- **FR-7.1:** `waiter` must see live status of both bakery and drinks fulfillment tasks under one unified order card.
- **FR-7.2:** `waiter` must be able to mark collected items/order as `collected` and subsequently `served` once delivered to the customer.
- **FR-7.3:** Waiters must only view and manage their own orders unless explicitly overridden by `admin`.

### FR-8: Waiter Financial Account (Auditable Ledger)
- **FR-8.1:** Every waiter must have an auditable financial ledger (`waiter_ledger_entries`) rather than a manually editable balance field.
- **FR-8.2:** Issuing items to a waiter automatically appends an immutable `debit_issuance` ledger entry linked to the `order_id` and `fulfillment_id`.
- **FR-8.3:** Recording a waiter settlement appends an immutable `credit_settlement` ledger entry with amount, timestamp, `recorded_by`, and reference note (settlement authority pending `OQ-01`).
- **FR-8.4:** Corrections to erroneous entries must be made via explicit compensating entries (`adjustment_debit`, `adjustment_credit`, or `reversal`) with a mandatory reason and audit log—never by deleting or overwriting past entries.
- **FR-8.5:** Current outstanding balance per waiter must be derived reliably as `SUM(debits) - SUM(credits)`.

### FR-9: Inventory & Wastage Tracking
- **FR-9.1:** The system must track stock levels for raw ingredients (`ingredients`) and finished bakery products (`products` in the `bakery` department).
- **FR-9.2:** Every stock change must produce an immutable `stock_movements` record capturing item reference, movement type (`production_in`, `ingredient_consume`, `sale_issue`, `purchase_in`, `wastage`, `adjustment`), quantity delta, actor, and timestamp.
- **FR-9.3:** Low-stock thresholds must be configurable per ingredient/product so `admin` and `baker` / `bakery_cashier` receive visibility on items needing replenishment.

### FR-10: Administration & Reporting
- **FR-10.1:** `admin` must have dashboards and exportable/filterable views for:
  - Total sales by date range, department (`bakery` vs. `drinks`), category, product, and waiter.
  - Order pipeline and fulfillment turnaround times.
  - Bakery production output, ingredient consumption, and wastage summary.
  - Current inventory valuation/levels and stock movement history.
  - Waiter ledger statements, issued totals, settlements, and outstanding balances.
  - System audit trail for sensitive financial, stock, and menu actions.

---

## 5. Non-Functional Requirements

- **NFR-1 (Consistency & Integrity):** All stock deductions, production batch postings, order creation, and waiter ledger entries must execute inside ACID PostgreSQL transactions. Partial writes (e.g., deducting stock without recording the ledger debit) must be impossible.
- **NFR-2 (Security & Defense in Depth):** Every write and sensitive read must be authorized on the Express.js backend using verified Supabase JWTs and role checks, reinforced by PostgreSQL constraints and Supabase Row Level Security (RLS).
- **NFR-3 (Immutability & Auditability):** Financial ledger rows, stock movement rows, order item price/name snapshots, and audit logs must be append-only.
- **NFR-4 (Real-Time Responsiveness):** Order submissions and fulfillment status changes should reflect on relevant Cashier and Waiter dashboards within ~1–2 seconds under normal lounge Wi-Fi conditions via Supabase Realtime.
- **NFR-5 (Simplicity & Maintainability):** Architecture must stay a clean modular monolith suited to a single small lounge operation—avoiding distributed queues, separate microservices, or unnecessary abstractions.
- **NFR-6 (Usability):** Role-focused Flutter interfaces must minimize taps for high-frequency lounge actions (order entry, status transitions, item issuance).

---

## 6. Core Business Rules Summary

1. **Single Central Catalog Rule:** Only `admin` manages `categories` and `products`. No duplicate per-department product tables may exist.
2. **Historical Snapshot Rule:** `order_items` always store `product_name_snapshot`, `category_name_snapshot`, `department_snapshot`, and `unit_price_snapshot` at creation time.
3. **Soft-Deactivation Rule:** Products and employee accounts are deactivated (`is_active = false`), never hard-deleted once referenced by historical records.
4. **Unified Order / Split Fulfillment Rule:** One customer order produces one `orders` header, one or more `order_items`, and at most one `order_fulfillments` task per participating department.
5. **Ledger Append-Only Rule:** Waiter balances are always calculated from `waiter_ledger_entries`; no direct balance overwriting is permitted.
6. **Transactional Issuance Rule:** Marking a fulfillment task `issued` must atomically update fulfillment status, deduct stock (where applicable), and post the waiter ledger debit.
