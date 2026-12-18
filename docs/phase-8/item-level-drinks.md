# Item-Level Drinks Preparation

## Why item-level statuses

Drinks are prepared independently. A group-level status forces every drink to
move together, so one ready drink cannot be shown as ready while another is
still pending. Phase 8 therefore allows each drinks item to move through:

```text
pending -> preparing -> ready
```

Backward transitions are rejected. `issued` and `cancelled` items cannot be
prepared again.

## Database flow

`update_department_item_status` performs the following in one transaction:

1. Locks the order, drinks fulfillment, and item.
2. Validates that the actor is an active `drinks_cashier`.
3. Validates the order and fulfillment are still editable.
4. Validates the item belongs to the drinks fulfillment.
5. Applies the allowed item transition.
6. Recalculates the fulfillment status from active item statuses.
7. Consumes ingredients once if the derived status becomes `ready`.
8. Updates `handled_by`.
9. Writes an audit log entry.
10. Returns the updated order.

The order status trigger then recalculates the parent order.

## Ingredient consumption

The helper `consume_drinks_ingredients`:

- Sums active recipe quantities multiplied by item quantities.
- Ignores cancelled items.
- Locks each ingredient stock row.
- Refuses the update when stock is insufficient.
- Writes one `ingredient_consume` movement per ingredient.
- Reuses `order_fulfillment` as the reference type and the fulfillment id as the
  reference id.
- Returns early when consumption movements already exist.

Consumption occurs when the **last active drinks item becomes ready**. This
matches the existing Phase 7 department-ready semantics and prevents partial
preparation from consuming ingredients early.

## Bakery compatibility

Bakery remains grouped:

- `advance_department_fulfillment` continues to move bakery items with the
  fulfillment.
- The item synchronization trigger still mirrors bakery statuses.
- Cancellation always cascades to item statuses.

## Grouped drinks compatibility

`advance_department_fulfillment` still supports drinks for Phase 7 callers:

- `pending -> preparing` moves pending items to preparing.
- `pending/preparing -> ready` moves active items to ready and consumes
  ingredients.
- Individual ready items are never regressed.

## Partial issuance

When part of an item is issued:

- `issued_quantity` increases.
- The item stays `ready` until fully issued.
- The UI shows issued and outstanding quantities.
- The fulfillment remains `ready` until every active item is fully issued.
