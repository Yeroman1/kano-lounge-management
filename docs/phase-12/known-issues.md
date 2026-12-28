# Phase 12: Known Issues & Open Business Decisions

## 1. Verification Script Compatibility Notes

1. **`phase6:verify` stale RLS assertion:** `server/scripts/verify-phase6.ts` fails on `Drinks cashiers must not read raw ingredients directly` because Phase 8 migration `202612030015_phase8_rls_updates.sql` intentionally granted `drinks_cashier` read access to `drinks` and `shared` ingredients.
2. **`phase7:verify` stale transition assertion:** `server/scripts/verify-phase7.ts` expects `advance_department_fulfillment(..., 'bakery', ..., 'ready')` from `pending` to fail, whereas Phase 8 migration `202612030016_phase8_item_level_drinks.sql` intentionally enabled `pending -> ready` for bakery.

## 2. Unresolved Business Decisions (Carried from Phases 1–11)

1. **Waiter Settlement Workflow (`OQ-01`):** `credit_settlement` ledger entries and reporting columns exist, but no UI/endpoint currently records cash settlements until settlement authority (Admin vs. Cashiers vs. Head Cashier) and balance allocation rules are confirmed.
2. **Sales Accounting Basis (`OQ-02`):** Reports currently measure sales using issued value (`fulfillment_issue_items.line_total` / `debit_issuance`) with ordered value, payments received, and outstanding debt reported separately.
3. **Weighted-Average Cost on Reversals:** Stock movement reversals restore quantity without recalculating historical weighted-average cost.
4. **Finished Goods Valuation:** Ingredient stock is valued by cost; finished bakery products do not compute recipe cost roll-ups.
5. **Android Release Keystore & Hosting:** No external hosting target or production release keystore was provided in this environment, so `flutter build apk --release` signs with debug keys locally until `client/android/key.properties` is configured, and backend deployment remains manual.
6. **Custom Launcher Icon / Splash Artwork:** Android uses the standard Flutter launcher icon and white launch background until custom Kano Lounge artwork assets are supplied.
