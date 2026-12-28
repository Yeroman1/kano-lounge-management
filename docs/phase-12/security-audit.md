# Phase 12: Security Audit — Kano Lounge Management System

## 1. Authentication & Provisioning

| Control | Implementation | Status |
| --- | --- | --- |
| Token Verification | Express `authenticate` middleware verifies Supabase JWT via `client.auth.getUser(token)` | Verified |
| Account Activation Enforcement | `public.users.is_active` checked server-side on every authenticated request (`403 ACCOUNT_INACTIVE`) | Verified |
| Role Trust Boundary | Role is always loaded from `public.users` on the server; client-supplied role claims are ignored | Verified |
| Public Registration | Disabled; employee provisioning is CLI-only (`npm run employee:provision`) using `service_role` | Verified |

## 2. Authorization & Row Level Security (RLS)

- **API Route Guards:** Every router under `/api/v1` (except `/api/v1/health`) applies `router.use(auth)` and `requireRole(...)` per endpoint.
- **Database RLS:** Enabled across `users`, `categories`, `products`, `orders`, `order_fulfillments`, `order_items`, `fulfillment_issues`, `fulfillment_issue_items`, `ingredients`, `ingredient_stock`, `product_stock`, `stock_movements`, `stock_receipts`, `inventory_categories`, `low_stock_alerts`, `recipes`, `recipe_versions`, `recipe_items`, `production_batches`, `waiter_ledger_entries`, and `audit_logs`.
- **Append-Only Financial & Stock Ledgers:** `stock_movements`, `stock_receipts`, `fulfillment_issues`, `fulfillment_issue_items`, `waiter_ledger_entries`, and `audit_logs` enforce immutability via `prevent_row_mutation()` triggers (`UPDATE`/`DELETE` blocked).
- **Privileged RPC Lockdown:** Transactional RPCs (`create_customer_order`, `advance_department_fulfillment`, `issue_department_fulfillment`, `record_stock_receiving`, `record_inventory_adjustment`, `reverse_stock_movement`, `complete_production_batch`, etc.) are `REVOKE ALL` from `PUBLIC, anon, authenticated` and `GRANT EXECUTE` to `service_role` only.

## 3. Secrets & Credential Handling

- `.gitignore` excludes `.env`, `.env.*`, `*.pem`, `*.key`, `*.jks`, `*.keystore`, `client/android/key.properties`, `server/.demo-accounts*.json`, and `*service-role*`.
- Flutter `EnvConfig` (`client/lib/core/config/env_config.dart`) accepts only `API_BASE_URL`, `SUPABASE_URL`, and `SUPABASE_ANON_KEY` via `--dart-define`. `SUPABASE_SERVICE_ROLE_KEY` is never referenced in `client/`.
- No debug prints of tokens or credentials exist in `client/` or `server/`.

## 4. API & Production Hardening

- **HTTP Headers:** `helmet()` enabled in `server/src/app.ts`.
- **Rate Limiting:** Global `/api/v1` limiter (600 req / 15 min) plus strict write limiters (`employeeWriteLimiter`, `menuWriteLimiter`, `inventoryWriteLimiter`, `productionWriteLimiter`, `orderWriteLimiter`, `fulfillmentWriteLimiter`, `reportExportLimiter`, `authLimiter`).
- **Reverse Proxy Support (Added in Phase 12):** `app.set('trust proxy', 1)` enabled in `server/src/app.ts` so rate-limiters identify client IPs behind cloud load balancers.
- **CORS:** Configured via `CORS_ORIGIN`; startup warning emitted if `NODE_ENV=production` and `CORS_ORIGIN=*`.
- **Error Handling:** `errorHandler` masks unhandled 500 error messages in production (`Internal server error.`), returning structured `{ error: { code, message } }` payloads without stack traces.
- **Body Size Limit:** `express.json({ limit: '1mb' })` prevents oversized JSON payloads; image uploads enforce `PRODUCT_IMAGE_MAX_BYTES` (default 5 MB).

## 5. Findings & Resolutions

1. **Finding:** Migration `202612030021_phase10_inventory_integrity.sql` existed in the repository but had not been applied to the live Supabase database, causing `phase10:verify` idempotency conflict checks to fail.
   - **Resolution:** Applied `202612030021_phase10_inventory_integrity.sql` via `npm run db:apply` and re-verified `phase10:verify` (passed).
2. **Finding:** `server/src/app.ts` lacked `trust proxy`, and `server/src/server.ts` lacked a forced-exit timeout on graceful shutdown.
   - **Resolution:** Added `app.set('trust proxy', 1)`, production wildcard CORS warning, and a 10-second shutdown timeout in `server.ts`.
3. **Finding:** Android `AndroidManifest.xml` used the raw package label `kano_lounge_client` and lacked `key.properties` release signing support.
   - **Resolution:** Updated `android:label="Kano Lounge"` and added conditional `key.properties` signing in `client/android/app/build.gradle.kts`.
4. **Remaining Operational Note:** Ensure Supabase Dashboard **Authentication -> Providers -> Email -> Enable Email Signup** is turned **OFF** in production so public self-registration remains blocked at the identity provider layer as well as the API layer.
