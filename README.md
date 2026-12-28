# Kano Lounge Management System

An operational and financial management system for Kano Lounge coordinating **bakery production**, **bakery counter sales**, **drinks preparation**, **waiter order management**, **inventory tracking**, and **admin reporting**.

## Technology Stack

- **Frontend:** Flutter (Dart, null-safe, Riverpod, GoRouter)
- **Backend:** Node.js + Express.js (TypeScript modular monolith)
- **Database & Auth:** Supabase PostgreSQL, Supabase Auth, Supabase Realtime

---

## Repository Structure

```text
kano-lounge-management/
├── client/          # Flutter application (feature-first architecture)
├── server/          # Express.js TypeScript backend API
├── database/        # Supabase configuration and migration workflow
├── docs/
│   ├── phase-1/     # Requirements, workflows, architecture, DB design, permissions
│   └── phase-2/     # Supabase, server, and Flutter project foundations
├── .gitignore
├── CONTRIBUTING.md
└── README.md
```

---

## Prerequisites

- **Flutter SDK** (Dart null-safety enabled)
- **Node.js** `>= 20.x` and **npm**
- **Supabase** project (cloud or local Supabase CLI)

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
- `npm test` — Run backend tests
- `npm run employee:provision` — Provision one employee login + profile (server-side CLI)
- `npm run demo:provision` — Provision the seven development-only demo accounts
- `npm run demo:verify` — Verify demo logins, roles, and RLS (API must be running)
- `npm run db:apply -- <migration.sql>` — Apply an idempotent SQL migration
- `npm run storage:ensure` — Create/update the public product image bucket
- `npm run phase5:verify` — Verify Phase 5 columns, bucket, and snapshot integrity
- `npm run phase6:verify` — Verify Phase 6 recipes, production, stock math, and RLS
- `npm run phase7:verify` — Verify Phase 7 order lifecycle, snapshots, and routing
- `npm run phase8:verify` — Verify Phase 8 department issuance, stock, ledger, and item-level drinks
- `npm run phase10:verify` — Verify Phase 10 inventory integrity, idempotency, and RBAC
- `npm run phase9:verify` — Verify Phase 9 ledger integrity and account balances
- `npm run phase11:verify` — Verify Phase 11 reporting RPCs, filters, dates, and RBAC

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

### 3. Supabase & Database (`database/`)

See [database/README.md](./database/README.md) for local and remote Supabase setup and migration commands.

### 4. Demo Accounts (Development Only)

Kano is login-only; there is no registration. Provision the seven demo accounts
from `server/` with `npm run demo:provision`. Credentials are written to the
gitignored `server/.demo-accounts.local.json` and are development-only. See
[docs/phase-4/demo-accounts.md](./docs/phase-4/demo-accounts.md).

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

- **Backend (`server/`):** Copy `server/.env.production.example` to your hosting environment, or build the multi-stage container via `server/Dockerfile`. Configure `NODE_ENV=production`, explicit `CORS_ORIGIN` values, and verify `GET /api/v1/health`.
- **Database (`database/`):** Apply migrations `202612030001` through `202612030022` sequentially via `npm run db:apply -- <migration.sql>`, disable public signup in Supabase Auth, and configure daily backups / PITR (see [docs/phase-12/database-migration-guide.md](./docs/phase-12/database-migration-guide.md) and [docs/phase-12/backup-and-recovery.md](./docs/phase-12/backup-and-recovery.md)).
- **Android Client (`client/`):** Configure `client/android/key.properties` and build a release APK with production `--dart-define` values (see [docs/phase-12/android-release-guide.md](./docs/phase-12/android-release-guide.md)).

