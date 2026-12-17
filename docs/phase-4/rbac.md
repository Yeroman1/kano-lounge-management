# Phase 4: Roles and Access Control (RBAC)

## 1. Roles

Roles are part of the product domain and are stored on `public.users.role`
(PostgreSQL enum `public.user_role`). Wire values are stable:

| Wire value | Product role | Dashboard route |
| --- | --- | --- |
| `admin` | Administrator | `/admin` |
| `baker` | Baker | `/baker` |
| `bakery_cashier` | Bakery Cashier | `/bakery-cashier` |
| `drinks_cashier` | Drinks Cashier | `/drinks-cashier` |
| `waiter` | Waiter | `/waiter` |

The canonical permission intent remains
`docs/phase-1/permissions-matrix.md`. Phase 4 only enforces the authentication and
employee-management boundaries; menu/orders/inventory policies belong to later
phases.

## 2. Source of Truth

The trusted role is the `public.users.role` value for the authenticated
`auth.users` id, read by the Express `authenticate` middleware. Flutter displays
and routes on this value but never chooses it.

Invariants:

- One employee profile per auth user (`public.users.id references auth.users(id)`).
- `role` is set by an Admin through `PATCH /api/v1/employees/:id/role`, or at
  provisioning time by the trusted server-side CLI (`employee:provision` /
  `demo:provision`). There is no in-app or HTTP account-creation path.
- `is_active` gates both API access and database access.

## 3. Backend Enforcement

Every protected request passes through:

```text
request -> authenticate -> requireRole([...]) -> handler
```

- `authenticate`:
  - Parses `Authorization: Bearer <token>` (missing/malformed -> `401`).
  - Verifies the token with `supabase.auth.getUser(token)` (`401` if invalid).
  - Loads `public.users` for that id (`ACCOUNT_NOT_PROVISIONED` if absent).
  - Rejects `is_active = false` (`ACCOUNT_INACTIVE`).
  - Builds `AuthContext { user, role }` for downstream handlers.
- `requireRole(roles)`:
  - Returns `403 INSUFFICIENT_ROLE` when the authenticated role is not allowed.
  - Runs after `authenticate`, so deactivated users are rejected first.

## 4. Phase 4 Endpoint Matrix

| Endpoint | Admin | Baker | Bakery Cashier | Drinks Cashier | Waiter | Unauthenticated |
| --- | --- | --- | --- | --- | --- | --- |
| `GET /api/v1/health` | yes | yes | yes | yes | yes | yes |
| `GET /api/v1/me` | yes | yes | yes | yes | yes | `401` |
| `GET /api/v1/employees` | yes | `403` | `403` | `403` | `403` | `401` |
| `POST /api/v1/employees` | `404` | `404` | `404` | `404` | `404` | `404` |
| `GET /api/v1/employees/:id` | yes | `403` | `403` | `403` | `403` | `401` |
| `PATCH /api/v1/employees/:id` | yes | `403` | `403` | `403` | `403` | `401` |
| `PATCH /api/v1/employees/:id/role` | yes | `403` | `403` | `403` | `403` | `401` |
| `PATCH /api/v1/employees/:id/status` | yes | `403` | `403` | `403` | `403` | `401` |

`401` = unauthenticated / invalid token. `403` = authenticated but not allowed
(or deactivated).

## 5. Flutter Enforcement (UX Only)

Flutter routing is a convenience layer, not a security boundary:

- Unauthenticated -> `/login`.
- Authenticated -> route derived from the trusted role.
- Admin-only “Manage employees” action and `/admin/employees` route are shown only
  for `admin`.
- Logout and session expiry return to `/login`.
- Role changes are picked up on `/me` refresh (startup, token refresh, or manual
  refresh), after which the router redirects to the new role's dashboard.

All real authorization is enforced by the backend and RLS.

## 6. Database RLS Alignment

Migrations `202612030002_users_and_roles.sql` and
`202612030007_rls_policies.sql` provide:

- `private.current_active_role()` returns the role only for an authenticated,
  active employee (NULL otherwise).
- Role-scoped policies for later-phase tables follow the permissions matrix.
- Deactivated users lose data access even with a valid JWT.

Phase 4 does not add new business tables; it hardens the identity/role layer those
policies depend on.

## 7. Privilege-Escalation Protections

- Roles are never accepted from the client as a grant; only Admin requests
  through the role endpoint can mutate roles, with `requireRole(['admin'])`.
- An Admin cannot change their **own** role (`SELF_ROLE_CHANGE_FORBIDDEN`),
  preventing accidental self-demotion/lockout through the API.
- An Admin cannot deactivate themselves (`SELF_DEACTIVATION_FORBIDDEN`).
- The **last active Admin** cannot be demoted or deactivated
  (`LAST_ADMIN_PROTECTED`), preserving an administrator.
- All role/status changes require a valid, active Admin session from the server,
  not from Flutter state.
- Deactivated accounts are banned in Supabase Auth and rejected by
  `authenticate`, so a disabled employee cannot regain access after token refresh.

## 8. Verification

- `server/tests/authorization.matrix.test.ts` exercises every role against every
  admin route, `/me`, IDOR attempts, and privilege-escalation attempts.
- `server/tests/auth.header.test.ts` covers bearer header parsing.
- `server/tests/integration/live.test.ts` (skipped unless Supabase is configured)
  verifies live token/profile behavior without mutating data.
- Flutter tests assert role routing for all five roles and admin-only employee
  management visibility.

See `docs/phase-4/testing.md` for commands and results.
