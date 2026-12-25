import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/formatters.dart';
import '../../auth/application/auth_providers.dart';
import '../../reports/application/report_providers.dart';
import '../../reports/domain/report_labels.dart';
import '../../reports/domain/report_models.dart';
import '../../reports/presentation/report_view.dart';
import '../../reports/presentation/widgets/report_states.dart';
import '../../reports/presentation/widgets/report_widgets.dart';

class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  ConsumerState<AdminDashboardScreen> createState() =>
      _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> {
  static const _presets = <String, String>{
    'today': 'Today',
    'this_week': 'This week',
    'this_month': 'This month',
  };

  String _preset = 'this_month';

  ReportQuery get _query => ReportQuery(preset: _preset);

  Future<void> _refresh() async {
    ref.invalidate(overviewReportProvider(_query));
    try {
      await ref.read(overviewReportProvider(_query).future);
    } catch (_) {
      // The watched provider renders the error state.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final overviewAsync = ref.watch(overviewReportProvider(_query));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Reports',
            onPressed: () => context.go('/admin/reports'),
            icon: const Icon(Icons.bar_chart_outlined),
          ),
          IconButton(
            tooltip: 'Inventory dashboard',
            onPressed: () => context.go('/admin/inventory'),
            icon: const Icon(Icons.warehouse_outlined),
          ),
          IconButton(
            tooltip: 'Waiter accounts',
            onPressed: () => context.go('/admin/waiter-accounts'),
            icon: const Icon(Icons.account_balance_wallet_outlined),
          ),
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
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Operations overview',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh dashboard',
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in _presets.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: _preset == entry.key,
                    onSelected: (_) => setState(() => _preset = entry.key),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            _QuickActions(onRefresh: _refresh),
            const SizedBox(height: 12),
            overviewAsync.when(
              loading: () => const ReportLoadingState(
                message: 'Loading dashboard…',
              ),
              error: (error, _) => ReportErrorState(
                error: error,
                title: 'Unable to load dashboard',
                onRetry: () => ref.invalidate(overviewReportProvider(_query)),
              ),
              data: (overview) => _buildOverview(context, overview),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverview(BuildContext context, OverviewReport overview) {
    final theme = Theme.of(context);
    final sales = overview.sales;
    final orders = overview.orders;
    final waiters = overview.waiters;
    final inventory = overview.inventoryLevels;
    final production = overview.production;
    final activity = overview.activity;

    final metrics = <ReportViewMetric>[
      ReportViewMetric('Sales (issued)', formatEtb(sales.summary.totalSales)),
      ReportViewMetric('Orders', '${orders.summary.totalOrders}'),
      ReportViewMetric('Completed orders', '${orders.summary.completedOrders}'),
      ReportViewMetric('Pending orders', '${orders.summary.pendingOrders}'),
      ReportViewMetric(
        'Outstanding waiter debt',
        formatEtb(waiters.summary.totalOutstanding),
      ),
      ReportViewMetric(
        'Low stock items',
        '${inventory.summary.lowStockCount}',
      ),
      ReportViewMetric(
        'Out of stock',
        '${inventory.summary.outOfStockCount}',
      ),
      ReportViewMetric(
        'Completed batches',
        '${production.summary.completedBatches}',
      ),
    ];

    final salesChart = ReportChartData(
      title: 'Sales trend',
      subtitle: 'Issued sales value by bucket (ETB)',
      points: [
        for (final point in sales.series)
          ReportChartPoint(
            label: formatShortDateLabel(point.bucket),
            value: point.sales,
          ),
      ],
    );

    final statusBreakdown = ReportViewBreakdown(
      title: 'Orders by status',
      columns: const ['Status', 'Orders', 'Ordered value (ETB)'],
      rows: [
        for (final row in orders.statusDistribution)
          [
            formatOrderStatus(row.status),
            '${row.orderCount}',
            formatMoney(row.orderedValue),
          ],
      ],
    );

    final productionBreakdown = ReportViewBreakdown(
      title: 'Completed production output',
      columns: const ['Product', 'Batches', 'Actual', 'Wastage', 'Net finished'],
      rows: [
        for (final row in production.products)
          [
            row.productName,
            '${row.batchCount}',
            formatQuantity(row.actualQuantity),
            formatQuantity(row.wastageQuantity),
            formatQuantity(row.netFinishedQuantity),
          ],
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReportMetaBar(meta: overview.meta),
        const SizedBox(height: 12),
        ReportMetricsWrap(metrics: metrics),
        const SizedBox(height: 12),
        ReportChartCard(chart: salesChart),
        const SizedBox(height: 12),
        ReportBreakdownCard(breakdown: statusBreakdown),
        const SizedBox(height: 12),
        _SectionCard(
          title: 'Inventory needing attention',
          icon: Icons.warning_amber_outlined,
          actionLabel: 'Inventory',
          onAction: () => context.go('/admin/inventory/low-stock'),
          child: inventory.attention.isEmpty
              ? Text(
                  'No low-stock or out-of-stock items right now.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              : Column(
                  children: [
                    for (final row in inventory.attention)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          row.isOutOfStock
                              ? Icons.error_outline
                              : Icons.warning_amber_outlined,
                          color: row.isOutOfStock
                              ? theme.colorScheme.error
                              : theme.colorScheme.tertiary,
                        ),
                        title: Text(row.name),
                        subtitle: Text(
                          '${formatItemType(row.itemType)} · ${row.stockStatus}',
                        ),
                        trailing: Text(
                          '${formatQuantity(row.quantityOnHand)} ${row.unitOfMeasure}',
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 12),
        _SectionCard(
          title: 'Waiter outstanding balances',
          icon: Icons.account_balance_wallet_outlined,
          actionLabel: 'Waiter accounts',
          onAction: () => context.go('/admin/waiter-accounts'),
          child: waiters.top.isEmpty
              ? Text(
                  'No waiters with outstanding balances.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              : Column(
                  children: [
                    for (final row in waiters.top)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(row.waiterName),
                        subtitle: Text(
                          row.isActive ? 'Active' : 'Inactive',
                        ),
                        trailing: Text(formatEtb(row.outstandingBalance)),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 12),
        ReportBreakdownCard(breakdown: productionBreakdown),
        const SizedBox(height: 12),
        _SectionCard(
          title: 'Recent orders',
          icon: Icons.receipt_long_outlined,
          actionLabel: 'Orders report',
          onAction: () => context.go('/admin/reports/orders'),
          child: orders.recent.isEmpty
              ? Text(
                  'No orders in this period.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              : Column(
                  children: [
                    for (final order in orders.recent)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('${order.orderNumber} · ${order.waiterName}'),
                        subtitle: Text(
                          '${formatOrderStatus(order.status)} · '
                          '${formatReportDateTime(order.createdAt)}',
                        ),
                        trailing: Text(formatEtb(order.totalAmount)),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 12),
        _SectionCard(
          title: 'Recent activity',
          icon: Icons.history,
          actionLabel: 'Activity report',
          onAction: () => context.go('/admin/reports/activity'),
          child: activity.rows.isEmpty
              ? Text(
                  'No audit events in this period.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              : Column(
                  children: [
                    for (final row in activity.rows)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.bolt_outlined, size: 20),
                        title: Text('${row.actorName} · ${row.action}'),
                        subtitle: Text(
                          '${formatRole(row.actorRole)} · '
                          '${row.entityType}${row.entityId == null ? '' : ' ${row.entityId}'} · '
                          '${formatReportDateTime(row.createdAt)}',
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.onRefresh});

  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Quick actions', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: () => context.go('/admin/employees'),
                  icon: const Icon(Icons.people_outline),
                  label: const Text('Manage employees'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => context.go('/admin/reports'),
                  icon: const Icon(Icons.bar_chart_outlined),
                  label: const Text('Reports'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => context.go('/admin/inventory'),
                  icon: const Icon(Icons.warehouse_outlined),
                  label: const Text('Inventory'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => context.go('/admin/ingredients'),
                  icon: const Icon(Icons.inventory_2_outlined),
                  label: const Text('Manage ingredients'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => context.go('/admin/recipes'),
                  icon: const Icon(Icons.menu_book_outlined),
                  label: const Text('Manage recipes'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => context.go('/admin/bakery-stock'),
                  icon: const Icon(Icons.bakery_dining_outlined),
                  label: const Text('Bakery finished stock'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => context.go('/admin/menu'),
                  icon: const Icon(Icons.restaurant_menu),
                  label: const Text('Manage menu'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => context.go('/admin/waiter-accounts'),
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  label: const Text('Waiter accounts'),
                ),
                OutlinedButton.icon(
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Reload data'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
                if (actionLabel != null && onAction != null)
                  TextButton(
                    onPressed: onAction,
                    child: Text(actionLabel!),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            child,
          ],
        ),
      ),
    );
  }
}
