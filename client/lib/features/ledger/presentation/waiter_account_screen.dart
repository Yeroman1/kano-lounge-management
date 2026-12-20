import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/ledger_providers.dart';
import '../domain/ledger_models.dart';
import 'widgets/ledger_filter_bar.dart';
import 'widgets/ledger_states.dart';
import 'widgets/ledger_transactions_list.dart';
import 'widgets/waiter_balance_card.dart';

class WaiterAccountScreen extends ConsumerStatefulWidget {
  const WaiterAccountScreen({super.key});

  @override
  ConsumerState<WaiterAccountScreen> createState() =>
      _WaiterAccountScreenState();
}

class _WaiterAccountScreenState extends ConsumerState<WaiterAccountScreen> {
  static const _pageSize = 20;

  LedgerDepartment? _department;
  LedgerEntryType? _entryType;
  DateTime? _from;
  DateTime? _to;
  int _page = 1;

  LedgerTransactionsQuery get _query => LedgerTransactionsQuery(
    department: _department,
    entryType: _entryType,
    from: _from,
    to: _to,
    page: _page,
    pageSize: _pageSize,
  );

  void _resetPage() {
    if (_page != 1) {
      _page = 1;
    }
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final now = DateTime.now();
    final current = isFrom ? _from : _to;
    var initial = current ?? now;
    if (initial.isAfter(now)) {
      initial = now;
    }

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
      helpText: isFrom ? 'Transactions from' : 'Transactions to',
    );
    if (picked == null || !mounted) {
      return;
    }

    setState(() {
      if (isFrom) {
        _from = DateTime(picked.year, picked.month, picked.day);
        if (_to != null && _from!.isAfter(_to!)) {
          _to = null;
        }
      } else {
        _to = DateTime(picked.year, picked.month, picked.day, 23, 59, 59, 999);
        if (_from != null && _to!.isBefore(_from!)) {
          _from = null;
        }
      }
      _resetPage();
    });
  }

  Future<void> _refresh() async {
    ref.invalidate(myAccountProvider);
    ref.invalidate(myTransactionsProvider);
    try {
      await Future.wait([
        ref.read(myAccountProvider.future),
        ref.read(myTransactionsProvider(_query).future),
      ]);
    } catch (_) {
      // Errors are rendered by the watched providers.
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(ledgerRealtimeProvider);
    final theme = Theme.of(context);
    final accountAsync = ref.watch(myAccountProvider);
    final pageAsync = ref.watch(myTransactionsProvider(_query));

    return Scaffold(
      appBar: AppBar(
        title: const Text('My account'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: accountAsync.when(
          loading: () => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: const [
              SizedBox(height: 160),
              Center(child: CircularProgressIndicator()),
            ],
          ),
          error: (error, _) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              const SizedBox(height: 80),
              LedgerErrorState(
                error: error,
                onRetry: () => ref.invalidate(myAccountProvider),
              ),
            ],
          ),
          data: (detail) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              WaiterBalanceCard(account: detail.account),
              const SizedBox(height: 24),
              Text('Transaction history', style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                'Only items issued to you by the cashier are charged to your '
                'account. Order submission does not create debt.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              LedgerFilterBar(
                department: _department,
                entryType: _entryType,
                from: _from,
                to: _to,
                onDepartmentChanged: (value) => setState(() {
                  _department = value;
                  _resetPage();
                }),
                onEntryTypeChanged: (value) => setState(() {
                  _entryType = value;
                  _resetPage();
                }),
                onFromPressed: () => _pickDate(isFrom: true),
                onToPressed: () => _pickDate(isFrom: false),
                onClear: () => setState(() {
                  _department = null;
                  _entryType = null;
                  _from = null;
                  _to = null;
                  _page = 1;
                }),
              ),
              const SizedBox(height: 12),
              LedgerTransactionsList(
                pageAsync: pageAsync,
                emptyMessage: _hasFilters
                    ? 'No transactions match these filters.'
                    : 'No transactions yet. Issued items will appear here.',
                onRetry: () => ref.invalidate(myTransactionsProvider(_query)),
                onPrevious: () => setState(() {
                  _page = _page > 1 ? _page - 1 : 1;
                }),
                onNext: () => setState(() {
                  _page += 1;
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool get _hasFilters =>
      _department != null || _entryType != null || _from != null || _to != null;
}
