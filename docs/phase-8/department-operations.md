# Department Operations

## Data model

Phase 8 reuses the Phase 7 order model:

- `orders` is the customer-facing order owned by a waiter.
- `order_fulfillments` has one row per department for an order.
- `order_items` stores product snapshots and the item status.
- `fulfillment_issues` records each issuance event.
- `fulfillment_issue_items` stores immutable issue lines.
- `waiter_ledger_entries` receives one debit per issuance event.
- `stock_movements` records stock changes with the issue or fulfillment as the
  reference.

No duplicate catalog, order, or inventory table is introduced.

## Department lifecycle

Bakery:

```text
pending -> preparing -> ready -> issued
```

Drinks:

```text
pending -> preparing -> ready -> issued
```

For drinks, item statuses drive the fulfillment status:

- all active items `ready` or `issued` -> fulfillment `ready`
- any active item `preparing`, `ready`, or `issued` -> fulfillment `preparing`
- otherwise -> fulfillment `pending`

Once every active item is issued, the fulfillment becomes `issued`. Partial
drinks issuance keeps the fulfillment at `ready`.

## Order status aggregation

The Phase 7 order trigger remains the source of truth. A department that is
`ready` or `issued` counts as ready. The parent order moves through `open`,
`in_progress`, `ready`, `collected`, `served`, or `cancelled`.

Cancellation cascades to all fulfillment and item statuses. No item can be
prepared or issued after cancellation.

## Department isolation

The Express API derives the cashier department from the authenticated role:

- `bakery_cashier` -> `bakery`
- `drinks_cashier` -> `drinks`

Cashiers cannot override this with query parameters. Administrators may read
department queue, stock, and transactions but must provide `department`. They
cannot update statuses or issue items.

## Database guarantees

Migration 0014 provides:

- `order_items.issued_quantity` with `0 <= issued_quantity <= quantity`.
- Immutable issue headers and lines.
- Idempotency on `(fulfillment_id, idempotency_key)`.
- Unique stock movement references for fulfillment issuance and ingredient
  consumption.
- Transactional stock and ledger posting.

Migration 0016 adds:

- `idx_order_items_fulfillment_status` for derived status queries.
- A shared idempotent `consume_drinks_ingredients` helper.
- `update_department_item_status` for drinks item transitions.
- Updated item synchronization that keeps bakery grouped while allowing drinks
  item-level preparation.

Migration 0017 repairs environments where an early 0014 draft left
`order_items.issued_quantity` nullable without a default. It backfills nulls and
restores the default, `NOT NULL`, and check constraint.
