# Phase 5: Centralized Menu Management

## 1. Overview

Phase 5 makes the admin-managed product catalog the **single source of truth**
for every department. Admins create categories and products once; waiters,
bakers, and cashiers read role-filtered views of the same records. There are no
separate bakery, drinks, or cashier product tables.

The Flutter client exposes:

| Route | Audience | Purpose |
| --- | --- | --- |
| `/admin/menu` | Admin | Search, filter, paginate, activate, and mark products available |
| `/admin/menu/new` | Admin | Create a product |
| `/admin/menu/:id` and `/admin/menu/:id/edit` | Admin | Edit a product, image, and history |
| `/admin/menu/categories` | Admin | Create/edit categories and toggle category status |
| `/baker/menu` | Baker | Read-only active bakery products |
| `/bakery-cashier/menu` | Bakery Cashier | Read-only active bakery products |
| `/drinks-cashier/menu` | Drinks Cashier | Read-only active drinks products |
| `/waiter/menu` | Waiter | Read-only active and available products across departments |

All read screens use the same `/products` and `/categories` endpoints; the API
applies the role visibility rules. The client does not duplicate menu data.

### Admin interface behavior

- **Overview:** product image, name, category, department, price, availability,
  active status, and pagination.
- **Search and filters:** search by name, filter by department, category, and
  active status. Filters always reset pagination to page 1.
- **Sorting:** name, price, created date, updated date, active status, and
  availability, in ascending or descending order.
- **Confirmations:** activating/deactivating a product, changing availability,
  removing an image, and deactivating a category all require confirmation.
- **Details:** the edit screen shows product ID, category and derived department,
  status, created/updated timestamps, and recent product history.

## 2. Product Rules

- `name`: required, 1–150 characters, case-insensitive unique.
- `categoryId`: required, must reference an existing **active** category.
- `unitPrice`: required, `0` or greater, at most two decimal places.
- `unitOfMeasure`: defaults to `unit`.
- `sku`: optional, at most 64 characters, unique when present.
- `trackFinishedStock`: defaults to `false`; inventory integration is a later phase.
- `lowStockThreshold`: defaults to `0`, at most three decimal places.
- `isActive`: defaults to `true`; managed from the product status action.
- `isAvailable`: defaults to `true`; managed from the availability switch.
- `department` is **derived from the category** and is not accepted from product
  requests.

Products and categories are never hard-deleted in Phase 5. Deactivate them so
historical order records remain intact.

## 3. Availability and Status

`isActive` controls whether a product is published in operational menus.
`isAvailable` controls whether it can currently be ordered. A product can be
active but unavailable, for example when it temporarily runs out.

| Role | Sees |
| --- | --- |
| Admin | Active and inactive, available and unavailable products |
| Waiter | Active + available products in all departments |
| Baker / Bakery Cashier | Active bakery products, including unavailable ones |
| Drinks Cashier | Active drinks products, including unavailable ones |

## 4. Images

Product images use the public-read Supabase Storage bucket `product-images`:

- Uploads and removals go through the Express API using the service-role key.
- The Flutter client never receives the service-role key.
- `PUT /api/v1/products/:id/image` accepts a raw image body, not multipart.
- Supported types: `image/jpeg`, `image/png`, `image/webp`.
- Maximum size: 5 MB.
- The server validates the declared content type and magic bytes.
- Object paths are `products/<product-id>/<uuid>.<ext>`.
- Replacing an image saves the new path first, then best-effort deletes the old one.
- The bucket has no client write policy.

## 5. Audit Trail

Successful mutations append rows to `public.audit_logs`:

- `menu.category.created`
- `menu.category.updated`
- `menu.category.status.changed`
- `menu.product.created`
- `menu.product.updated`
- `menu.product.status.changed`
- `menu.product.availability.changed`
- `menu.product.image.updated`
- `menu.product.image.removed`

Admins can read product history from `GET /api/v1/products/:id/history`. Audit
failures are logged server-side and never cause a successful business operation
to fail.

## 6. Historical Integrity

`order_items` snapshots product name, category name, department, unit, and price.
Updating or deactivating a product must not rewrite those snapshots. The live
verification script exercises this in a transaction and rolls it back.

## 7. Related Documentation

- [Product categories](product-categories.md)
- [Centralized data flow](centralized-data-flow.md)
- [API endpoints](api-endpoints.md)
- [Testing and verification](testing.md)
