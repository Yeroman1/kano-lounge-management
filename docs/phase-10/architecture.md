# Phase 10 Architecture

## Server layering

- Routes: `server/src/modules/inventory/inventory.routes.ts`
  - `createIngredientsRouter` (`/api/v1/ingredients`)
  - `createProductStockRouter` (`/api/v1/product-stock`)
  - `createInventoryCategoriesRouter` (`/api/v1/inventory/categories`)
  - `createInventoryRouter` (`/api/v1/inventory`)
- Controller: `inventory.controller.ts` handles HTTP status codes and delegates.
- Service: `inventory.service.ts` implements authorization-aware queries,
  validation beyond Zod, RPC calls, audit logging, and DTO cost stripping.
- Schemas: `inventory.schemas.ts` validates body/params/query strictly.
- Types/mappers: `inventory.types.ts` maps Supabase relation shapes to stable
  camelCase DTOs and converts numeric strings.
- Unit conversion: `unitConversion.ts` normalizes supported units and performs
  mass/volume base conversion.
- Error mapping: `server/src/utils/rpcError.ts` maps database errors, including
  idempotency conflicts -> `409 IDEMPOTENCY_CONFLICT`.

## Data flow

1. A write request validates the payload, actor role, and target.
2. The service passes an idempotency key to a PostgreSQL RPC wrapper.
3. Migration `0021` acquires a transaction advisory lock keyed by the
   idempotency key, checks for an existing operation record, validates that the
   key is not being reused for a different target/operation, and then calls the
   original implementation function (renamed with an `_internal` suffix).
4. The RPC updates stock, inserts `stock_movements`/receipt/alerts/audit rows,
   and records the idempotency key in the same transaction.
5. The service maps rows to DTOs, removing cost fields for non-admin roles.
6. Flutter providers call the repository and invalidate inventory queries after
   mutations so dashboards, lists, alerts, and valuation refresh.

## Integrity model

- Migration `0019` defines the Phase 10 schema, RPC implementations, categories,
  receipts, alerts, and cost columns.
- Migration `0020` defines RLS and grants.
- Migration `0021` adds the integrity/idempotency wrappers without editing
  existing applied migrations. Internal functions are not executable by API
  roles; only `service_role` may call the public wrappers.

## Flutter layering

- Domain: `client/lib/features/inventory/domain/inventory_models.dart` and
  `inventory_repository.dart`.
- Data: `supabase_inventory_repository.dart` uses the existing API client;
  `disabled_inventory_repository.dart` supports unconfigured environments.
- Application: `inventory_providers.dart` provides repository, query families,
  and `invalidateInventoryData`.
- Presentation: dashboard, categories, receiving, movements, valuation,
  low-stock, ingredient management, and finished stock screens.
- Idempotency keys are generated once per action dialog with
  `client/lib/core/network/idempotency_key.dart`, so retries reuse the same key.
