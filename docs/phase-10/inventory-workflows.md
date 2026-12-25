# Phase 10 Inventory Workflows

## Stock receiving

1. Admin opens **Inventory dashboard -> Stock receiving** (or an ingredient's
   purchase action).
2. Select ingredient, enter quantity, optional converted unit, supplier, total
   cost ETB, delivery reference, partial-delivery flag, and notes.
3. The client generates an idempotency key once when the dialog opens.
4. The server calls `record_stock_receiving`; stock increases, a receipt row and
   movement row are written, and low-stock alerts resolve if appropriate.
5. Replaying the same request returns the existing receipt and does not add
   stock again. Reusing the key for another ingredient/operation returns
   `409 IDEMPOTENCY_CONFLICT`.

## Adjustments and wastage

- **Adjustment (set):** set stock to a non-negative new quantity with a required
  reason.
- **Adjustment (delta):** add or remove a non-zero quantity with a required
  reason.
- **Wastage:** delta mode only, positive quantity, required reason, movement
  type `wastage`.
- Both ingredient and finished-product screens support these operations; the
  dedicated ledger shows the resulting movement. Costs are not reconstructed
  for non-admin users.

## Movement ledger and reversals

- The unified ledger combines ingredient and finished-product movements and can
  filter by item type, item, and movement type.
- Reversible movements are `purchase_in`, `wastage`, and `adjustment`.
- Admin reversal requires a reason and idempotency key. It creates a
  compensating `reversal` movement linked by `relatedMovementId`; original rows
  remain immutable.
- Reversal does not rewrite historical weighted-average cost. See
  `open-questions.md`.

## Low-stock alerts

- Alert condition: threshold > 0 and quantity on hand <= threshold for an active
  item.
- One active alert is deduplicated per item; it resolves when stock rises above
  threshold.
- Admin sees all alerts; baker sees bakery/shared ingredients and products;
  bakery cashier sees product alerts; drinks cashier sees drinks/shared
  ingredients. Alerts are accessible from the admin dashboard, baker dashboard,
  and cashier Stock tab.

## Valuation

- Ingredient valuation uses weighted-average unit cost when available, else
  latest receipt cost; otherwise the item is reported with missing cost.
- Total value = quantity on hand * chosen unit cost, rounded to two decimals.
- Finished-product valuation is intentionally excluded in Phase 10.

## Categories

- Admin creates/updates/activates/deactivates categories scoped to bakery,
  drinks, or shared.
- Ingredients can optionally be assigned to a compatible category; category
  filters are available in ingredient management.
- Deactivating a category does not delete historical ingredients.
