# Phase 12: Final Project Report — Kano Lounge Management System

## 1. System Overview

Kano Lounge Management System is an end-to-end operational and financial management platform for a lounge combining a bakery, drinks bar, table waiter service, inventory control, and executive reporting.

- **Frontend:** Flutter (Dart, null-safe, Riverpod, GoRouter, Material 3, `fl_chart`, `file_saver`, `supabase_flutter`).
- **Backend:** Node.js + Express.js (TypeScript modular monolith with Zod validation, Helmet, rate limiting, `pdfkit`, and `pg`/`@supabase/supabase-js`).
- **Database & Auth:** Supabase PostgreSQL (22 ordered migrations), Supabase Auth (login-only, no self-signup), Supabase Storage (`product-images`), and Supabase Realtime.

## 2. Implemented Features by Role

- **Admin:** Employee listing/role/status management; centralized menu categories, products, pricing, availability, and image uploads; recipe creation/versioning/activation (bakery & drinks); inventory categories, supplier receiving, adjustments, waste, reversals, low-stock alerts, and stock valuation; waiter account ledger monitoring; KPI dashboard & 10 reports with CSV/PDF exports.
- **Baker:** Read-only central menu; bakery ingredient availability & production-linked movements; production batch lifecycle (draft, in progress, ingredient consumption, wastage, transactional completion, history).
- **Bakery Cashier:** Read-only central menu; incoming bakery order queue; finished bakery stock availability; partial/full product issuance deducting `product_stock` and posting waiter ledger debits; transaction history.
- **Drinks Cashier:** Read-only central menu; incoming drinks queue with item-level preparation (`pending` -> `preparing` -> `ready`); automatic recipe-based ingredient deduction at `ready`; issuance to waiters with ledger debits; drinks ingredient stock & transaction history.
- **Waiter:** Read-only active central menu; single-order creation with automatic bakery/drinks routing; Realtime tracking of combined order & per-department statuses; collection, serving, and cancellation (before preparation); personal financial account balance & ledger history.

## 3. Database & Security Architecture

- **Single Source of Truth:** One `categories` + `products` menu catalog; `order_items` and `production_batches` capture immutable name/price/unit snapshots.
- **Immutability & Atomicity:** `stock_movements`, `stock_receipts`, `fulfillment_issues`, `fulfillment_issue_items`, `waiter_ledger_entries`, and `audit_logs` are append-only (`prevent_row_mutation()`). All stock and financial mutations execute in PostgreSQL transactions with row locks and idempotency keys.
- **Zero-Trust Client:** Flutter never holds `SUPABASE_SERVICE_ROLE_KEY`; Express verifies JWTs via `supabase.auth.getUser`, loads trusted roles from `public.users`, enforces `requireRole(...)`, and locks privileged RPCs to `service_role`.
