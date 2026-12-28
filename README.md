# Kano Lounge Management System

An operational and financial management system for Kano Lounge coordinating **bakery production**, **bakery counter sales**, **drinks preparation**, **waiter order management**, **inventory tracking**, **waiter financial accounts**, and **admin reporting**. The current Phase 12 release adds production hardening, final testing, Android release configuration, and deployment/backup runbooks.

## Technology Stack

- **Frontend:** Flutter (Dart 3.12+, Riverpod, GoRouter, Material 3, `fl_chart`, `file_saver`, `supabase_flutter`)
- **Backend:** Node.js 20 + Express.js (TypeScript modular monolith, Zod validation, Helmet, rate limiting, `pdfkit`)
- **Database & Auth:** Supabase PostgreSQL (22 ordered migrations), Supabase Auth (login-only), Supabase Storage (`product-images`), Supabase Realtime
- **Delivery:** Multi-stage Docker build for the API and Gradle release signing for Android APK/App Bundle builds

---

## Repository Structure

```text
kano-lounge-management/
├── client/                                  # Flutter application
│   ├── android/                             # Android host app and release signing configuration
│   ├── ios/                                 # iOS host project
│   ├── linux/                               # Linux host project
│   ├── macos/                               # macOS host project
│   ├── web/                                 # Web host project
│   ├── windows/                             # Windows host project
│   ├── assets/
│   ├── lib/
│   │   ├── app/                             # App shell and startup screen
│   │   ├── core/
│   │   │   ├── config/                      # Environment and Supabase bootstrap
│   │   │   ├── constants/
│   │   │   ├── errors/
│   │   │   ├── network/                     # API client and idempotency key
│   │   │   ├── router/
│   │   │   ├── theme/
│   │   │   └── utils/                       # Shared formatters
│   │   ├── features/                        # Each feature uses application/, data/, domain/, presentation/
│   │   │   ├── auth/
│   │   │   ├── cashier/
│   │   │   ├── dashboard/                   # presentation/ only
│   │   │   ├── employees/
│   │   │   ├── inventory/
│   │   │   ├── ledger/
│   │   │   ├── menu/
│   │   │   ├── orders/
│   │   │   ├── production/
│   │   │   ├── recipes/
│   │   │   └── reports/
│   │   └── main.dart
│   ├── test/
│   │   ├── auth/
│   │   ├── cashier/
│   │   ├── employees/
│   │   ├── inventory/
│   │   ├── ledger/
│   │   ├── menu/
│   │   ├── orders/
│   │   ├── production/
│   │   ├── recipes/
│   │   ├── reports/
│   │   ├── support/                         # Shared test fakes
│   │   └── widget_test.dart
│   ├── analysis_options.yaml
│   ├── pubspec.yaml
│   ├── pubspec.lock
│   └── .env.example
├── server/                                  # Express.js + TypeScript API
│   ├── src/
│   │   ├── config/                          # Environment and Supabase clients
│   │   ├── middleware/                      # Auth, RBAC, validation, logging, errors, rate limits
│   │   ├── modules/
│   │   │   ├── audit/                       # Audit service
│   │   │   ├── auth/                        # Controller, routes, middleware, service
│   │   │   ├── employees/                   # Controller, routes, schemas, provisioning, service
│   │   │   ├── health/                      # Health controller and routes
│   │   │   ├── inventory/                   # Controller, routes, schemas, service, types, unit conversion
│   │   │   ├── ledger/                      # Controller, routes, schemas, service, types
│   │   │   ├── menu/                        # Categories, products, images, visibility
│   │   │   ├── orders/                      # Controller, routes, schemas, service, types
│   │   │   ├── production/                  # Controller, routes, schemas, service, types
│   │   │   ├── recipes/                     # Controller, routes, schemas, service, types
│   │   │   └── reports/                     # Reporting controller, routes, schemas, service, dates,
│   │   │                                    # formatting, exporters, exports, types
│   │   ├── routes/                          # API v1 route registration
│   │   ├── types/                           # Express request type extensions
│   │   ├── utils/                           # App and RPC error helpers
│   │   ├── app.ts
│   │   └── server.ts
│   ├── scripts/                             # DB migration, storage, provisioning, and phase verification CLIs
│   ├── tests/                               # Unit, route, service, export, and demo tests
│   │   ├── integration/                     # Live Supabase integration tests
│   │   ├── support/                         # Test server helper
│   │   └── production.hardening.test.ts     # Phase 12 proxy and error-masking checks
│   ├── Dockerfile                           # Multi-stage production image
│   ├── .dockerignore
│   ├── .env.example
│   ├── package.json
│   ├── package-lock.json
│   └── tsconfig.json
├── database/                                # Supabase database workflow
│   ├── supabase/
│   │   ├── migrations/                      # 22 ordered SQL migrations (202612030001–202612030022)
│   │   ├── seed/
│   │   └── config.toml
│   ├── migrations/                          # Legacy migration notes/pointer
│   ├── .env.example
│   └── README.md
├── docs/
│   ├── phase-1/                             # Requirements, workflows, architecture, DB design, permissions
│   ├── phase-2/                             # Supabase, server, and Flutter project foundations
│   ├── phase-3/                             # Database schema, security, integrity, and menu data flow
│   ├── phase-4/                             # Authentication, RBAC, employee management, demo accounts
│   ├── phase-5/                             # Centralized categories, products, media, and availability
│   ├── phase-6/                             # Ingredients, recipes, inventory integration, bakery production
│   ├── phase-7/                             # Waiter orders, routing, lifecycle, and department queues
│   ├── phase-8/                             # Department operations, item-level drinks, stock and ledger
│   ├── phase-9/                             # Waiter financial accounts and ledger integrity
│   ├── phase-10/                            # Inventory receiving, conversions, alerts, valuation, reversals
│   ├── phase-11/                            # Admin dashboard, reports, and CSV/PDF exports
│   └── phase-12/                            # Testing report, security audit, deployment and release guides
├── .gitignore
├── CONTRIBUTING.md
└── README.md
```

