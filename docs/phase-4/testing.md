# Phase 4: Testing

Verified on 2026-12-09 with Node (`tsx`) and Flutter 3.44.6 / Dart 3.12.2.

## 1. Commands

```bash
# Backend
cd server
npm run typecheck
npm test          # all tests, including live (skipped when unconfigured)
npm run test:unit # unit/route tests only, excludes live integration

# Flutter
cd client
flutter analyze
flutter test
```

## 2. Backend Results

`npm run typecheck` -> clean.

`npm test` -> **45 passing, 0 skipped**. The live Supabase integration tests ran
because `server/.env` is configured.

| Test file | Coverage |
| --- | --- |
| `tests/health.test.ts` | Health endpoint and request id |
| `tests/auth.header.test.ts` | Bearer parsing: missing, malformed, `Bearer` case, empty token |
| `tests/auth.middleware.test.ts` | Missing/invalid token, unprovisioned user, inactive user |
| `tests/auth.me.test.ts` | `/me` success and error paths |
| `tests/requireRole.test.ts` | Role guard allow/deny behavior |
| `tests/authorization.matrix.test.ts` | All 5 roles on admin routes, `/me`, IDOR, privilege escalation |
| `tests/employees.schemas.test.ts` | Update/role/status validation, unknown fields |
| `tests/employees.routes.test.ts` | Admin list/role/status behavior, no creation endpoint, self/last-admin guards |
| `tests/provisioning.demo.test.ts` | Seven demo definitions, role counts, unique identities, password generation, provisioning schema |
| `tests/integration/live.test.ts` | Live token/profile read-only checks (skipped unless configured) |

## 3. Flutter Results

`flutter analyze` -> **No issues found**.

`flutter test` -> **23 passing**.

| Test file | Coverage |
| --- | --- |
| `test/auth/auth_controller_test.dart` | Restore session, no session, sign-in success/failure, sign-out, inactive account, expired session, role change on token refresh |
| `test/auth/login_screen_test.dart` | Branding/fields, validation, invalid credentials, success routing, expired-session notice, unconfigured disable |
| `test/auth/routing_test.dart` | Each of the 5 roles routes to its dashboard, admin-only employee action, unauthenticated -> login, sign-out -> login |
| `test/employees/employee_management_test.dart` | Admin list, self marker, no account-creation controls, status action |
| `test/widget_test.dart` | Unconfigured boot renders the login experience safely |

Test doubles live in `test/support/fakes.dart`.

## 4. Live Supabase Integration Tests

`server/tests/integration/live.test.ts` runs only when Supabase is configured
(URL + anon key + service role). It is read-only and does not create business
records. Without configuration the two tests are skipped, which is expected in CI
and local runs without secrets.

To run them:

```bash
cd server
# set SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY
npm test
```

## 5. Demo Account Verification

With `server/.env` configured and the API running:

```bash
cd server
npm run demo:provision
# in another terminal, with the API running
npm run demo:verify
```

Result: all seven demo accounts authenticated, each `/me` returned the expected
role, the admin received `200` on `/employees`, every non-admin received `403`,
and each waiter's RLS-scoped read returned only their own `public.users` row with
no access to another waiter's ledger entries.

## 6. Manual Role Matrix Check

Automated tests cover the matrix with fakes; for a real environment follow
`docs/phase-4/employee-management.md` section 8. Expected results:

| Caller | `/me` | Admin employee routes |
| --- | --- | --- |
| unauthenticated | `401` | `401` |
| any active employee | `200` | `403 INSUFFICIENT_ROLE` |
| inactive employee | `403 ACCOUNT_INACTIVE` | `403 ACCOUNT_INACTIVE` |
| admin | `200` | allowed |

## 7. Baseline and Notes

- Pre-Phase-4 backend baseline: `npm run typecheck` clean, `npm test` 32/32.
  Phase 4 adds tests without weakening existing coverage.
- Live integration tests skip automatically when Supabase credentials are absent;
  they must not be made mandatory without secrets in CI.
- Flutter tests use fake repositories and never contact Supabase, so they are
  deterministic and offline.
