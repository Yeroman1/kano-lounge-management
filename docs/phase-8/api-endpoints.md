# Phase 8 API Endpoints

Base path: `/api/v1/orders`. All routes require an active Supabase JWT and an
active `public.users` profile.

## Summary

| Method | Path | Roles | Description |
| --- | --- | --- | --- |
| `GET` | `/department/queue` | `bakery_cashier`, `drinks_cashier`, `admin` | Read a department queue. |
| `GET` | `/department/stock` | `bakery_cashier`, `drinks_cashier`, `admin` | Read department stock. |
| `GET` | `/department/transactions` | `bakery_cashier`, `drinks_cashier`, `admin` | Read issuance history. |
| `PATCH` | `/:id/fulfillments/:department` | `bakery_cashier`, `drinks_cashier` | Advance a department to `preparing` or `ready`. |
| `PATCH` | `/:id/fulfillments/:department/items/:itemId` | `drinks_cashier` | Advance one drink item. |
| `POST` | `/:id/fulfillments/:department/issues` | `bakery_cashier`, `drinks_cashier` | Issue ready items. |
| `GET` | `/:id/fulfillments/:department` | `bakery_cashier`, `drinks_cashier`, `admin` | Read one department task. |

Cashiers use their role-owned department. Administrators must pass
`department=bakery|drinks` on queue, stock, and transaction reads.

## Queue

```http
GET /api/v1/orders/department/queue?department=drinks&status=ready&page=1&pageSize=20
```

Query:

- `department`: optional for cashiers, required for admins.
- `status`: `pending`, `preparing`, `ready`, or `issued`.
- `page`: default `1`.
- `pageSize`: default `20`, maximum `50`.

Response:

```json
{
  "tasks": [
    {
      "order": {
        "id": "uuid",
        "orderNumber": "ORD-000123",
        "waiterId": "uuid",
        "waiterName": "Waiter One",
        "tableReference": "Table 4",
        "notes": null,
        "status": "in_progress",
        "totalAmount": 55,
        "currency": "ETB",
        "createdAt": "2026-12-15T10:00:00.000Z",
        "updatedAt": "2026-12-15T10:05:00.000Z"
      },
      "fulfillment": {
        "id": "uuid",
        "department": "drinks",
        "status": "ready",
        "handledById": "uuid",
        "handledByName": "Drinks Cashier",
        "issuedAt": null,
        "createdAt": "2026-12-15T10:00:00.000Z",
        "updatedAt": "2026-12-15T10:05:00.000Z",
        "items": [
          {
            "id": "uuid",
            "fulfillmentId": "uuid",
            "productId": "uuid",
            "productName": "Mango Juice",
            "categoryName": "Juices",
            "department": "drinks",
            "unitOfMeasure": "glass",
            "unitPrice": 25,
            "quantity": 1,
            "issuedQuantity": 0,
            "lineTotal": 25,
            "imageUrl": "https://.../juice.jpg",
            "status": "ready",
            "note": null,
            "createdAt": "2026-12-15T10:00:00.000Z",
            "updatedAt": "2026-12-15T10:05:00.000Z"
          }
        ]
      }
    }
  ],
  "pagination": {
    "page": 1,
    "pageSize": 20,
    "total": 1,
    "totalPages": 1
  }
}
```

## Fulfillment status

```http
PATCH /api/v1/orders/:id/fulfillments/bakery
```

```json
{ "status": "preparing" }
```

- Accepts `preparing` or `ready`.
- Bakery `pending -> ready` is allowed.
- Drinks status changes are item-driven but grouped Phase 7 calls remain
  supported.
- Returns `{ "task": { ... } }`.

## Item status

```http
PATCH /api/v1/orders/:id/fulfillments/drinks/items/:itemId
```

```json
{ "status": "preparing" }
```

- Drinks only.
- Accepts `preparing` or `ready`.
- Allowed transitions are `pending -> preparing` and `preparing -> ready`.
- Returns `{ "task": { ... } }`.

## Issuance

```http
POST /api/v1/orders/:id/fulfillments/drinks/issues
```

```json
{
  "idempotencyKey": "issue-m9abc123-9f2e",
  "items": [
    { "orderItemId": "uuid", "quantity": 1 },
    { "orderItemId": "uuid", "quantity": 2 }
  ]
}
```

Response:

```json
{
  "issueId": "uuid",
  "orderId": "uuid",
  "fulfillmentId": "uuid",
  "department": "drinks",
  "totalAmount": 55,
  "currency": "ETB",
  "fulfillmentStatus": "issued",
  "idempotent": false,
  "task": { "...": "..." }
}
```

- Fulfillment must be `ready`.
- Quantities must be positive and cannot exceed outstanding quantities.
- Replaying the same key returns `idempotent: true` without duplicate rows.
- Bakery issuance deducts finished stock.
- Drinks issuance does not deduct finished product stock.
- Both departments post one waiter ledger debit per issue.

## Stock

```http
GET /api/v1/orders/department/stock?department=bakery
```

Response: `{ "stock": [ ... ] }`.

Bakery rows contain tracked finished products. Drinks rows contain active
drinks or shared ingredients.

## Transactions

```http
GET /api/v1/orders/department/transactions?department=drinks&page=1&pageSize=20
```

Response: `{ "transactions": [ ... ], "pagination": { ... } }`.

## Errors

- `400 VALIDATION_ERROR`: invalid body, params, or query.
- `400 DEPARTMENT_REQUIRED`: administrator omitted `department`.
- `403 FORBIDDEN`: wrong role or wrong department.
- `404 FULFILLMENT_NOT_FOUND` / `ORDER_NOT_FOUND`: missing or unauthorized row.
- `409`/`422`-style RPC business failures are surfaced with safe messages for
  invalid transitions, insufficient stock, issued/cancelled orders, or quantity
  conflicts.
