import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_client_provider.dart';
import '../../auth/application/auth_providers.dart';
import '../../orders/domain/order_models.dart';
import '../data/disabled_cashier_repository.dart';
import '../data/supabase_cashier_repository.dart';
import '../domain/cashier_models.dart';
import '../domain/cashier_repository.dart';

final cashierRepositoryProvider = Provider<CashierRepository>((ref) {
  final api = ref.watch(supabaseApiProvider);
  if (api == null) {
    return const DisabledCashierRepository();
  }
  return SupabaseCashierRepository(api);
});

final cashierQueueProvider = FutureProvider.autoDispose
    .family<
      CashierQueuePage,
      ({OrderDepartment department, CashierQueueQuery query})
    >((ref, key) {
      return ref
          .watch(cashierRepositoryProvider)
          .listQueue(key.department, key.query);
    });

final cashierStockProvider = FutureProvider.autoDispose
    .family<List<CashierStockItem>, OrderDepartment>((ref, department) {
      return ref.watch(cashierRepositoryProvider).listStock(department);
    });

final cashierTransactionsProvider = FutureProvider.autoDispose
    .family<CashierTransactionPage, ({OrderDepartment department, int page})>((
      ref,
      key,
    ) {
      return ref
          .watch(cashierRepositoryProvider)
          .listTransactions(key.department, page: key.page);
    });

/// Keeps department queues, stock, and issuance history fresh.
final cashierRealtimeProvider = Provider.autoDispose<void>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    return;
  }

  final channel = client.channel(
    'phase8-cashier-${DateTime.now().microsecondsSinceEpoch}',
  );

  void invalidateCashier(PostgresChangePayload payload) {
    ref.invalidate(cashierQueueProvider);
    ref.invalidate(cashierStockProvider);
    ref.invalidate(cashierTransactionsProvider);
  }

  for (final table in const [
    'orders',
    'order_fulfillments',
    'order_items',
    'fulfillment_issues',
    'fulfillment_issue_items',
    'ingredient_stock',
    'product_stock',
    'stock_movements',
  ]) {
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: table,
      callback: invalidateCashier,
    );
  }

  channel.subscribe();
  ref.onDispose(() {
    unawaited(client.removeChannel(channel));
  });
});
