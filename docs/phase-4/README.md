# Phase 4: Authentication and RBAC

Phase 4 adds employee authentication, role-based access control, Admin-only
employee management, and the supporting security hardening.

## Documents

| Document | Contents |
| --- | --- |
| [authentication.md](authentication.md) | Supabase Auth flow, session restore, token refresh/expiry, logout, errors, configuration |
| [rbac.md](rbac.md) | Five roles, endpoint access matrix, middleware, database alignment, escalation protections |
| [security.md](security.md) | Defense in depth, token verification, deactivation, rate limiting, secrets, audit, limitations |
| [employee-management.md](employee-management.md) | Admin-controlled provisioning outside the app, employee API, Admin protections, Flutter UI, manual checks |
| [demo-accounts.md](demo-accounts.md) | The seven development-only demo accounts, credential retrieval, reset, and verification |
| [testing.md](testing.md) | Commands, backend/Flutter coverage and results, demo verification, live integration tests |

## Scope Boundaries

- Included: login-only authentication, logout, session persistence, role
  routing, Admin CLI provisioning, Admin role/status management, backend
  auth/role enforcement, audit rows, seven demo accounts, tests, docs.
- Excluded: public registration/self-signup, in-app account creation, password
  reset/MFA, and Phase 5+ domains (menu, orders, inventory, dashboards beyond
  placeholders).
- Prior architecture references: `docs/phase-1/permissions-matrix.md`,
  `docs/phase-3/database-security.md`, `docs/phase-3/open-questions.md`.
