# Flutter Client Foundation

Phase 2 initializes the Flutter application under `client/` with a Riverpod app
shell, GoRouter navigation, a Material 3 theme, environment handling, a Supabase
bootstrap, and a lightweight HTTP client. Business screens are added in later
phases.

## Project metadata and dependencies

- Package: `kano_lounge_client`, version `1.0.0+1`, Dart SDK `^3.12.2`
- Runtime dependencies: `flutter_riverpod`, `go_router`, `http`, `supabase_flutter`, `cupertino_icons`
- Dev dependencies: `flutter_test`, `flutter_lints` (v6)
- Lints: `package:flutter_lints/flutter.yaml`
- Platform runners: Android, iOS, web, Linux, macOS, Windows
- Assets directory placeholder: `client/assets/.gitkeep`

## Environment configuration

`client/.env.example` lists client-safe values only:

- `API_BASE_URL` (default `http://localhost:4000/api/v1`)
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`

`SUPABASE_SERVICE_ROLE_KEY` must never appear in the client.

Values are supplied at compile time via `--dart-define` and read by
`EnvConfig` in `lib/core/config/env_config.dart`. `EnvConfig.isSupabaseConfigured`
is true only when the URL and anon key are non-empty and do not contain template
placeholders.

## App shell

- **`lib/main.dart`** — ensures bindings are initialized; if Supabase is
  configured, calls `Supabase.initialize(url, publishableKey)` with the
  compile-time values; then runs `ProviderScope(child: KanoApp())`.
- **`lib/app/app.dart`** — `KanoApp` (`ConsumerWidget`) builds
  `MaterialApp.router` with the app title, fixed light theme, hidden debug
  banner, and the router from `appRouterProvider`.
- **`lib/core/router/app_router.dart`** — `GoRouter` with initial location `/`
  and a single named route `startup` rendering `StartupScreen`.
- **`lib/app/startup_screen.dart`** — Phase 2 placeholder screen showing the app
  name/subtitle and the configured API base URL and Supabase client status.
- **`lib/core/theme/app_theme.dart`** — Material 3 light theme seeded from a
  warm espresso/bakery palette, green secondary, light surface, flat cards with
  outline borders, and rounded filled inputs.

## Core utilities

| File | Purpose |
| --- | --- |
| `lib/core/config/env_config.dart` | Compile-time env values and `isSupabaseConfigured` |
| `lib/core/config/supabase_client_provider.dart` | `supabaseClientProvider` returning the initialized client or `null` when unconfigured |
| `lib/core/constants/app_constants.dart` | App name, subtitle, and 15-second API timeout |
| `lib/core/errors/app_exception.dart` | `AppException` with message, code, optional status code |
| `lib/core/network/api_client.dart` | `ApiClient` and `apiClientProvider` |

`ApiClient` sends `GET` requests to `$baseUrl$path` with JSON headers and an
optional bearer token, applies the API timeout, decodes JSON objects, and throws
`AppException` from the server's `error` payload for non-2xx responses. The
provider disposes the underlying HTTP client when the provider is disposed.

## Feature-first layering

`lib/features/README.md` defines the structure for later feature modules:

```text
features/<feature_name>/
├── data/          # API calls, DTOs, repository implementations
├── domain/        # Pure models, enums, repository interfaces
├── application/   # Riverpod providers / notifiers / state controllers
└── presentation/  # Screens and widgets
```

## Test

`test/widget_test.dart` pumps `ProviderScope(child: KanoApp())` and verifies the
foundation screen renders the app name and subtitle.

## Related documents

- [server-foundation.md](server-foundation.md)
- [Phase 4 authentication](../phase-4/authentication.md)
- [testing.md](testing.md)
