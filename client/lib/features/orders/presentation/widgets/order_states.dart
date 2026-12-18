import 'package:flutter/material.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../auth/domain/auth_failures.dart';
import '../../domain/order_models.dart';

class OrderStatusChip extends StatelessWidget {
  const OrderStatusChip._({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  factory OrderStatusChip.forOrder(BuildContext context, CustomerOrder order) {
    final scheme = Theme.of(context).colorScheme;
    final (background, foreground) = switch (order.status) {
      OrderStatus.open => (
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
      ),
      OrderStatus.inProgress => (
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
      ),
      OrderStatus.ready => (scheme.primaryContainer, scheme.onPrimaryContainer),
      OrderStatus.collected => (
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      OrderStatus.served => (scheme.primary, scheme.onPrimary),
      OrderStatus.cancelled => (scheme.errorContainer, scheme.onErrorContainer),
    };
    return OrderStatusChip._(
      label: order.displayStatusLabel,
      background: background,
      foreground: foreground,
    );
  }

  factory OrderStatusChip.forFulfillment(
    BuildContext context,
    OrderFulfillmentStatus status,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final (background, foreground) = switch (status) {
      OrderFulfillmentStatus.pending => (
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      OrderFulfillmentStatus.preparing => (
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
      ),
      OrderFulfillmentStatus.ready => (
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
      ),
      OrderFulfillmentStatus.issued => (
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
      ),
      OrderFulfillmentStatus.cancelled => (
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
    };
    return OrderStatusChip._(
      label: status.label,
      background: background,
      foreground: foreground,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(
          context,
        ).textTheme.labelSmall?.copyWith(color: foreground),
      ),
    );
  }
}

class OrderErrorState extends StatelessWidget {
  const OrderErrorState({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 40),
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

class OrderEmptyState extends StatelessWidget {
  const OrderEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(icon, size: 36, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

String friendlyOrderError(Object error) {
  if (error is AuthFailure) {
    return error.message;
  }
  if (error is AppException) {
    return error.message;
  }
  return 'Something went wrong. Please try again.';
}

bool orderErrorRequiresSignOut(Object error) {
  final String? code = error is AuthFailure
      ? error.code
      : error is AppException
      ? error.code
      : null;

  return error is SessionExpiredFailure ||
      code == 'INVALID_TOKEN' ||
      code == 'ACCOUNT_INACTIVE' ||
      code == 'ACCOUNT_NOT_PROVISIONED';
}
