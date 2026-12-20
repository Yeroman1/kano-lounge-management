import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_client_provider.dart';
import '../../auth/application/auth_providers.dart';
import '../data/disabled_ledger_repository.dart';
import '../data/supabase_ledger_repository.dart';
import '../domain/ledger_models.dart';
import '../domain/ledger_repository.dart';

final ledgerRepositoryProvider = Provider<LedgerRepository>((ref) {
  final api = ref.watch(supabaseApiProvider);
  if (api == null) {
    return const DisabledLedgerRepository();
  }
  return SupabaseLedgerRepository(api);
});

final myAccountProvider = FutureProvider.autoDispose<WaiterAccountDetail>((
  ref,
) {
  return ref.watch(ledgerRepositoryProvider).getMyAccount();
});

final myTransactionsProvider = FutureProvider.autoDispose
    .family<LedgerTransactionPage, LedgerTransactionsQuery>((ref, query) {
      return ref.watch(ledgerRepositoryProvider).getMyTransactions(query);
    });

final waiterAccountsProvider = FutureProvider.autoDispose
    .family<WaiterAccountPage, WaiterAccountListQuery>((ref, query) {
      return ref.watch(ledgerRepositoryProvider).listAccounts(query);
    });

final waiterAccountProvider = FutureProvider.autoDispose
    .family<WaiterAccountDetail, String>((ref, waiterId) {
      return ref.watch(ledgerRepositoryProvider).getAccount(waiterId);
    });

final waiterAccountTransactionsProvider = FutureProvider.autoDispose
    .family<
      LedgerTransactionPage,
      ({String waiterId, LedgerTransactionsQuery query})
    >((ref, key) {
      return ref
          .watch(ledgerRepositoryProvider)
          .listTransactionsForWaiter(key.waiterId, key.query);
    });

/// Keeps waiter account summaries and history fresh while screens are mounted.
final ledgerRealtimeProvider = Provider.autoDispose<void>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    return;
  }

  final channel = client.channel(
    'phase9-ledger-${DateTime.now().microsecondsSinceEpoch}',
  );

  void invalidateLedger(PostgresChangePayload payload) {
    ref.invalidate(myAccountProvider);
    ref.invalidate(myTransactionsProvider);
    ref.invalidate(waiterAccountsProvider);
    ref.invalidate(waiterAccountProvider);
    ref.invalidate(waiterAccountTransactionsProvider);
  }

  channel.onPostgresChanges(
    event: PostgresChangeEvent.all,
    schema: 'public',
    table: 'waiter_ledger_entries',
    callback: invalidateLedger,
  );

  channel.subscribe();
  ref.onDispose(() {
    unawaited(client.removeChannel(channel));
  });
});
