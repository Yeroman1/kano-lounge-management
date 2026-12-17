# Phase 2: Project Foundation

Phase 2 establishes the runnable skeleton for the Kano Lounge Management System:
the Supabase/database pipeline, the Express.js TypeScript server, and the
Flutter client shell. It intentionally contains no business logic; domains are
added in Phase 3+.

## Documents

| Document | Contents |
| --- | --- |
| [database-foundation.md](database-foundation.md) | Supabase CLI config, env placeholders, credential separation, migration workflow, gitignore |
| [server-foundation.md](server-foundation.md) | Express layout, env validation, middleware, error contract, health endpoint, scripts |
| [client-foundation.md](client-foundation.md) | Flutter app shell, routing, theme, env config, Supabase bootstrap, API client, feature layering |
| [testing.md](testing.md) | Commands and Phase 2 test coverage for server and client |

## Source branches and commits

Phase 2 was merged into `develop` in three foundation branches:

| Branch | Merge commit | Contents |
| --- | --- | --- |
| `feature/supabase-foundation` | `03934ef` | `database/` Supabase config, env example, setup guide, root `.gitignore` |
| `feature/server-foundation` | `4c3b25f` | `server/` TypeScript Express package, config, middleware, health module, tests |
| `feature/client-foundation` | `8c8d3ce` | `client/` Flutter project, app shell, core utilities, platform runners, widget test |

The root `README.md` quick-start guide was added afterwards in `597641a`.

## Scope boundaries

- **Included:** Supabase CLI configuration and migration directories, environment
  templates, credential separation rules, root `.gitignore`, Express server
  foundation (config validation, logging, error handling, validation middleware,
  health check), Flutter foundation (Riverpod shell, GoRouter, Material 3 theme,
  environment config, Supabase bootstrap, HTTP client), platform runners, and
  smoke tests for both server and client.
- **Excluded:** business tables, RLS policies, seed/demo data (Phase 3),
  authentication and employee management (Phase 4+), all domain modules
  (menu, orders, production, inventory, ledger, reporting).
- **Note:** The docs describe the Phase 2 baseline as merged. Files such as
  `client/lib/app/startup_screen.dart` and `server/src/app.ts` were extended by
  later phases; see the phase-specific docs for their current state.

## Verification

```bash
# From server/
npm install
npm run typecheck
npm test

# From client/
flutter pub get
flutter analyze
flutter test
```

## Related documents

- [Phase 1 architecture and design](../phase-1/)
- [database/README.md](../../database/README.md) - Supabase setup and migration commands
- [Phase 3 database and menu data flow](../phase-3/)
