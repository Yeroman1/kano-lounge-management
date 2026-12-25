# Phase 11 - Reporting API

Base URL: `/api/v1/reports`

All endpoints require:

```http
Authorization: Bearer <supabase-access-token>
```

and an active employee profile with role `admin`. Non-admin or missing sessions
receive the standard auth error envelope (`401`/`403`).

## Date range contract

- `from` and `to` are strict `YYYY-MM-DD` dates.
- Supply **both** `from` and `to`, or neither.
- Supplying a range together with `preset` is rejected (`400 VALIDATION_ERROR`).
- Supplying only one of `from`/`to` is rejected.
- `preset` values: `today`, `yesterday`, `this_week`, `this_month`,
  `previous_month`.
- When neither range nor preset is supplied, the default is `this_month`.
- Custom spans greater than 366 inclusive calendar days are rejected.
- All boundaries are **Africa/Addis_Ababa** (UTC+3, no DST). The resolved range
  is half-open UTC `[from, to)`; responses include
  `meta.range = { timezone, preset, fromDate, toDate, from, to }`.
- The inventory levels endpoint is a snapshot and must **not** receive `from`,
  `to`, or `preset` (strict schema rejects them).

## List endpoints

| Endpoint | Report key | Paging | Key filters |
| --- | --- | --- | --- |
| `GET /overview` | `overview` | No | date range only |
| `GET /sales` | `sales` | No | date, `granularity`, `department`, `categoryId`, `productId`, `waiterId`, `employeeId`, `sort`, `search` |
| `GET /orders` | `orders` | Yes | date, `status`, `department`, `waiterId`, `employeeId`, `search`, `sort` |
| `GET /products` | `products` | Yes | date, `department`, `categoryId`, `productId`, `sort`, `includeInactive`, `search` |
| `GET /waiters` | `waiters` | Yes | date, `department`, `waiterId`, `includeInactive`, `search` |
| `GET /waiters/transactions` | `waiter-transactions` | Yes | date, `waiterId`, `department`, `entryType`, `employeeId`, `search` |
| `GET /inventory/levels` | `inventory-levels` | Yes | no date; `department`, `itemType`, `stockStatus`, `categoryId`, `search` |
| `GET /inventory/movements` | `inventory-movements` | Yes | date, `department`, `itemType`, `movementType`, `ingredientId`, `productId`, `employeeId`, `search` |
| `GET /inventory/receipts` | `inventory-receipts` | Yes | date, `department`, `ingredientId`, `employeeId`, `search` |
| `GET /production` | `production` | Yes | date, `status`, `productId`, `bakerId`, `employeeId`, `search` |
| `GET /activity` | `activity` | Yes | date, `actorId`, `action`, `entityType`, `search` |

Paging parameters: `page` (integer ≥ 1, default 1), `pageSize` (integer 1–100,
default 20). Queries use `.strict()` validation, so unknown parameters are
rejected with `400 VALIDATION_ERROR`.

## Response shape

Paginated report:

```json
{
  "meta": {
    "report": "sales",
    "generatedAt": "2026-12-20T10:00:00.000Z",
    "currency": "ETB",
    "timezone": "Africa/Addis_Ababa",
    "range": {
      "timezone": "Africa/Addis_Ababa",
      "preset": "this_month",
      "fromDate": "2026-12-01",
      "toDate": "2026-12-20",
      "from": "2026-11-30T21:00:00.000Z",
      "to": "2026-12-20T21:00:00.000Z"
    }
  },
  "summary": {},
  "rows": [],
  "pagination": { "page": 1, "pageSize": 20, "total": 25, "totalPages": 2 }
}
```

Each report also includes its own aggregates/breakdowns (for example `series`,
`departments`, `categories`, `products`, `statusDistribution`, `byType`,
`items`, `actions`, `actors`, `availability`). See
[report-definitions.md](./report-definitions.md).

## Export endpoint

```http
GET /reports/:report/export?format=csv|pdf&<same filters as list endpoint>
```

- `:report` is one of the ten report keys (`waiter-transactions`,
  `inventory-levels`, `inventory-movements`, `inventory-receipts`, etc.).
- `format` defaults to `csv`; any other value is rejected.
- Paging parameters are not accepted.
- Inventory levels exports omit date parameters.

Response headers:

- `Content-Type`: `text/csv; charset=utf-8` or `application/pdf`
- `Content-Disposition: attachment; filename="<filename>"`
- `Cache-Control: no-store`
- `X-Report-Format: csv|pdf`
- `X-Report-Row-Count: <exported rows>`
- `X-Report-Truncated: true|false`

Filenames follow `kano-lounge-${report}-${fromDate}_to_${toDate}.${format}`
(for example `kano-lounge-sales-2026-12-01_to_2026-12-20.csv`). Inventory levels
uses a snapshot filename `kano-lounge-inventory-levels-${snapshotDate}.${format}`.

The export endpoint is rate-limited (`reportExportLimiter`: 60 requests per 15
minutes per client) and capped at 5,000 exported rows; larger result sets set
`X-Report-Truncated: true` and include a truncation note in CSV/PDF.

## Error codes

| Status | Code | Cause |
| --- | --- | --- |
| 400 | `VALIDATION_ERROR` | Invalid filters, strict-schema violation, bad date range, unknown export report/format |
| 401 | `UNAUTHENTICATED` | Missing/invalid bearer token |
| 403 | `FORBIDDEN` | Authenticated non-admin profile |
| 429 | `RATE_LIMITED` | Export limiter exceeded |
| 502 | `REPORT_GENERATION_FAILED` | Upstream report RPC/database failure |
