import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../application/inventory_providers.dart';
import 'inventory_ui_helpers.dart';

class InventoryValuationScreen extends ConsumerWidget {
  const InventoryValuationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final valuation = ref.watch(inventoryValuationProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Stock valuation'),
        leading: IconButton(
          tooltip: 'Back to inventory',
          onPressed: () => context.go('/admin/inventory'),
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(inventoryValuationProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(inventoryValuationProvider);
          await ref.read(inventoryValuationProvider.future);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            valuation.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => InventoryErrorCard(
                message: inventoryErrorText(error),
                onRetry: () => ref.invalidate(inventoryValuationProvider),
              ),
              data: (data) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _MetricCard(
                          label: 'Total ingredient value',
                          value: data.totalValueLabel,
                          icon: Icons.payments_outlined,
                        ),
                        _MetricCard(
                          label: 'Items valued',
                          value: '${data.itemsWithCost}/${data.totalItems}',
                          icon: Icons.inventory_2_outlined,
                        ),
                        _MetricCard(
                          label: 'Missing costs',
                          value: '${data.itemsMissingCost}',
                          icon: Icons.help_outline,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Ingredient stock valuation',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Uses weighted-average cost when available, otherwise '
                      'latest receipt cost. Finished products are excluded in '
                      'this phase.',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    if (data.items.isEmpty)
                      const InventoryEmptyCard(
                        icon: Icons.payments_outlined,
                        title: 'No ingredient stock to value',
                        message:
                            'Valuation appears once ingredients are configured.',
                      )
                    else
                      Card(
                        child: Column(
                          children: [
                            for (final item in data.items)
                              ListTile(
                                dense: true,
                                title: Text(item.name),
                                subtitle: Text(
                                  '${item.quantityLabel} • ${item.unitCostLabel} '
                                  '• ${item.costSourceLabel}',
                                ),
                                trailing: Text(
                                  item.valueLabel,
                                  style: theme.textTheme.titleSmall,
                                ),
                              ),
                          ],
                        ),
                      ),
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
      width: 180,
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
