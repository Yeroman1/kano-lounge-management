# Database and Supabase Foundation

Phase 2 prepares the migration pipeline and environment documentation. No
business tables, RLS policies, or seed/demo data are created in this phase.

## Files

| Path | Purpose |
| --- | --- |
| `database/supabase/config.toml` | Supabase CLI project configuration |
| `database/supabase/migrations/.gitkeep` | Ordered migration directory (populated in Phase 3) |
| `database/supabase/seed/.gitkeep` | Seed directory (populated in Phase 3+) |
| `database/.env.example` | Placeholder credentials for CLI/database tooling |
| `database/README.md` | Setup guide for cloud and local Supabase, credential rules, migration workflow |
| `.gitignore` (root) | Ignores Flutter, Node, Supabase, and env files |

## Supabase CLI configuration

`database/supabase/config.toml` defines:

| Section | Setting |
| --- | --- |
| Project | `project_id = "kano-lounge-management"` |
| API | Enabled on port `54321`, schemas `public` and `graphql_public`, search path `public, extensions`, `max_rows = 1000` |
| Database | Postgres `15`, port `5432`, shadow port `54320` |
| Studio | Enabled on port `54323` |
| Auth | Enabled, `site_url = "http://localhost:3000"`, `enable_signup = false` |

Signup is disabled because Kano is a login-only system; employee accounts are
provisioned by administrators rather than self-registration.

## Environment template

`database/.env.example` lists placeholders only:

- `SUPABASE_PROJECT_REF`
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `SUPABASE_SERVICE_ROLE_KEY`
- `SUPABASE_DB_URL`

Real values are never committed. Each application directory has its own
template: `server/.env.example` and `client/.env.example`.

## Credential separation

| Environment | Allowed keys | Purpose |
| --- | --- | --- |
| `client/` (Flutter) | `SUPABASE_URL`, `SUPABASE_ANON_KEY` | Supabase Auth login and RLS-scoped Realtime reads |
| `server/` (Express) | `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, `DATABASE_URL` | Verified JWT inspection, privileged user management, ACID PostgreSQL transactions |

`SUPABASE_SERVICE_ROLE_KEY` and `DATABASE_URL` must never be bundled into the
Flutter client or committed to Git.

## Migration workflow

All schema changes are captured as ordered, version-controlled SQL files in
`database/supabase/migrations/`:

```bash
# From database/
supabase migration new <descriptive_migration_name>
supabase db reset

# Push to a linked remote project
supabase link --project-ref <your-project-ref>
supabase db push
```

## Local vs cloud setup

- **Cloud development project (recommended to start):** create a Supabase
  project, copy the project URL, anon key, service role key, and Postgres
  connection string, then populate `server/.env` and `client/.env`.
- **Local stack:** run `supabase start` and `supabase status` from `database/`,
  then copy the printed URL, keys, and DB URL into the application env files.

## Related documents

- [database/README.md](../../database/README.md)
- [server-foundation.md](server-foundation.md)
- [Phase 3 database schema](../phase-3/database-schema.md)
