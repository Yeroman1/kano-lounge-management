import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/application/auth_providers.dart';
import '../../orders/domain/order_models.dart';
import '../../orders/presentation/widgets/order_states.dart';
import '../application/cashier_providers.dart';
import '../domain/cashier_models.dart';

class CashierDashboardScreen extends ConsumerWidget {
  const CashierDashboardScreen({super.key, required this.department});

  final OrderDepartment department;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(cashierRealtimeProvider);
    final profile = ref.watch(authControllerProvider).profile;
    final isBakery = department == OrderDepartment.bakery;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            isBakery ? 'Bakery Cashier Dashboard' : 'Drinks Cashier Dashboard',
          ),
          actions: [
            IconButton(
              tooltip: 'Refresh my role',
              onPressed: () =>
                  ref.read(authControllerProvider.notifier).refreshProfile(),
              icon: const Icon(Icons.refresh),
            ),
            IconButton(
              tooltip: 'Sign out',
              onPressed: () =>
                  ref.read(authControllerProvider.notifier).signOut(),
              icon: const Icon(Icons.logout),
            ),
          ],
          bottom: TabBar(
            tabs: const [
              Tab(icon: Icon(Icons.pending_actions_outlined), text: 'Queue'),
              Tab(icon: Icon(Icons.inventory_2_outlined), text: 'Stock'),
              Tab(
                icon: Icon(Icons.receipt_long_outlined),
                text: 'Transactions',
              ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _QueueTab(department: department),
            _StockTab(department: department),
            _TransactionsTab(department: department),
          ],
        ),
        bottomNavigationBar: profile == null
            ? null
            : SafeArea(
                minimum: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  '${profile.fullName} · ${isBakery ? 'Bakery counter' : 'Drinks counter'}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
      ),
    );
  }
}

class _QueueTab extends ConsumerWidget {
  const _QueueTab({required this.department});

  final OrderDepartment department;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (department: department, query: const CashierQueueQuery());
    final queue = ref.watch(cashierQueueProvider(key));

    return queue.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => OrderErrorState(
        message: friendlyOrderError(error),
        onRetry: () => ref.invalidate(cashierQueueProvider),
      ),
      data: (page) => RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(cashierQueueProvider);
          await ref.read(cashierQueueProvider(key).future);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _QueueSummary(page: page),
            const SizedBox(height: 12),
            if (page.tasks.isEmpty)
              const OrderEmptyState(
                icon: Icons.check_circle_outline,
                title: 'No active department tasks',
                message:
                    'New orders appear here automatically as waiters submit them.',
              )
            else
              for (final task in page.tasks) ...[
                _TaskCard(department: department, task: task),
                const SizedBox(height: 12),
              ],
          ],
        ),
      ),
    );
  }
}

class _QueueSummary extends StatelessWidget {
  const _QueueSummary({required this.page});

  final CashierQueuePage page;

