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

---

## Documentation & Workflow

- **Phase 1 Architecture & Design:** [docs/phase-1/](./docs/phase-1/)
- **Phase 2 Project Foundation:** [docs/phase-2/](./docs/phase-2/)
- **Phase 3 Database & Menu Data Flow:** [docs/phase-3/](./docs/phase-3/)
- **Git Branching & Contribution Guide:** [CONTRIBUTING.md](./CONTRIBUTING.md)

