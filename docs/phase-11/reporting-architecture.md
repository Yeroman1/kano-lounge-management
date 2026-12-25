# Phase 11 - Reporting Architecture

## Database layer

`database/supabase/migrations/202612030022_phase11_reporting.sql` adds:

- Supporting indexes for reporting predicates (orders by created date/status,
  ledger entries by created date, stock movements by created date/type,
  production batches by produced/completed date, audit logs by created date,
  fulfillment issues by created date).
- Ten `SECURITY DEFINER` SQL functions that aggregate and paginate report data:
  `report_sales`, `report_orders`, `report_products`, `report_waiters`,
  `report_waiter_transactions`, `report_inventory_levels`,
  `report_inventory_movements`, `report_inventory_receipts`,
  `report_production`, and `report_activity`.
- `REVOKE ALL` from `public`/`authenticated`/`anon` and `GRANT EXECUTE` only to
  `service_role`.

All functions accept the resolved UTC range (or no range for inventory levels),
the report-specific filters, and paging. Each returns a single JSON payload
containing `meta`, `summary`, aggregates/breakdowns where relevant, `rows`, and
(for paginated reports) `pagination`.

## Server layer

Module: `server/src/modules/reports/`

| File | Responsibility |
| --- | --- |
| `reporting.dates.ts` | Preset resolution and Addis Ababa day/week/month boundaries |
| `reporting.schemas.ts` | Strict Zod query schemas, export format schema, report keys |
| `reporting.types.ts` | Shared report response/summary/pagination types |
| `reporting.format.ts` | Response formatting helpers for report payloads |
| `reporting.exports.ts` | CSV (UTF-8 BOM + RFC 4180) and PDFKit renderers |
| `reporting.exporters.ts` | Maps each report payload into export metadata, summary, columns, rows, notes |
| `reporting.service.ts` | Role enforcement, RPC invocation, overview orchestration, export loading/capping |
| `reporting.controller.ts` | Express handlers and response/header writing |
| `reporting.routes.ts` | Router wiring: `authenticate` → `requireRole('admin')` → handlers |

Key behaviour:

- The router is mounted at `/reports` in `server/src/routes/index.ts`.
- Export requests pass through `reportExportLimiter` (60 requests per 15
  minutes) before the controller.
- `SupabaseReportingService.overview` calls the report RPCs in parallel with
  fixed page sizes: sales (day), orders (5), waiters (5), inventory levels
  (all + low attention), production (5), activity (8).
- Export loading forces `page=1` and `pageSize=5000`; when more rows match, the
  document is marked truncated.
- The service itself calls `assertAdmin` so admin-only access holds even when
  controllers are bypassed in tests.

Error mapping:

- Zod validation failures → existing `400 VALIDATION_ERROR` envelope.
- Non-admin actor → `403 FORBIDDEN`.
- Upstream RPC validation error (`22023`) → `400 VALIDATION_ERROR`.
- Other RPC/database failures → `502 REPORT_GENERATION_FAILED` (controller
  error handler).
- Unknown report key on `/reports/:report/export` → validation/not-found envelope.

## Flutter layer

Module: `client/lib/features/reports/`

| Path | Responsibility |
| --- | --- |
| `domain/report_models.dart` | `ReportKey`, `ReportPreset`, `ReportQuery`, all typed report models, `OverviewReport` |
| `domain/report_repository.dart` | `ReportRepository` interface, `ReportDownload`, `ReportFileSaver` interface |
| `domain/report_labels.dart` | Label formatters for statuses, types, roles, sorts |
| `data/supabase_report_repository.dart` | HTTP implementation using `SupabaseApi` |
| `data/disabled_report_repository.dart` | Unconfigured fallback throwing `REPORTING_NOT_CONFIGURED` |
| `application/report_providers.dart` | Repository, overview, report-view, and file-saver providers |
| `presentation/report_view.dart` | Normalizes each typed report into metrics, chart, breakdowns, columns, rows, notes |
| `presentation/reports_hub_screen.dart` | Report directory |
| `presentation/report_detail_screen.dart` | Filters, pagination, export, and report rendering |
| `presentation/widgets/` | State cards, bar chart (`fl_chart`), metric/table/pagination/notes widgets |

Networking:

- `ApiClient.getBytes` performs a binary GET, parses `Content-Disposition`
  filename and `X-Report-*` headers, and decodes JSON error envelopes on
  non-2xx responses.
- `SupabaseApi.getBytes` reuses the token-refresh retry wrapper
  (`_withToken<T>`).
- Downloads are saved via `file_saver` behind the injectable
  `ReportFileSaver` provider so widget tests can use a fake saver.

Core utilities used by reporting: `client/lib/core/utils/formatters.dart`
(EAT date/time formatting, ETB money, quantities, percentages, compact
currency).

## Request flow

1. Admin opens `/admin` or `/admin/reports/:report`.
2. Riverpod providers call `ReportRepository` with a `ReportQuery`.
3. `SupabaseReportRepository` builds `/reports/...` paths with query parameters
   and calls `SupabaseApi` (Bearer token attached, retried after refresh).
4. Express verifies the Supabase session, requires the admin role, validates the
   query, invokes the service.
5. Service calls the Supabase RPC through the service-role admin client and
   returns JSON.
6. Flutter parses the typed model, converts it with the view adapter, and renders
   metrics, charts, tables, and pagination.
7. Export uses the same filters against `/reports/:report/export`, receives
   bytes, and saves them through `ReportFileSaver`.
