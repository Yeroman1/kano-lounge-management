# Phase 4: Authentication — Kano Lounge Management System

## 1. Provider and Scope

Authentication uses **Supabase Auth** (email + password) as the identity provider.
This phase implements:

- Secure employee login (Admin-created accounts only).
- Logout.
- Session persistence and restoration after app restart.
- Access-token handling and one-shot refresh on `401`.
- Expired-session handling.
- Safe, user-facing authentication errors.
- Role-based routing after login.

Kano is a **login-only** application. It does **not** implement public
registration, employee self-registration, or an in-app account-creation screen.
Supabase public signup must be disabled for the project. Employee logins are
provisioned by an administrator through a trusted server-side CLI that uses the
service-role key, then delivered to the employee manually. See
[demo-accounts.md](demo-accounts.md) and
[employee-management.md](employee-management.md).

## 2. Components

| Layer | Responsibility |
| --- | --- |
| Flutter (`client/lib/features/auth/`) | Login UI, session lifecycle, token attach/refresh, role routing |
| Supabase Auth | Password verification, JWT issuance, session persistence, token refresh |
| Express (`server/src/modules/auth/`) | Verifies the access token, loads the trusted employee profile/role, rejects inactive accounts |
| PostgreSQL | `public.users` stores role + `is_active`; RLS blocks deactivated/unauthed reads |

Passwords never reach the Express server. The Flutter client calls Supabase Auth
directly with the public anon/publishable key.

## 3. Login Flow

```text
Flutter LoginScreen
  -> supabase.auth.signInWithPassword(email, password)
  <- Supabase session (access token + refresh token, persisted locally)
  -> GET /api/v1/me   (Authorization: Bearer <access_token>)
       -> Express verifies token via supabase.auth.getUser(token)
       -> Express loads public.users (role, is_active)
       -> 200 { user } or 403 ACCOUNT_INACTIVE / ACCOUNT_NOT_PROVISIONED
  -> AuthController stores trusted profile
  -> GoRouter redirects to the dashboard for the trusted role
```

The role used for routing is always the one returned by the backend. Flutter
never submits or infers a role for authorization decisions.

## 4. Session Persistence and Restoration

- `supabase_flutter` persists the session locally (and auto-refreshes tokens).
- On startup, `AuthController` calls `AuthRepository.restoreSession()`:
  - No stored session -> unauthenticated -> `/login`.
  - Stored session -> `GET /me` -> authenticated -> role dashboard.
- While restoring, the router shows `/loading`.
- If restoration fails for any auth reason, the client signs out and shows the
  login screen with a safe error message.

## 5. Token Handling, Refresh, and Expiry

- `SupabaseApi` attaches `auth.currentSession.accessToken` to every API call.
- On a `401` from Express it calls `auth.refreshSession()` **once**, then retries
  the request with the new token.
- If refresh fails or the retry still returns `401`, it throws
  `SessionExpiredFailure`. The controller clears the session and routes to login.
- Express verifies tokens using the Supabase Auth server (`getUser(token)`); it
  never trusts token claims without verification and never accepts client-supplied
  roles.

## 6. Logout

- Flutter calls `supabase.auth.signOut()`, which clears the persisted session.
- `AuthController` clears local state and the router redirects to `/login`.
- Supabase emits `signedOut`, which keeps the controller state consistent if a
  session ends elsewhere.

## 7. Safe Error Messages

| Situation | Message shown |
| --- | --- |
| Missing/empty fields | Field-level validation messages |
| Wrong credentials | `Invalid email or password.` |
| Deactivated/banned account | `This account has been deactivated. Contact an administrator.` |
| Unprovisioned auth user | `This login has no employee profile. Contact an administrator.` |
| Expired session | `Your session has expired. Please sign in again.` |
| Rate limited / too many attempts | `Too many sign-in attempts. Please try again later.` |
| Supabase not configured | Configuration notice on the login screen |
| Unexpected failure | `Unable to sign in. Please try again.` |

Internal codes and Supabase error details are never surfaced to the user.

## 8. Configuration

Client (`--dart-define` or tooling):

```text
API_BASE_URL=http://localhost:4000/api/v1
SUPABASE_URL=https://your-project-ref.supabase.co
SUPABASE_ANON_KEY=your-supabase-anon-key
```

Choose `API_BASE_URL` for the run target:

- Windows desktop / iOS simulator: `http://localhost:4000/api/v1`
- Android emulator: `http://10.0.2.2:4000/api/v1`
- Physical device: `http://<host-LAN-IP>:4000/api/v1`

Android debug builds allow local HTTP to `10.0.2.2` via the debug-only manifest
(`usesCleartextTraffic`). Production builds must use an HTTPS API.

The service-role key must never be placed in `client/`.

Server (`server/.env`):

```text
SUPABASE_URL=...
SUPABASE_ANON_KEY=...
SUPABASE_SERVICE_ROLE_KEY=...
DATABASE_URL=...   # only needed for applying migrations
```

`database/supabase/config.toml` sets `enable_signup = false` for local Supabase.
For a hosted project, also disable “Allow new users to sign up” in the Supabase
Dashboard under **Authentication → Providers → Email**. Verify with
`GET /auth/v1/settings` that `disable_signup` is `true`.

Development demo accounts are created by `npm run demo:provision` in `server/`
and verified with `npm run demo:verify`. Credentials are written only to the
gitignored `server/.demo-accounts.local.json`.

## 9. Known Limitations

- No public registration, self-service password reset, MFA, or forced first-login
  password change in this phase. Credentials are distributed by the administrator.
- Role changes made by an admin propagate on the next `/me` call (app start,
  token refresh, or manual "Refresh my role"). There is no realtime role push.
- A deactivated user's already-issued JWT remains cryptographically valid until
  expiry, but Express rejects it (`ACCOUNT_INACTIVE`) and RLS returns no rows
  because `private.current_active_role()` is NULL.
