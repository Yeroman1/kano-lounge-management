# Phase 2 Testing and Verification

Phase 2 ships smoke tests that confirm both project foundations build and run.

## Server

```bash
cd server
npm install
npm run typecheck
npm test
```

Coverage in `server/tests/health.test.ts`:

- `GET /api/v1/health` returns `200` with `status`, `service`, and `timestamp`.
- Unknown routes return structured `404` responses with code `NOT_FOUND`.

The tests start the Express app on an ephemeral port and close it after each
case, so no running Supabase instance or environment credentials are required.

## Client

```bash
cd client
flutter pub get
flutter analyze
flutter test
```

Coverage in `client/test/widget_test.dart`:

- `KanoApp` renders the startup screen, including the app name and subtitle.

## Manual quick checks

```bash
# From server/
npm run dev
curl http://localhost:4000/api/v1/health

# From client/
flutter run --dart-define=API_BASE_URL=http://localhost:4000/api/v1
```

## Related documents

- [server-foundation.md](server-foundation.md)
- [client-foundation.md](client-foundation.md)
