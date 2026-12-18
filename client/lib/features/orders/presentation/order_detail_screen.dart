import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/application/auth_providers.dart';
import '../application/order_providers.dart';
import '../domain/order_models.dart';
import 'widgets/order_states.dart';

class OrderDetailScreen extends ConsumerStatefulWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends ConsumerState<OrderDetailScreen> {
  bool _busy = false;

  Future<void> _runAction({
    required String title,
    required String message,
    required String successMessage,
    required Future<CustomerOrder> Function() action,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }

    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(orderProvider);
      ref.invalidate(ordersProvider);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(friendlyOrderError(error))));
      if (orderErrorRequiresSignOut(error)) {
        ref.read(authControllerProvider.notifier).signOut();
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _collect(CustomerOrder order) {
    return _runAction(
      title: 'Mark order collected?',
      message:
          'Confirm that every ready item for ${order.orderNumber} has been '
          'collected from the bakery and drinks counters.',
      successMessage: '${order.orderNumber} marked collected.',
      action: () => ref.read(orderRepositoryProvider).collectOrder(order.id),
    );
  }

  Future<void> _serve(CustomerOrder order) {
    return _runAction(
      title: 'Mark order served?',
      message:
          'Confirm that ${order.orderNumber} has been delivered to '
          '${order.tableLabel}.',
      successMessage: '${order.orderNumber} marked served.',
      action: () => ref.read(orderRepositoryProvider).serveOrder(order.id),
    );
  }

  Future<void> _cancel(CustomerOrder order) async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel order?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cancel ${order.orderNumber} before departments start preparing.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLength: 500,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Reason (optional)',
                hintText: 'For example: customer changed mind',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep order'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Cancel order'),
          ),
        ],
      ),
    );
    final reason = controller.text.trim();
    controller.dispose();
    if (confirmed != true || !mounted) {
      return;
    }

    setState(() => _busy = true);
    try {
      await ref
          .read(orderRepositoryProvider)
          .cancelOrder(order.id, reason: reason.isEmpty ? null : reason);
      ref.invalidate(orderProvider);
      ref.invalidate(ordersProvider);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${order.orderNumber} cancelled.')),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(friendlyOrderError(error))));
      if (orderErrorRequiresSignOut(error)) {
        ref.read(authControllerProvider.notifier).signOut();
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(orderRealtimeProvider);
    final order = ref.watch(orderProvider(widget.orderId));

    return Scaffold(
      appBar: AppBar(
        title: Text(order.valueOrNull?.orderNumber ?? 'Order details'),
        actions: [
          IconButton(
            tooltip: 'Refresh order',
            onPressed: () => ref.invalidate(orderProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: order.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => OrderErrorState(
          message: friendlyOrderError(error),
          onRetry: () => ref.invalidate(orderProvider),
        ),
        data: (value) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(orderProvider);
            await ref.read(orderProvider(widget.orderId).future);
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              _OrderHeader(order: value),
              if (value.canCollect) ...[
                const SizedBox(height: 16),
                _ActionPanel(
                  icon: Icons.shopping_bag_outlined,
                  title: 'Ready for collection',
                  message:
                      'All active departments have marked their items ready. '
                      'Collect the items before serving the table.',
                  buttonLabel: _busy ? 'Updating...' : 'Mark collected',
                  onPressed: _busy ? null : () => _collect(value),
                ),
              ],
              if (value.canServe) ...[
                const SizedBox(height: 16),
                _ActionPanel(
                  icon: Icons.room_service_outlined,
                  title: 'Ready to serve',
                  message:
                      'The order has been collected. Mark it served once '
                      'everything has reached the table.',
                  buttonLabel: _busy ? 'Updating...' : 'Mark served',
                  onPressed: _busy ? null : () => _serve(value),
                ),
              ],
              if (value.status == OrderStatus.open ||
                  value.status == OrderStatus.inProgress) ...[
                const SizedBox(height: 16),
                const _WaitingPanel(),
              ],
              if (value.canCancel) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : () => _cancel(value),
                    icon: const Icon(Icons.cancel_outlined),
                    label: const Text('Cancel order'),
                  ),
                ),
              ],
              if (value.status == OrderStatus.served) ...[
                const SizedBox(height: 16),
                const _ClosedPanel(
                  icon: Icons.check_circle_outline,
                  message: 'This order has been served.',
                ),
              ],
              if (value.status == OrderStatus.cancelled) ...[
                const SizedBox(height: 16),
                const _ClosedPanel(
                  icon: Icons.cancel_outlined,
                  message: 'This order was cancelled.',
                ),
              ],
              const SizedBox(height: 24),
              Text(
                'Department progress',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (value.fulfillments.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'Department details are not available for this order.',
                    ),
                  ),
                )
              else
                for (final fulfillment in value.fulfillments) ...[
                  _FulfillmentCard(fulfillment: fulfillment),
                  const SizedBox(height: 8),
                ],
              if (value.notes != null && value.notes!.trim().isNotEmpty) ...[
                const SizedBox(height: 16),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.notes_outlined),
                    title: const Text('Order notes'),
                    subtitle: Text(value.notes!),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => context.go('/waiter/orders'),
                icon: const Icon(Icons.list_alt),
                label: const Text('Back to orders'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrderHeader extends StatelessWidget {
  const _OrderHeader({required this.order});

  final CustomerOrder order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        order.orderNumber,
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${order.tableLabel} • ${order.createdLabel}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                OrderStatusChip.forOrder(context, order),
              ],
            ),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(
                  child: _HeaderMetric(
                    label: 'Items',
                    value: order.itemCountLabel,
                  ),
                ),
                Expanded(
                  child: _HeaderMetric(
                    label: 'Waiter',
                    value: order.waiterName ?? 'You',
                  ),
                ),
                Expanded(
                  child: _HeaderMetric(
                    label: 'Total',
                    value: order.totalLabel,
                    emphasize: true,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderMetric extends StatelessWidget {
  const _HeaderMetric({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          overflow: TextOverflow.ellipsis,
          style: emphasize
              ? theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                )
              : theme.textTheme.bodyMedium,
        ),
      ],
    );
  }
}

class _FulfillmentCard extends StatelessWidget {
  const _FulfillmentCard({required this.fulfillment});

  final OrderFulfillment fulfillment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  fulfillment.department == OrderDepartment.bakery
                      ? Icons.bakery_dining_outlined
                      : Icons.local_cafe_outlined,
                  color: colors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    fulfillment.department.label,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                OrderStatusChip.forFulfillment(context, fulfillment.status),
              ],
            ),
            if (fulfillment.handledByName != null) ...[
              const SizedBox(height: 4),
              Text(
                'Handled by ${fulfillment.handledByName}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 8),
            for (final item in fulfillment.items) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${item.quantityLabel} × ${item.productName}',
                          style: theme.textTheme.bodyMedium,
                        ),
                        if (item.note != null && item.note!.trim().isNotEmpty)
                          Text(
                            'Note: ${item.note}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        if (item.issuedQuantity > 0)
                          Text(
                            item.isFullyIssued
                                ? 'Issued ${item.issuedQuantityLabel}'
                                : 'Issued ${item.issuedQuantityLabel} of '
                                      '${item.quantityLabel}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.tertiary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      OrderStatusChip.forFulfillment(context, item.status),
                      const SizedBox(height: 4),
                      Text(
                        item.lineTotalLabel,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActionPanel extends StatelessWidget {
  const _ActionPanel({
    required this.icon,
    required this.title,
    required this.message,
    required this.buttonLabel,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String message;
  final String buttonLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: theme.colorScheme.onPrimaryContainer),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: onPressed, child: Text(buttonLabel)),
          ],
        ),
      ),
    );
  }
}

class _WaitingPanel extends StatelessWidget {
  const _WaitingPanel();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: ListTile(
        leading: Icon(Icons.soup_kitchen_outlined),
        title: Text('Waiting for department updates'),
        subtitle: Text(
          'Fresh updates appear automatically as bakery and drinks staff '
          'prepare the items.',
        ),
      ),
    );
  }
}

class _ClosedPanel extends StatelessWidget {
  const _ClosedPanel({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(leading: Icon(icon), title: Text(message)),
    );
  }
}
