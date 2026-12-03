# Phase 1: System Architecture — Kano Lounge Management System

## 1. Architectural Style

Kano Lounge Management System uses a **pragmatic 3-tier modular monolithic architecture** backed by Supabase services:

- **Client Tier:** Single **Flutter** application serving all 5 roles via role-based navigation and dashboards.
- **Application / Business Logic Tier:** **Node.js + Express.js** modular monolith exposing a versioned REST API (`/api/v1/...`).
- **Data, Auth & Realtime Tier:** **Supabase** (PostgreSQL database, Supabase Auth, Supabase Realtime).

This design avoids premature complexity (no microservices, message brokers, or duplicate databases) while guaranteeing strong transactional consistency, strict centralized menu governance, and real-time operational coordination across the lounge.

---

## 2. High-Level Architecture Diagram

```mermaid
flowchart TB
    subgraph Clients["Flutter Application (Role-Based Workspaces)"]
        AdminUI["Admin Dashboard"]
        BakerUI["Baker Workspace"]
        BakeryUI["Bakery Cashier Queue"]
        DrinksUI["Drinks Cashier Queue"]
        WaiterUI["Waiter Order & Ledger"]
    end

    subgraph Auth["Supabase Auth"]
        JWT["Authentication & JWT Issuance"]
    end

    subgraph Backend["Express.js Modular Monolith (Node.js)"]
        MW["Auth & RBAC Middleware"]
        MenuMod["Menu Module"]
        OrderMod["Orders & Splitting Module"]
        FulfillMod["Fulfillment Module"]
        ProdMod["Bakery Production Module"]
        InvMod["Inventory Module"]
        LedgerMod["Waiter Ledger Module"]
        ReportMod["Reports & Audit Module"]
    end

    subgraph Data["Supabase PostgreSQL + Realtime"]
        PG[("PostgreSQL (ACID Transactions, Constraints, RLS)")]
        RT["Supabase Realtime (WebSocket Change Feeds)"]
    end

    Clients -->|"1. Sign in / Refresh Token"| JWT
    Clients -->|"2. REST API Requests + Bearer JWT"| MW
    MW --> MenuMod & OrderMod & FulfillMod & ProdMod & InvMod & LedgerMod & ReportMod
    MenuMod & OrderMod & FulfillMod & ProdMod & InvMod & LedgerMod & ReportMod -->|"3. Transactional SQL / Service Role"| PG
    PG -->|"4. Postgres Changes (orders, fulfillments, stock, ledger)"| RT
    RT -->|"5. Live UI Updates (scoped by RLS)"| Clients
```

---

## 3. Component Responsibilities

### 3.1 Flutter Frontend (`client`)
- **Authentication & Session Handling:** Integrates the official Supabase Flutter SDK for sign-in, token refresh, and sign-out.
- **Role-Based Shell:** Fetches the authenticated user's profile/role (`GET /api/v1/me`) on startup and renders only the permitted workspace (`admin`, `baker`, `bakery_cashier`, `drinks_cashier`, or `waiter`).
- **API Client:** Sends all commands (create order, update drink status, issue items, record batch, record settlement, edit menu) to Express.js with `Authorization: Bearer <access_token>`. Never bypasses Express.js to mutate financial or stock tables directly.
- **Realtime Listener:** Subscribes to Supabase Realtime channels (e.g., `order_fulfillments`, `orders`, `product_stock`, `waiter_ledger_entries`) to trigger instant queue refreshes without polling.

### 3.2 Express.js Modular Monolith (`server`)
Organized internally by business domain so modules remain cohesive and maintainable:

| Module | Core Responsibilities |
| --- | --- |
| `auth` & `users` | Verify Supabase JWT, load active user profile & role, Admin-only employee provisioning and deactivation (syncing Supabase Auth + `users` table) |
| `menu` | Admin-only CRUD for `categories` and central `products`; role-filtered read endpoints for all operational roles |
| `orders` | Validate active menu items, capture snapshots, create `orders` + `order_items` + split `order_fulfillments` atomically |
| `fulfillment` | Manage Bakery and Drinks queues, enforce stock checks, execute atomic issuance (`fulfillment` + `stock` + `waiter_ledger`) |
| `production` | Manage bakery production targets/batches, atomic ingredient deduction, finished stock credit, and wastage logging |
| `inventory` | Track `ingredients` and `product_stock`, purchase entries, adjustments, wastage, and low-stock queries |
| `ledger` | Append-only `waiter_ledger_entries`, balance calculation, authorized settlements, and compensating adjustments |
| `reports` | Aggregated sales, production yield, stock valuation, waiter balances, and audit log queries for Admin |
| `audit` | Shared helper recording structured before/after metadata in `audit_logs` within the same DB transaction |

