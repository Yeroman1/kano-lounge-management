# Phase 3: Open Questions & Database Implications

These unresolved business decisions remain open for your confirmation. Phase 3 SQL migrations implement only the structures that remain valid regardless of how these decisions are finalized.

> **Phase 4 note:** None of these open questions block authentication or RBAC.
> Phase 4 only depends on identity, role, and `is_active`, which are already
> settled in `docs/phase-1/permissions-matrix.md` and the Phase 3 users/roles
> migration. The business rules below remain pending for their respective
> phases (orders, ledger, production, etc.).

---

### OQ-01: Waiter Settlement Authority & Department Scope (Critical)
- **Unresolved Question:** Are waiter settlements (`credit_settlement`) recorded only by a central authority (`admin` or head cashier), or can `bakery_cashier` and `drinks_cashier` each collect and record settlements for their own department? Does each waiter carry **one combined ETB balance** or **separate Bakery vs. Drinks balances**?
- **What Phase 3 Implemented:**
  - `waiter_ledger_entries` includes a nullable `department` column (`'bakery'` | `'drinks'`). Issuance debits populate `department` automatically; settlements can either leave `department = NULL` (unified lounge balance) or set `department` (per-department balance).
  - Direct client writes to `waiter_ledger_entries` are disabled in RLS.
- **Pending Decision Impact:** Determines Express.js RBAC rules on `POST /api/v1/ledger/settlements`, whether `department` becomes `NOT NULL` for settlements, and whether `waiter_account_balances` needs a per-department breakdown view.

---

### OQ-02: Waiter Ledger Debit Trigger Point
- **Unresolved Question:** Confirm whether `debit_issuance` is posted when a Cashier marks items **`issued`** (recommended) or when the Waiter marks the order **`served`**.
- **Database Implication:** `waiter_ledger_entries` links both `order_id` and `fulfillment_id`, supporting either choice. However, if debiting happens per-department on `issued`, partial issuances (bakery issued first, drinks issued later) are tracked accurately immediately upon handover.

---

### OQ-03: Order Cancellation & Ledger Reversal Authority
- **Unresolved Question:** Can an order or item be cancelled after a department marks it `preparing`, `ready`, or `issued`? If an already-issued item is returned/spoiled, who can post a `reversal` ledger entry and restore or write off stock?
- **Database Implication:** Schema already supports `cancelled` statuses and `reversal` + `related_entry_id` on `waiter_ledger_entries`, but workflow guards and role permissions wait on your rule.

---

### OQ-04: Bakery Production Planning Source
- **Unresolved Question:** Who creates daily production requirements (`admin`, `bakery_cashier` restock requests, or `baker` self-planned)?
- **Database Implication:** `production_batches` includes `planned_quantity` and `actual_quantity`. If formal Admin-assigned daily target sheets are desired, a `production_plans` table can be added cleanly in a future migration without altering existing tables.

---

### OQ-05: Manual Ingredient Entry vs. Product Recipes (BOM)
- **Unresolved Question:** Does the Baker enter actual consumed ingredients manually per batch (`production_consumptions`), or should the system pre-fill/auto-deduct from predefined `product_recipes`?
- **Database Implication:** `production_consumptions` captures actual usage in either model. If BOM recipes are wanted, a `product_recipes` table (`product_id`, `ingredient_id`, `standard_quantity`) will be added later.

---

### OQ-06: Finished Bakery Stock Negative-Balance Policy & Quantity Units
- **Unresolved Question:**
  1. Should `bakery_cashier` be strictly blocked from issuing when `product_stock.quantity_on_hand < requested_quantity`, or allowed with an override warning?
  2. Should order item quantities be restricted to whole integers (`1`, `2`) for all menu products?
- **Database Implication:** Phase 3 sets `CHECK (quantity_on_hand >= 0)` on `product_stock` and `NUMERIC(12, 3)` on `order_items.quantity`. Relaxing negative stock or enforcing integer quantities (`quantity = floor(quantity)`) is a simple single-constraint migration once confirmed.

---

### OQ-07: Drinks Ingredient Deduction Depth
- **Unresolved Question:** `ingredients` supports `department_scope = 'drinks'` (e.g., coffee beans, milk, syrups, bottled stock). Should issuing drinks in Phase 4+ **automatically deduct** drink ingredients/bottles, or only track drinks ingredients via manual restock/wastage/consumption movements?
- **Database Implication:** If automatic deduction on drink issuance is required, a `product_recipes` / `drink_stock` link will be needed alongside `OQ-05`.

---

### OQ-08: Cashier Shift Reconciliation
- **Unresolved Question:** Do Bakery Cashiers and Drinks Cashiers require formal shift open/close sessions (`cashier_shifts`) for cash drawer reconciliation?
- **Database Implication:** Not assumed in Phase 3; can be added as an additive `cashier_shifts` table linked to `order_fulfillments` and `waiter_ledger_entries` if required.

---

### OQ-09: Waiter Credit Limits
- **Unresolved Question:** Should waiters have a configurable maximum outstanding ETB balance that blocks new issuances?
- **Database Implication:** Would add `credit_limit_etb NUMERIC(12, 2)` to `public.users` (or lounge settings) and a check inside issuance transactions.

---

### OQ-10: Tax / VAT, Service Charges & Receipt Printing
- **Resolution Update:** Currency is now confirmed as **ETB** (`NUMERIC(12, 2)`).
- **Remaining Question:** Are VAT/tax or service charges applied on top of menu prices on customer orders, and is thermal receipt/kitchen ticket printing required?
- **Database Implication:** If tax/service charges apply, `tax_amount` and `service_charge_amount` columns would be added to `orders` / `order_items` before Phase 4 order APIs.

---

### OQ-11: Single Lounge & Online Connectivity Assumption
- **Unresolved Question:** Confirm Kano operates as a single location with reliable local Wi-Fi/internet (no multi-branch `branch_id` partitioning or offline client queue sync required).
