# Phase 3: Data Integrity & Transactional Rules — Kano Lounge Management System

## 1. Financial Integrity (ETB)

1. **Fixed-Point Monetary Storage:**
   - All ETB monetary values (`products.unit_price`, `orders.total_amount`, `order_items.unit_price_snapshot`, `order_items.line_total`, `waiter_ledger_entries.amount`) use `NUMERIC(12, 2)`. Floating-point types (`real`, `double precision`) are strictly prohibited.
2. **Line Total & Snapshot Consistency:**
   - `order_items` enforces `CHECK (line_total = ROUND(unit_price_snapshot * quantity, 2))` so stored line totals can never drift from snapshot unit price × quantity.
3. **Immutable Waiter Ledger (`waiter_ledger_entries`):**
   - A `BEFORE UPDATE OR DELETE` trigger (`public.prevent_row_mutation()`) rejects any attempt to modify or delete committed ledger entries.
   - `amount` is strictly positive (`CHECK (amount > 0)`), paired with an explicit `direction` (`debit` or `credit`) validated against `entry_type`:
     - `debit_issuance`, `adjustment_debit` → `direction = 'debit'`
     - `credit_settlement`, `adjustment_credit` → `direction = 'credit'`
     - `reversal` → `related_entry_id IS NOT NULL` (links directly to the entry being reversed).
   - Outstanding balances are computed from the ledger (`waiter_account_balances` view), eliminating manual balance tampering.

---

## 2. Stock & Production Integrity

1. **Non-Negative Stock Guardrails:**
   - `ingredient_stock.quantity_on_hand` and `product_stock.quantity_on_hand` enforce `CHECK (quantity_on_hand >= 0)` (`OQ-06` notes the single constraint change if negative-stock counter overrides are later approved).
2. **Single-Target XOR on `stock_movements`:**
   - Every movement row must reference *either* a finished `product_id` *or* an `ingredient_id` (`CHECK ((product_id IS NOT NULL AND ingredient_id IS NULL) OR (product_id IS NULL AND ingredient_id IS NOT NULL))`), preventing ambiguous or orphaned movements.
   - `quantity_delta` enforces `<> 0`, and `prevent_row_mutation()` makes `stock_movements` append-only.
3. **Deadlock-Safe Locking Order:**
   - Express.js transactions modifying multiple `product_stock` or `ingredient_stock` rows must acquire `SELECT ... FOR UPDATE` locks sorted deterministically by `product_id` / `ingredient_id` UUID ascending.

---

## 3. Transactional Boundaries (Mandatory ACID Operations)

The following operations **must** execute inside a single PostgreSQL `BEGIN ... COMMIT` transaction:

1. **Create Customer Order:**
   - Validate all requested `products` are active → insert `orders` → insert `order_fulfillments` (1 per distinct department) → insert `order_items` with ETB/name snapshots → update `orders.total_amount` → write `audit_logs`.
2. **Complete Bakery Production Batch:**
   - Lock `ingredient_stock` rows → deduct each `production_consumptions.quantity_used` → insert `stock_movements` (`ingredient_consume`) → lock/upsert `product_stock` → add `actual_quantity` → insert `stock_movements` (`production_in`) → mark batch `completed` → write `audit_logs`.
3. **Bakery Cashier Issuance:**
   - Lock `order_fulfillments` (`department = 'bakery'`) and `product_stock` rows → deduct issued quantities → insert `stock_movements` (`sale_issue`) → mark fulfillment & items `issued` → recompute parent `orders.status` → insert `waiter_ledger_entries` (`debit_issuance`, `department = 'bakery'`) → write `audit_logs`.
4. **Drinks Cashier Issuance:**
   - Lock `order_fulfillments` (`department = 'drinks'`) → mark fulfillment & items `issued` → recompute parent `orders.status` → insert `waiter_ledger_entries` (`debit_issuance`, `department = 'drinks'`) → write `audit_logs` *(plus optional ingredient deduction once `OQ-07` is confirmed)*.
5. **Waiter Settlement / Adjustment / Reversal:**
   - Insert `waiter_ledger_entries` (`credit_settlement` / `adjustment_*` / `reversal`) → write `audit_logs`.

---

## 4. Historical Record Preservation & Deletion Rules

- **Restrictive Foreign Keys (`ON DELETE RESTRICT`):** Applied to `users`, `categories`, `products`, `ingredients`, `orders`, `order_fulfillments`, and `waiter_ledger_entries` so historical transactions can never be wiped by parent deletion.
- **Cascade Only Within Draft/Unsent Composition:** `order_fulfillments` and `order_items` cascade only if an unissued `orders` row were deleted in an administrative cleanup, and `production_consumptions` cascades with `production_batches`. Once ledger entries or stock movements reference an order/fulfillment, `ON DELETE RESTRICT` blocks deletion altogether.
- **Soft Deactivation:** Products (`products.is_active`), categories (`categories.is_active`), ingredients (`ingredients.is_active`), and staff (`users.is_active`) are deactivated rather than deleted.
