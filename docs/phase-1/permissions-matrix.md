# Phase 1: Role Permissions Matrix — Kano Lounge Management System

## Legend

- **Manage:** Full create, read, update, and soft-deactivate / operational control
- **Create:** Create new records
- **Read:** View records (scoped as noted)
- **Update:** Modify allowed fields or advance allowed status transitions
- **Auto:** Generated automatically by a server-side transaction triggered by the role's action
- **Pending (OQ-xx):** Final permission depends on an unresolved business decision in [open-questions.md](./open-questions.md)
- **—:** Explicitly denied

---

## Permissions Matrix

| Domain / Resource | Admin | Baker | Bakery Cashier | Drinks Cashier | Waiter |
| --- | --- | --- | --- | --- | --- |
| **Employee Accounts & Roles** | Manage | Read (own profile) | Read (own profile) | Read (own profile) | Read (own profile) |
| **Central Menu Categories** | Manage | Read (bakery) | Read (bakery) | Read (drinks) | Read (active all) |
| **Central Menu Products & Prices** | Manage | Read (bakery) | Read (bakery) | Read (drinks) | Read (active all) |
| **Bakery Production Plans / Targets** | Manage *(OQ-04)* | Read / Update progress | Read *(if OQ-04)* | — | — |
| **Bakery Production Batches** | Read | Create / Update | Read (summary) | — | — |
| **Production Ingredient Consumption** | Read | Create / Update (via batch) | — | — | — |
| **Raw Ingredients Catalog & Purchases** | Manage | Read (bakery ingredients) | — | Read *(if OQ-07)* | — |
| **Finished Bakery Stock Levels** | Read / Adjust | Auto (+ on batch complete) | Read / Auto (- on issue) | — | — |
| **Wastage Records** | Read / Create | Create (production wastage) | Create (counter wastage) | Create *(if OQ-07)* | — |
| **Stock Adjustments (Physical Count)** | Create (audited) | — | — | — | — |
| **Customer Orders (Main Order)** | Read (all) | — | Read (orders w/ bakery items) | Read (orders w/ drink items) | Create / Read (own) / Update (collect, serve) |
| **Order Cancellation / Void** | Pending *(OQ-03)* | — | — | — | Pending *(OQ-03)* |
| **Bakery Fulfillment Tasks** | Read (all) | — | Read / Update (`ready`, `issued`) | — | Read (own orders) |
| **Drinks Fulfillment Tasks** | Read (all) | — | — | Read / Update (`preparing`, `ready`, `issued`) | Read (own orders) |
| **Waiter Ledger — Issuance Debits** | Read (all) | — | Auto (on bakery issue) | Auto (on drinks issue) | Read (own) |
| **Waiter Ledger — Settlements** | Pending *(OQ-01)* | — | Pending *(OQ-01)* | Pending *(OQ-01)* | Read (own) |
| **Waiter Ledger — Reversals / Adjustments** | Create *(OQ-03)* | — | — | — | Read (own) |
| **Sales, Inventory & Financial Reports** | Read (all) | Read (own production) | Read (own dept summary) | Read (own dept summary) | Read (own orders/balance) |
| **System Audit Logs** | Read (all) | — | — | — | — |

---

## Key Security Enforcement Notes

1. **Centralized Menu Protection:** Only `admin` endpoints expose `POST`, `PATCH`, or deactivate routes for `categories` and `products`. All other roles receive read-only filtered views.
2. **Department Isolation:**
   - `bakery_cashier` can act only on `order_fulfillments` where `department = 'bakery'`.
   - `drinks_cashier` can act only on `order_fulfillments` where `department = 'drinks'`.
3. **Waiter Data Scoping:** `waiter` queries for `orders` and `waiter_ledger_entries` are strictly filtered by `waiter_id = auth.uid()` at both the Express.js API and PostgreSQL RLS layers.
4. **No Direct Balance Edits:** No role—not even `admin`—can overwrite historical `waiter_ledger_entries` or `stock_movements`. Corrections occur only via audited compensating entries.

