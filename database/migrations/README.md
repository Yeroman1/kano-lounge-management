# Migration Location Notice

Supabase CLI configuration (`database/supabase/config.toml`) was established in Phase 2 and resolves migrations from **`database/supabase/migrations/`**.

To preserve the Phase 2 Supabase CLI layout without duplicating SQL files, all ordered Phase 3 SQL migrations are stored in:

- `database/supabase/migrations/`

See [../README.md](../README.md) for commands to apply migrations locally or to a linked Supabase project.
