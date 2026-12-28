# Phase 12: Database Migration Guide

## 1. Migration Inventory (`database/supabase/migrations/`)

All 22 SQL migrations are ordered chronologically from `202612030001` through `202612030022`:

1. `202612030001_extensions_and_core_functions.sql` — Extensions, `set_updated_at()`, `prevent_row_mutation()`.
2. `202612030002_users_and_roles.sql` — `users` table and 5 operational roles.
3. `202612030003_centralized_menu.sql` — Single-source `categories` and `products`.
4. `202612030004_orders_and_department_fulfillment.sql` — `orders`, `order_fulfillments`, `order_items`.
5. `202612030005_inventory_and_bakery_production.sql` — `ingredients`, `ingredient_stock`, `product_stock`, `production_batches`, `production_consumptions`, `stock_movements`.
6. `202612030006_waiter_ledger_and_audit_logs.sql` — `waiter_ledger_entries`, `waiter_account_balances`, `audit_logs`.
7. `202612030007_rls_policies.sql` — Baseline RLS policies and `private.current_active_role()`.
8. `202612030008_phase5_product_media_and_availability.sql` — `products.image_path`, `is_available`, `product-images` bucket.
9. `202612030009_phase6_recipes_and_production.sql` — `recipes`, `recipe_versions`, `recipe_items`, production RPCs.
10. `202612030010_phase6_production_snapshots.sql` — Production batch product snapshots.
11. `202612030011_phase6_rls_hardening.sql` — Tightened inventory/production RLS.
12. `202612030012_phase7_order_management.sql` — `create_customer_order`, `collect_customer_order`, `serve_customer_order`, `cancel_customer_order`.
13. `202612030013_phase7_department_fulfillment.sql` — Department fulfillment progression.
14. `202612030014_phase8_department_operations.sql` — `fulfillment_issues`, `fulfillment_issue_items`, `issue_department_fulfillment`.
15. `202612030015_phase8_rls_updates.sql` — Cashier RLS updates (including drinks cashier ingredient read scope).
16. `202612030016_phase8_item_level_drinks.sql` — Item-level drinks status and `consume_drinks_ingredients`.
17. `202612030017_phase8_repair_issued_quantity.sql` — `order_items.issued_quantity` repair.
18. `202612030018_phase9_ledger_accounts.sql` — `source_type`/`source_reference`, `waiter_account_balances` view, ledger RPCs.
19. `202612030019_phase10_inventory_management.sql` — `inventory_categories`, unit conversions, `stock_receipts`, `low_stock_alerts`, receiving/adjustment/reversal RPCs.
20. `202612030020_phase10_inventory_rls.sql` — Phase 10 RLS & RPC grants.
21. `202612030021_phase10_inventory_integrity.sql` — Advisory-locked idempotency wrappers for receiving/adjustments/reversals.
22. `202612030022_phase11_reporting.sql` — 10 admin SQL reporting functions (`UTC+3` Addis boundaries).

## 2. Applying Migrations to Production

Take a pre-migration backup first (`backup-and-recovery.md`), then apply each migration sequentially using `DATABASE_URL`:

```powershell
cd server
Get-ChildItem ../database/supabase/migrations/*.sql | Sort-Object Name | ForEach-Object {
  npm run db:apply -- $_.FullName
  if ($LASTEXITCODE -ne 0) { throw "Migration failed: $($_.Name)" }
}
```

## 3. Post-Migration Verification

Run the read-only/rolled-back checks:

```powershell
cd server
npm run phase8:verify
npm run phase9:verify
npm run phase10:verify
npm run phase11:verify
```
