# Express Server Foundation

Phase 2 initializes the Node.js + Express.js TypeScript backend as a modular
monolith under `server/`.

## Package and scripts

- Package: `kano-lounge-server`, main entry `dist/server.js`
- Dependencies: `express`, `cors`, `helmet`, `dotenv`, `zod`, `@supabase/supabase-js`
- Dev dependencies: `typescript`, `tsx`, `@types/express`, `@types/cors`, `@types/node`
- `tsconfig.json`: ES2022 target, CommonJS modules, strict mode, `src/` to `dist/`, tests excluded from compilation

| Script | Command |
| --- | --- |
| `npm run dev` | `tsx watch src/server.ts` |
| `npm run build` | `tsc` |
| `npm start` | `node dist/server.js` |
| `npm run typecheck` | `tsc --noEmit` |
| `npm test` | `tsx --test tests/health.test.ts` |

## Directory layout

```text
server/
├── .env.example
├── package.json
├── tsconfig.json
├── src/
│   ├── app.ts
│   ├── server.ts
│   ├── config/
│   │   ├── env.ts
│   │   └── supabase.ts
│   ├── middleware/
│   │   ├── errorHandler.ts
│   │   ├── notFoundHandler.ts
│   │   ├── requestLogger.ts
│   │   └── validateRequest.ts
│   ├── modules/
│   │   └── health/
│   │       ├── health.controller.ts
│   │       └── health.routes.ts
│   ├── routes/
│   │   └── index.ts
│   └── utils/
│       └── appError.ts
└── tests/
    └── health.test.ts
```

## Environment validation

`src/config/env.ts` loads `.env` with `dotenv` and validates variables with a
Zod schema. Invalid configuration logs field errors and exits with status `1`.

| Variable | Rule |
| --- | --- |
| `NODE_ENV` | `development`, `test`, or `production`; default `development` |
| `PORT` | Positive integer; default `4000` |
| `CORS_ORIGIN` | String; default `*` (comma-separated list supported) |
| `SUPABASE_URL` | Optional URL or empty string |
| `SUPABASE_ANON_KEY` | Optional string; default `""` |
| `SUPABASE_SERVICE_ROLE_KEY` | Optional string; default `""` |
| `DATABASE_URL` | Optional string; default `""` |

`isSupabaseConfigured()` returns true only when `SUPABASE_URL` and
`SUPABASE_SERVICE_ROLE_KEY` are present and do not contain template
placeholders.

## Supabase admin client

`src/config/supabase.ts` exposes `getSupabaseAdminClient()`, a lazily created
service-role client with session persistence and token auto-refresh disabled.
If credentials are not configured it throws an `AppError` with status `503` and
code `SUPABASE_NOT_CONFIGURED`. The client is strictly backend-only.

## Application assembly

`createApp()` in `src/app.ts` builds the Express app with middleware in order:

1. `helmet()` security headers
2. `cors()` using `CORS_ORIGIN` (`*` or comma-separated origins), credentials enabled
3. `express.json({ limit: '1mb' })`
4. `requestLogger`
5. `/api/v1` router
6. `notFoundHandler`
7. `errorHandler`

`src/server.ts` listens on `env.PORT` and handles `SIGINT`/`SIGTERM` by closing
the HTTP server before exiting.

## Middleware and error utilities

- **`requestLogger`** — assigns or reuses `x-request-id` (from header or UUID),
  echoes it on the response, and logs method, URL, status, duration in ms, and
  request ID when the response finishes.
- **`notFoundHandler`** — forwards a structured `404 NOT_FOUND` `AppError` for
  unknown routes.
- **`errorHandler`** — renders a consistent JSON error envelope:
  - Zod errors: `400` with code `VALIDATION_ERROR` and flattened field details
  - `AppError`: its status, code, message, and optional details
  - Unknown errors: `500 INTERNAL_SERVER_ERROR`; message hidden in production
- **`validateRequest.ts`** — `validateBody`, `validateQuery`, and
  `validateParams` middleware factories that parse with a Zod schema and replace
  the request segment with parsed data or forward the error.
- **`appError.ts`** — `AppError` class (status, machine-readable code, message,
  optional details) and `asyncHandler` wrapper for async route handlers.

Error response shape:

```json
{
  "error": {
    "code": "NOT_FOUND",
    "message": "Route not found: GET /api/v1/non-existent"
  }
}
```

## Health endpoint

`GET /api/v1/health` returns `200`:

```json
{
  "status": "ok",
  "service": "kano-lounge-api",
  "environment": "development",
  "supabaseConfigured": false,
  "uptimeSeconds": 12,
  "timestamp": "2026-12-03T06:00:00.000Z"
}
```

## Tests

`tests/health.test.ts` starts the app on an ephemeral port and verifies:

1. `GET /api/v1/health` returns `200` with expected status, service, and timestamp fields.
2. Unknown routes return `404` with code `NOT_FOUND`.

## Related documents

- [Phase 4 authentication](../phase-4/authentication.md)
- [Phase 4 RBAC](../phase-4/rbac.md)
- [testing.md](testing.md)