---

## Prerequisites

- **Flutter SDK** (Dart `^3.12.2`) with an Android toolchain for release builds
- **Node.js** `>= 20.x` and **npm**
- **Supabase** project (cloud or local Supabase CLI)
- **Docker** (optional, for the production API container)

---

## Quick Start

### 1. Express.js Backend (`server/`)

```bash
cd server
cp .env.example .env
npm install
npm run dev
```

Verify the server is running:

```bash
curl http://localhost:4000/api/v1/health
```

Available scripts in `server/`:
- `npm run dev` — Start development server with hot reload (`tsx`)
- `npm run build` — Compile TypeScript to `dist/`
- `npm start` — Run compiled production build (`dist/server.js`)
- `npm run typecheck` — Run `tsc --noEmit`
- `npm test` — Run backend unit tests plus the live integration suite
- `npm run test:unit` — Run backend unit tests without the live integration suite
- `npm run employee:provision` — Provision one employee login + profile (server-side CLI)
- `npm run demo:provision` — Provision the seven development-only demo accounts
- `npm run demo:verify` — Verify demo logins, roles, and RLS (API must be running)
- `npm run db:apply -- <migration.sql>` — Apply an idempotent SQL migration
- `npm run storage:ensure` — Create/update the public product image bucket
- `npm run phase5:verify` — Verify Phase 5 columns, bucket, and snapshot integrity
- `npm run phase6:verify` — Verify Phase 6 recipes, production, stock math, and RLS (stale pre-Phase-8 assertion; see known issues)
- `npm run phase7:verify` — Verify Phase 7 order lifecycle, snapshots, and routing (stale pre-Phase-8 assertion; see known issues)
- `npm run phase8:verify` — Verify Phase 8 department issuance, stock, ledger, and item-level drinks
- `npm run phase9:verify` — Verify Phase 9 ledger integrity and account balances
- `npm run phase10:verify` — Verify Phase 10 inventory integrity, idempotency, and RBAC
- `npm run phase11:verify` — Verify Phase 11 reporting RPCs, filters, dates, and RBAC

