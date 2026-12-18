# Realtime and Access Control

## Access control

| Operation | Bakery cashier | Drinks cashier | Admin | Waiter |
| --- | --- | --- | --- | --- |
| Read own department queue | Yes | Yes | Read-only with department | No |
| Read own department stock | Yes | Yes | Read-only with department | No |
| Read own department transactions | Yes | Yes | Read-only with department | No |
| Advance fulfillment | Own department | Own department | No | No |
| Advance drink item | No | Yes | No | No |
| Issue fulfillment | Own department | Own department | No | No |
| Read waiter order | No | No | Yes | Own orders |

The Express service derives the cashier department from the trusted role. Query
parameters cannot widen a cashier's access. Admin reads fail with
`DEPARTMENT_REQUIRED` when no department is supplied.

## Database privileges

Phase 8 RPCs are `SECURITY DEFINER` and granted to `service_role` only:

- `issue_department_fulfillment`
- `update_department_item_status`
- `consume_drinks_ingredients`
- `advance_department_fulfillment`

`anon` and `authenticated` cannot execute them directly. Flutter calls Express,
which validates the JWT and active profile before invoking the database.

## RLS

Migration 0015 exposes department queue, stock, and issue history through the
server-side service role. Direct authenticated mutation of Phase 8 tables is
not required. Existing immutable triggers protect issue headers, issue lines,
and stock movements from updates and deletes.

## Realtime

The Flutter cashier layer subscribes to:

- `orders`
- `order_fulfillments`
- `order_items`
- `fulfillment_issues`
- `fulfillment_issue_items`
- `ingredient_stock`
- `product_stock`
- `stock_movements`

Any change invalidates:

- Department queue providers.
- Department stock provider.
- Department transaction providers.

The waiter order detail continues to use the Phase 7 realtime provider for
orders, fulfillments, and items.

## Realtime safety

Realtime is a refresh signal only. The server and database remain authoritative.
A missed realtime event is recovered by refresh or by the next provider read.
