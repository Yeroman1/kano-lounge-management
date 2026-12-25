# Phase 10 Role Interfaces and Permissions

## Server RBAC summary

| Capability | Admin | Baker | Bakery cashier | Drinks cashier | Waiter |
| --- | --- | --- | --- | --- | --- |
| Read ingredients / ingredient movements | yes | yes | no | no | no |
| Read product stock | yes | yes | yes | no | no |
| Read inventory categories | yes | yes | no | no | no |
| Create/update ingredient, status, receipts, legacy purchase, adjustments | yes | no | no | no | no |
| Manage categories | yes | no | no | no | no |
| Inventory summary / valuation / receipts history | yes | no | no | no | no |
| Unified movements ledger | yes | yes | no | no | no |
| Reverse movement | yes | no | no | no | no |
| Unified ingredient/product adjustment or wastage | yes | no | no | no | no |
| Low-stock alerts | all | bakery/shared ingredients + products | product alerts | drinks/shared ingredients | no |

Cost fields and movement cost data are stripped for non-admin roles.

## Flutter interfaces

### Admin
- **Inventory dashboard** (`/admin/inventory`): summary metric cards, active
  low-stock alerts, recent movements, quick actions to all inventory screens.
- **Ingredients** (`/admin/ingredients`): category filter, low-stock filter,
  costs/value display, category assignment in editor, idempotent receipt and
  adjustment/wastage dialogs.
- **Inventory categories** (`/admin/inventory/categories`): scope/status
  filters, create/edit, activate/deactivate.
- **Stock receiving** (`/admin/inventory/receiving`): receipt list, ingredient
  filter, idempotent new-receipt dialog.
- **Finished stock** (`/admin/bakery-stock`): idempotent set/delta adjustment or
  wastage.
- **Stock movements** (`/admin/inventory/movements`): type/item filters and
  reason-driven reversal for reversible movements.
- **Valuation** (`/admin/inventory/valuation`): totals, missing-cost count, and
  per-item cost source.
- **Low-stock alerts** (`/admin/inventory/low-stock`): all active alerts.
- **Recipes** (`/admin/recipes`): Bakery/Drinks selector; enforces compatible
  ingredient scopes per department.

### Baker
- Dashboard quick action and route `/baker/low-stock` for low-stock alerts.
- Read-only ingredient management (`/baker/ingredients`) with categories/costs
  hidden or stripped server-side; movement history remains available.
- Production/recipe consumption continues to use the same stock engine.

### Cashiers
- Stock tab shows department stock and low-stock count; an Alerts button routes
  to `/bakery-cashier/low-stock` or `/drinks-cashier/low-stock` with
  role-filtered alerts.

### Waiter
- No Phase 10 inventory screens or endpoints are exposed to waiters.
