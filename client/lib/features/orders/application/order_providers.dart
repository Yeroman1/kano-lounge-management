import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_client_provider.dart';
import '../../auth/application/auth_providers.dart';
import '../data/disabled_order_repository.dart';
import '../data/supabase_order_repository.dart';
import '../domain/order_models.dart';
import '../domain/order_repository.dart';

final orderRepositoryProvider = Provider<OrderRepository>((ref) {
  final api = ref.watch(supabaseApiProvider);
  if (api == null) {
    return const DisabledOrderRepository();
  }
  return SupabaseOrderRepository(api);
});

final ordersProvider = FutureProvider.autoDispose
    .family<OrderPage, OrderListQuery>((ref, query) {
      return ref.watch(orderRepositoryProvider).listOrders(query);
    });

final orderProvider = FutureProvider.autoDispose.family<CustomerOrder, String>((
  ref,
  id,
) {
  return ref.watch(orderRepositoryProvider).getOrder(id);
});

/// Keeps waiter order lists and details fresh while the screen is mounted.
final orderRealtimeProvider = Provider.autoDispose<void>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    return;
  }

  final channel = client.channel(
    'phase7-orders-${DateTime.now().microsecondsSinceEpoch}',
  );

  void invalidateOrders(PostgresChangePayload payload) {
    ref.invalidate(ordersProvider);
    ref.invalidate(orderProvider);
  }

  for (final table in const ['orders', 'order_fulfillments', 'order_items']) {
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: table,
      callback: invalidateOrders,
    );
  }

  channel.subscribe();
  ref.onDispose(() {
    unawaited(client.removeChannel(channel));
  });
});
