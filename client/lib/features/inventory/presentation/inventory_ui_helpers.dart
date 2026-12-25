import 'package:flutter/material.dart';

import '../../../core/errors/app_exception.dart';
import '../../auth/domain/auth_failures.dart';
import '../domain/inventory_models.dart';

String inventoryErrorText(Object error) {
  if (error is AuthFailure) {
    return error.message;
  }
  if (error is AppException) {
    return error.message;
  }
  return 'Something went wrong. Please try again.';
}

String trimInventoryNumber(double value) {
  final text = value.toStringAsFixed(3);
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}

String formatInventoryDateTime(DateTime? value) {
  if (value == null) {
    return '—';
  }
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

class InventoryErrorCard extends StatelessWidget {
  const InventoryErrorCard({
    super.key,
    required this.message,
    required this.onRetry,
  });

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

class InventoryEmptyCard extends StatelessWidget {
  const InventoryEmptyCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(icon, size: 36),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class StockMovementTile extends StatelessWidget {
  const StockMovementTile({
    super.key,
    required this.movement,
    this.showItem = true,
    this.onReverse,
  });

  final StockMovement movement;
  final bool showItem;
  final VoidCallback? onReverse;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final positive = movement.quantityDelta >= 0;
    final subtitleParts = <String>[
      if (showItem) movement.itemName,
      '${positive ? '+' : ''}${trimInventoryNumber(movement.quantityDelta)}'
          ' ${movement.unitOfMeasure ?? ''}'.trim(),
      'balance ${trimInventoryNumber(movement.balanceAfter)}',
      if (movement.recordedByName != null) movement.recordedByName!,
      formatInventoryDateTime(movement.createdAt),
    ];
    if (movement.inputQuantity != null &&
        movement.inputUnit != null &&
        movement.inputQuantity != movement.quantityDelta) {
      subtitleParts.insert(
        1,
        'entered ${trimInventoryNumber(movement.inputQuantity!)} '
            '${movement.inputUnit}',
      );
    }
    if (movement.totalCostEtb != null) {
      subtitleParts.add('ETB ${trimInventoryNumber(movement.totalCostEtb!)}');
    }

    return ListTile(
      dense: true,
      leading: CircleAvatar(
        backgroundColor: movement.movementType == 'reversal'
            ? colors.tertiaryContainer
            : positive
            ? colors.primaryContainer
            : colors.errorContainer,
        foregroundColor: movement.movementType == 'reversal'
            ? colors.onTertiaryContainer
            : positive
            ? colors.onPrimaryContainer
            : colors.onErrorContainer,
        child: Icon(
          movement.movementType == 'reversal'
              ? Icons.undo
              : positive
              ? Icons.south_west
              : Icons.north_east,
          size: 18,
        ),
      ),
      title: Text(
        showItem
            ? '${movement.typeLabel} • ${movement.itemName}'
            : movement.typeLabel,
      ),
      subtitle: Text(subtitleParts.join(' • ')),
      trailing: onReverse == null
          ? null
          : OutlinedButton(
              onPressed: onReverse,
              child: const Text('Reverse'),
            ),
    );
  }
}

class LowStockAlertTile extends StatelessWidget {
  const LowStockAlertTile({super.key, required this.alert});

  final LowStockAlert alert;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      leading: Icon(Icons.warning_amber_outlined, color: colors.error),
      title: Text(alert.itemName),
      subtitle: Text(
        '${alert.itemType == 'product' ? 'Finished product' : 'Ingredient'}'
        ' • ${alert.quantityLabel} • ${alert.status}',
      ),
    );
  }
}
