# Phase 11 - Data Accuracy Notes

This document records how each reported figure is derived and the known
boundaries of Phase 11 reporting.

## Timezone and date ranges

- Reporting days, weeks, months, and presets are computed in
  `Africa/Addis_Ababa` (UTC+3, no daylight saving), then converted to half-open
  UTC instants `[from, to)` before querying timestamp columns.
- This avoids off-by-one-day errors at midnight EAT and ensures the same range
  is used for API responses and exports.
- A custom range may span at most 366 inclusive calendar days.

## Sales vs ordered value vs payments

- **Sales (issued value):** sum of `fulfillment_issue_items.line_total` for
  fulfillment issues created in the selected range, mirrored by ledger
  `debit_issuance` entries. This is the figure labelled "Total sales" in sales
  reports and the admin dashboard.
- **Ordered value:** sum of `orders.total_amount` excluding cancelled orders;
  reported separately in the orders report.
- **Issued value on orders:** issued fulfillment item value per order.
- **Payments received:** ledger credits with entry type `credit_settlement`.
  No workflow currently writes settlement entries, so this figure is 0 in
  practice unless such entries exist in data. It is clearly labelled.
- **Outstanding waiter debt:** current all-time waiter account balances
  (overall/bakery/drinks) and is never clipped to the selected date range.

## Order definitions

- Completed = status `served`.
- Fulfilled = status `collected` or `served`.
- Pending = `open`, `in_progress`, or `ready`.
- Cancelled orders are reported separately and excluded from ordered value.
- Completion rate = `served / (total − cancelled)`, expressed as a 0–1 ratio in
  API payloads and formatted as a percentage in Flutter.

## Product reporting

- All menu products are included, including products with zero sales in the
  selected range.
- Product/category names on report rows are the latest issue snapshots in range;
  current catalog names are returned separately so renames are visible.
- Product performance is based on issued quantity/value, not order basket adds.

## Production reporting

- Aggregated actual quantity, wastage, net finished quantity (actual − wastage),
  ingredient usage, product output, and availability include **completed**
  batches only.
- Planned quantity covers non-cancelled batches (draft, in progress, completed).
- Quantities belong to specific products/units and are not summed across
  different products or units in the UI. Summary totals only sum quantities for
  the same unit context as defined by the SQL functions.

## Inventory reporting

- Inventory levels are a current snapshot; date filters are not applicable and
  are omitted by the client and rejected by the strict schema.
- Low stock = threshold > 0 and quantity on hand ≤ threshold (includes zero).
  Out of stock = quantity on hand = 0.
- Ingredient valuation uses weighted-average cost where available, otherwise
  latest receipt cost. Finished products are not valued.
- Movement quantity deltas are signed; cost fields are blank when no cost was
  recorded. Reversals appear as compensating `reversal` movements and never edit
  the original row.

## Waiter ledger reporting

- Ledger entries are immutable; waiter transaction reporting is a filtered view
  of those rows, not a recomputed balance run.
- Waiter outstanding balances are account-current values, while period debits,
  credits, and entry counts are range-filtered. The UI labels the scope column
  explicitly.

## Activity reporting

- Activity comes from backend audit logs. Coverage is limited to actions that
  currently write audit entries (for example inventory receipts/movements,
  production, ledger entries, order lifecycle events, and employee/menu
  administration where audited). Actions without audit writes will not appear.

## Verification safeguards

- `server/scripts/verify-phase11.ts` creates a future-dated fixture in a
  rolling-back transaction, validates all ten report RPCs, cross-checks totals
  and filters, checks pagination/search/date boundaries, and asserts invalid
  query handling.
- Server unit tests cover schema/date validation, service role enforcement and
  orchestration, route permissions/headers, and CSV/PDF export rendering.
- Flutter tests cover model parsing, query serialization, Addis formatting, view
  adapters, dashboard/overview rendering, report filters/pagination, export
  saving, disabled reporting error states, and admin report navigation.
