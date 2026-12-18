# Phase 7: Waiter Flutter Interface

## 1. Routes & Role Isolation

All Waiter screens sit under `/waiter` in `client/lib/core/router/app_router.dart`, guarded by `authControllerProvider` (`AppRole.waiter` only):

| Route | Screen | Purpose |
| --- | --- | --- |
| `/waiter` | `WaiterDashboardScreen` | Overview metrics, quick actions, and active recent orders |
| `/waiter/orders` | `WaiterOrdersScreen` | Active & history order tabs (`?view=active` / `?view=history`) + search |
| `/waiter/orders/new` | `CreateOrderScreen` | Table picker, central menu browser, category filter, search, cart & submit |
| `/waiter/orders/:id` | `OrderDetailScreen` | Live department/item progress, collection, serving, and open-order cancellation |
| `/waiter/menu` | `RoleMenuScreen` | Read-only active central menu view |

---

## 2. Screen Responsibilities

### Waiter Dashboard (`WaiterDashboardScreen`)
- **Overview Cards:** Displays **Active orders**, **Pending orders**, **Ready to collect**, and **Served orders**.
- **Quick Actions:** New order, Active orders, Order history, and View menu.
- **Recent Activity:** Lists up to 5 latest active orders via `OrderCard`, showing order number, table label, timestamp, item count, ETB total, and per-department status chips (`Bakery` / `Drinks`).
- **Live Updates:** Watches `orderRealtimeProvider` (subscribed to `orders`, `order_fulfillments`, `order_items` via Supabase Realtime).

### New Order (`CreateOrderScreen`)
- **Table Selection:** Text input with quick suggestions (`Table 1`–`Table 8` plus recently used table references).
- **Central Menu Browsing:** Loads active & available products (`menuProductsProvider`) and active categories (`menuCategoriesProvider`).
- **Category Filter & Search:** Horizontal `ChoiceChip` bar (`All` + active categories) and debounced search input.
- **Cart & Order Review:** Quantity steppers (`+` / `-`), bottom total bar (ETB), modal **Order summary** sheet with per-item notes (`Add note` / `Edit note`), remove action, and **Place order** button sending a client-generated `idempotencyKey`.

### Active Orders & History (`WaiterOrdersScreen`)
- Segmented switch between **Active** (`open`, `in_progress`, `ready`, `collected`) and **History** (`served`, `cancelled`).
- Search by order number or table reference with pull-to-refresh and Realtime invalidation.

### Order Details (`OrderDetailScreen`)
- Displays order header (order number, table, timestamp, item count, waiter name, ETB total, and `OrderStatusChip` including `Partially ready`).
- Groups line items under **Department progress** cards (`Bakery` and `Drinks`), showing cashier handler name, item quantity, unit/line ETB snapshots, and item notes.
- Context-aware actions:
  - **Mark collected** when `order.canCollect` is true (`status == ready` and all active departments are ready/issued).
  - **Mark served** when `order.canServe` is true (`status == collected`).
  - **Cancel order** (with optional reason) when `order.canCancel` is true (`status == open` and all fulfillments are `pending`).