For production configuration, start from `server/.env.production.example` and follow the [Production & Deployment](#production--deployment) section below.

### 2. Flutter Client (`client/`)

```bash
cd client
cp .env.example .env
flutter pub get
flutter analyze
flutter test
flutter run
```

To pass environment defines explicitly at run time:

```bash
flutter run \
  --dart-define=API_BASE_URL=http://localhost:4000/api/v1 \
  --dart-define=SUPABASE_URL=https://your-project-ref.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=your-supabase-anon-key
```

> **Security Note:** Never place `SUPABASE_SERVICE_ROLE_KEY` in `client/`. Only `SUPABASE_URL` and `SUPABASE_ANON_KEY` belong in the Flutter app.

For Android release signing and APK/App Bundle builds, see [docs/phase-12/android-release-guide.md](./docs/phase-12/android-release-guide.md).

### 3. Supabase & Database (`database/`)

Migrations live in `database/supabase/migrations/` and are applied in order from `202612030001` through `202612030022`. See [database/README.md](./database/README.md) for local and remote Supabase setup, and [docs/phase-12/database-migration-guide.md](./docs/phase-12/database-migration-guide.md) for production migration steps.

### 4. Demo Accounts (Development Only)

Kano is login-only; there is no registration. Provision the seven demo accounts
from `server/` with `npm run demo:provision`. Credentials are written to the
gitignored `server/.demo-accounts.local.json` and are development-only. See
[docs/phase-4/demo-accounts.md](./docs/phase-4/demo-accounts.md).

Never run `demo:provision` against production. Provision real staff accounts with:

```bash
cd server
npm run employee:provision -- --email staff@kano.example --name "Staff Name" --role admin
```

---

## Documentation & Workflow

- **Phase 1 Architecture & Design:** [docs/phase-1/](./docs/phase-1/)
- **Phase 2 Project Foundation:** [docs/phase-2/](./docs/phase-2/)
- **Phase 3 Database & Menu Data Flow:** [docs/phase-3/](./docs/phase-3/)
- **Phase 4 Authentication & Employee Management:** [docs/phase-4/](./docs/phase-4/)
- **Phase 5 Centralized Menu Management:** [docs/phase-5/](./docs/phase-5/)
- **Phase 6 Ingredients, Recipes & Bakery Production:** [docs/phase-6/](./docs/phase-6/)
- **Phase 7 Waiter Order Management:** [docs/phase-7/](./docs/phase-7/)
- **Phase 8 Department Operations:** [docs/phase-8/](./docs/phase-8/)
- **Phase 9 Waiter Financial Accounts & Ledger:** [docs/phase-9/](./docs/phase-9/)
- **Phase 10 Inventory Management:** [docs/phase-10/](./docs/phase-10/)
- **Phase 11 Admin Dashboard & Reports:** [docs/phase-11/](./docs/phase-11/)
- **Phase 12 Final Testing, Security & Deployment:** [docs/phase-12/](./docs/phase-12/)
- **Git Branching & Contribution Guide:** [CONTRIBUTING.md](./CONTRIBUTING.md)

---

## Production & Deployment

- **Backend (`server/`):** Configure the secrets from `server/.env.production.example`, including `NODE_ENV=production` and explicit `CORS_ORIGIN` values. Deploy with the multi-stage `server/Dockerfile` (non-root runtime with health check) or run `npm ci && npm run build && npm start`, then verify `GET /api/v1/health`. See [production-environment.md](./docs/phase-12/production-environment.md) and [deployment-guide.md](./docs/phase-12/deployment-guide.md).
- **Database, Auth & Storage (`database/`):** Take a pre-migration backup, apply migrations `202612030001` through `202612030022` sequentially via `npm run db:apply -- <migration.sql>`, run `npm run storage:ensure`, disable public email signup in Supabase Auth, and enable daily backups / PITR. See [database-migration-guide.md](./docs/phase-12/database-migration-guide.md) and [backup-and-recovery.md](./docs/phase-12/backup-and-recovery.md).
- **Android Client (`client/`):** Configure the untracked `client/android/key.properties` for release signing, then build an APK or App Bundle with production `--dart-define` values; never include `SUPABASE_SERVICE_ROLE_KEY`. See [android-release-guide.md](./docs/phase-12/android-release-guide.md).
- **Verification & Known Issues:** Phase 12 verification passed `npm run typecheck`, 189 backend tests, `flutter analyze`, 89 Flutter tests, and a release APK build. See [testing-report.md](./docs/phase-12/testing-report.md), [security-audit.md](./docs/phase-12/security-audit.md), and [known-issues.md](./docs/phase-12/known-issues.md).

