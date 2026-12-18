# Stock, Issuance, and Ledger

## Issuance transaction

`issue_department_fulfillment` runs as one database transaction:

1. Validates the cashier, order, fulfillment, idempotency key, and items.
2. Locks the order and fulfillment.
3. Returns the original issue when the idempotency key was already used.
4. Requires the fulfillment to be `ready`.
5. Validates item ownership, quantities, and snapshot prices.
6. Creates the immutable `fulfillment_issues` header.
7. Creates immutable `fulfillment_issue_items` lines.
8. Deducts bakery finished stock when applicable.
9. Updates `order_items.issued_quantity` and item status.
10. Derives fulfillment status (`ready` for partial, `issued` for complete).
11. Posts one waiter ledger debit when the total is greater than zero.
12. Writes an audit log entry.
13. Returns the issue summary.

Any failure rolls back the whole operation.

## Bakery stock

Bakery products must have `track_finished_stock = true`. Each issued quantity
writes a `sale_issue` movement against `product_stock`, with:

- `reference_type = 'fulfillment_issue'`
- `reference_id = fulfillment_issues.id`
- `recorded_by = cashier user id`

Insufficient finished stock aborts the issuance.

## Drinks ingredients

Drinks consume recipe ingredients, not finished product stock. Consumption is
triggered when the drinks fulfillment becomes ready, either through item-level
readiness or grouped Phase 7 advancement.

For each ingredient requirement:

- `quantity = SUM(active recipe item quantity * order item quantity)`
- Ingredient stock is locked and validated.
- One `ingredient_consume` movement is written with
  `reference_type = 'order_fulfillment'` and the fulfillment id.
- The helper returns early if consumption already exists.

Cancelled items are excluded from consumption. Drinks without an active recipe
consume nothing.

## Ledger

Each issuance event creates one `debit_issuance` entry:

- Waiter: the order's waiter.
- Department: issuing department.
- Amount: sum of issued line totals.
- Currency: ETB.
- Links: order, fulfillment, and issue id.
- Unique issue linkage prevents duplicate debits.

Settlement, payment collection, refunds, and reversal entries are outside Phase
8. See the Phase 8 README for the documented open questions.

## Idempotency

Two layers protect issuance:

- `(fulfillment_id, idempotency_key)` unique constraint.
- Advisory transaction lock keyed by fulfillment and idempotency key.

Replaying a request returns the existing issue and `idempotent: true`. It does
not create new issue lines, stock movements, or ledger entries.

## Audit trail

Phase 8 writes:

- `fulfillment.issued`
- `drinks.item_status_changed`
- `drinks.ingredients_consumed`
- Express-level `order.item_status_changed`
- Existing `order.fulfillment_status_changed`

Item status audit metadata includes the order, fulfillment, product name, item
status, and derived fulfillment status.
