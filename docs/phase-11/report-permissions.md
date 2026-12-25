# Phase 11 - Report Permissions

## Access matrix

| Capability | Admin | Baker | Bakery Cashier | Drinks Cashier | Waiter |
| --- | --- | --- | --- | --- | --- |
| Admin dashboard (`/admin`) | Yes | No | No | No | No |
| Reports hub (`/admin/reports`) | Yes | No | No | No | No |
| All report endpoints (`/api/v1/reports/*`) | Yes | No | No | No | No |
| Report export (`/reports/:report/export`) | Yes | No | No | No | No |
| Direct execution of report SQL functions | No (service role only) | No | No | No | No |

Waiters continue to see only their own ledger account via the Phase 9 waiter
account APIs; they do not receive admin report endpoints.

## Enforcement layers

1. **Routing (Flutter):** report routes are nested under `/admin`, and the
   existing GoRouter redirect confines authenticated users to their own role
   route prefix. Non-admin roles cannot navigate to `/admin/reports/...`.
2. **Express middleware:** `reporting.routes.ts` applies `authenticate` followed
   by `requireRole('admin')` to the whole `/reports` router (including exports).
3. **Service layer:** every `SupabaseReportingService` method calls
   `assertAdmin(actor)`, returning `403 FORBIDDEN` for non-admin roles. This
   holds even if a controller is invoked without router middleware in tests.
4. **Database:** report SQL functions are `SECURITY DEFINER` with
   `search_path = public, pg_temp`-style hardening, execute privileges revoked
   from `public`, `anon`, and `authenticated`, and granted only to
   `service_role`. The API uses the server-side service-role Supabase client;
   tokens never reach report SQL directly.
5. **RLS compatibility:** the backend still validates the caller's bearer token
   through Supabase Auth and loads the trusted employee profile before role
   checks, so deactivated/non-employee profiles are rejected as in earlier
   phases.

## Least-privilege reporting

- Reports return cost data (inventory valuation, receipt costs, movement costs)
  only to admins because the entire module is admin-only.
- No report endpoint mutates operational data. The only side effects are reading
  RPCs, rate-limit counters, and generated export buffers.
- Client-side disabled repository (`DisabledReportRepository`) is used when
  Supabase is unconfigured; it throws `REPORTING_NOT_CONFIGURED` so the UI shows
  an error state instead of issuing unauthenticated requests.
- Report exports are subject to the `reportExportLimiter` (60 requests per 15
  minutes) in addition to authentication and role checks.
