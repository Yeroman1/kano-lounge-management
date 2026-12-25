import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_exception.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/auth_failures.dart';
import '../../production/application/production_providers.dart';
import '../../production/domain/production_models.dart';

class BakerDashboardScreen extends ConsumerWidget {
  const BakerDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final profile = auth.profile;
    final overview = ref.watch(productionOverviewProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Baker Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () {
              ref.invalidate(productionOverviewProvider);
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
          ref.invalidate(productionOverviewProvider);
          await ref.read(productionOverviewProvider.future);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              profile == null
                  ? 'Production overview'
                  : 'Hello, ${profile.fullName}',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Track today\'s bake, pending batches, and ingredient stock.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            const _DashboardQuickActions(),
            const SizedBox(height: 20),
            overview.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => _OverviewError(
                message: _friendlyError(error),
                onRetry: () => ref.invalidate(productionOverviewProvider),
              ),
              data: (data) => _OverviewBody(overview: data),
            ),
          ],
        ),
      ),
    );
  }
}

class _OverviewBody extends StatelessWidget {
  const _OverviewBody({required this.overview});

  final ProductionOverview overview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _MetricCard(
              label: "Today's output",
              value: _trim(overview.actualProducedToday),
              icon: Icons.bakery_dining_outlined,
            ),
            _MetricCard(
              label: 'Products produced',
              value: '${overview.productsProducedToday}',
              icon: Icons.category_outlined,
            ),
            _MetricCard(
              label: 'Pending batches',
              value: '${overview.pendingBatches.length}',
              icon: Icons.pending_actions_outlined,
            ),
            _MetricCard(
              label: "Today's wastage",
              value: _trim(overview.wastageToday),
              icon: Icons.delete_outline,
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text('Ingredient warnings', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        if (overview.lowStockIngredients.isEmpty)
          Card(
            child: ListTile(
              leading: const Icon(Icons.check_circle_outline),
              title: const Text('All ingredients are above their thresholds.'),
            ),
          )
        else
          Card(
            child: Column(
              children: [
                for (final ingredient in overview.lowStockIngredients)
                  ListTile(
                    dense: true,
                    leading: Icon(
                      Icons.warning_amber_outlined,
                      color: colors.error,
                    ),
                    title: Text(ingredient.name),
                    subtitle: Text(
                      '${ingredient.stockLabel} on hand • threshold ${ingredient.thresholdLabel}',
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: Text(
                'Recent production activity',
                style: theme.textTheme.titleMedium,
              ),
            ),
            TextButton(
              onPressed: () => context.go('/baker/production/history'),
              child: const Text('View all'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (overview.recentBatches.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No production activity yet. Create your first batch to get started.',
              ),
            ),
          )
        else
          Card(
            child: Column(
              children: [
                for (final batch in overview.recentBatches)
                  ListTile(
                    dense: true,
                    leading: Icon(_statusIcon(batch.status)),
                    title: Text('${batch.batchCode} • ${batch.productName}'),
                    subtitle: Text(
                      '${batch.status.label} • ${batch.producedDateLabel} • ${batch.bakerName ?? 'Unknown baker'}',
                    ),
                    trailing: Text(
                      batch.status == ProductionBatchStatus.completed
                          ? batch.actualLabel
                          : batch.plannedLabel,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  static IconData _statusIcon(ProductionBatchStatus status) {
    return switch (status) {
      ProductionBatchStatus.draft => Icons.edit_note,
      ProductionBatchStatus.inProgress => Icons.local_fire_department_outlined,
      ProductionBatchStatus.completed => Icons.check_circle_outline,
      ProductionBatchStatus.cancelled => Icons.cancel_outlined,
    };
  }
}

class _DashboardQuickActions extends StatelessWidget {
  const _DashboardQuickActions();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          onPressed: () => context.go('/baker/production'),
          icon: const Icon(Icons.play_circle_outline),
          label: const Text('Production batches'),
        ),
        FilledButton.tonalIcon(
          onPressed: () => context.go('/baker/production/history'),
          icon: const Icon(Icons.history),
          label: const Text('Production history'),
        ),
        FilledButton.tonalIcon(
          onPressed: () => context.go('/baker/ingredients'),
          icon: const Icon(Icons.inventory_2_outlined),
          label: const Text('Ingredient stock'),
        ),
        FilledButton.tonalIcon(
          onPressed: () => context.go('/baker/low-stock'),
          icon: const Icon(Icons.warning_amber_outlined),
          label: const Text('Low stock alerts'),
        ),
        OutlinedButton.icon(
          onPressed: () => context.go('/baker/menu'),
          icon: const Icon(Icons.restaurant_menu),
          label: const Text('Bakery menu'),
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
      width: 160,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: theme.colorScheme.primary),
              const SizedBox(height: 12),
              Text(value, style: theme.textTheme.headlineMedium),
              const SizedBox(height: 4),
              Text(label, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _OverviewError extends StatelessWidget {
  const _OverviewError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.error_outline, size: 36),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

String _friendlyError(Object error) {
  if (error is AuthFailure) {
    return error.message;
  }
  if (error is AppException) {
    return error.message;
  }
  return 'Something went wrong. Please try again.';
}

String _trim(double value) {
  final text = value.toStringAsFixed(3);
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}
