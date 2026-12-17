# Phase 5: Centralized Menu Data Flow

## 1. Single Catalog

```text
Admin creates category + product
              |
              v
     Supabase PostgreSQL
     categories / products
              |
              v
       Express API read
   (role visibility rules)
              |
     +--------+---------+----------+-------------+
     |                  |          |             |
   Admin             Waiter      Baker      Cashiers
 (everything)   (active+available) (bakery)  (department)
```

There is one `public.products` table and one `public.categories` table. No role
has its own copy of the menu, and no product is inserted into multiple
department catalogs.

## 2. Source of Truth

- Category department is authoritative.
- Product price and availability live on `products`.
- Role visibility is computed at read time from the authenticated user's role.
- Flutter screens render API responses directly; they do not cache a second
  business catalog.
- Order history keeps immutable snapshots in `order_items`, independent of the
  current product record.

## 3. Role Visibility Matrix

| Role | Products | Categories |
| --- | --- | --- |
| Admin | All | All |
| Waiter | Active + available, all departments | Active, all departments |
| Baker | Active, bakery | Active, bakery |
| Bakery Cashier | Active, bakery | Active, bakery |
| Drinks Cashier | Active, drinks | Active, drinks |

The same rules apply to list and single-product reads, so a direct request for a
hidden product returns `404 PRODUCT_NOT_FOUND`.

## 4. Write Flow

```text
Flutter admin form
       |
       v
Express: auth -> admin role -> validation -> service
       |
       +--> validate category + uniqueness
       +--> write products/categories
       +--> append audit_logs
       +--> upload/remove image in Storage
       v
JSON product/category response
       |
       v
Flutter invalidates menu providers and reloads
```

Only an authenticated, active admin may mutate categories, products,
availability, status, images, or read product history.

## 5. Historical Snapshot Protection

`order_items` stores:

- `product_name_snapshot`
- `category_name_snapshot`
- `department_snapshot`
- `unit_of_measure_snapshot`
- `unit_price_snapshot`
- `line_total`

These values must not change when a product is renamed, repriced, moved, made
unavailable, or deactivated. The Phase 5 verification script inserts a temporary
order and item, performs those updates, asserts the snapshot is unchanged, and
rolls the entire transaction back.

## 6. Image Flow

```text
Flutter image picker
       |
       v
raw PUT /products/:id/image
       |
       v
Express: auth -> admin -> 5 MB limit -> magic-byte check
       |
       v
Supabase Storage product-images/<product-id>/<uuid>.<ext>
       |
       v
products.image_path updated -> public URL returned
```

The bucket is public-read. All writes use the service-role key on the server, and
the client never stores or sees that key.

## 7. Why This Avoids Duplication

- One category edit updates every role view.
- One availability change immediately affects waiter reads.
- One product record keeps pricing and audit history in a single place.
- Role screens only filter the central data; they do not own or copy it.
- Order snapshots protect history without creating parallel future catalogs.

## 8. Related Documentation

- [Menu management](menu-management.md)
- [Product categories](product-categories.md)
- [API endpoints](api-endpoints.md)
- [Testing and verification](testing.md)
