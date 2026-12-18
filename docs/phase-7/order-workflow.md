# Phase 7: Customer Order Workflow

## End-to-End Order Creation & Service Flow

```mermaid
sequenceDiagram
    actor Waiter
    participant Flutter as Flutter Waiter UI
    participant Express as Express Orders API
    participant PG as Supabase PostgreSQL
    participant RT as Supabase Realtime

    Waiter->>Flutter: Select table, browse central menu, add Bakery + Drinks
    Waiter->>Flutter: Review cart & tap Place order (with idempotencyKey)
    Flutter->>Express: POST /api/v1/orders (Bearer JWT)
    Express->>PG: Validate active/available products & authoritative ETB prices
    Express->>PG: RPC create_customer_order(...) [Transaction]
    PG->>PG: Advisory lock on (waiter_id, idempotency_key)
    PG->>PG: Insert 1 orders row + order_fulfillments + snapshot order_items
    PG-->>Express: created_order_id, was_created
    Express->>PG: Write audit_logs (if was_created = true)
    Express-->>Flutter: 201 Created (or 200 on replay) + OrderDto
    PG-->>RT: Broadcast INSERT on orders, order_fulfillments, order_items
    RT-->>Flutter: Refresh Waiter & Cashier queues
```

---

## Step-by-Step Responsibilities

1. **Menu Browsing (`Waiter`):** Queries `GET /api/v1/menu/products?isActive=true&isAvailable=true` and `GET /api/v1/menu/categories`.
2. **Order Submission (`Waiter` → `Express` → `PostgreSQL`):**
   - Express checks `requireRole('waiter')`, validates payload via `createOrderSchema` (no duplicate `productId` lines, positive quantities up to 3 decimals, `idempotencyKey`), and looks up authoritative product/category rows.
   - `create_customer_order` inserts `orders`, splits distinct departments (`bakery`, `drinks`) into `order_fulfillments`, inserts snapshot `order_items`, and computes `orders.total_amount`.
3. **Department Preparation (`Bakery Cashier` & `Drinks Cashier`):**
   - Each cashier polls/subscribes to `GET /api/v1/orders/department/queue` and transitions their department task via `PATCH /api/v1/orders/:id/fulfillments/:department` (`pending` → `preparing` → `ready`).
4. **Collection & Serving (`Waiter`):**
   - Once all active departments reach `ready` (or `issued`), the parent order becomes `ready`.
   - Waiter records collection via `POST /api/v1/orders/:id/collect` (`ready` → `collected`).
   - Waiter confirms delivery to the table via `POST /api/v1/orders/:id/serve` (`collected` → `served`).
5. **Cancellation (`Waiter`):**
   - Only untouched `open` orders (where every department fulfillment is still `pending`) can be cancelled via `POST /api/v1/orders/:id/cancel`.
