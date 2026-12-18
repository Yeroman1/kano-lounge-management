# Phase 6: Recipe Management

## 1. Model

Each bakery product may have one recipe. A recipe has many versions, and each
version has one or more ingredient quantities.

```text
product 1 --- 0..1 recipe 1 --- * recipe_version 1 --- * recipe_item --- ingredient
```

- Recipe versions start as `draft`.
- Activating a draft makes it `active` and archives the previous active version.
- Active and archived versions are immutable.
- There can be at most one active version per recipe, enforced by a partial
  unique index.

## 2. Permissions

| Action | Admin | Baker |
| --- | --- | --- |
| Read recipe and active version | Yes | Yes |
| List versions | Yes | Yes |
| Create recipe | Yes | No |
| Rename/deactivate recipe | Yes | No |
| Create draft version | Yes | No |
| Edit draft version | Yes | No |
| Activate version | Yes | No |

Only active bakery or shared ingredients may be used. Drinks ingredients are
rejected. Recipe products must belong to the bakery department.

### Open question: recipe ownership

Admin-only recipe management is the confirmed project decision. If operations
later decide bakers should create or tune recipes, the permission matrix, API
guards, RLS policies, and UI all need a coordinated change. This is a product
ownership question, not a missing capability.

## 3. Version Lifecycle

1. Admin creates the recipe for a bakery product.
2. Admin creates a draft version with ingredient quantities.
3. Admin may edit the draft while it remains a draft.
4. Admin activates the version.
5. Activation archives any previously active version and sets `activated_at`.
6. The new active version cannot be edited.

A baker creating a batch reads the active version and prefills consumption.
Existing batches keep the `recipe_version_id` that was selected at creation, so
later recipe changes do not rewrite production history. Batches also snapshot the
product name and unit at creation (migration 0010), so catalog renames do not
affect historical batches either.

## 4. Quantity Semantics

Phase 6 does not have a recipe yield or batch-size field. Recipe quantities are
treated as **per finished unit**:

```text
prefilled consumption = recipe item quantity x planned batch quantity
```

Example: a recipe uses `0.5 kg` flour per loaf; a batch planned for `10` units
prefills `5 kg` flour. The baker can edit all consumption quantities before
completion. If a future phase adds a yield or standard batch size, this
assumption and the prefill calculation must be updated together.

## 5. Admin UI

Route: `/admin/recipes`

- Lists active bakery products.
- Shows whether a recipe exists, its active version, and item quantities.
- Creates a recipe when none exists.
- Opens a version sheet to list versions and create a new draft.
- Allows activation of non-active versions.
- Allows editing only draft versions.
- Shows loading, empty, and error states.

The product must already exist in Phase 5 Menu management. Products with
finished-stock tracking are marked `Tracked`.

## 6. Data Protection

- No hard-delete recipe endpoint exists.
- Only draft versions are editable.
- Activation is one transaction: archive the old active version, activate the
  target, and write an audit log.
- Recipe ingredients use `ON DELETE RESTRICT`, so an ingredient with recipe
  history cannot be removed.
- Recipe version writes are audited as `recipe.version.created`,
  `recipe.version.updated`, and `recipe.version.activated`.
- Recipe creation and rename are audited as `recipe.created` and
  `recipe.updated`.

## 7. Failure Cases

| Case | Result |
| --- | --- |
| Product is not bakery | `400 RECIPE_REQUIRES_BAKERY_PRODUCT` |
| Recipe already exists for product | `409 RECIPE_ALREADY_EXISTS` |
| Version has no items or more than 100 | `400 VALIDATION_ERROR` |
| Duplicate ingredient in one version | `400 VALIDATION_ERROR` |
| Ingredient is inactive or drinks-scoped | RPC rejection, no rows written |
| Editing an active/archived version | RPC rejection, `409 OPERATION_REJECTED` |
| Unknown recipe or version | `404` |

## 8. Related Documentation

- [Database changes](database-changes.md)
- [API endpoints](api-endpoints.md)
- [Production workflow](production-workflow.md)
