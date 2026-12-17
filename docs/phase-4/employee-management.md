# Phase 4: Employee Account Management

## 1. Overview

Kano is login-only. Accounts are **provisioned outside the application** by an
administrator using trusted server-side tooling that holds the Supabase
service-role key. The Flutter app and the public HTTP API do not expose any
account-creation, registration, or sign-up path.

After provisioning, the administrator delivers the login credentials to the
employee manually. The employee signs in with those credentials and is routed to
the dashboard for their assigned role.

Employee data model (subset):

| Field | Notes |
| --- | --- |
| `id` | UUID, same as `auth.users.id` |
| `fullName` | 1–120 chars |
| `email` | Lowercased, unique; changed only through administration |
| `phone` | Optional, 3–30 chars |
| `role` | `admin`, `baker`, `bakery_cashier`, `drinks_cashier`, `waiter` |
| `isActive` | `true` by default; `false` bans the auth user |
| `createdAt` / `updatedAt` | ISO timestamps |

API responses use camelCase: `{ id, fullName, email, phone, role, isActive,
createdAt, updatedAt }`.

## 2. Provisioning (Outside the Application)

Run these commands from the `server/` directory on a trusted machine with
`server/.env` configured (`SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`).

### Provision one employee

```bash
cd server
npm run employee:provision -- \
  --email amina@kano-lounge.example \
  --name "Amina Bello" \
  --role waiter \
  --phone "+251911000000"
```

If `--password` is omitted, the script generates a unique temporary password and
prints it once. The administrator must deliver it to the employee securely.

### Provision the seven demo accounts

```bash
cd server
npm run demo:provision
```

See [demo-accounts.md](demo-accounts.md) for the account list and credential
handling.

### First administrator

Bootstrap the first administrator with the same CLI:

```bash
cd server
npm run employee:provision -- \
  --email admin@your-domain.example \
  --name "Kano Lounge Administrator" \
  --role admin
```

No manual SQL insert or dashboard profile linking is required. The script creates
the Supabase Auth login (confirmed email) and the matching `public.users` profile
in one operation.

### Provisioning guarantees

- Uses `supabase.auth.admin.createUser` through the service-role key on the
  server only.
- `email_confirm: true`, so the account is immediately usable.
- Creates/updates exactly one `public.users` profile per Auth user.
- Rejects an email already linked to a different employee profile.
- Idempotent: re-running updates the password and profile instead of duplicating.
- Never accepts a role from an ordinary user; roles are supplied by the operator.
- Never prints or returns the service-role key.

## 3. Administrator HTTP API

These endpoints remain available to an authenticated, active **Admin** for
day-to-day management. There is no creation endpoint.

| Method | Path | Purpose |
| --- | --- | --- |
| `GET` | `/api/v1/employees` | List all employee profiles -> `{ employees: [...] }` |
| `GET` | `/api/v1/employees/:id` | Fetch one -> `{ employee: {...} }` |
| `PATCH` | `/api/v1/employees/:id` | Update `fullName` / `phone` -> `{ employee }` |
| `PATCH` | `/api/v1/employees/:id/role` | Change role -> `{ employee }` |
| `PATCH` | `/api/v1/employees/:id/status` | Activate/deactivate -> `{ employee }` |

Write endpoints are rate-limited by `employeeWriteLimiter`.

### Role request

```json
{ "role": "bakery_cashier" }
```

### Status request

```json
{ "isActive": false }
```

## 4. Admin Protections

| Scenario | Result |
| --- | --- |
| Change own role | `400 SELF_ROLE_CHANGE_FORBIDDEN` |
| Deactivate self | `400 SELF_DEACTIVATION_FORBIDDEN` |
| Demote/deactivate last active Admin | `400 LAST_ADMIN_PROTECTED` |
| Change to same role / same status | No-op, current profile returned |
| Non-admin calls any employee route | `403 INSUFFICIENT_ROLE` |
| Missing/invalid token | `401` auth error |
| Unknown employee id (valid UUID) | `404 EMPLOYEE_NOT_FOUND` |
| Malformed id | `400 VALIDATION_ERROR` |

## 5. Deactivation Semantics

`PATCH /:id/status { isActive: false }`:

1. Bans the Supabase Auth user (`ban_duration: '876000h'`).
2. Sets `public.users.is_active = false`.
3. Blocks future sign-ins/token refreshes, rejects current JWTs in Express
   (`ACCOUNT_INACTIVE`), and removes RLS access.

Reactivation sets `is_active = true` and clears the ban (`ban_duration: 'none'`).
If the profile update fails after the auth ban, the ban is reverted best-effort.

## 6. Audit Events

The Admin HTTP API writes append-only audit rows via the audit service for:

- `employee.profile.updated`
- `employee.role.changed`
- `employee.deactivated`
- `employee.reactivated`

Each row records `actorId`, `actorRole`, entity id, and before/after metadata (no
passwords or tokens).

CLI provisioning runs outside an authenticated admin session, so it does not write
an `actor_id`-bound audit row. Provisioning output and the gitignored credentials
file are the operational record.

## 7. Flutter Admin UI

`/admin/employees` (Admin only, reached from the Admin dashboard):

- Lists employee name, email, role label, active status, and a “You” marker.
- Per-row menu: change role, activate/deactivate (hidden on your own row).
- No “Add employee” action and no account-creation dialog exist.
- Empty state explains that accounts are provisioned through server-side tooling.
- Success/error snackbars; session expiry or deactivation signs out to login.
- The list refreshes after mutations.

Non-admins never see the entry point, and the route itself is guarded.

## 8. Manual Verification

1. Configure `server/.env` and the client Supabase settings (see
   [authentication.md](authentication.md)).
2. Apply migrations: `supabase db push` (or your project's migration workflow).
3. Provision accounts with `npm run employee:provision` or
   `npm run demo:provision`.
4. Start the API (`cd server; npm run dev`) and the app (`cd client; flutter run`).
5. Sign in as each employee and confirm:
   - the correct dashboard loads (`/admin`, `/waiter`, `/baker`,
     `/bakery-cashier`, `/drinks-cashier`), and
   - no account-creation controls are visible.
6. Confirm the API denies non-admin calls, for example:

   ```bash
   curl -i http://localhost:4000/api/v1/employees \
     -H "Authorization: Bearer <employee_access_token>"
   # -> 403 { "error": { "code": "INSUFFICIENT_ROLE", ... } }
   ```

7. Confirm `POST /api/v1/employees` returns `404` (no creation endpoint).
8. Deactivate one employee as Admin, then confirm their next request returns
   `403 ACCOUNT_INACTIVE` and the app returns to login.

No real business records are required for these checks.
