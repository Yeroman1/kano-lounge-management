import 'package:flutter/material.dart';

import '../../domain/ledger_models.dart';

class WaiterAccountCard extends StatelessWidget {
  const WaiterAccountCard({super.key, required this.account, this.onTap});

  final WaiterAccount account;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: colors.primaryContainer,
                    foregroundColor: colors.onPrimaryContainer,
                    child: Text(
                      _initials(account.waiterName),
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account.waiterName,
                          style: theme.textTheme.titleMedium,
                        ),
                        Text(
                          '${account.entryCount} ledger '
                          '${account.entryCount == 1 ? 'entry' : 'entries'}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!account.isActive)
                    Chip(
                      label: const Text('Inactive'),
                      visualDensity: VisualDensity.compact,
                    ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Outstanding',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          account.outstandingLabel,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: account.hasOutstanding
                                ? colors.error
                                : colors.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _DepartmentAmount(
                    icon: Icons.bakery_dining_outlined,
                    label: 'Bakery',
                    value: account.bakeryOutstandingLabel,
                    color: Colors.orange.shade800,
                  ),
                  const SizedBox(width: 16),
                  _DepartmentAmount(
                    icon: Icons.local_drink_outlined,
                    label: 'Drinks',
                    value: account.drinksOutstandingLabel,
                    color: Colors.blue.shade700,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Last activity: ${account.lastEntryLabel}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) {
      return '?';
    }
    final first = parts.first[0];
    final last = parts.length > 1 ? parts.last[0] : '';
    return '$first$last'.toUpperCase();
  }
}

class _DepartmentAmount extends StatelessWidget {
  const _DepartmentAmount({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        Text(value, style: theme.textTheme.bodyMedium),
      ],
    );
  }
}
