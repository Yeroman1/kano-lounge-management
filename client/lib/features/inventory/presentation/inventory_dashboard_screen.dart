import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../application/inventory_providers.dart';
import '../domain/inventory_models.dart';
import 'inventory_ui_helpers.dart';

class InventoryDashboardScreen extends ConsumerWidget {
  const InventoryDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(inventorySummaryProvider);
    final alerts = ref.watch(
      inventoryLowStockProvider(const LowStockQuery(status: 'active')),
    );
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Inventory management'),
        leading: IconButton(
          tooltip: 'Back to dashboard',
          onPressed: () => context.go('/admin'),
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(inventorySummaryProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(inventorySummaryProvider);
          ref.invalidate(inventoryLowStockProvider);
          await ref.read(inventorySummaryProvider.future);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            summary.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => InventoryErrorCard(
                message: inventoryErrorText(error),
                onRetry: () => ref.invalidate(inventorySummaryProvider),
              ),
              data: (data) => _SummarySection(summary: data),
            ),
            const SizedBox(height: 16),
            Text('Quick actions', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            const _QuickActions(),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Active low stock alerts',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                TextButton(
                  onPressed: () => context.go('/admin/inventory/low-stock'),
                  child: const Text('View all'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            alerts.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => InventoryErrorCard(
                message: inventoryErrorText(error),
                onRetry: () => ref.invalidate(inventoryLowStockProvider),
              ),
              data: (rows) {
                if (rows.isEmpty) {
                  return const Card(
                    child: ListTile(
                      leading: Icon(Icons.check_circle_outline),
                      title: Text('No active low stock alerts.'),
                    ),
                  );
                }
                return Card(
                  child: Column(
                    children: [
                      for (final alert in rows.take(5))
                        LowStockAlertTile(alert: alert),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Recent movements',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                TextButton(
                  onPressed: () => context.go('/admin/inventory/movements'),
                  child: const Text('View all'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            summary.maybeWhen(
              data: (data) {
                if (data.recentMovements.isEmpty) {
                  return const InventoryEmptyCard(
                    icon: Icons.swap_vert,
                    title: 'No stock movements yet',
                    message: 'Receipts, production and adjustments appear here.',
                  );
                }
                return Card(
                  child: Column(
                    children: [
                      for (final movement in data.recentMovements)
                        StockMovementTile(movement: movement),
                    ],
                  ),
                );
              },
              orElse: () => const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummarySection extends StatelessWidget {
  const _SummarySection({required this.summary});

  final InventorySummary summary;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        _MetricCard(
          label: 'Ingredients',
          value: '${summary.activeIngredients}/${summary.totalIngredients} active',
          icon: Icons.inventory_2_outlined,
        ),
        _MetricCard(
          label: 'Low stock items',
          value:
              '${summary.lowStockIngredients} ingredients, ${summary.lowStockProducts} products',
          icon: Icons.warning_amber_outlined,
        ),
        _MetricCard(
          label: 'Active alerts',
          value: '${summary.activeAlerts}',
          icon: Icons.notifications_active_outlined,
        ),
        _MetricCard(
          label: 'Categories',
          value: '${summary.totalCategories}',
          icon: Icons.category_outlined,
        ),
        _MetricCard(
          label: 'Stock valuation',
          value: summary.valuationLabel,
          icon: Icons.payments_outlined,
        ),
        _MetricCard(
          label: 'Finished products',
          value: '${summary.totalFinishedProducts}',
          icon: Icons.bakery_dining_outlined,
        ),
      ],
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          onPressed: () => context.go('/admin/inventory/receiving'),
          icon: const Icon(Icons.move_to_inbox_outlined),
          label: const Text('Stock receiving'),
        ),
        FilledButton.tonalIcon(
          onPressed: () => context.go('/admin/ingredients'),
          icon: const Icon(Icons.inventory_2_outlined),
          label: const Text('Ingredients'),
        ),
        FilledButton.tonalIcon(
          onPressed: () => context.go('/admin/inventory/categories'),
          icon: const Icon(Icons.category_outlined),
          label: const Text('Categories'),
        ),
        FilledButton.tonalIcon(
          onPressed: () => context.go('/admin/bakery-stock'),
          icon: const Icon(Icons.bakery_dining_outlined),
          label: const Text('Finished stock'),
        ),
        FilledButton.tonalIcon(
          onPressed: () => context.go('/admin/inventory/movements'),
          icon: const Icon(Icons.swap_vert),
          label: const Text('Movements'),
        ),
        FilledButton.tonalIcon(
          onPressed: () => context.go('/admin/inventory/valuation'),
          icon: const Icon(Icons.payments_outlined),
          label: const Text('Valuation'),
        ),
        OutlinedButton.icon(
          onPressed: () => context.go('/admin/inventory/low-stock'),
          icon: const Icon(Icons.warning_amber_outlined),
          label: const Text('Low stock'),
        ),
      ],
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
      width: 170,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: theme.colorScheme.primary),
              const SizedBox(height: 12),
              Text(value, style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(label, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
