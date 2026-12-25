# Phase 11 - Admin Dashboard

The admin home route `/admin` now renders a live operational dashboard backed by
`GET /api/v1/reports/overview`. It is available only to authenticated admin
users; other roles keep their existing role dashboards.

## Layout

- **App bar:** `Admin Dashboard`, plus actions for Reports, Inventory dashboard,
  Waiter accounts, refresh profile, and sign out.
- **Period selector:** choice chips for `Today`, `This week`, and `This month`
  (default `This month`) using the Addis Ababa reporting calendar.
- **Quick actions:** `Manage employees`, `Reports`, `Inventory`,
  `Manage ingredients`, `Manage recipes`, `Bakery finished stock`,
  `Manage menu`, `Waiter accounts`, and `Reload data`. The existing employee,
  menu, recipe, inventory, and bakery stock paths are unchanged.
- **Report metadata:** resolved date range, timezone, and generated timestamp.
- **KPI cards:** issued sales, orders, completed orders, pending orders,
  outstanding waiter debt, low-stock items, out-of-stock items, and completed
  production batches.
- **Sales trend chart:** issued sales value by bucket from the overview series.
- **Orders by status:** status counts and ordered value.
- **Inventory needing attention:** low/out-of-stock items with on-hand quantity
  and status; links to low-stock alerts.
- **Waiter outstanding balances:** top waiters by outstanding balance with a
  link to waiter accounts.
- **Completed production output:** per-product batches, actual, wastage, and net
  finished quantities.
- **Recent orders:** latest orders with status, waiter, timestamp, and ordered
  value; links to the orders report.
- **Recent activity:** latest audit events with actor, role, action, entity, and
  timestamp; links to the activity report.

## States and refresh

- **Loading:** centered progress indicator with `Loading dashboard…`.
- **Error:** `Unable to load dashboard` card with the API error message and a
  `Try again` button. When Supabase is unconfigured (or reporting is disabled),
  the dashboard settles into this state rather than spinning indefinitely; quick
  actions remain usable.
- **Refresh:** pull-to-refresh, the app-bar refresh icon, `Reload data`, and
  switching the period chip invalidate and refetch the overview.
- **Empty data:** sections show friendly empty messages (for example no
  low-stock items, no orders, no activity).

## Behavioural notes

- Sales on the dashboard means issued sales value, not ordered order value.
- Waiter outstanding balances are current all-time balances; period debits and
  payments are not substituted for them.
- No payment/settlement controls are shown because no settlement-writing
  workflow exists yet.
- The dashboard never computes financial figures client-side; it renders values
  returned by the overview API.
