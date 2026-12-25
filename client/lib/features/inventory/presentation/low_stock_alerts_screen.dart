import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/domain/app_role.dart';
import '../application/inventory_providers.dart';
import '../domain/inventory_models.dart';
import 'inventory_ui_helpers.dart';

class LowStockAlertsScreen extends ConsumerStatefulWidget {
  const LowStockAlertsScreen({super.key, required this.role});

  final AppRole role;

  @override
  ConsumerState<LowStockAlertsScreen> createState() =>
      _LowStockAlertsScreenState();
}

class _LowStockAlertsScreenState extends ConsumerState<LowStockAlertsScreen> {
  String _itemType = 'all';

  LowStockQuery get _query => LowStockQuery(
    status: 'active',
    itemType: _itemType == 'all' ? null : _itemType,
    limit: 200,
  );

  @override
  Widget build(BuildContext context) {
    final alerts = ref.watch(inventoryLowStockProvider(_query));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Low stock alerts'),
        leading: IconButton(
          tooltip: 'Back to dashboard',
          onPressed: () => context.go(widget.role.dashboardPath),
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(inventoryLowStockProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(inventoryLowStockProvider);
          await ref.read(inventoryLowStockProvider(_query).future);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<String>(
              initialValue: _itemType,
              decoration: const InputDecoration(labelText: 'Item type'),
              items: const [
                DropdownMenuItem(value: 'all', child: Text('All items')),
                DropdownMenuItem(
                  value: 'ingredient',
                  child: Text('Ingredients'),
                ),
                DropdownMenuItem(
                  value: 'product',
                  child: Text('Finished products'),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() => _itemType = value);
                }
              },
            ),
            const SizedBox(height: 12),
            alerts.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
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
                      for (final alert in rows) LowStockAlertTile(alert: alert),
                    ],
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
