import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/formatters.dart';
import '../application/report_providers.dart';
import '../domain/report_models.dart';
import 'report_view.dart';
import 'widgets/report_states.dart';
import 'widgets/report_widgets.dart';

class ReportDetailScreen extends ConsumerStatefulWidget {
  const ReportDetailScreen({super.key, required this.report});

  final ReportKey report;

  @override
  ConsumerState<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends ConsumerState<ReportDetailScreen> {
  late ReportQuery _query;
  late String _preset;
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  String? _exportingFormat;

  bool get _hasDateRange => widget.report != ReportKey.inventoryLevels;

  bool get _supportsSearch => switch (widget.report) {
    ReportKey.orders ||
    ReportKey.products ||
    ReportKey.inventoryLevels ||
    ReportKey.inventoryMovements ||
    ReportKey.inventoryReceipts ||
    ReportKey.activity => true,
    _ => false,
  };

  bool get _supportsDepartment => switch (widget.report) {
    ReportKey.sales ||
    ReportKey.orders ||
    ReportKey.waiterTransactions ||
    ReportKey.inventoryLevels ||
    ReportKey.inventoryMovements ||
    ReportKey.inventoryReceipts => true,
    _ => false,
  };

  @override
  void initState() {
    super.initState();
    _preset = ReportPreset.thisMonth.wireValue;
    _query = ReportQuery(preset: _preset, pageSize: 20);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  ReportQuery get _effectiveQuery {
    if (_hasDateRange) {
      return _query;
    }
    return _query.copyWith(preset: null, from: null, to: null);
  }

  ReportViewRequest get _request => ReportViewRequest(
    report: widget.report,
    query: _effectiveQuery,
  );

  void _apply(ReportQuery next) {
    setState(() {
      _query = next.copyWith(page: 1);
    });
  }

  Future<void> _onPresetChanged(String? value) async {
    if (value == null) {
      return;
    }
    if (value == ReportPreset.custom.wireValue) {
      await _pickCustomRange();
      return;
    }
    setState(() {
      _preset = value;
      _query = _query.copyWith(preset: value, from: null, to: null, page: 1);
    });
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final initialStart =
        DateTime.tryParse(_query.from ?? '') ??
        now.subtract(const Duration(days: 29));
    final initialEnd = DateTime.tryParse(_query.to ?? '') ?? now;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 5, 12, 31),
      initialDateRange: DateTimeRange(
        start: initialStart.isAfter(initialEnd) ? initialEnd : initialStart,
        end: initialEnd.isBefore(initialStart) ? initialStart : initialEnd,
      ),
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      _preset = ReportPreset.custom.wireValue;
      _query = _query.copyWith(
        preset: null,
        from: formatCalendarDate(picked.start),
        to: formatCalendarDate(picked.end),
        page: 1,
      );
    });
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) {
        return;
      }
      _apply(_query.copyWith(search: value.trim()));
    });
  }

  Future<void> _refresh() async {
    ref.invalidate(reportViewProvider(_request));
    try {
      await ref.read(reportViewProvider(_request).future);
    } catch (_) {
      // The watched provider renders the error state.
    }
  }

  Future<void> _export(String format) async {
    setState(() => _exportingFormat = format);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final repository = ref.read(reportRepositoryProvider);
      final download = await repository.exportReport(
        widget.report,
        _effectiveQuery,
        format: format,
      );
      final saver = ref.read(reportFileSaverProvider);
      final path = await saver.save(
        filename: download.filename,
        bytes: download.bytes,
        format: format,
      );
      if (!mounted) {
        return;
      }
      final notes = <String>[
        if (download.truncated) 'first 5000 rows only',
        if (path != null && path.isNotEmpty) path,
      ];
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            notes.isEmpty
                ? 'Exported ${download.filename}'
                : 'Exported ${download.filename} (${notes.join(' · ')})',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      final message = error is AppException
          ? error.message
          : 'Unable to export this report.';
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) {
        setState(() => _exportingFormat = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final viewAsync = ref.watch(reportViewProvider(_request));
    final isExporting = _exportingFormat != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.report.label),
        leading: IconButton(
          tooltip: 'All reports',
          onPressed: () => context.go('/admin/reports'),
          icon: const Icon(Icons.arrow_back),
        ),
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
            _buildFilters(context),
            const SizedBox(height: 12),
            _buildExportBar(context, isExporting),
            const SizedBox(height: 12),
            viewAsync.when(
              loading: () => const ReportLoadingState(),
              error: (error, _) => ReportErrorState(
                error: error,
                onRetry: () => ref.invalidate(reportViewProvider(_request)),
              ),
              data: (view) => _buildReport(context, view),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilters(BuildContext context) {
    final theme = Theme.of(context);
    final controls = <Widget>[];

    if (_hasDateRange) {
      controls.add(
        SizedBox(
          width: 200,
          child: DropdownButtonFormField<String>(
            key: ValueKey('preset-$_preset'),
            initialValue: _preset,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Date range'),
            items: [
              for (final preset in ReportPreset.values)
                DropdownMenuItem(value: preset.wireValue, child: Text(preset.label)),
            ],
            onChanged: _onPresetChanged,
          ),
        ),
      );
      if (_preset == ReportPreset.custom.wireValue) {
        controls.add(
          SizedBox(
            width: 230,
            child: OutlinedButton.icon(
              onPressed: _pickCustomRange,
              icon: const Icon(Icons.date_range_outlined),
              label: Text(
                _query.from != null && _query.to != null
                    ? '${_query.from} → ${_query.to}'
                    : 'Choose dates',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        );
      }
    }

    if (widget.report == ReportKey.sales) {
      controls.add(
        _dropdown(
          label: 'Trend',
          value: _query.granularity ?? 'day',
          options: const {'day': 'Daily', 'week': 'Weekly', 'month': 'Monthly'},
          onChanged: (value) => _apply(_query.copyWith(granularity: value)),
        ),
      );
    }

    if (_supportsDepartment) {
      controls.add(
        _dropdown(
          label: 'Department',
          value: _query.department ?? 'all',
          options: const {'all': 'All departments', 'bakery': 'Bakery', 'drinks': 'Drinks'},
          onChanged: (value) =>
              _apply(_query.copyWith(department: value == 'all' ? null : value)),
        ),
      );
    }

    switch (widget.report) {
      case ReportKey.orders:
        controls.add(
          _dropdown(
            label: 'Status',
            value: _query.status ?? 'all',
            options: const {
              'all': 'All statuses',
              'open': 'Open',
              'in_progress': 'In progress',
              'ready': 'Ready',
              'collected': 'Collected',
              'served': 'Served',
              'cancelled': 'Cancelled',
            },
            onChanged: (value) =>
                _apply(_query.copyWith(status: value == 'all' ? null : value)),
          ),
        );
      case ReportKey.products:
        controls.add(
          _dropdown(
            label: 'Sort',
            value: _query.sort ?? 'sales_desc',
            options: const {
              'sales_desc': 'Sales (high to low)',
              'sales_asc': 'Sales (low to high)',
              'quantity_desc': 'Quantity (high to low)',
              'quantity_asc': 'Quantity (low to high)',
            },
            onChanged: (value) => _apply(_query.copyWith(sort: value)),
          ),
        );
        controls.add(
          SizedBox(
            width: 200,
            child: SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: const Text('Inactive products'),
              value: _query.includeInactive ?? false,
              onChanged: (value) =>
                  _apply(_query.copyWith(includeInactive: value)),
            ),
          ),
        );
      case ReportKey.waiterTransactions:
        controls.add(
          _dropdown(
            label: 'Entry type',
            value: _query.entryType ?? 'all',
            options: const {
              'all': 'All entry types',
              'debit_issuance': 'Issued items (debit)',
              'credit_settlement': 'Settlement payment (credit)',
              'adjustment_debit': 'Debit adjustment',
              'adjustment_credit': 'Credit adjustment',
              'reversal': 'Reversal',
            },
            onChanged: (value) =>
                _apply(_query.copyWith(entryType: value == 'all' ? null : value)),
          ),
        );
      case ReportKey.inventoryLevels:
        controls.add(
          _dropdown(
            label: 'Item type',
            value: _query.itemType ?? 'all',
            options: const {
              'all': 'All items',
              'ingredient': 'Ingredients',
              'product': 'Finished products',
            },
            onChanged: (value) =>
                _apply(_query.copyWith(itemType: value == 'all' ? null : value)),
          ),
        );
        controls.add(
          _dropdown(
            label: 'Stock status',
            value: _query.stockStatus ?? 'all',
            options: const {
              'all': 'All stock',
              'low': 'Low stock',
              'out': 'Out of stock',
            },
            onChanged: (value) =>
                _apply(_query.copyWith(stockStatus: value)),
          ),
        );
      case ReportKey.inventoryMovements:
        controls.add(
          _dropdown(
            label: 'Item type',
            value: _query.itemType ?? 'all',
            options: const {
              'all': 'All items',
              'ingredient': 'Ingredients',
              'product': 'Finished products',
            },
            onChanged: (value) =>
                _apply(_query.copyWith(itemType: value == 'all' ? null : value)),
          ),
        );
        controls.add(
          _dropdown(
            label: 'Movement',
            value: _query.movementType ?? 'all',
            options: const {
              'all': 'All movement types',
              'purchase_in': 'Purchase in',
              'production_in': 'Production in',
              'ingredient_consume': 'Ingredient consumption',
              'sale_issue': 'Sale issue',
              'wastage': 'Wastage',
              'adjustment': 'Adjustment',
              'reversal': 'Reversal',
            },
            onChanged: (value) => _apply(
              _query.copyWith(movementType: value == 'all' ? null : value),
            ),
          ),
        );
      case ReportKey.production:
        controls.add(
          _dropdown(
            label: 'Status',
            value: _query.status ?? 'all',
            options: const {
              'all': 'All statuses',
              'draft': 'Draft',
              'in_progress': 'In progress',
              'completed': 'Completed',
              'cancelled': 'Cancelled',
            },
            onChanged: (value) =>
                _apply(_query.copyWith(status: value == 'all' ? null : value)),
          ),
        );
      default:
        break;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.tune, size: 18, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text('Filters', style: theme.textTheme.titleMedium),
                const Spacer(),
                if (_hasDateRange)
                  Text(
                    'Addis Ababa (EAT) calendar days',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            if (!_hasDateRange) ...[
              const SizedBox(height: 8),
              Text(
                'Inventory levels are a current snapshot; date filters do not apply.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: controls,
            ),
            if (_supportsSearch) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  labelText: 'Search',
                  hintText: 'Type to filter rows',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: () {
                            _searchDebounce?.cancel();
                            _searchController.clear();
                            _apply(_query.copyWith(search: null));
                          },
                          icon: const Icon(Icons.close),
                        ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dropdown({
    required String label,
    required String value,
    required Map<String, String> options,
    required ValueChanged<String> onChanged,
  }) {
    return SizedBox(
      width: 200,
      child: DropdownButtonFormField<String>(
        key: ValueKey('$label-$value'),
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final entry in options.entries)
            DropdownMenuItem(value: entry.key, child: Text(entry.value)),
        ],
        onChanged: (next) {
          if (next != null) {
            onChanged(next);
          }
        },
      ),
    );
  }

  Widget _buildExportBar(BuildContext context, bool isExporting) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            'Export respects current filters and date range (max 5000 rows).',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: isExporting ? null : () => _export('csv'),
          icon: _exportingFormat == 'csv'
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.table_view_outlined),
          label: const Text('CSV'),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: isExporting ? null : () => _export('pdf'),
          icon: _exportingFormat == 'pdf'
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.picture_as_pdf_outlined),
          label: const Text('PDF'),
        ),
      ],
    );
  }

  Widget _buildReport(BuildContext context, ReportViewData view) {
    final pagination = view.pagination;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReportMetaBar(meta: view.meta),
        const SizedBox(height: 12),
        ReportMetricsWrap(metrics: view.metrics),
        if (view.chart != null) ...[
          const SizedBox(height: 12),
          ReportChartCard(chart: view.chart!),
        ],
        for (final breakdown in view.breakdowns) ...[
          const SizedBox(height: 12),
          ReportBreakdownCard(breakdown: breakdown),
        ],
        const SizedBox(height: 12),
        ReportTableCard(
          columns: view.columns,
          rows: view.rows,
          emptyMessage: view.emptyMessage,
        ),
        if (pagination != null) ...[
          const SizedBox(height: 4),
          ReportPaginationBar(
            pagination: pagination,
            onPrevious: pagination.hasPrevious
                ? () => setState(() {
                    _query = _query.copyWith(page: pagination.page - 1);
                  })
                : null,
            onNext: pagination.hasNext
                ? () => setState(() {
                    _query = _query.copyWith(page: pagination.page + 1);
                  })
                : null,
          ),
        ],
        const SizedBox(height: 12),
        ReportNotesCard(notes: view.notes),
      ],
    );
  }
}
