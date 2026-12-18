# Phase 6: API Endpoints

Base URL: `/api/v1`. Every endpoint requires a valid Supabase bearer token and an
active employee profile. Roles are enforced by the server, not the client.

## 1. Ingredients

| Method | Path | Role | Purpose |
| --- | --- | --- | --- |
| `GET` | `/ingredients` | Admin, Baker | List ingredients |
| `GET` | `/ingredients/:id` | Admin, Baker | Read one ingredient |
| `GET` | `/ingredients/:id/movements` | Admin, Baker | Read recent stock movements |
| `POST` | `/ingredients` | Admin | Create an ingredient |
| `PATCH` | `/ingredients/:id` | Admin | Update name, scope, unit, threshold |
| `PATCH` | `/ingredients/:id/status` | Admin | Activate or deactivate |
| `POST` | `/ingredients/:id/purchases` | Admin | Record a purchase |
| `POST` | `/ingredients/:id/adjustments` | Admin | Set an absolute stock balance |

### List query parameters

- `search`: name search, up to 100 characters.
- `scope`: `bakery`, `drinks`, or `shared`.
- `isActive`: `true` or `false`.
- `lowStock`: `true` or `false`.

Response: `{ "ingredients": [ ... ] }`.

### Create body

```json
{
  "name": "Bread Flour",
  "departmentScope": "bakery",
  "unitOfMeasure": "kg",
  "lowStockThreshold": 5,
  "isActive": true
}
```

`isActive` is accepted on create only. General update accepts `name`,
`departmentScope`, `unitOfMeasure`, and `lowStockThreshold`.

### Purchase body

```json
{ "quantity": 25.5, "reason": "Weekly delivery" }
```

Quantity must be greater than zero with at most 3 decimal places.

### Adjustment body

```json
{ "newQuantity": 18.75, "reason": "Physical stock count" }
```

The reason is required. Adjustments set the balance, not a delta.

### Movements query

- `limit`: default `50`, maximum `200`.

Response: `{ "movements": [ ... ] }`, newest first.

## 2. Finished Bakery Stock

| Method | Path | Role | Purpose |
| --- | --- | --- | --- |
| `GET` | `/product-stock` | Admin, Baker, Bakery Cashier | List tracked bakery stock |
| `POST` | `/product-stock/:productId/adjustments` | Admin | Set finished stock |

Only bakery products with `trackFinishedStock = true` are returned. Non-admin
reads exclude inactive products.

Adjustment body:

```json
{ "newQuantity": 12, "reason": "End-of-day count" }
```

## 3. Recipes and Versions

| Method | Path | Role | Purpose |
| --- | --- | --- | --- |
| `GET` | `/products/:id/recipe` | Admin, Baker | Read the product recipe and active version |
| `POST` | `/recipes` | Admin | Create a recipe for a bakery product |
| `PATCH` | `/recipes/:id` | Admin | Rename or activate/deactivate a recipe |
| `GET` | `/recipes/:id/versions` | Admin, Baker | List versions, newest first |
| `POST` | `/recipes/:id/versions` | Admin | Create a draft version |
| `GET` | `/recipe-versions/:versionId` | Admin, Baker | Read one version |
| `PATCH` | `/recipe-versions/:versionId` | Admin | Update a draft version |
| `POST` | `/recipe-versions/:versionId/activate` | Admin | Activate a version |

### Create recipe body

```json
{ "productId": "uuid", "name": "Fresh Bread Recipe" }
```

`name` is optional; the default is `<product name> Recipe`. The product must be
an active bakery product in the API check path.

### Version body

```json
{
  "notes": "Higher hydration",
  "items": [
    { "ingredientId": "uuid", "quantity": 0.5 },
    { "ingredientId": "uuid", "quantity": 0.02 }
  ]
}
```

- 1 to 100 items.
- Each ingredient may appear once.
- Ingredients must be active and scoped `bakery` or `shared`.
- Quantities must be positive with at most 3 decimal places.
- Only draft versions can be updated.
- Activation archives the previous active version atomically.

Recipe response:

```json
{
  "recipe": {
    "id": "uuid",
    "productId": "uuid",
    "productName": "Fresh Bread",
    "name": "Fresh Bread Recipe",
    "isActive": true,
    "activeVersion": { "...": "version or null" },
    "createdAt": "2026-12-12T08:00:00.000Z",
    "updatedAt": "2026-12-12T08:00:00.000Z"
  }
}
```

`GET /products/:id/recipe` returns `{ "recipe": null }` when no recipe exists.

## 4. Production Batches

| Method | Path | Role | Purpose |
| --- | --- | --- | --- |
| `GET` | `/production/batches` | Admin, Baker | List batches |
| `POST` | `/production/batches` | Baker | Create a draft batch |

| `GET` | `/production/batches/:id` | Admin, Baker | Read one batch |
| `PATCH` | `/production/batches/:id` | Baker | Update an owned draft/in-progress batch |
| `POST` | `/production/batches/:id/start` | Baker | Move draft to in progress |
| `PUT` | `/production/batches/:id/consumptions` | Baker | Replace consumption rows |
| `POST` | `/production/batches/:id/complete` | Baker | Complete and apply stock |
| `POST` | `/production/batches/:id/cancel` | Baker | Cancel an owned editable batch |
| `GET` | `/production/batches/:id/movements` | Admin, Baker | Read batch stock movements |

