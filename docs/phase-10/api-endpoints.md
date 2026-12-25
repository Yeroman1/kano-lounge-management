# Phase 10 API Endpoints

Base path: `/api/v1`. All endpoints require
`Authorization: Bearer <supabase-access-token>`.

## Ingredients (legacy + Phase 10 extensions)

| Method | Path | Roles | Purpose |
| --- | --- | --- | --- |
| `GET` | `/ingredients` | admin, baker | List/filter ingredients (scope, active, lowStock, categoryId, search) |
| `GET` | `/ingredients/:id` | admin, baker | Get one ingredient |
| `POST` | `/ingredients` | admin | Create ingredient |
| `PATCH` | `/ingredients/:id` | admin | Update ingredient; cost fields stripped for non-admin responses |
| `PATCH` | `/ingredients/:id/status` | admin | Activate/deactivate |
| `POST` | `/ingredients/:id/purchases` | admin | Legacy purchase alias; accepts optional idempotency fields |
| `POST` | `/ingredients/:id/receipts` | admin | Record a stock receipt (`idempotencyKey` required); `201` new, `200` replay |
| `POST` | `/ingredients/:id/adjustments` | admin | Legacy set-adjustment endpoint |
| `GET` | `/ingredients/:id/movements` | admin, baker | Ingredient movement history (`limit` 1-200) |

## Finished product stock

| Method | Path | Roles | Purpose |
| --- | --- | --- | --- |
| `GET` | `/product-stock` | admin, baker, bakery_cashier | List finished product stock |
| `POST` | `/product-stock/:productId/adjustments` | admin | Legacy set-adjustment endpoint |

## Inventory categories

Path prefix: `/inventory/categories`

| Method | Path | Roles | Purpose |
| --- | --- | --- | --- |
| `GET` | `/` | admin, baker | List categories; filters `scope`, `isActive` |
| `POST` | `/` | admin | Create category |
| `PATCH` | `/:id` | admin | Update category |
| `PATCH` | `/:id/status` | admin | Activate/deactivate category |

## Inventory operations, ledger, alerts, valuation

| Method | Path | Roles | Purpose |
| --- | --- | --- | --- |
| `GET` | `/inventory/summary` | admin | Dashboard counts, valuation total, recent movements |
| `GET` | `/inventory/valuation` | admin | Ingredient stock valuation |
| `GET` | `/inventory/receipts` | admin | Receipt history; filters `ingredientId`, `limit` |
| `GET` | `/inventory/low-stock` | admin, baker, bakery_cashier, drinks_cashier | Role-filtered low-stock alerts; filters `status`, `itemType`, `limit` |
| `GET` | `/inventory/movements` | admin, baker | Unified movement ledger; filters `itemType`, `itemId`, `movementType`, `limit` |
| `POST` | `/inventory/movements/:id/reverse` | admin | Reverse a reversible movement with `reason` + `idempotencyKey` |
| `POST` | `/inventory/ingredients/:id/adjustments` | admin | Unified ingredient adjustment/wastage (`mode`, `movementType`, `quantity`, optional `unit`, `reason`, `idempotencyKey`) |
| `POST` | `/inventory/product-stock/:productId/adjustments` | admin | Unified finished-product adjustment/wastage |

## Selected payload shapes

### Record receipt

```json
{
  "quantity": 12,
  "unit": "kg",
  "supplierName": "Kano Millers",
  "totalCostEtb": 540,
  "receivedAt": "2026-12-17T08:00:00.000Z",
  "deliveryReference": "DN-001",
  "isPartialDelivery": false,
  "notes": "Morning delivery",
  "idempotencyKey": "receipt-..."
}
```

Response: `{ receipt, ingredient, replayed }`. Replay of the same key/target
returns `200`; a new receipt returns `201`.

### Unified adjustment/wastage

```json
{
  "mode": "delta",
  "movementType": "wastage",
  "quantity": 2,
  "unit": "kg",
  "reason": "Damaged during storage",
  "idempotencyKey": "adjustment-..."
}
```

`mode` is `set` or `delta`; `movementType` is `adjustment` or `wastage`.
Wastage requires `mode: "delta"` and `quantity > 0`.

### Reverse movement

```json
{ "reason": "Wrong delivery entry", "idempotencyKey": "reversal-..." }
```

Response: `{ reversal: { movementId, reversedMovementId, targetType, targetId,
quantityOnHand, replayed } }`.

## Error notes

- `409 IDEMPOTENCY_CONFLICT`: an idempotency key was reused for a different
  operation or target.
- `400` validation errors are returned before handlers run.
- Role mismatches return `403 FORBIDDEN`; missing/invalid auth returns `401`.
- Cost fields (`latestUnitCostEtb`, `averageUnitCostEtb`, `stockValueEtb`,
  movement unit/total costs, valuation totals) are stripped for non-admin roles.
