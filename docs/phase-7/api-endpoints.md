# Phase 7: Express.js Order Management API Endpoints

Base path: `/api/v1/orders` (all routes require `authenticate` middleware with active Supabase JWT and active `public.users` profile).

---

## Endpoints Summary

| Method | Path | Allowed Roles | Description |
| --- | --- | --- | --- |
| `GET` | `/api/v1/orders` | `waiter`, `admin` | List orders (`view=active \| history`, optional `status`, `search`, pagination). Waiters are scoped to `waiter_id = actor.userId`. |
| `POST` | `/api/v1/orders` | `waiter` | Create a customer order with server-validated products, ETB price snapshots, department splitting, and `idempotencyKey`. |
| `GET` | `/api/v1/orders/:id` | `waiter`, `admin` | Retrieve order details, fulfillments, and items (`404 ORDER_NOT_FOUND` if another waiter requests it). |
| `POST` | `/api/v1/orders/:id/collect` | `waiter` | Transition order from `ready` to `collected` once all active departments are ready/issued. |
| `POST` | `/api/v1/orders/:id/serve` | `waiter` | Transition order from `collected` to `served`. |
| `POST` | `/api/v1/orders/:id/cancel` | `waiter` | Cancel an untouched `open` order (`reason` optional, max 500 chars) when all fulfillments are `pending`. |
| `GET` | `/api/v1/orders/department/queue` | `bakery_cashier`, `drinks_cashier` | Read department-isolated fulfillment queue (`status=pending \| preparing \| ready`, pagination). |
| `PATCH` | `/api/v1/orders/:id/fulfillments/:department` | `bakery_cashier`, `drinks_cashier` | Advance own department (`bakery` or `drinks`) to `preparing` or `ready`. |

*(Waiters browse active menu products and categories via the existing Phase 5 endpoints: `GET /api/v1/menu/products?isActive=true&isAvailable=true` and `GET /api/v1/menu/categories`.)*

---

## Request / Response Contracts

### `POST /api/v1/orders`
Request body (`createOrderSchema`, `.strict()`):
```json
{
  "idempotencyKey": "order-m9abc123-9f2e",
  "tableReference": "Table 03",
  "notes": "Serve together if possible",
  "items": [
    { "productId": "<uuid>", "quantity": 2, "itemNote": "Fresh slice" },
    { "productId": "<uuid>", "quantity": 1 }
  ]
}
```
- **Responses:**
  - `201 Created`: `{ "order": { ...OrderDto } }` on first creation (writes `audit_logs` `order.created`).
  - `200 OK`: `{ "order": { ...OrderDto } }` on idempotent replay (`was_created = false`).
  - `400 VALIDATION_ERROR`: Invalid UUID, duplicate `productId` in `items`, non-positive quantity, or short `idempotencyKey`.
  - `409 ORDER_PRODUCT_UNAVAILABLE`: Any selected product or category is missing, inactive, or unavailable.

### `PATCH /api/v1/orders/:id/fulfillments/:department`
Request body (`updateFulfillmentSchema`, `.strict()`):
```json
{
  "status": "preparing"
}
```
- `status` accepts `'preparing'` or `'ready'` only (`'issued'` is rejected with `400 VALIDATION_ERROR` until Phase 8).
- Returns `403 FORBIDDEN` if a `bakery_cashier` targets `drinks` (or vice versa).
- Returns `200 OK` with `{ "task": { ...DepartmentQueueTaskDto } }` and records `order.fulfillment_status_changed` in `audit_logs`.
