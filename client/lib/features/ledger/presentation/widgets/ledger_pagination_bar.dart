import 'package:flutter/material.dart';

class LedgerPaginationBar extends StatelessWidget {
  const LedgerPaginationBar({
    super.key,
    required this.page,
    required this.totalPages,
    required this.total,
    required this.itemLabel,
    required this.onPrevious,
    required this.onNext,
  });

  final int page;
  final int totalPages;
  final int total;
  final String itemLabel;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currentPage = totalPages == 0 ? 0 : page;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$total $itemLabel',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          IconButton(
            onPressed: onPrevious,
            tooltip: 'Previous page',
            icon: const Icon(Icons.chevron_left),
          ),
          Text(
            'Page $currentPage of $totalPages',
            style: theme.textTheme.bodySmall,
          ),
          IconButton(
            onPressed: onNext,
            tooltip: 'Next page',
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}
