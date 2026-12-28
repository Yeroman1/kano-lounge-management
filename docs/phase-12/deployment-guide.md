# Phase 12: Deployment Guide — Kano Lounge Management System

## 1. Prerequisites

- Live Supabase project (PostgreSQL + Auth + Storage).
- Node.js 20+ hosting target for the Express API (Docker-ready via `server/Dockerfile`, or Node process host such as Render, Railway, Fly.io, or Cloud Run).
- Flutter SDK (for building the Android APK).

## 2. Step 1 — Database & Storage Setup (Supabase)

1. Apply all migrations `202612030001` through `202612030022` in order (see `database-migration-guide.md`).
2. Ensure the `product-images` storage bucket exists:
   ```powershell
   cd server
   npm run storage:ensure
   ```
3. In the Supabase Dashboard, disable public email signups (**Authentication -> Providers -> Email -> Disable Signup**).
4. Do **not** run `npm run demo:provision` against production. Provision real staff accounts with:
   ```powershell
   cd server
   npm run employee:provision -- --email staff@kano.example --name "Staff Name" --role admin
   ```

## 3. Step 2 — Backend Deployment (Express API)

### Option A: Docker Container

```powershell
cd server
docker build -t kano-lounge-api:latest .
docker run -d --name kano-lounge-api -p 4000:4000 --env-file .env.production kano-lounge-api:latest
```

### Option B: Direct Node.js Host

```powershell
cd server
npm ci
npm run build
npm start
```

Configure all variables from `server/.env.production.example` in your host's secret manager, then verify:

```powershell
curl https://api.your-domain.example.com/api/v1/health
```

Expected response: `200 OK` with `"status": "ok"` and `"supabaseConfigured": true`.

## 4. Step 3 — Flutter Android Release Build

See `android-release-guide.md` for keystore creation and `flutter build apk --release` with production `--dart-define` values.

## 5. Deployment Status Note

Production hosting credentials were not supplied in this workspace; therefore, no external backend deployment or public store publishing was executed. Production container/environment templates and release build verification were completed locally.
