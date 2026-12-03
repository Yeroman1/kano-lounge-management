# Phase 1: Open Questions & Unresolved Business Decisions

The items below represent business rules that must not be assumed during architecture and design. Each item explains the options and why your confirmation is needed before Phase 2 (implementation).

---

### OQ-01: Waiter Settlement Authority & Department Scope
- **Question:** Who is authorized to receive cash/payments from waiters and record `credit_settlement` entries (e.g., `admin` only, `bakery_cashier` / `drinks_cashier` for their respective departments, or a designated head cashier)? Should a waiter maintain **one combined balance** across the whole lounge or **separate balances** for Bakery vs. Drinks?
- **Why it matters:** Determines RBAC permissions on the settlement endpoint, whether `waiter_ledger_entries` requires a mandatory `department` scope on settlements, and how the Waiter and Admin settlement screens are designed.

---

### OQ-02: Exact Trigger Point for Waiter Ledger Debit
- **Question:** Should the waiter's account be debited at the exact moment a Cashier marks a fulfillment task **`issued`** (recommended, matching physical handover), or only when the Waiter marks the order **`served`**?
- **Why it matters:** Directly controls accountability if items leave the counter/bar before reaching the table, and dictates which transaction (`issue` vs. `serve`) writes `debit_issuance` rows.

---

### OQ-03: Order Modification, Cancellation, and Reversal Rules
- **Question:**
  1. Can a Waiter edit or cancel an order (or individual items) after submission if a department has already marked it `preparing`, `ready`, or `issued`?
  2. If an already-issued item is returned or damaged, who is allowed to void/reverse the `waiter_ledger_entries` debit and restore (or write off as wastage) the stock?
- **Why it matters:** Determines state-machine transitions for `orders` and `order_fulfillments`, and defines whether reversal workflows and Admin PIN/approval overrides are required.

---

### OQ-04: Bakery Production Planning Ownership
- **Question:** Who creates daily "bakery production requirements" for the Baker?
  - Option A: `admin` enters daily production targets.
  - Option B: `bakery_cashier` submits restock requests based on counter demand.
  - Option C: `baker` plans batches independently using low-stock indicators.
- **Why it matters:** Defines whether we need a `production_plans` table with assignment workflows or simply a low-stock dashboard plus batch logging for the Baker.

---

### OQ-05: Ingredient Consumption Tracking (Manual vs. Recipe/BOM)
- **Question:** When the Baker records a production batch, should consumed ingredients be entered **manually as actual amounts**, or auto-calculated from predefined **product recipes (Bills of Materials)** with optional variance adjustments?
- **Why it matters:** Adding recipes (`product_recipes`) adds menu setup effort for the Admin, whereas manual ingredient entry is faster to launch but relies on Baker accuracy for costing and shrinkage tracking.

---

### OQ-06: Finished Bakery Stock Enforcement & Quantity Units
- **Question:**
  1. If system finished stock for a bakery item is `0` (e.g., a batch was baked physically before being logged in the app), should the Bakery Cashier be **strictly blocked** from issuing, or allowed with an explicit warning/negative-stock flag?
  2. Are all sellable menu items priced and sold in whole integers (1 loaf, 2 cups), or are decimal quantities (e.g., 0.5 kg) needed?
- **Why it matters:** Determines whether `product_stock.quantity_on_hand` carries a strict `>= 0` database constraint and shapes Flutter quantity stepper/input controls.

---

### OQ-07: Drinks Inventory & Ingredient Deduction Depth
- **Question:** Should the Drinks module **only** track drink preparation/issuance sales, or also track inventory for drinks ingredients and packaged beverages (e.g., bottled water/soft drinks, milk, syrups, coffee beans)?
- **Why it matters:** Impacts whether `drinks_cashier` needs stock/wastage UI and whether issuing drinks must also run stock deduction transactions inside PostgreSQL.

---

### OQ-08: Cashier Shift Handover & Cash Drawer Reconciliation
- **Question:** Do Bakery Cashiers and Drinks Cashiers work in formal **shifts** (opening float, closing count, expected vs. actual reconciliation), or are reports strictly timestamp/date-range based?
- **Why it matters:** If shift-based reconciliation is required, we must introduce a `cashier_shifts` entity in Phase 2 rather than relying purely on `created_at` date filters.

---

### OQ-09: Waiter Credit Limits & Overdue Alerts
- **Question:** Should each waiter have a maximum outstanding balance cap (blocking new issuances until partial settlement), or only soft visual alerts on the Admin dashboard?
- **Why it matters:** Affects transactional validation during `bakery_cashier` and `drinks_cashier` issuance and requires an extra configurable threshold on `users` or lounge settings.

---

### OQ-10: Currency, Taxes / Service Charges, and Printing
- **Question:** What currency symbol/code should be used across menus and ledgers? Are there VAT/tax or lounge service charges applied on top of menu prices? Is thermal receipt or kitchen/bar ticket printing needed?
- **Why it matters:** Determines monetary formatting, whether `orders` and `order_items` need tax/service-charge breakdown columns, and whether Flutter hardware printer packages are in scope.

---

### OQ-11: Lounge Operating Environment (Single Location & Connectivity)
- **Question:** Is Kano a single-location lounge (no multi-branch filtering needed), and can devices rely on continuous lounge Wi-Fi/internet, or is offline order queuing required?
- **Why it matters:** Keeping Kano single-location with online Supabase connectivity keeps the architecture lean; offline queuing or multi-branch tenancy would add major synchronization complexity.

