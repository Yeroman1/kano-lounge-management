# Phase 9 Flutter Client

## Routes

Added in `client/lib/core/router/app_router.dart`:

| Route | Screen | Access |
| --- | --- | --- |
| `/waiter/account` | `WaiterAccountScreen` | waiter dashboard |
| `/admin/waiter-accounts` | `AdminWaiterAccountsScreen` | admin dashboard |
| `/admin/waiter-accounts/:waiterId` | `AdminWaiterAccountDetailScreen` | admin dashboard |

The existing GoRouter role redirect keeps these routes under their role
dashboard. A waiter cannot open an admin account route.

## Entry points

- Waiter dashboard: compact balance card with overall, bakery, and drinks
  outstanding balances, recent account activity, and a link to the full account.
- Admin dashboard: app-bar account-wallet action opens the waiter account list.

## Feature structure

```text
client/lib/features/ledger/
  application/ledger_providers.dart
  data/disabled_ledger_repository.dart
  data/supabase_ledger_repository.dart
  domain/ledger_models.dart
  domain/ledger_repository.dart
  presentation/admin_waiter_account_detail_screen.dart
  presentation/admin_waiter_accounts_screen.dart
  presentation/waiter_account_screen.dart
  presentation/widgets/...
```

## Models and repository

`ledger_models.dart` mirrors the API DTOs:

- `WaiterAccount`
- `WaiterAccountTotals`
- `WaiterAccountDetail`
- `WaiterAccountPage`
- `LedgerTransaction`
- `LedgerTransactionItem`
- `LedgerTransactionPage`
- `LedgerTransactionsQuery`
- `WaiterAccountListQuery`

Amounts are parsed from server-provided numeric JSON values and formatted only
for display. The client performs no financial calculations or mutations.

`SupabaseLedgerRepository` uses the authenticated `SupabaseApi` helper. When
Supabase is not configured, `DisabledLedgerRepository` returns a safe
configuration error.

## Providers

- `ledgerRepositoryProvider`
- `myAccountProvider`
- `myTransactionsProvider`
- `waiterAccountsProvider`
- `waiterAccountProvider`
- `waiterAccountTransactionsProvider`
- `ledgerRealtimeProvider`

The realtime provider listens for `public.waiter_ledger_entries` changes and
invalidates account and transaction providers while ledger screens are mounted.
Query classes implement equality so Riverpod family keys remain stable.

## Screens

### Waiter account

- Overall, bakery, and drinks outstanding cards.
- Total debits, total credits, entry count, and last activity.
- Filterable history by department, entry type, and date range.
- Pagination with 20 entries per page.
- Pull-to-refresh and explicit refresh action.
- Explains that order submission alone does not create debt.

### Admin waiter accounts

- Aggregate totals across all waiter accounts.
- Search by waiter name with a debounced query.
- Include/exclude inactive waiters.
- Per-waiter outstanding and department breakdown cards.
- Pagination and navigation to account detail.

### Admin waiter account detail

- Same balance summary as the waiter view.
- Full filtered history for the selected waiter.
- Pull-to-refresh and realtime invalidation.

## Tests

- `client/test/ledger/ledger_models_test.dart`
- `client/test/ledger/waiter_account_screen_test.dart`
- `client/test/ledger/admin_waiter_accounts_test.dart`
- `client/test/support/ledger_fakes.dart`

Run:

```bash
cd client
flutter analyze
flutter test
```
