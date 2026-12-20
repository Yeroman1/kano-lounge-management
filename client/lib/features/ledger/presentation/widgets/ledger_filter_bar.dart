import 'package:flutter/material.dart';

import '../../domain/ledger_models.dart';

class LedgerFilterBar extends StatelessWidget {
  const LedgerFilterBar({
    super.key,
    required this.department,
    required this.entryType,
    required this.from,
    required this.to,
    required this.onDepartmentChanged,
    required this.onEntryTypeChanged,
    required this.onFromPressed,
    required this.onToPressed,
    required this.onClear,
  });

  final LedgerDepartment? department;
  final LedgerEntryType? entryType;
  final DateTime? from;
  final DateTime? to;
  final ValueChanged<LedgerDepartment?> onDepartmentChanged;
  final ValueChanged<LedgerEntryType?> onEntryTypeChanged;
  final VoidCallback onFromPressed;
  final VoidCallback onToPressed;
  final VoidCallback onClear;

  bool get _hasFilters =>
      department != null || entryType != null || from != null || to != null;

  String _dateLabel(String prefix, DateTime? value) {
    if (value == null) {
      return prefix;
    }
    final local = value.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '$prefix ${local.year}-$month-$day';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Filters', style: theme.textTheme.titleSmall),
                ),
                if (_hasFilters)
                  TextButton(
                    onPressed: onClear,
                    child: const Text('Clear filters'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('All departments'),
                  selected: department == null,
                  onSelected: (_) => onDepartmentChanged(null),
                ),
                for (final value in LedgerDepartment.values)
                  ChoiceChip(
                    label: Text(value.label),
                    selected: department == value,
                    onSelected: (_) => onDepartmentChanged(value),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Transaction type',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('All types'),
                  selected: entryType == null,
                  onSelected: (_) => onEntryTypeChanged(null),
                ),
                for (final value in LedgerEntryType.values)
                  ChoiceChip(
                    label: Text(value.label),
                    selected: entryType == value,
                    onSelected: (_) => onEntryTypeChanged(value),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: onFromPressed,
                  icon: const Icon(Icons.calendar_today_outlined, size: 16),
                  label: Text(_dateLabel('From', from)),
                ),
                OutlinedButton.icon(
                  onPressed: onToPressed,
                  icon: const Icon(Icons.event_outlined, size: 16),
                  label: Text(_dateLabel('To', to)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
