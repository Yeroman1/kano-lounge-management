# Phase 5 Completion Report: Centralized Menu Management

## 1. Scope

Phase 5 delivers one admin-managed product catalog shared by every role. No
department-specific product tables or client-side copies were introduced. This
phase stops before ordering, inventory, bakery production, and customer ordering.

Branch: `feature/phase-5`.

## 2. Database Changes

- `202612030003_centralized_menu.sql` (pre-existing): `categories` and `products`
  with department-on-category, ETB pricing, active status, and audit-friendly
  timestamps.
- `202612030008_phase5_product_media_and_availability.sql` (Phase 5 additive):
  - `products.image_path`
  - `products.is_available`
  - `products_image_path_not_blank`
  - `idx_products_active_available_name`
  - case-insensitive unique indexes for category and product names
  - public-read `product-images` storage bucket with JPEG/PNG/WebP limits and a
    read-only policy for anon/authenticated clients

No previously applied migration was modified. No Phase 6 tables or endpoints were
added.

## 3. API Endpoints

Categories:

- `GET /api/v1/categories`
- `POST /api/v1/categories` (admin)
- `PATCH /api/v1/categories/:id` (admin)
- `PATCH /api/v1/categories/:id/status` (admin)

Products:

- `GET /api/v1/products` (authenticated, role-filtered)
- `GET /api/v1/products/:id` (authenticated, role-filtered)
- `POST /api/v1/products` (admin)
- `PATCH /api/v1/products/:id` (admin)
- `PATCH /api/v1/products/:id/status` (admin)
- `PATCH /api/v1/products/:id/availability` (admin)
- `PUT /api/v1/products/:id/image` (admin)
- `DELETE /api/v1/products/:id/image` (admin)
- `GET /api/v1/products/:id/history` (admin)

All management routes enforce authentication and the admin role server-side.
Category, price, uniqueness, image type/size, and UUID validation are applied
before persistence. Successful menu changes are written to `audit_logs`.

## 4. Flutter Screens

- `/admin/menu` — search, department/category/status filters, sorting,
  pagination, availability status, and product actions.
- `/admin/menu/new` — create product with validation, category, price, image,
  unit, and availability.
- `/admin/menu/:id` and `/admin/menu/:id/edit` — edit product, view product
  details (ID, category/department, status, timestamps), manage image, and view
  product history.
- `/admin/menu/categories` — create/edit categories and toggle status.
- `/baker/menu`, `/bakery-cashier/menu` — read-only active bakery products.
- `/drinks-cashier/menu` — read-only active drinks products.
- `/waiter/menu` — read-only active and available products across departments.

Loading, empty, error, and success states are provided. Important actions use
confirmation dialogs. Riverpod manages state and GoRouter handles navigation.

## 5. Authorization Results

Automated route tests confirm:

- Every authenticated role can read categories and products.
- Only admin can create/update products and categories.
- Only admin can change status, availability, images, or read product history.
- Non-admin requests to admin routes return `403 FORBIDDEN`.
- Bad UUIDs and invalid pagination return `400 VALIDATION_ERROR`.
- Invalid image content is rejected with `400 INVALID_IMAGE_TYPE`.

Role visibility tests confirm:

- Admin sees all products and categories.
- Waiter sees active and available products only.
- Baker and Bakery Cashier see active bakery products.
- Drinks Cashier sees active drinks products.
- Deactivated or unavailable products are not orderable by waiters.

## 6. Historical Data Protection

`order_items` stores immutable name, category, department, unit, and unit-price
snapshots. The `phase5:verify` script creates a temporary order item at 120 ETB,
changes the product price to 140 ETB, renames it, and marks it unavailable and
inactive inside a transaction. It then asserts that the snapshot and line total
remain unchanged and that the historical item is still readable, before rolling
the transaction back.

No historical row is rewritten by product updates, deactivation, or image
changes.

## 7. Verification

- `npm run typecheck` — passed.
- `npm run test:unit` — 70 tests passed.
- `npm test` — 74 tests passed, including all live Supabase checks.
- `flutter analyze` — no issues.
- `flutter test` — 28 tests passed.
- `npm run db:apply` for migration 0008 — applied successfully.
- `npm run storage:ensure` — updated the public `product-images` bucket.
- `npm run phase5:verify` — passed and rolled back all temporary data.

## 8. Remaining Issues

- The Phase 6 order endpoint must explicitly reject inactive or unavailable
  products when creating order items. Phase 5 already hides them from waiters.
- Product and category hard delete are intentionally unavailable; deactivation
  preserves historical references.
- Changing a category's department moves its products between department views.
  Historical order snapshots are unaffected.
- Inventory, bakery production, customer ordering, and reporting integrations
  remain out of scope for Phase 5.

## 9. Approval Gate

Phase 5 is complete and awaiting review. Phase 6 has not been started.
