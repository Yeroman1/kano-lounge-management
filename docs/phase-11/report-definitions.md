# Phase 11 - Report Definitions

All monetary values are in ETB. Date-filtered reports use Addis Ababa
(`Africa/Addis_Ababa`, UTC+3) calendar days, converted to `[from, to)` UTC
instants. Paginated reports default to `page=1`, `pageSize=20` (maximum 100).

## Sales (`sales`)

- **Source:** fulfillment issues and issue items; ledger `debit_issuance` ties
  to the same issued value.
- **Definition:** sales is **issued value** (`fulfillment_issue_items.line_total`
  for issues created in range). It is not ordered order value.
- **Summary:** total sales, bakery sales, drinks sales, total quantity issued,
  issue count, line count.
- **Breakdowns:** time series buckets by `day` (default), `week`, or `month`;
  department; category; top products (up to 20 rows by issued sales).
- **Filters:** date range, `granularity` (`day|week|month`), `department`
  (`bakery|drinks`), `categoryId`, `productId`, `waiterId`, `employeeId`,
  `search`, `sort`.
- **Notes:** quantities are base stock units and are not summed across products
  in the UI beyond the report's explicit total quantity issued.

## Orders (`orders`)

- **Source:** orders, waiter profiles, fulfillment issues.
- **Statuses:** completed = `served`; fulfilled = `collected` or `served`;
  pending = `open`, `in_progress`, or `ready`; `cancelled` is reported
  separately.
- **Definitions:** completion rate = served orders / (total orders − cancelled
  orders). Ordered value excludes cancelled orders. Issued value reflects issued
  fulfillment items.
- **Outputs:** status distribution, department breakdown, waiter breakdown,
  paginated recent orders with fulfillment summaries.
- **Filters:** date range, `status`, `department`, `waiterId`, `employeeId`,
  `search` (order number/waiter/table), `page`, `pageSize`.

## Products (`products`)

- **Source:** menu products (including zero-sales products) joined with issue
  item snapshots in range.
- **Definitions:** rows include product/category names captured at latest issue
  in range plus current catalog names, active/available flags, sold quantity,
  issued sales, issue/order counts, and last issued timestamp.
- **Outputs:** catalog-wide summary, category breakdown, paginated product rows.
- **Filters:** date range, `sort` (`sales_desc` default, `sales_asc`,
  `quantity_desc`, `quantity_asc`), `includeInactive`, `department`,
  `categoryId`, `productId`, `search`, `page`, `pageSize`.

## Waiters (`waiters`)

- **Source:** waiter ledger accounts and ledger entries.
- **Definitions:** outstanding balances (overall, bakery, drinks) are current
  all-time values and are not limited to the selected date range. Period debits,
  credits, entry counts, and payments received are filtered by range.
- **Payments received:** only ledger credits with entry type
  `credit_settlement`; no settlement-writing workflow exists yet.
- **Outputs:** waiter counts, outstanding totals by department, period totals,
  paginated waiter rows including scope-specific outstanding balance.
- **Filters:** date range, `department`, `waiterId`, `search`, `includeInactive`,
  `page`, `pageSize`.

## Waiter transactions (`waiter-transactions`)

- **Source:** immutable `waiter_ledger_entries` with waiter and recorder names.
- **Outputs:** total entries, debits, credits, net change, payments received,
  paginated ledger rows.
- **Filters:** date range, `waiterId`, `department`, `entryType`
  (`debit_issuance`, `credit_settlement`, `adjustment_debit`,
  `adjustment_credit`, `reversal`), `employeeId`, `search`, `page`, `pageSize`.

## Inventory levels (`inventory-levels`)

- **Source:** current ingredients and finished-product stock.
- **Nature:** current snapshot; date filters do not apply and must not be sent.
- **Definitions:** low stock = threshold > 0 and quantity on hand ≤ threshold;
  out of stock = quantity on hand = 0. Ingredient valuation uses weighted-average
  cost when present, otherwise latest receipt cost; finished products are not
  valued.
- **Outputs:** item counts, low/out/in-stock counts, total ingredient valuation,
  ingredients-without-cost count, paginated rows with status, cost, cost source,
  and valuation.
- **Filters:** `department`, `itemType` (`ingredient|product`), `stockStatus`
  (`all|low|out`), `categoryId`, `search`, `page`, `pageSize`.

## Inventory movements (`inventory-movements`)

- **Source:** `stock_movements` for ingredients and finished products.
- **Definitions:** movement quantities are signed deltas (positive increases
  stock, negative decreases stock). Cost fields are blank when the source
  movement has no cost.
- **Outputs:** total movements, total cost, movements-without-cost count, by-type
  breakdown, by-item top-50 breakdown, paginated movement rows.
- **Filters:** date range, `department`, `itemType`, `movementType`
  (`purchase_in`, `production_in`, `ingredient_consume`, `sale_issue`,
  `wastage`, `adjustment`, `reversal`), `ingredientId`, `productId`,
  `employeeId`, `search`, `page`, `pageSize`.

## Inventory receipts (`inventory-receipts`)

- **Source:** stock receipts linked to ingredients and recording employees.
- **Outputs:** receipt count, total cost, receipts-without-cost count, distinct
  ingredients, partial deliveries, paginated receipt rows.
- **Filters:** date range, `department`, `ingredientId`, `employeeId`, `search`,
  `page`, `pageSize`.

## Production (`production`)

- **Source:** production batches, batch ingredients, and finished-product stock.
- **Definitions:** actual quantity, wastage, net finished quantity (actual −
  wastage), ingredient usage, product output, and availability refer to
  completed batches only where aggregated. Planned quantity excludes cancelled
  batches. Quantities are not summed across different products or units.
- **Outputs:** batch status counts, planned/actual/wastage/net totals, product
  output breakdown, ingredient usage breakdown, current finished availability,
  paginated batch rows.
- **Filters:** date range, `status` (`draft|in_progress|completed|cancelled`),
  `productId`, `bakerId`, `employeeId`, `search`, `page`, `pageSize`.

## Activity (`activity`)

- **Source:** audit logs with actor names and roles.
- **Outputs:** total events, distinct actors, top actions, top actors, paginated
  activity rows with metadata.
- **Filters:** date range, `actorId`, `action`, `entityType`, `search`, `page`,
  `pageSize`.
- **Limitation:** coverage is limited to actions that currently write backend
  audit entries.

## Overview (`overview`)

Combines a single-range view of sales (daily series), orders (status, recent 5),
waiters (top 5), inventory levels (all + low/out attention), production
(completed outputs and availability), and activity (latest 8). It accepts only
date-range parameters.
