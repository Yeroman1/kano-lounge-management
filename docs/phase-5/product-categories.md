# Phase 5: Product Categories

## 1. Purpose

Categories group products into the two operational departments while preserving
one central product catalog.

- `bakery`: bakery products.
- `drinks`: drinks products.

A product's department is always `categories.department` through its
`category_id`. There is no `products.department` column and no client-supplied
department on product create/update.

## 2. Fields

| Field | Notes |
| --- | --- |
| `id` | UUID |
| `name` | 1–120 characters, case-insensitive unique |
| `description` | Optional, up to 500 characters |
| `department` | `bakery` or `drinks` |
| `sort_order` | Whole number, default `0`; lower values display first |
| `is_active` | Default `true` |
| `created_by` | Admin user id |
| `created_at` / `updated_at` | Database timestamps |

API responses use camelCase and may include `productCount` for the admin list.

## 3. Admin Workflows

### Create and edit

Use `/admin/menu/categories` or:

- `POST /api/v1/categories`
- `PATCH /api/v1/categories/:id`

Both requests accept `name`, `department`, `description`, and `sortOrder`.
Duplicate names are rejected with `409 DUPLICATE_CATEGORY_NAME`.

### Activate and deactivate

Use `PATCH /api/v1/categories/:id/status` with `{ "isActive": false }`.

A category cannot be deactivated while it still has active products. The API
returns `409 CATEGORY_HAS_ACTIVE_PRODUCTS`; deactivate or move those products
first.

### Product assignment

Products can only be created or moved into an **active** category. Inactive
categories remain visible to admins for historical display, but the product
editor disables them for new assignments.

## 4. Read Visibility

Category reads follow the same role rules as products:

| Role | Categories returned |
| --- | --- |
| Admin | All categories, including inactive |
| Waiter | Active categories in all departments |
| Baker / Bakery Cashier | Active bakery categories |
| Drinks Cashier | Active drinks categories |

The admin UI uses category counts and status to decide whether a category is
safe to deactivate.

## 5. Data Integrity

- `categories.name` has a case-insensitive unique index.
- Deleting a category is not exposed in Phase 5.
- Deactivating a category keeps its products and history intact.
- Category changes are audited through the category audit actions.

## 6. Related Documentation

- [Menu management](menu-management.md)
- [Centralized data flow](centralized-data-flow.md)
- [API endpoints](api-endpoints.md)
