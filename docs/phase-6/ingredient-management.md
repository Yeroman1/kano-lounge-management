# Phase 6: Ingredient Management

## 1. Purpose

Ingredients are the raw materials consumed by bakery production. Each ingredient
has one department scope, one unit of measure, a low-stock threshold, and a
single stock balance. Ingredient stock is separate from finished bakery stock:
ingredients are consumed by batches, while finished products are what the bakery
counter sells in a later phase.

## 2. Model

| Field | Notes |
| --- | --- |
| `name` | Required, trimmed, unique. Maximum 150 characters. |
| `departmentScope` | `bakery`, `drinks`, or `shared`. |
| `unitOfMeasure` | Free-text unit such as `kg`, `g`, `l`, or `unit`. Maximum 32 characters. |
| `lowStockThreshold` | Non-negative quantity, at most 3 decimal places. `0` disables the warning. |
| `isActive` | Inactive ingredients cannot be used in new recipe versions or batches. |
| `quantityOnHand` | Read-only balance derived from `ingredient_stock`. |
| `isLowStock` | `quantityOnHand <= lowStockThreshold` when the threshold is positive. |

Stock is created automatically with each new ingredient, so reads never fail
before the first purchase.

## 3. Stock Movements

Ingredient balances change only through audited operations:

| Movement type | Trigger | Effect |
| --- | --- | --- |
| `purchase_in` | Admin records a purchase | Add quantity |
| `adjustment` | Admin sets an absolute balance | Set balance |
| `ingredient_consume` | Batch completion | Subtract each consumption |

Every movement stores:

- `product_id` or `ingredient_id` (exactly one).
- `quantity_delta` and resulting `balance_after`.
- `reference_type` / `reference_id` where applicable.
- Reason, recording employee, and timestamp.

`stock_movements` is append-only. There is no endpoint that edits or deletes a
movement.

## 4. Purchases and Adjustments

### Purchase

```json
{ "quantity": 25.5, "reason": "Weekly delivery" }
```

- Quantity must be positive with at most 3 decimal places.
- Reason is optional.
- The transaction increments stock and writes `purchase_in`.

### Adjustment

```json
{ "newQuantity": 18.75, "reason": "Physical stock count" }
```

- `newQuantity` is the resulting balance, not a delta.
- The reason is required.
- The transaction sets the balance and writes `adjustment` with the difference
  as `quantity_delta`.

Adjustments are the only way to correct a count after wastage, spillage, or a
miscount because Phase 6 has no ingredient wastage endpoint.

## 5. Permissions

| Capability | Admin | Baker | Others |
| --- | --- | --- | --- |
| List/read ingredients and movements | Yes | Yes, bakery/shared only | No |
| Create/update/deactivate ingredients | Yes | No | No |
| Record purchases | Yes | No | No |
| Adjust ingredient stock | Yes | No | No |

Enforcement exists in two layers:

- The API requires the admin role for writes and allows admin/baker reads.
- RLS limits authenticated reads to admin, or to a baker whose ingredient scope
  is `bakery` or `shared`.

The Baker UI is read-only: no add, purchase, adjust, or edit controls are
rendered.

## 6. Low-Stock Warnings

An ingredient is low when `lowStockThreshold > 0` and
`quantityOnHand <= lowStockThreshold`. The Baker dashboard lists active low-stock
ingredients with their unit and threshold. Low-stock data is loaded alongside the
production overview, so a refresh updates both.

The API supports `GET /ingredients?lowStock=true&isActive=true` for the same
filter.

## 7. API and UI

### API

| Method | Path | Role |
| --- | --- | --- |
| `GET` | `/ingredients` | Admin, Baker |
| `GET` | `/ingredients/:id` | Admin, Baker |
| `GET` | `/ingredients/:id/movements` | Admin, Baker |
| `POST` | `/ingredients` | Admin |
| `PATCH` | `/ingredients/:id` | Admin |
| `PATCH` | `/ingredients/:id/status` | Admin |
| `POST` | `/ingredients/:id/purchases` | Admin |
| `POST` | `/ingredients/:id/adjustments` | Admin |

List filters: `search`, `scope`, `isActive`, `lowStock`.

### UI

- Admin: `/admin/ingredients` - create, edit, activate/deactivate, purchase,
  adjust, and view recent movements.
- Baker: `/baker/ingredients` - read-only stock list and movement history.

Both screens show quantity on hand, unit, threshold, low-stock state, and active
state.

## 8. Validation and Failure Cases

| Case | Result |
| --- | --- |
| Duplicate ingredient name | `409 DUPLICATE_INGREDIENT_NAME` |
| Blank name, unit, or unknown scope | `400 VALIDATION_ERROR` |
| More than 3 decimal places | `400 VALIDATION_ERROR` |
| Purchase quantity not positive | `400 VALIDATION_ERROR` |
| Adjustment without a reason | `400 VALIDATION_ERROR` |
| Negative resulting balance | `400 VALIDATION_ERROR` |
| Ingredient used by a recipe | Cannot be hard-deleted; restrictive foreign key |
| Unknown ingredient | `404 INGREDIENT_NOT_FOUND` |

There is no hard-delete endpoint. Deactivate an ingredient instead.

## 9. Related Documentation

- [Bakery production](bakery-production.md)
- [Inventory integration](inventory-integration.md)
- [Recipe management](recipe-management.md)
- [API endpoints](api-endpoints.md)
- [Database changes](database-changes.md)
