import 'package:flutter/material.dart';

import '../../domain/ledger_models.dart';

class WaiterBalanceCard extends StatelessWidget {
  const WaiterBalanceCard({
    super.key,
    required this.account,
    this.compact = false,
    this.onViewAccount,
  });

  final WaiterAccount account;
  final bool compact;
  final VoidCallback? onViewAccount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final title = compact ? 'My account' : 'Waiter account';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        account.waiterName,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!compact && account.isActive)
                  Chip(
                    label: const Text('Active'),
                    visualDensity: VisualDensity.compact,
                    side: BorderSide(color: colors.outlineVariant),
                  ),
                if (onViewAccount != null)
                  TextButton(
                    onPressed: onViewAccount,
                    child: const Text('View account'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              compact ? 'Overall outstanding' : 'Outstanding balance',
              style: theme.textTheme.labelLarge?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              account.outstandingLabel,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: account.hasOutstanding ? colors.error : colors.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 24,
              runSpacing: 12,
              children: [
                _DepartmentMetric(
                  icon: Icons.bakery_dining_outlined,
                  color: Colors.orange.shade800,
                  label: 'Bakery outstanding',
                  value: account.bakeryOutstandingLabel,
                ),
                _DepartmentMetric(
                  icon: Icons.local_drink_outlined,
                  color: Colors.blue.shade700,
                  label: 'Drinks outstanding',
                  value: account.drinksOutstandingLabel,
                ),
              ],
            ),
            if (!compact) ...[
              const Divider(height: 32),
              Wrap(
                spacing: 28,
                runSpacing: 12,
                children: [
                  _SmallMetric(
                    label: 'Total debits',
                    value: account.totalDebitsLabel,
                  ),
                  _SmallMetric(
                    label: 'Total credits',
                    value: account.totalCreditsLabel,
                  ),
                  _SmallMetric(
                    label: 'Entries',
                    value: '${account.entryCount}',
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Last activity: ${account.lastEntryLabel}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DepartmentMetric extends StatelessWidget {
  const _DepartmentMetric({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            Text(
              value,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SmallMetric extends StatelessWidget {
  const _SmallMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(value, style: theme.textTheme.bodyMedium),
      ],
    );
  }
}
