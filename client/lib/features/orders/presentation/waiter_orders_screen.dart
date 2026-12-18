import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../application/order_providers.dart';
import '../domain/order_models.dart';
import 'widgets/order_card.dart';
import 'widgets/order_states.dart';

class WaiterOrdersScreen extends ConsumerStatefulWidget {
  const WaiterOrdersScreen({
    super.key,
    this.initialView = OrderListView.active,
  });

  final OrderListView initialView;

  @override
  ConsumerState<WaiterOrdersScreen> createState() => _WaiterOrdersScreenState();
}

class _WaiterOrdersScreenState extends ConsumerState<WaiterOrdersScreen> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  late OrderListView _view;
  String _search = '';

  OrderListQuery get _query =>
      OrderListQuery(view: _view, search: _search, pageSize: 50);

  @override
  void initState() {
    super.initState();
    _view = widget.initialView;
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) {
        return;
      }
      setState(() => _search = value.trim());
    });
  }

  Future<void> _refresh() async {
    ref.invalidate(ordersProvider);
    await ref.read(ordersProvider(_query).future);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(orderRealtimeProvider);
    final orders = ref.watch(ordersProvider(_query));

    return Scaffold(
      appBar: AppBar(
        title: Text('${_view.label} orders'),
        actions: [
          IconButton(
            tooltip: 'Refresh orders',
            onPressed: () => ref.invalidate(ordersProvider),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'New order',
            onPressed: () => context.push('/waiter/orders/new'),
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            SegmentedButton<OrderListView>(
              segments: const [
                ButtonSegment(
                  value: OrderListView.active,
                  label: Text('Active'),
                  icon: Icon(Icons.pending_actions_outlined),
                ),
                ButtonSegment(
                  value: OrderListView.history,
                  label: Text('History'),
                  icon: Icon(Icons.history),
                ),
              ],
              selected: {_view},
              onSelectionChanged: (selection) {
                setState(() => _view = selection.first);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                labelText: 'Search order number or table',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                        },
                        icon: const Icon(Icons.clear),
                      ),
              ),
            ),
            const SizedBox(height: 16),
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
                if (page.orders.isEmpty) {
                  return OrderEmptyState(
                    icon: _view == OrderListView.active
                        ? Icons.receipt_long_outlined
                        : Icons.history,
                    title: _view == OrderListView.active
                        ? 'No active orders'
                        : 'No order history yet',
                    message: _search.isEmpty
                        ? _view == OrderListView.active
                              ? 'Create an order to start tracking its bakery and drinks progress.'
                              : 'Served and cancelled orders will appear here.'
                        : 'No orders match your search.',
                    action: _view == OrderListView.active && _search.isEmpty
                        ? FilledButton.icon(
                            onPressed: () => context.push('/waiter/orders/new'),
                            icon: const Icon(Icons.add),
                            label: const Text('Create an order'),
                          )
                        : null,
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${page.total} ${page.total == 1 ? 'order' : 'orders'}',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final order in page.orders) ...[
                      OrderCard(
                        order: order,
                        onTap: () => context.push('/waiter/orders/${order.id}'),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
