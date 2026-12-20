import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/ledger_models.dart';
import 'ledger_entry_tile.dart';
import 'ledger_pagination_bar.dart';
import 'ledger_states.dart';

class LedgerTransactionsList extends StatelessWidget {
  const LedgerTransactionsList({
    super.key,
    required this.pageAsync,
    required this.emptyMessage,
    required this.onRetry,
    required this.onPrevious,
    required this.onNext,
  });

  final AsyncValue<LedgerTransactionPage> pageAsync;
  final String emptyMessage;
  final VoidCallback onRetry;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return pageAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: LedgerErrorState(error: error, onRetry: onRetry),
      ),
      data: (page) {
        if (page.transactions.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: LedgerEmptyState(message: emptyMessage),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final transaction in page.transactions) ...[
              LedgerEntryTile(transaction: transaction),
              const SizedBox(height: 8),
            ],
            LedgerPaginationBar(
              page: page.page,
              totalPages: page.totalPages,
              total: page.total,
              itemLabel: page.total == 1 ? 'transaction' : 'transactions',
              onPrevious: page.page > 1 ? onPrevious : null,
              onNext: page.page < page.totalPages ? onNext : null,
            ),
          ],
        );
      },
    );
  }
}
