import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/application/auth_providers.dart';
import '../../ledger/application/ledger_providers.dart';
import '../../ledger/presentation/widgets/ledger_entry_tile.dart';
import '../../ledger/presentation/widgets/ledger_states.dart';
import '../../ledger/presentation/widgets/waiter_balance_card.dart';
import '../../orders/application/order_providers.dart';
import '../../orders/domain/order_models.dart';
import '../../orders/presentation/widgets/order_card.dart';
import '../../orders/presentation/widgets/order_states.dart';

class WaiterDashboardScreen extends ConsumerWidget {
  const WaiterDashboardScreen({super.key});

  static const _query = OrderListQuery(pageSize: 50);
  static const _historyQuery = OrderListQuery(
    view: OrderListView.history,
    pageSize: 50,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(orderRealtimeProvider);
    ref.watch(ledgerRealtimeProvider);
    final theme = Theme.of(context);
    final auth = ref.watch(authControllerProvider);
    final orders = ref.watch(ordersProvider(_query));
    final historyOrders = ref.watch(ordersProvider(_historyQuery));
    final account = ref.watch(myAccountProvider);
    final profile = auth.profile;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Waiter Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () {
              ref.invalidate(ordersProvider);
              ref.read(authControllerProvider.notifier).refreshProfile();
            },
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(ordersProvider);
          await ref.read(ordersProvider(_query).future);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Text(
              profile == null ? 'Order overview' : 'Hello, ${profile.fullName}',
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Take orders, follow bakery and drinks progress, and serve your '
              'tables.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => context.push('/waiter/orders/new'),
                  icon: const Icon(Icons.add),
                  label: const Text('New order'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => context.go('/waiter/orders'),
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text('Active orders'),
                ),
                OutlinedButton.icon(
                  onPressed: () => context.go('/waiter/orders?view=history'),
                  icon: const Icon(Icons.history),
                  label: const Text('Order history'),
                ),
                OutlinedButton.icon(
                  onPressed: () => context.go('/waiter/menu'),
                  icon: const Icon(Icons.restaurant_menu),
                  label: const Text('View menu'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            orders.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => OrderErrorState(
                message: friendlyOrderError(error),
                onRetry: () => ref.invalidate(ordersProvider),
              ),
              data: (page) {
                final readyToCollect = page.orders
                    .where((order) => order.canCollect)
                    .length;
                final pendingCount = page.orders
                    .where((order) => order.status == OrderStatus.open)
                    .length;
                final servedCount =
                    historyOrders.valueOrNull?.orders
                        .where((order) => order.status == OrderStatus.served)
                        .length ??
                    0;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _MetricCard(
                          label: 'Active orders',
                          value: '${page.total}',
                          icon: Icons.receipt_long_outlined,
                        ),
                        _MetricCard(
                          label: 'Pending orders',
                          value: '$pendingCount',
                          icon: Icons.schedule_outlined,
                        ),
                        _MetricCard(
                          label: 'Ready to collect',
                          value: '$readyToCollect',
                          icon: Icons.shopping_bag_outlined,
                        ),
                        _MetricCard(
                          label: 'Served orders',
                          value: '$servedCount',
                          icon: Icons.check_circle_outline,
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Active orders',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        TextButton(
                          onPressed: () => context.go('/waiter/orders'),
                          child: const Text('View all'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (page.orders.isEmpty)
                      OrderEmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: 'No active orders',
                        message:
                            'Create an order for a table to start tracking its '
                            'bakery and drinks progress.',
                        action: FilledButton.icon(
                          onPressed: () => context.push('/waiter/orders/new'),
                          icon: const Icon(Icons.add),
                          label: const Text('Create an order'),
                        ),
                      )
                    else
                      for (final order in page.orders.take(5)) ...[
                        OrderCard(
                          order: order,
                          onTap: () =>
                              context.push('/waiter/orders/${order.id}'),
                        ),
                        const SizedBox(height: 8),
                      ],
                  ],
                );
              },
            ),
            const SizedBox(height: 24),
            account.when(
              loading: () => const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 12),
                      Text('Loading account balance...'),
                    ],
                  ),
                ),
              ),
              error: (error, _) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline),
                      const SizedBox(width: 12),
                      Expanded(child: Text(friendlyLedgerError(error))),
                      TextButton(
                        onPressed: () => ref.invalidate(myAccountProvider),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (detail) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WaiterBalanceCard(
                    account: detail.account,
                    compact: true,
                    onViewAccount: () => context.go('/waiter/account'),
                  ),
                  if (detail.recentTransactions.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Recent account activity',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        TextButton(
                          onPressed: () => context.go('/waiter/account'),
                          child: const Text('View all'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    for (final transaction in detail.recentTransactions.take(
                      3,
                    )) ...[
                      LedgerEntryTile(transaction: transaction),
                      const SizedBox(height: 8),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 160,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: theme.colorScheme.primary),
              const SizedBox(height: 12),
              Text(value, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 2),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