  @override
  Widget build(BuildContext context) {
    final pending = page.tasks
        .where(
          (task) => task.fulfillment.status == OrderFulfillmentStatus.pending,
        )
        .length;
    final preparing = page.tasks
        .where(
          (task) => task.fulfillment.status == OrderFulfillmentStatus.preparing,
        )
        .length;
    final ready = page.tasks
        .where(
          (task) => task.fulfillment.status == OrderFulfillmentStatus.ready,
        )
        .length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: _SummaryMetric(label: 'Pending', value: '$pending'),
            ),
            Expanded(
              child: _SummaryMetric(label: 'Preparing', value: '$preparing'),
            ),
            Expanded(
              child: _SummaryMetric(label: 'Ready', value: '$ready'),
            ),
            Expanded(
              child: _SummaryMetric(label: 'Active', value: '${page.total}'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          value,
          style: theme.textTheme.headlineSmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _TaskCard extends ConsumerStatefulWidget {
  const _TaskCard({required this.department, required this.task});

  final OrderDepartment department;
  final CashierTask task;

  @override
  ConsumerState<_TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends ConsumerState<_TaskCard> {
  bool _busy = false;

  CashierTask get _task => widget.task;

  void _refreshAll() {
    ref.invalidate(cashierQueueProvider);
    ref.invalidate(cashierStockProvider);
    ref.invalidate(cashierTransactionsProvider);
  }

  Future<void> _advanceFulfillment(String status) async {
    await _run(() async {
      await ref
          .read(cashierRepositoryProvider)
          .updateFulfillmentStatus(_task.order.id, widget.department, status);
    }, 'Department status updated.');
  }

  Future<void> _advanceItem(OrderItem item, String status) async {
    await _run(() async {
      await ref
          .read(cashierRepositoryProvider)
          .updateItemStatus(_task.order.id, widget.department, item.id, status);
    }, 'Item status updated.');
  }

  Future<void> _issue() async {
    final issued = await showDialog<bool>(
      context: context,
      builder: (context) =>
          _IssueDialog(task: _task, department: widget.department),
    );
    if (issued == true) {
      _refreshAll();
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Items issued.')));
    }
  }

  Future<void> _run(
    Future<void> Function() action,
    String successMessage,
  ) async {
    setState(() => _busy = true);
    try {
      await action();
      _refreshAll();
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final order = _task.order;
    final fulfillment = _task.fulfillment;
    final isBakery = widget.department == OrderDepartment.bakery;

    return Card(
      clipBehavior: Clip.antiAlias,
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
                      const SizedBox(height: 2),
                      Text(
                        '${order.tableLabel} · ${order.waiterName ?? 'Waiter'}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                OrderStatusChip.forFulfillment(context, fulfillment.status),
              ],
            ),
            if (order.notes != null && order.notes!.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Order note: ${order.notes}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
            const Divider(height: 20),
            for (final item in fulfillment.items) ...[
              _TaskItemRow(
                item: item,
                editable:
                    !isBakery &&
                    fulfillment.status != OrderFulfillmentStatus.issued,
                busy: _busy,
                onPreparing: () => _advanceItem(item, 'preparing'),
                onReady: () => _advanceItem(item, 'ready'),
              ),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 4),
            if (isBakery) _bakeryActions(fulfillment.status),
            if (!isBakery) _drinksActions(fulfillment.status),
          ],
        ),
      ),
    );
  }

  Widget _bakeryActions(OrderFulfillmentStatus status) {
    return switch (status) {
      OrderFulfillmentStatus.pending => _primaryAction(
        label: 'Start preparing',
        icon: Icons.play_arrow_outlined,
        onPressed: _busy ? null : () => _advanceFulfillment('preparing'),
      ),
      OrderFulfillmentStatus.preparing => _primaryAction(
        label: 'Mark all ready',
        icon: Icons.check_outlined,
        onPressed: _busy ? null : () => _advanceFulfillment('ready'),
      ),
      OrderFulfillmentStatus.ready => _primaryAction(
        label: 'Issue items',
        icon: Icons.output_outlined,
        onPressed: _busy ? null : _issue,
      ),
      _ => const SizedBox.shrink(),
    };
  }

  Widget _drinksActions(OrderFulfillmentStatus status) {
    return switch (status) {
      OrderFulfillmentStatus.pending ||
      OrderFulfillmentStatus.preparing => Text(
        'Mark each drink ready before issuing.',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      OrderFulfillmentStatus.ready => _primaryAction(
        label: 'Issue ready items',
        icon: Icons.output_outlined,
        onPressed: _busy ? null : _issue,
      ),
      _ => const SizedBox.shrink(),
    };
  }

  Widget _primaryAction({
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(_busy ? 'Updating...' : label),
      ),
    );
  }
}

class _TaskItemRow extends StatelessWidget {
  const _TaskItemRow({
    required this.item,
    required this.editable,
    required this.busy,
    required this.onPreparing,
    required this.onReady,
  });

  final OrderItem item;
  final bool editable;
  final bool busy;
  final VoidCallback onPreparing;
  final VoidCallback onReady;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ItemThumbnail(imageUrl: item.imageUrl),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.productName,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  OrderStatusChip.forFulfillment(context, item.status),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '${item.quantityLabel} · ${item.lineTotalLabel}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (item.issuedQuantity > 0 && !item.isFullyIssued)
                Text(
                  'Issued ${item.issuedQuantityLabel}, '
                  '${item.outstandingQuantityLabel} outstanding',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.tertiary,
                  ),
                ),
              if (item.note != null && item.note!.trim().isNotEmpty)
                Text(
                  'Note: ${item.note}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              if (editable &&
                  item.status == OrderFulfillmentStatus.pending) ...[
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: busy ? null : onPreparing,
                  icon: const Icon(Icons.play_arrow, size: 18),
                  label: const Text('Start'),
                ),
              ],
              if (editable &&
                  item.status == OrderFulfillmentStatus.preparing) ...[
                const SizedBox(height: 6),
                FilledButton.tonalIcon(
                  onPressed: busy ? null : onReady,
                  icon: const Icon(Icons.check, size: 18),
                  label: const Text('Mark ready'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ItemThumbnail extends StatelessWidget {
  const _ItemThumbnail({required this.imageUrl});

  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 52,
        height: 52,
        child: imageUrl == null
            ? Container(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: const Icon(Icons.local_cafe_outlined),
              )
            : Image.network(
                imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Container(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: const Icon(Icons.local_cafe_outlined),
                ),
              ),
      ),
    );
  }
}

class _IssueDialog extends ConsumerStatefulWidget {
  const _IssueDialog({required this.task, required this.department});

