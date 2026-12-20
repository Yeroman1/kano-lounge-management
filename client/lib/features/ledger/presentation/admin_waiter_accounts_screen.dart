import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../application/ledger_providers.dart';
import '../domain/ledger_models.dart';
import 'widgets/ledger_pagination_bar.dart';
import 'widgets/ledger_states.dart';
import 'widgets/waiter_account_card.dart';

class AdminWaiterAccountsScreen extends ConsumerStatefulWidget {
  const AdminWaiterAccountsScreen({super.key});

  @override
  ConsumerState<AdminWaiterAccountsScreen> createState() =>
      _AdminWaiterAccountsScreenState();
}

class _AdminWaiterAccountsScreenState
    extends ConsumerState<AdminWaiterAccountsScreen> {
  static const _pageSize = 20;

  final _searchController = TextEditingController();
  Timer? _debounce;
  String _search = '';
  bool _includeInactive = true;
  int _page = 1;

  WaiterAccountListQuery get _query => WaiterAccountListQuery(
    search: _search,
    includeInactive: _includeInactive,
    page: _page,
    pageSize: _pageSize,
  );

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) {
        return;
      }
      setState(() {
        _search = value.trim();
        _page = 1;
      });
    });
  }

  Future<void> _refresh() async {
    ref.invalidate(waiterAccountsProvider);
    try {
      await ref.read(waiterAccountsProvider(_query).future);
    } catch (_) {
      // The watched provider renders the error state.
    }
  }

  @override
  Widget build(BuildContext context) {
    final pageAsync = ref.watch(waiterAccountsProvider(_query));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Waiter accounts'),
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
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'Search waiters',
                hintText: 'Name or email',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _debounce?.cancel();
                          _searchController.clear();
                          setState(() {
                            _search = '';
                            _page = 1;
                          });
                        },
                        icon: const Icon(Icons.close),
                      ),
              ),
            ),
            const SizedBox(height: 16),
            pageAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: LedgerErrorState(
                  error: error,
                  onRetry: () => ref.invalidate(waiterAccountsProvider),
                ),
              ),
              data: (page) => _buildContent(page),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(WaiterAccountPage page) {
    final theme = Theme.of(context);
    final emptyMessage = _search.isEmpty
        ? 'No waiters have ledger accounts yet.'
        : 'No waiters match "$_search".';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _AccountsSummaryCard(
          totals: page.totals,
          includeInactive: _includeInactive,
          onIncludeInactiveChanged: (value) => setState(() {
            _includeInactive = value;
            _page = 1;
          }),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text('Waiter accounts', style: theme.textTheme.titleLarge),
            ),
            Text(
              '${page.total} total',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (page.accounts.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: LedgerEmptyState(
              icon: Icons.people_outline,
              message: emptyMessage,
            ),
          )
        else
          for (final account in page.accounts) ...[
            WaiterAccountCard(
              account: account,
              onTap: () =>
                  context.go('/admin/waiter-accounts/${account.waiterId}'),
            ),
            const SizedBox(height: 8),
          ],
        if (page.accounts.isNotEmpty)
          LedgerPaginationBar(
            page: page.page,
            totalPages: page.totalPages,
            total: page.total,
            itemLabel: page.total == 1 ? 'waiter' : 'waiters',
            onPrevious: page.page > 1
                ? () => setState(() {
                    _page -= 1;
                  })
                : null,
            onNext: page.page < page.totalPages
                ? () => setState(() {
                    _page += 1;
                  })
                : null,
          ),
      ],
    );
  }
}

class _AccountsSummaryCard extends StatelessWidget {
  const _AccountsSummaryCard({
    required this.totals,
    required this.includeInactive,
    required this.onIncludeInactiveChanged,
  });

  final WaiterAccountTotals totals;
  final bool includeInactive;
  final ValueChanged<bool> onIncludeInactiveChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.account_balance_wallet_outlined,
                  color: colors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${totals.activeWaiters} active of '
                    '${totals.totalWaiters} waiters',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Total outstanding',
              style: theme.textTheme.labelLarge?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              totals.totalOutstandingLabel,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 24,
              runSpacing: 12,
              children: [
                _TotalMetric(
                  label: 'Bakery',
                  value: totals.totalBakeryOutstandingLabel,
                  color: Colors.orange.shade800,
                  icon: Icons.bakery_dining_outlined,
                ),
                _TotalMetric(
                  label: 'Drinks',
                  value: totals.totalDrinksOutstandingLabel,
                  color: Colors.blue.shade700,
                  icon: Icons.local_drink_outlined,
                ),
              ],
            ),
            const Divider(height: 28),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Include inactive waiters'),
              value: includeInactive,
              onChanged: onIncludeInactiveChanged,
            ),
          ],
        ),
      ),
    );
  }
}

class _TotalMetric extends StatelessWidget {
  const _TotalMetric({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  final String label;
  final String value;
  final Color color;
  final IconData icon;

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