### 3.3 Supabase PostgreSQL & Auth & Realtime
- **Supabase Auth:** Manages password hashing, user UUIDs (`auth.users.id`), and signed JWTs.
- **PostgreSQL:** Acts as the authoritative transactional store (`pg` / transaction-capable query client or RPC/SQL transactions). Enforces foreign keys, `CHECK` constraints, immutability rules, and Row Level Security (RLS).
- **Supabase Realtime:** Broadcasts committed PostgreSQL changes over WebSockets to authorized Flutter clients (filtered by RLS policies).

---

## 4. Communication & Data Flow

### Why Writes Go Through Express.js (Not Direct Client-to-DB)
1. **Multi-step Atomicity:** Issuing bakery items updates `order_fulfillments`, updates `orders`, locks and decrements `product_stock`, inserts `stock_movements`, inserts `waiter_ledger_entries`, and logs `audit_logs`. Performing this inside one server-side PostgreSQL transaction prevents partial failures.
2. **Server-Authoritative Pricing & Snapshots:** Express.js reads authoritative prices from `products` at order creation—clients never submit trusted prices or totals.
3. **Centralized Business Rule Enforcement:** Prevents operational users from creating duplicate products, forging ledger credits, or bypassing stock checks.

### Typical Request Lifecycle (Example: Bakery Issuance)
1. `bakery_cashier` taps **Issue Items** in Flutter.
2. Flutter sends `POST /api/v1/fulfillments/:id/issue` with the user's Supabase JWT.
3. Express.js middleware validates the JWT, fetches `users` row (`is_active = true`, `role = 'bakery_cashier'`), and verifies the fulfillment belongs to `department = 'bakery'`.
4. Fulfillment service opens a PostgreSQL `BEGIN` transaction, locks relevant `product_stock` rows (`SELECT ... FOR UPDATE`), verifies stock, inserts `stock_movements`, updates `order_fulfillments` and `orders`, inserts `waiter_ledger_entries`, writes `audit_logs`, and `COMMIT`s.
5. Express.js returns HTTP `200` with updated fulfillment state; simultaneously, Supabase Realtime notifies the `waiter` and `admin` clients.

---

## 5. Security Architecture

### 5.1 Authentication & Backend Authorization
- Every protected Express.js endpoint requires a valid Supabase JWT (`Authorization: Bearer <token>`).
- Express.js verifies the JWT signature and checks the database `users` record on every request (ensuring newly deactivated employees are blocked immediately, even before JWT expiry).
- Role-based middleware (`requireRole([...])`) guards every route explicitly.

### 5.2 Credential Hygiene
- **Flutter client** holds only the public `SUPABASE_URL` and `SUPABASE_ANON_KEY` (never the `service_role` key).
- **Express.js server** holds `SUPABASE_SERVICE_ROLE_KEY` and direct PostgreSQL `DATABASE_URL` strictly in server-side environment variables (`.env` excluded from Git).

### 5.3 Database Constraints & Row Level Security (RLS)
- **RLS Enabled on All Tables:** Even if a client holds the `anon` key for Realtime subscriptions, RLS restricts `SELECT` access by role and ownership (e.g., a Waiter can only subscribe to/read their own `orders` and `waiter_ledger_entries`; Cashiers see their department's `order_fulfillments`).
- **No Direct Client Mutations:** RLS policies deny client `INSERT`/`UPDATE`/`DELETE` via PostgREST on operational tables (`orders`, `order_items`, `order_fulfillments`, `waiter_ledger_entries`, `stock_movements`, `products`, `users`), funneling all writes through the Express.js backend.
- **Performance Pattern:** RLS policies wrap `auth.uid()` inside `(select auth.uid())` to avoid per-row re-evaluation.

### 5.4 Transactional Concurrency & Financial Integrity
- **Stock & Issuance Transactions:** Use `BEGIN ... COMMIT` with row-level locks (`FOR UPDATE`) on `product_stock` / `ingredient_stock` rows (ordered deterministically by UUID to avoid deadlocks).
- **Append-Only Enforcement:** `waiter_ledger_entries`, `stock_movements`, and `audit_logs` have no `UPDATE` or `DELETE` endpoints; database triggers or `REVOKE UPDATE, DELETE` rules can additionally enforce immutability at the PostgreSQL layer.
- **Audit Logging:** Every sensitive operation (menu price/status change, user role/status change, stock adjustment, wastage entry, waiter settlement, ledger reversal) records `actor_id`, `action`, `entity_type`, `entity_id`, `metadata` (JSONB), and `created_at`.

