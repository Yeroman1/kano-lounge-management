# Phase 11 - Admin Dashboard & Reports

Phase 11 replaces the admin placeholder dashboard with an operational overview
and adds an admin-only reporting module backed by dedicated PostgreSQL report
functions, paginated APIs, and CSV/PDF exports.

## Delivered

- Migration `database/supabase/migrations/202612030022_phase11_reporting.sql`:
  reporting indexes, 10 `SECURITY DEFINER` report functions, and service-role
  grants (no direct `authenticated` execution).
- Server `reports` module (mounted at `/api/v1/reports`):
  - Admin-only overview endpoint combining sales, orders, waiters, inventory,
    production, and activity.
  - Ten report endpoints with filters, search, sorting, and pagination.
  - CSV and PDF export endpoint with a 5,000-row export cap.
- Flutter reporting feature:
  - Typed report models, query serialization, label formatters, and view
    adapters.
  - `ReportsHubScreen` and `ReportDetailScreen` with date presets, custom
    ranges, report-specific filters, search, pagination, charts, and CSV/PDF
    downloads.
  - Real `AdminDashboardScreen` with preset switch (`Today`, `This week`,
    `This month`), KPI cards, sales chart, breakdowns, inventory/waiter/production
    panels, recent orders, recent activity, and preserved quick actions.
  - Admin routes `/admin/reports` and `/admin/reports/:report`.
- Backend unit tests (`reports.schemas`, `reports.service`, `reports.routes`,
  `reports.exports`), live database verification (`npm run phase11:verify`), and
  Flutter model/widget tests.
- Documentation in `docs/phase-11/`.

## Core reporting rules

1. **Sales means issued value.** Sales is `fulfillment_issue_items.line_total`
   (ledger `debit_issuance`) for issues created in the selected range. Ordered
   order value, payments received, and waiter outstanding debt are reported
   separately and labelled explicitly.
2. **Addis Ababa reporting dates.** Day/week/month boundaries use
   `Africa/Addis_Ababa` (UTC+3, no DST); the backend converts them to half-open
   UTC instants `[from, to)`.
3. **Range contract.** `from`/`to` are strict `YYYY-MM-DD` and must be supplied
   together. Supplying both a range and `preset` is rejected. With neither, the
   default preset is `this_month`. Custom spans are capped at 366 inclusive
   days.
4. **Inventory levels are a snapshot.** The inventory levels report ignores
   date ranges; its clients must not send date parameters.
5. **Completed production only for totals.** Production actual, wastage, net
   finished, ingredient usage, and product output include completed batches
   only; cancelled batches are excluded from planned quantity.
6. **Admin only.** Every report, the overview, and exports require the `admin`
   role at both router and service layers; report RPCs are executable only by
   `service_role`.
7. **Exports.** CSV is UTF-8 with BOM and RFC 4180 quoting; PDF is generated
   with `pdfkit`. Both respect the active filters and are capped at 5,000 rows.
8. **No invented money workflows.** Payment received is limited to existing
   `credit_settlement` ledger credits. No settlement-writing workflow is added.

## API routes

All routes are under `/api/v1/reports` and require a Supabase access token for
an active admin profile.

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/overview` | Dashboard overview |
| GET | `/sales` | Issued sales summary, trend, department/category/product breakdowns |
| GET | `/orders` | Order status summary, breakdowns, paginated order rows |
| GET | `/products` | Product performance across the catalog |
| GET | `/waiters` | Waiter outstanding balances and period activity |
| GET | `/waiters/transactions` | Paginated waiter ledger transactions |
| GET | `/inventory/levels` | Current ingredient/product stock snapshot |
| GET | `/inventory/movements` | Stock movement history and aggregates |
| GET | `/inventory/receipts` | Ingredient receipt history |
| GET | `/production` | Batch production summary, outputs, usage, availability |
| GET | `/activity` | Audited activity events |
| GET | `/:report/export?format=csv\|pdf` | Report export download |

## Flutter routes

| Route | Screen |
| --- | --- |
| `/admin` | Admin dashboard (overview) |
| `/admin/reports` | Reporting hub (all 10 reports) |
| `/admin/reports/:report` | Report detail, filters, charts, table, exports |

`:report` accepts `sales`, `orders`, `products`, `waiters`,
`waiter-transactions`, `inventory-levels`, `inventory-movements`,
`inventory-receipts`, `production`, or `activity`. Unknown keys fall back to the
hub.

The admin dashboard is reached from the admin home route; reports are reachable
from the dashboard app-bar chart icon and the `Reports` quick action.

## Verification

```bash
# From server/
npm run typecheck
npm run test:unit
npm run phase11:verify

# From client/
flutter analyze
flutter test
```

`phase11:verify` requires migrations `0022` applied and `DATABASE_URL`
configured in `server/.env`. It validates grants, all ten RPCs with a
rolling-back fixture, filters, search, pagination, date boundaries, and invalid
input handling.

## Related documents

- [admin-dashboard.md](./admin-dashboard.md)
- [reporting-architecture.md](./reporting-architecture.md)
- [report-definitions.md](./report-definitions.md)
- [reporting-api.md](./reporting-api.md)
- [report-exporting.md](./report-exporting.md)
- [report-permissions.md](./report-permissions.md)
- [data-accuracy.md](./data-accuracy.md)
- [open-questions.md](./open-questions.md)
