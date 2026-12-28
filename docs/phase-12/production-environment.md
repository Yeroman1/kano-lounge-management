# Phase 12: Production Environment Configuration

## 1. Backend Variables (`server/.env.production.example`)

| Variable | Required | Description |
| --- | --- | --- |
| `NODE_ENV` | Yes | Must be `production` |
| `PORT` | Yes | HTTP port (default `4000`) |
| `CORS_ORIGIN` | Yes | Comma-separated allowed origins (avoid `*` in production) |
| `SUPABASE_URL` | Yes | Supabase project URL (`https://<ref>.supabase.co`) |
| `SUPABASE_ANON_KEY` | Yes | Supabase public anon key |
| `SUPABASE_SERVICE_ROLE_KEY` | Yes | Secret server-only key; **never** ship to Flutter |
| `DATABASE_URL` | For migrations/CLI | PostgreSQL connection string for `db:apply` |
| `PRODUCT_IMAGE_BUCKET` | Optional | Storage bucket name (default `product-images`) |
| `PRODUCT_IMAGE_MAX_BYTES` | Optional | Upload size cap in bytes (default `5242880`) |

## 2. Flutter Client Variables (`client/.env.production.example`)

Passed at compile time via `--dart-define` or `--dart-define-from-file`:

| Variable | Description |
| --- | --- |
| `API_BASE_URL` | HTTPS URL of the deployed Express API (`/api/v1`) |
| `SUPABASE_URL` | Supabase project URL |
| `SUPABASE_ANON_KEY` | Supabase public anon key only |

Never pass `SUPABASE_SERVICE_ROLE_KEY` or `DATABASE_URL` to Flutter builds.
