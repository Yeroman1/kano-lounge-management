import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../domain/report_models.dart';

class ReportsHubScreen extends StatelessWidget {
  const ReportsHubScreen({super.key});

  IconData _iconFor(ReportKey key) => switch (key) {
    ReportKey.sales => Icons.trending_up,
    ReportKey.orders => Icons.receipt_long_outlined,
    ReportKey.products => Icons.restaurant_menu,
    ReportKey.waiters => Icons.room_service_outlined,
    ReportKey.waiterTransactions => Icons.swap_horiz,
    ReportKey.inventoryLevels => Icons.inventory_2_outlined,
    ReportKey.inventoryMovements => Icons.sync_alt,
    ReportKey.inventoryReceipts => Icons.local_shipping_outlined,
    ReportKey.production => Icons.bakery_dining_outlined,
    ReportKey.activity => Icons.history,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
        actions: [
          IconButton(
            tooltip: 'Admin dashboard',
            onPressed: () => context.go('/admin'),
            icon: const Icon(Icons.dashboard_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Reporting workspace', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 6),
                  Text(
                    'Explore operational reports, filter by Addis Ababa '
                    '(EAT) date ranges, and export CSV or PDF files. All '
                    'reports require an administrator account.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (final report in ReportKey.values) ...[
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: theme.colorScheme.primaryContainer,
                  foregroundColor: theme.colorScheme.onPrimaryContainer,
                  child: Icon(_iconFor(report)),
                ),
                title: Text(report.label),
                subtitle: Text(report.description),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go('/admin/reports/${report.wireValue}'),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}
