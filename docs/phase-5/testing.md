# Phase 5: Testing and Verification

## 1. Prerequisites

- `server/.env` contains `SUPABASE_URL`, `SUPABASE_ANON_KEY`,
  `SUPABASE_SERVICE_ROLE_KEY`, and `DATABASE_URL`.
- Migration `202612030008_phase5_product_media_and_availability.sql` is applied.
- The `product-images` storage bucket exists.
- Demo accounts are provisioned (`npm run demo:provision`).

## 2. Apply Phase 5 Infrastructure

From `server/`:

```powershell
npm run db:apply -- ..\database\supabase\migrations\202612030008_phase5_product_media_and_availability.sql
npm run storage:ensure
```

The migration is additive and idempotent. It adds:

- `products.image_path`
- `products.is_available`
- `products_image_path_not_blank`
- `idx_products_active_available_name`
- `uq_categories_name_ci`
- `uq_products_name_ci`
- The public-read `product-images` bucket and read policy

## 3. Automated Server Checks

From `server/`:

```powershell
npm run typecheck
npm test
npm run phase5:verify
```

Coverage includes:

- Category/product schema defaults, strict fields, and price precision.
- Role visibility matrix for all five roles.
- Deactivated or unavailable products are not orderable by waiters.
- Search wildcard escaping.
- JPEG/PNG/WebP magic-byte validation and 5 MB limit.
- Route authorization: every role can read, only admin can mutate or read history.
- Pagination and route parameter validation.
- Raw image upload handling and non-image rejection.
- Live Supabase checks for Phase 5 columns and bucket configuration.
- Historical order snapshot protection with a rolled-back transaction.

The actual order-creation guard that rejects deactivated products belongs to
Phase 6. Phase 5 already prevents waiters from reading inactive or unavailable
products, so they cannot be selected for a new order.

`phase5:verify` creates temporary verification records and rolls them back. It
does not leave business data behind.

## 4. Automated Flutter Checks

From `client/`:

```powershell
flutter analyze
flutter test
```

Widget coverage includes:

- Admin navigation from the dashboard to menu management.
- Product list rendering and product editor navigation.
- Availability confirmation: cancel leaves the product unchanged; confirm
  persists through the repository.
- Category and sort controls update the central product query.
- Product details show the product ID, category/department, and history.
- Category management navigation and product counts.
- Waiter read-only menu with no add/edit controls.

## 5. Manual Smoke Test

1. Sign in at `http://localhost:3001` as `admin@kano.demo`.
2. Open **Manage menu**.
3. Open **Manage categories**, create a bakery category, then return to the menu.
4. Create a product in that category, including a JPEG/PNG/WebP image.
5. Edit the product, change its price, and confirm the history section updates.
6. Toggle availability off and on.
7. Sign in as a waiter and open **View menu**; unavailable products must not appear.
8. Sign in as a baker or bakery cashier; only active bakery products appear.
9. Sign in as a drinks cashier; only active drinks products appear.
10. Confirm no non-admin role sees add/edit/status/image controls.

Use only disposable test products during manual testing, or deactivate them after
the run. Phase 5 does not expose hard-delete endpoints.

## 6. Expected Ports

- API: `http://localhost:4000`
- Flutter web: `http://localhost:3001` when port 3000 is occupied by PostgreSQL
- `server/.env` `CORS_ORIGIN` must include the Flutter origin.

## 7. Related Documentation

- [Menu management](menu-management.md)
- [Product categories](product-categories.md)
- [Centralized data flow](centralized-data-flow.md)
- [API endpoints](api-endpoints.md)