  final CashierTask task;
  final OrderDepartment department;

  @override
  ConsumerState<_IssueDialog> createState() => _IssueDialogState();
}

class _IssueDialogState extends ConsumerState<_IssueDialog> {
  final _formKey = GlobalKey<FormState>();
  final _controllers = <String, TextEditingController>{};
  final _idempotencyKey = newCashierIssueKey();
  bool _busy = false;
  String? _error;

  List<OrderItem> get _issuableItems => widget.task.fulfillment.items
      .where(
        (item) =>
            item.status != OrderFulfillmentStatus.cancelled &&
            !item.isFullyIssued,
      )
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    for (final item in _issuableItems) {
      _controllers[item.id] = TextEditingController(
        text: item.outstandingQuantityLabel,
      );
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final inputs = <CashierIssueItemInput>[];
    for (final item in _issuableItems) {
      final quantity = double.tryParse(
        _controllers[item.id]?.text.trim() ?? '',
      );
      if (quantity == null || quantity <= 0) {
        continue;
      }
      inputs.add(
        CashierIssueItemInput(orderItemId: item.id, quantity: quantity),
      );
    }

    if (inputs.isEmpty) {
      setState(() => _error = 'Enter at least one quantity to issue.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await ref
          .read(cashierRepositoryProvider)
          .issueFulfillment(
            widget.task.order.id,
            widget.department,
            idempotencyKey: _idempotencyKey,
            items: inputs,
          );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _error = friendlyOrderError(error);
      });
      if (orderErrorRequiresSignOut(error)) {
        ref.read(authControllerProvider.notifier).signOut();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _issuableItems;

    return AlertDialog(
      title: Text('Issue ${widget.task.order.orderNumber}'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Confirm the quantities handed to '
                '${widget.task.order.waiterName ?? 'the waiter'}.',
              ),
              const SizedBox(height: 12),
              if (items.isEmpty)
                const Text('There are no outstanding items to issue.')
              else
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        for (final item in items) ...[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item.productName),
                                    Text(
                                      'Outstanding ${item.outstandingQuantityLabel} '
                                      '${item.unitOfMeasure}',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              SizedBox(
                                width: 100,
                                child: TextFormField(
                                  controller: _controllers[item.id],
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: const InputDecoration(
                                    labelText: 'Quantity',
                                    isDense: true,
                                  ),
                                  validator: (value) {
                                    final quantity = double.tryParse(
                                      value?.trim() ?? '',
                                    );
                                    if (quantity == null || quantity < 0) {
                                      return 'Invalid';
                                    }
                                    if (quantity > item.outstandingQuantity) {
                                      return 'Too high';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy || items.isEmpty ? null : _submit,
          child: Text(_busy ? 'Issuing...' : 'Issue items'),
        ),
      ],
    );
  }
}

class _StockTab extends ConsumerWidget {
  const _StockTab({required this.department});

  final OrderDepartment department;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stock = ref.watch(cashierStockProvider(department));

    return stock.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => OrderErrorState(
        message: friendlyOrderError(error),
        onRetry: () => ref.invalidate(cashierStockProvider),
      ),
      data: (items) => RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(cashierStockProvider);
          await ref.read(cashierStockProvider(department).future);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            if (items.isEmpty)
              const OrderEmptyState(
                icon: Icons.inventory_2_outlined,
                title: 'No stock items configured',
                message:
                    'Stock appears here when products or ingredients are set up.',
              )
            else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${items.where((item) => item.isLowStock).length} low stock',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => context.go(
                      department == OrderDepartment.bakery
                          ? '/bakery-cashier/low-stock'
                          : '/drinks-cashier/low-stock',
                    ),
                    icon: const Icon(Icons.warning_amber_outlined, size: 18),
                    label: const Text('Alerts'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final item in items) ...[
                _StockCard(item: item),
                const SizedBox(height: 8),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _StockCard extends StatelessWidget {
  const _StockCard({required this.item});

  final CashierStockItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: item.isLowStock
              ? colors.errorContainer
              : colors.primaryContainer,
          foregroundColor: item.isLowStock
              ? colors.onErrorContainer
              : colors.onPrimaryContainer,
          child: Icon(
            item.itemType == CashierStockItemType.product
                ? Icons.bakery_dining_outlined
                : Icons.local_drink_outlined,
          ),
        ),
        title: Text(item.name),
        subtitle: Text(
          '${item.itemType.label} · Low threshold ${item.thresholdLabel}',
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(item.quantityLabel, style: theme.textTheme.titleMedium),
            if (item.isLowStock)
              Text(
                'Low stock',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.error,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TransactionsTab extends ConsumerStatefulWidget {
  const _TransactionsTab({required this.department});

  final OrderDepartment department;

  @override
  ConsumerState<_TransactionsTab> createState() => _TransactionsTabState();
}

class _TransactionsTabState extends ConsumerState<_TransactionsTab> {
  int _page = 1;

  @override
  Widget build(BuildContext context) {
    final key = (department: widget.department, page: _page);
    final transactions = ref.watch(cashierTransactionsProvider(key));

    return transactions.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => OrderErrorState(
        message: friendlyOrderError(error),
        onRetry: () => ref.invalidate(cashierTransactionsProvider),
      ),
      data: (page) => RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(cashierTransactionsProvider);
          await ref.read(cashierTransactionsProvider(key).future);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            if (page.transactions.isEmpty)
              const OrderEmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'No transactions yet',
                message:
                    'Issued orders will be recorded here with their quantities.',
              )
            else
              for (final transaction in page.transactions) ...[
                _TransactionCard(transaction: transaction),
                const SizedBox(height: 8),
              ],
            if (page.totalPages > 1) ...[
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton(
                    onPressed: _page <= 1
                        ? null
                        : () => setState(() => _page -= 1),
                    child: const Text('Previous'),
                  ),
                  const SizedBox(width: 12),
                  Text('Page ${page.page} of ${page.totalPages}'),
                  const SizedBox(width: 12),
                  OutlinedButton(
                    onPressed: _page >= page.totalPages
                        ? null
                        : () => setState(() => _page += 1),
                    child: const Text('Next'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TransactionCard extends StatelessWidget {
  const _TransactionCard({required this.transaction});

  final CashierTransaction transaction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: colors.tertiaryContainer,
          foregroundColor: colors.onTertiaryContainer,
          child: const Icon(Icons.receipt_long_outlined),
        ),
        title: Text(transaction.orderNumber),
        subtitle: Text(
          '${transaction.createdLabel} · '
          '${transaction.issuedByName ?? 'Cashier'}',
        ),
        trailing: Text(
          transaction.totalLabel,
          style: theme.textTheme.titleSmall?.copyWith(color: colors.primary),
        ),
        children: [
          for (final item in transaction.items)
            ListTile(
              dense: true,
              title: Text(item.productName),
              subtitle: Text(item.quantityLabel),
              trailing: Text(item.lineTotalLabel),
            ),
        ],
      ),
    );
  }
}
