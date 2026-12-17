# Phase 5: Menu API Endpoints

Base URL: `/api/v1`. Every endpoint requires a valid Supabase bearer token and an
active employee profile. Role checks are enforced by the server, never trusted
from the client.

## 1. Categories

| Method | Path | Role | Purpose |
| --- | --- | --- | --- |
| `GET` | `/categories` | Any authenticated role | List visible categories |
| `POST` | `/categories` | Admin | Create a category |
| `PATCH` | `/categories/:id` | Admin | Update name, department, description, or sort order |
| `PATCH` | `/categories/:id/status` | Admin | Activate or deactivate a category |

### List query parameters

- `department`: `bakery` or `drinks`.
- `isActive`: `true` or `false`; ignored when role visibility requires active rows.

### Create body

```json
{
  "name": "Cakes & Pastries",
  "department": "bakery",
  "description": "Baked fresh daily",
  "sortOrder": 10
}
```

`isActive` may be supplied on create and defaults to `true`. It is not accepted
by the general update endpoint.

### Status body

```json
{ "isActive": false }
```

Response: `{ "category": { ... } }`. A category with active products cannot be
deactivated (`409 CATEGORY_HAS_ACTIVE_PRODUCTS`).

## 2. Products

| Method | Path | Role | Purpose |
| --- | --- | --- | --- |
| `GET` | `/products` | Any authenticated role | Role-filtered, paginated product list |
| `GET` | `/products/:id` | Any authenticated role | Read one visible product |
| `POST` | `/products` | Admin | Create a product |
| `PATCH` | `/products/:id` | Admin | Update product details |
| `PATCH` | `/products/:id/status` | Admin | Activate or deactivate |
| `PATCH` | `/products/:id/availability` | Admin | Mark available or unavailable |
| `PUT` | `/products/:id/image` | Admin | Upload raw image bytes |
| `DELETE` | `/products/:id/image` | Admin | Remove the product image |
| `GET` | `/products/:id/history` | Admin | Read product audit history |

### List query parameters

| Parameter | Notes |
| --- | --- |
| `search` | Literal name search, up to 100 characters |
| `categoryId` | UUID |
| `department` | `bakery` or `drinks` |
| `isActive` | `true` or `false` |
| `isAvailable` | `true` or `false` |
| `sortBy` | `name`, `price`, `createdAt`, `updatedAt`, `availability`, `active` |
| `sortDir` | `asc` or `desc` |
| `page` | Default `1` |
| `pageSize` | Default `20`, maximum `100` |

Role filters are applied on top of these parameters. For example, a waiter cannot
see unavailable products even if `isAvailable=true` is omitted.

### List response

```json
{
  "products": [
    {
      "id": "uuid",
      "name": "Fresh Bread",
      "description": "Baked daily.",
      "sku": "BRD-001",
      "unitPrice": 35.5,
      "currency": "ETB",
      "unitOfMeasure": "unit",
      "trackFinishedStock": false,
      "lowStockThreshold": 0,
      "isActive": true,
      "isAvailable": true,
      "imageUrl": "https://.../product-images/products/uuid/uuid.jpg",
      "category": {
        "id": "uuid",
        "name": "Bread",
        "department": "bakery",
        "isActive": true
      },
      "createdAt": "2026-12-11T18:00:00.000Z",
      "updatedAt": "2026-12-11T18:00:00.000Z"
    }
  ],
  "pagination": {
    "page": 1,
    "pageSize": 20,
    "total": 1,
    "totalPages": 1
  }
}
```

### Create/update body

```json
{
  "name": "Fresh Bread",
  "description": "Baked daily.",
  "categoryId": "uuid",
  "sku": "BRD-001",
  "unitPrice": 35.5,
  "unitOfMeasure": "unit",
  "trackFinishedStock": false,
  "lowStockThreshold": 0,
  "isAvailable": true
}
```

Create also accepts `isActive` (default `true`). General update accepts at least
one field; it does not accept `isActive`, and it never accepts a department.
Department comes from the selected category.

### Status and availability bodies

```json
{ "isActive": false }
```

```json
{ "isAvailable": false }
```

### Image upload

```bash
curl -X PUT "http://localhost:4000/api/v1/products/<id>/image" \
  -H "Authorization: Bearer <access-token>" \
  -H "Content-Type: image/jpeg" \
  --data-binary "@bread.jpg"
```

- Raw body only; do not use `multipart/form-data`.
- Allowed types: `image/jpeg`, `image/png`, `image/webp`.
- Maximum size: 5 MB.
- The server checks magic bytes in addition to `Content-Type`.
- Response: `{ "product": { ... } }` with the new `imageUrl`.

### History response

```json
{
  "history": [
    {
      "id": "uuid",
      "actorId": "uuid",
      "actorRole": "admin",
      "action": "menu.product.updated",
      "metadata": {
        "priceChanged": true,
        "before": { "unitPrice": 35.5 },
        "after": { "unitPrice": 40.0 }
      },
      "createdAt": "2026-12-11T18:00:00.000Z",
      "actor": {
        "fullName": "Kano Admin",
        "email": "admin@kano.demo"
      }
    }
  ]
}
```

History is capped at the 100 most recent product audit rows.

## 3. Error Codes

| Code | Status | Meaning |
| --- | --- | --- |
| `VALIDATION_ERROR` | 400 | Invalid body, query, params, or price precision |
| `AUTH_REQUIRED` | 401 | Missing or invalid bearer token |
| `FORBIDDEN` | 403 | Role is not allowed to perform the action |
| `CATEGORY_NOT_FOUND` | 400/404 | Category missing or not visible |
| `CATEGORY_INACTIVE` | 400 | Product assignment to inactive category |
| `DUPLICATE_CATEGORY_NAME` | 409 | Case-insensitive name already exists |
| `CATEGORY_HAS_ACTIVE_PRODUCTS` | 409 | Category deactivation blocked |
| `DUPLICATE_PRODUCT_NAME` | 409 | Product name already exists |
| `DUPLICATE_SKU` | 409 | SKU already exists |
| `PRODUCT_NOT_FOUND` | 404 | Product missing or hidden by role visibility |
| `INVALID_IMAGE_TYPE` | 400 | Missing/unsupported/mismatched image content |
| `IMAGE_TOO_LARGE` | 413 | Raw image exceeds 5 MB |
| `IMAGE_UPLOAD_FAILED` | 500 | Storage upload failed |
| `RATE_LIMITED` | 429 | Too many menu writes in the rate-limit window |

## 4. Rate Limiting

Menu writes and image operations use `menuWriteLimiter`: 60 requests per 15
minutes per client. The general API limit still applies.

## 5. Related Documentation

- [Menu management](menu-management.md)
- [Product categories](product-categories.md)
- [Testing and verification](testing.md)