### List query parameters

- `status`: `draft`, `in_progress`, `completed`, or `cancelled`.
- `productId`: UUID.
- `bakerId`: UUID.
- `from`, `to`: ISO dates compared to `producedAt`.
- `page`: default `1`.
- `pageSize`: default `20`, maximum `100`.

Response: `{ "batches": [ ... ], "pagination": { ... } }`.

### Create body

```json
{
  "productId": "uuid",
  "plannedQuantity": 10,
  "recipeVersionId": "uuid-or-null",
  "notes": "Morning bake"
}
```

The product must be bakery with `trackFinishedStock = true`. If a recipe version
is supplied, it must be active and belong to the same product.

### Update body

```json
{
  "plannedQuantity": 12,
  "actualQuantity": 11,
  "wastageQuantity": 1,
  "recipeVersionId": "uuid-or-null",
  "notes": "Second tray added"
}
```

All fields are optional, but at least one is required. The batch must be owned by
the baker and still be `draft` or `in_progress`. The API revalidates
`wastageQuantity <= actualQuantity` after merging the patch with the current row.
If the batch changed state first, the response is `409 BATCH_STATE_CHANGED`.

### Batch response fields

`ProductionBatchDto` includes:

- `id`, `batchCode`, `productId`.
- `productName` and `productUnitOfMeasure` resolved from the creation snapshot.
- `bakerId`, `bakerName`.
- `plannedQuantity`, `actualQuantity`, `wastageQuantity`.
- `status`, `notes`.
- `producedAt`, `startedAt`, `completedAt`, `completedByName`.
- `recipeVersionId`.
- `consumptions[]`.
- `createdAt`, `updatedAt`.

### Consumption body

```json
{
  "items": [
    { "ingredientId": "uuid", "quantityUsed": 5 },
    { "ingredientId": "uuid", "quantityUsed": 0.2 }
  ]
}
```

The array may be empty, has at most 100 rows, and each ingredient may appear
once. Consumption can be saved while the batch is draft or in progress.

### Complete body

```json
{
  "actualQuantity": 10,
  "wastageQuantity": 1,
  "consumptions": [
    { "ingredientId": "uuid", "quantityUsed": 5 }
  ],
  "notes": "One tray overbaked"
}
```

- `actualQuantity` must be greater than zero.
- `wastageQuantity` defaults to `0` and cannot exceed `actualQuantity`.
- `consumptions` is optional; when supplied it replaces existing rows first.
- Completion is transactional and idempotent for already-completed batches.
- Insufficient ingredient stock returns `409 INSUFFICIENT_STOCK` and applies no
  changes.

### Cancel body

```json
{ "reason": "Oven unavailable" }
```

The reason is optional and does not block cancellation.

## 5. Error Codes

| Code | Status | Meaning |
| --- | --- | --- |
| `VALIDATION_ERROR` | 400 | Invalid body, query, params, or quantity precision |
| `AUTH_REQUIRED` | 401 | Missing or invalid bearer token |
| `FORBIDDEN` | 403 | Role is not allowed, or batch is not owned by the baker |
| `INGREDIENT_NOT_FOUND` | 404 | Ingredient missing |
| `PRODUCT_NOT_FOUND` | 404 | Product missing |
| `RECIPE_NOT_FOUND` | 404 | Recipe missing |
| `RECIPE_VERSION_NOT_FOUND` | 404 | Recipe version missing |
| `PRODUCTION_BATCH_NOT_FOUND` | 404 | Batch missing |
| `NOT_FOUND` | 404 | Record missing inside an RPC |
| `DUPLICATE_INGREDIENT_NAME` | 409 | Ingredient name already exists |
| `DUPLICATE_RECORD` | 409 | Unique constraint inside an RPC |
| `RECIPE_ALREADY_EXISTS` | 409 | Product already has a recipe |
| `RECIPE_REQUIRES_BAKERY_PRODUCT` | 400 | Recipe product is not bakery |
| `RECIPE_VERSION_MISMATCH` | 400 | Version does not belong to the product |
| `RECIPE_VERSION_NOT_ACTIVE` | 400 | Selected version is not active |
| `PRODUCTION_REQUIRES_TRACKED_BAKERY_PRODUCT` | 400 | Product is not bakery/tracked |
| `BATCH_NOT_EDITABLE` | 409 | Batch is completed or cancelled |
| `BATCH_STATE_CHANGED` | 409 | Batch state changed before a conditional update/start/cancel |
| `BATCH_ALREADY_STARTED` | 409 | Start called on a non-draft batch |
| `WASTAGE_EXCEEDS_ACTUAL` | 400 | Wastage is greater than actual output |
| `INSUFFICIENT_STOCK` | 409 | Completion would drive ingredient stock below zero |
| `OPERATION_REJECTED` | 409 | RPC rejected the state transition |
| `RATE_LIMITED` | 429 | Too many writes in the rate-limit window |

## 6. Rate Limiting

- `inventoryWriteLimiter`: 60 requests per 15 minutes for ingredient, stock, and
  recipe mutations.
- `productionWriteLimiter`: 120 requests per 15 minutes for batch mutations.
- The general API limit still applies.

## 7. Related Documentation

- [Recipe management](recipe-management.md)
- [Production workflow](production-workflow.md)
- [Database changes](database-changes.md)
- [Testing and verification](testing.md)
