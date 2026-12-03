# Database & Supabase Foundation (`database/`)

This directory holds the Supabase configuration and database migration workflow for the **Kano Lounge Management System**.

> **Phase 2 Scope:** No Phase 3 business tables, RLS policies, or seed/demo data are created yet. This directory prepares the migration pipeline and environment documentation.

---

## Directory Layout

```text
database/
├── .env.example
├── README.md
└── supabase/
    ├── config.toml
    ├── migrations/
    │   └── .gitkeep
    └── seed/
        └── .gitkeep
```

---

## Credential Separation

| Environment | Allowed Keys | Purpose |
| --- | --- | --- |
| `client/` (Flutter) | `SUPABASE_URL`, `SUPABASE_ANON_KEY` | Supabase Auth login & RLS-scoped Realtime reads |
| `server/` (Express) | `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, `DATABASE_URL` | Verified JWT inspection, privileged user management, ACID PostgreSQL transactions |

**Never** bundle `SUPABASE_SERVICE_ROLE_KEY` or `DATABASE_URL` into the Flutter client or commit `.env` files to Git.

---

## Connecting a Local Development Environment to Supabase

### Option A: Cloud Supabase Development Project (Recommended to start)
1. Create a development project in the Supabase Dashboard.
2. Copy **Project URL**, **anon public key**, **service_role key**, and **Postgres connection string** from **Project Settings → API / Database**.
3. Populate `server/.env` from `server/.env.example` and `client/.env` from `client/.env.example`.

### Option B: Local Supabase Stack (Supabase CLI + Docker)
1. Install the Supabase CLI (`npm install -g supabase` or Scoop/Homebrew).
2. From `database/`, run:
   ```bash
   supabase start
   supabase status
   ```
3. Copy the local `API URL`, `anon key`, `service_role key`, and `DB URL` printed by `supabase status` into `server/.env` and `client/.env`.

---

## Migration Workflow (Phase 3+)

All schema changes must be captured as ordered, version-controlled SQL migration files inside `database/supabase/migrations/`:

```bash
# From database/
supabase migration new <descriptive_migration_name>

# Apply pending migrations to local Supabase
supabase db reset

# Push migrations to a linked remote Supabase project
supabase link --project-ref <your-project-ref>
supabase db push
```

