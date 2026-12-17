# Phase 3: Database Security & RLS Strategy — Kano Lounge Management System

## 1. Security Architecture (Defense in Depth)

Kano never relies on Flutter UI hiding for authorization. Access control is enforced across three layers:

1. **Authentication Layer (Supabase Auth):** Every session carries a signed JWT containing `auth.uid()`.
2. **Backend Authorization Layer (Express.js):** All mutations and privileged queries pass through Express.js middleware that verifies the JWT, loads `public.users` (`is_active = true`, `role`), and enforces role-specific business rules inside PostgreSQL transactions.
3. **Database Layer (PostgreSQL RLS + Privileges + Constraints):** Every table in `public` has Row Level Security (`ENABLE ROW LEVEL SECURITY`) enabled, `anon` privileges are revoked, and direct client writes on sensitive tables are blocked at the database layer.

---

## 2. Role Helper Function (`private.current_active_role()`)

To avoid recursive RLS queries on `public.users` and optimize per-query evaluation:

- A dedicated `private` schema holds `private.current_active_role()`:
  - Marked `SECURITY DEFINER` with `SET search_path = ''`.
  - Queries `public.users` for `id = (select auth.uid())` AND `is_active = true`.
  - Returns `NULL` for unauthenticated or deactivated users, immediately cutting off all RLS-protected reads.
- `PUBLIC` and `anon` have `EXECUTE` revoked; only `authenticated` (and `service_role`) can invoke it inside RLS expressions wrapped in `(select private.current_active_role())`.

---

## 3. Row Level Security Policy Matrix

> **Note:** Express.js connects with `service_role` (or direct DB connection) for server-authorized multi-table transactions (`orders`, `order_fulfillments`, `production_batches`, `stock_movements`, `waiter_ledger_entries`, `users`, `audit_logs`). RLS below governs direct client/Supabase Realtime access via the `authenticated` role.

| Table | `SELECT` Allowed For | `INSERT / UPDATE / DELETE` via Client (`authenticated`) | Protected Backend-Only Operations |
| --- | --- | --- | --- |
| `users` | `admin` (all); any active user (`id = (select auth.uid())`) | **Denied** | Creating staff, changing `role`, toggling `is_active` |
| `categories` | Any active user (`admin` sees all; operational roles see `is_active = true`) | **Denied** (or `admin` via Express) | Creating, renaming, deactivating categories |
| `products` | Any active user (`admin` sees all; operational roles see `is_active = true`) | **Denied** (or `admin` via Express) | Creating, pricing, activating/deactivating products |
| `orders` | `admin` (all); `waiter` (own `waiter_id`); `bakery_cashier` / `drinks_cashier` (orders containing their dept fulfillment) | **Denied** | Creating orders with price snapshots, updating status |
| `order_fulfillments` | `admin` (all); `waiter` (own order); `bakery_cashier` (`department = 'bakery'`); `drinks_cashier` (`department = 'drinks'`) | **Denied** | Status transitions & issuance transactions |
| `order_items` | `admin` (all); `waiter` (own order); `bakery_cashier` (`department_snapshot = 'bakery'`); `drinks_cashier` (`department_snapshot = 'drinks'`) | **Denied** | Creating snapshot lines & updating item status |
| `ingredients` | `admin`, `baker`, `bakery_cashier`, `drinks_cashier` | **Denied** | Managing ingredient catalog |
| `ingredient_stock` | `admin`, `baker`, `bakery_cashier`, `drinks_cashier` | **Denied** | Transactional stock updates |
| `product_stock` | `admin`, `baker`, `bakery_cashier` | **Denied** | Transactional finished bakery stock updates |
| `production_batches` | `admin`, `baker`, `bakery_cashier` | **Denied** | Creating/completing batches & ingredient deductions |
| `production_consumptions` | `admin`, `baker` | **Denied** | Logging batch ingredient consumption |
| `stock_movements` | `admin`, `baker` (bakery/shared), `bakery_cashier` (bakery), `drinks_cashier` (drinks) | **Denied (immutable)** | All stock movement inserts via backend transactions |
| `waiter_ledger_entries` | `admin` (all); `waiter` (`waiter_id = (select auth.uid())`) | **Denied (immutable)** | Issuance debits, settlements (`OQ-01`), reversals (`OQ-03`) |
| `waiter_account_balances` | Inherits `waiter_ledger_entries` RLS (`security_invoker = true`) | **Read-only view** | Derived automatically |
| `audit_logs` | `admin` only | **Denied (immutable)** | Backend audit inserts |

---

## 4. Privilege Escalation & Credential Protections

1. **Self-Role Modification Blocked:** Users have zero `INSERT` or `UPDATE` RLS policies on `public.users`. A user cannot promote themselves to `admin` or reactivate a deactivated account.
2. **Service-Role Isolation:** `SUPABASE_SERVICE_ROLE_KEY` resides exclusively in `server/.env` and is never shipped in Flutter builds.
3. **Explicit Anon Lockdown:** `REVOKE ALL ON ALL TABLES IN SCHEMA public FROM anon;` ensures unauthenticated requests cannot read any lounge data.
4. **Realtime Scoping:** When Flutter subscribes to Supabase Realtime on `order_fulfillments`, `orders`, or `waiter_ledger_entries`, Supabase evaluates these exact `SELECT` RLS policies before pushing row change events—preventing a Waiter from receiving another Waiter's ledger or order events, and keeping Bakery/Drinks queues isolated by department.
