import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_exception.dart';
import '../../auth/domain/auth_failures.dart';
import '../application/production_providers.dart';
import '../domain/production_models.dart';

class ProductionHistoryScreen extends ConsumerStatefulWidget {
  const ProductionHistoryScreen({super.key});

  @override
  ConsumerState<ProductionHistoryScreen> createState() =>
      _ProductionHistoryScreenState();
}

class _ProductionHistoryScreenState
    extends ConsumerState<ProductionHistoryScreen> {
  ProductionBatchStatus? _status;

  ProductionQuery get _query => ProductionQuery(status: _status, pageSize: 100);

  @override
  Widget build(BuildContext context) {
    final batches = ref.watch(productionBatchesProvider(_query));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Production history'),
        leading: IconButton(
          tooltip: 'Back to production',
          onPressed: () => context.go('/baker/production'),
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(productionBatchesProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(productionBatchesProvider);
          await ref.read(productionBatchesProvider(_query).future);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            DropdownButtonFormField<ProductionBatchStatus?>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Status filter'),
              items: const [
                DropdownMenuItem(value: null, child: Text('All statuses')),
                DropdownMenuItem(
                  value: ProductionBatchStatus.draft,
                  child: Text('Draft'),
                ),
                DropdownMenuItem(
                  value: ProductionBatchStatus.inProgress,
                  child: Text('In progress'),
                ),
                DropdownMenuItem(
                  value: ProductionBatchStatus.completed,
                  child: Text('Completed'),
                ),
                DropdownMenuItem(
                  value: ProductionBatchStatus.cancelled,
                  child: Text('Cancelled'),
                ),
              ],
              onChanged: (value) => setState(() => _status = value),
            ),
            const SizedBox(height: 16),
            batches.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => _HistoryError(
                message: _friendlyError(error),
                onRetry: () => ref.invalidate(productionBatchesProvider),
              ),
              data: (page) {
                if (page.batches.isEmpty) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('No production history matches this filter.'),
                    ),
                  );
                }

                return Card(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      headingRowColor: WidgetStatePropertyAll(
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                      ),
                      columns: const [
                        DataColumn(label: Text('Batch')),
                        DataColumn(label: Text('Product')),
                        DataColumn(label: Text('Planned')),
                        DataColumn(label: Text('Actual')),
                        DataColumn(label: Text('Wasted')),
                        DataColumn(label: Text('Production date')),
                        DataColumn(label: Text('Baker')),
                        DataColumn(label: Text('Status')),
                      ],
                      rows: [
                        for (final batch in page.batches)
                          DataRow(
                            cells: [
                              DataCell(Text(batch.batchCode)),
                              DataCell(Text(batch.productName)),
                              DataCell(Text(batch.plannedLabel)),
                              DataCell(
                                Text(
                                  batch.status ==
                                          ProductionBatchStatus.completed
                                      ? batch.actualLabel
                                      : '—',
                                ),
                              ),
                              DataCell(
                                Text(
                                  batch.status ==
                                          ProductionBatchStatus.completed
                                      ? batch.wastageLabel
                                      : '—',
                                ),
                              ),
                              DataCell(Text(batch.producedDateLabel)),
                              DataCell(
                                Text(batch.bakerName ?? 'Unknown baker'),
                              ),
                              DataCell(
                                _HistoryStatusChip(status: batch.status),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryStatusChip extends StatelessWidget {
  const _HistoryStatusChip({required this.status});

  final ProductionBatchStatus status;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (background, foreground) = switch (status) {
      ProductionBatchStatus.draft => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
      ProductionBatchStatus.inProgress => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      ProductionBatchStatus.completed => (
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      ProductionBatchStatus.cancelled => (
        colors.errorContainer,
        colors.onErrorContainer,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.label,
        style: Theme.of(
          context,
        ).textTheme.labelSmall?.copyWith(color: foreground),
      ),
    );
  }
}

class _HistoryError extends StatelessWidget {
  const _HistoryError({required this.message, required this.onRetry});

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
