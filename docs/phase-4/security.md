# Phase 4: Security Notes

## 1. Defense in Depth

Authentication and authorization are enforced at several independent layers:

1. **Supabase Auth** validates credentials and issues tokens, with public sign-up
   disabled.
2. **Express `authenticate`** verifies the token server-side on every request and
   loads the trusted employee profile.
3. **Express `requireRole`** enforces endpoint authorization.
4. **PostgreSQL RLS** and `private.current_active_role()` constrain data access.
5. **Flutter** provides UX-level routing/visibility only.

A failure in one layer does not grant access on its own.

## 2. Token Verification

`authenticate` uses `supabase.auth.getUser(token)` over the network. Consequences:

- Forged or tampered tokens fail signature/authority verification.
- Revoked or expired tokens are rejected (`401 INVALID_TOKEN`).
- The role is read from the database, not from JWT claims or request input.
- The server does not cache identity beyond a request in this phase.

## 3. Trusted Identity, No Client Role Claims

- The API never accepts a role as proof of permission.
- `POST /employees` and role/status endpoints are Admin-only via middleware.
- `GET /me` is the client's source for its current role.
- Flutter route guards are convenience only; any direct HTTP call still hits
  Express + RLS.

## 4. Account Deactivation

Deactivation (`PATCH /employees/:id/status` with `isActive: false`) performs two
actions:

1. Sets `public.users.is_active = false`.
2. Bans the Supabase Auth user so new sign-ins and token refreshes fail.

Enforcement layers handle an already-issued JWT:

- Express `authenticate` returns `403 ACCOUNT_INACTIVE`.
- RLS `private.current_active_role()` becomes NULL, so queries return no rows.
- The Flutter client signs out and returns to login when it sees
  `ACCOUNT_INACTIVE` / `ACCOUNT_NOT_PROVISIONED`.

Reactivation clears the ban and sets `is_active = true`.

## 5. Employee Provisioning Safety

There is no HTTP or in-app account-creation path. Provisioning runs only through
trusted server-side tooling (`npm run employee:provision` /
`npm run demo:provision`):

- Uses the service-role key exclusively from `server/.env` on a trusted machine.
- Requires `fullName`, `email`, and `role`; generates a unique temporary
  password unless one is supplied.
- Rejects duplicate/conflicting emails before linking a profile.
- Creates the auth user with `email_confirm: true` (no self-signup).
- Upserts exactly one matching `public.users` profile per auth user; idempotent.
- Never prints or returns the service-role key, refresh tokens, or internals.
- Demo credentials are written only to the gitignored
  `server/.demo-accounts.local.json` and are labeled development-only.
- `POST /api/v1/employees` is not routed, so no role can create accounts over
  HTTP.

Admin protections prevent:

- Self role change (`SELF_ROLE_CHANGE_FORBIDDEN`).
- Self deactivation (`SELF_DEACTIVATION_FORBIDDEN`).
- Removing/deactivating the last active Admin (`LAST_ADMIN_PROTECTED`).

## 6. IDOR and Enumeration

- Every employee route is Admin-only, and `:id` is validated as a UUID.
- The only self-service identity route is `GET /me`, which ignores any id input and
  resolves identity from the verified token.
- Error responses are generic (`NOT_FOUND`, `FORBIDDEN`, etc.) and do not expose
  whether unrelated auth users exist.

## 7. Rate Limiting

- Global API limiter on `/api/v1`.
- Stricter `authLimiter` on `/api/v1/me` to reduce token/session abuse.
- Stricter write limiter on employee mutations.
- Login throttling is provided by Supabase Auth itself; the client also shows a
  safe "too many attempts" message.

## 8. Secrets and Key Boundaries

- The service-role key exists only in `server/.env` and server code.
- The Flutter app uses only the Supabase URL + anon/publishable key.
- `.env` files and `server/.demo-accounts.local.json` are not committed
  (gitignored).
- Demo passwords are auto-generated, never hardcoded in Flutter source or docs,
  and are development-only.
- Supabase hosted public signup must be disabled (`Authentication → Providers →
  Email → Allow new users to sign up` off); verify `GET /auth/v1/settings`
  reports `disable_signup: true`.
- API responses never include service-role or refresh tokens.
- The client refuses to start Supabase if configuration is missing and shows a
  configuration notice instead of falling back to insecure behavior.

## 9. Audit Trail

Admin profile update/role change/status change emit append-only rows via
`server/src/modules/audit/audit.service.ts` with the acting Admin id and metadata.
CLI provisioning is an operator action outside an authenticated session and does
not create an `actor_id`-bound audit row. Audit rows are not editable through the
employee API.

## 10. Error Handling

- Server errors use stable codes (`INVALID_TOKEN`, `ACCOUNT_INACTIVE`,
  `ACCOUNT_NOT_PROVISIONED`, `INSUFFICIENT_ROLE`, `VALIDATION_ERROR`, etc.).
- The client maps them to safe messages and never displays stack traces, SQL, or
  Supabase internals.
- Session-expiry on employee actions triggers a local sign-out and login redirect.

## 11. Known Limitations / Follow-ups

- Role changes are not realtime; they apply on the next `/me` call (startup, token
  refresh, or manual refresh). Until then the old JWT still carries the old role,
  but Express re-reads the role from `public.users` on every request, so API
  enforcement updates immediately.
- CLI provisioning performs Auth and profile writes as separate calls. It is
  idempotent and safe to re-run; a rare mid-operation failure can leave an Auth
  user without a profile, which is rejected by `authenticate` until the script is
  re-run.
- If the last-admin guard is evaluated concurrently, two simultaneous demotions
  could in theory pass. Acceptable for this phase; a database-level guard or
  transaction is a future hardening item.
- Email changes are not exposed in the employee API; email is immutable except
  through Supabase administration.
- No password reset / MFA / forced first-login rotation yet.
