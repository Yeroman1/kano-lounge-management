# Cashier Workflows

## Bakery cashier

1. Open the Bakery Cashier Dashboard.
2. Review the queue, table, waiter, notes, and item quantities.
3. Select **Start preparing** for a pending fulfillment.
4. Select **Mark all ready** when the whole bakery fulfillment is ready.
5. Select **Issue items**, confirm the quantities, and submit.
6. The server records the issue, deducts finished product stock, and posts the
   waiter ledger debit.
7. The queue, stock, and transactions tabs refresh automatically.

Bakery issuance requires `track_finished_stock = true` on every issued product.
Products without finished-stock tracking cannot be issued until their stock
policy changes.

## Drinks cashier

1. Open the Drinks Cashier Dashboard.
2. For each drink, select **Start** when preparation begins.
3. Select **Mark ready** when that drink is ready.
4. Repeat for each drink item.
5. When all active drinks are ready, select **Issue ready items**.
6. The server consumes recipe ingredients once, records the issue, and posts the
   waiter ledger debit.
7. Partial quantities are supported; outstanding quantities remain visible.

## Issuance dialog

- The outstanding quantity is prefilled for each active item.
- Issued quantity must be positive and cannot exceed the outstanding quantity.
- Re-entering or retrying the same dialog uses the same idempotency key.
- A successful replay does not duplicate issue rows, stock movements, or ledger
  debits.

## Stock tab

- Bakery displays finished products with `track_finished_stock = true`.
- Drinks displays active ingredients scoped to `drinks` or `shared`.
- Low-stock rows are highlighted when quantity is at or below the configured
  threshold.

## Transactions tab

The transactions tab lists immutable issuance events for the cashier's
department, including order number, time, issuing cashier, total amount, and
issued item lines.

## Waiter visibility

The waiter order detail displays:

- Department status.
- Each item status.
- Issued quantity when issuance has started.
- Outstanding quantity for partial issuance.
- Realtime updates while the detail screen is open.
