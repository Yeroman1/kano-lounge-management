import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/core/utils/formatters.dart';
import 'package:kano_lounge_client/features/reports/domain/report_labels.dart';
import 'package:kano_lounge_client/features/reports/domain/report_models.dart';
import 'package:kano_lounge_client/features/reports/presentation/report_view.dart';

import '../support/report_fakes.dart';

void main() {
  group('report enums and labels', () {
    test('all wire keys map to report keys', () {
      for (final key in ReportKey.values) {
        expect(ReportKey.fromWire(key.wireValue), key);
      }
      expect(ReportKey.fromWire('unknown'), isNull);
    });

    test('labels format known backend values', () {
      expect(formatDepartment('bakery'), 'Bakery');
      expect(formatDepartment(null), 'All departments');
      expect(formatOrderStatus('served'), 'Served');
      expect(formatProductionStatus('in_progress'), 'In progress');
      expect(formatEntryType('credit_settlement'), 'Settlement payment (credit)');
      expect(formatMovementType('sale_issue'), 'Sale issue');
      expect(formatItemType('product'), 'Finished product');
      expect(formatCostSource('latest'), 'Latest receipt cost');
      expect(formatRole('bakery_cashier'), 'Bakery cashier');
      expect(formatSortOption('quantity_asc'), 'Quantity (low to high)');
    });
  });

  group('ReportQuery', () {
    test('serializes preset, filters, and paging', () {
      const query = ReportQuery(
        preset: 'this_week',
        department: 'bakery',
        search: '  croissant  ',
        page: 2,
        pageSize: 50,
      );
      final params = query.toQueryParameters();
      expect(params, {
        'preset': 'this_week',
        'department': 'bakery',
        'search': 'croissant',
        'page': '2',
        'pageSize': '50',
      });
    });

    test('custom range overrides preset and can omit date/paging', () {
      const query = ReportQuery(
        preset: 'this_month',
        from: '2026-12-01',
        to: '2026-12-10',
        page: 3,
        pageSize: 20,
      );
      final params = query.toQueryParameters();
      expect(params['from'], '2026-12-01');
      expect(params['to'], '2026-12-10');
      expect(params.containsKey('preset'), isFalse);
      expect(params['page'], '3');

      final exportParams = query.toQueryParameters(
        includePaging: false,
        includeDate: false,
      );
      expect(exportParams, isEmpty);
    });

    test('copyWith clears nullable fields and resets equality', () {
      const query = ReportQuery(
        preset: 'today',
        department: 'drinks',
        search: 'tea',
        page: 2,
      );
      final updated = query.copyWith(
        preset: null,
        department: null,
        search: null,
        page: 1,
      );
      expect(updated.preset, isNull);
      expect(updated.department, isNull);
      expect(updated.search, isNull);
      expect(updated.page, 1);
      expect(updated, const ReportQuery(page: 1, pageSize: 20));
    });
  });

  group('report model parsing', () {
    test('parses sales report including meta range', () {
      final report = SalesReport.fromJson(sampleSalesJson());
      expect(report.meta.report, 'sales');
      expect(report.meta.currency, 'ETB');
      expect(report.meta.range?.fromDate, '2026-12-01');
      expect(report.meta.range?.presetLabel, 'This month');
      expect(report.summary.totalSales, 1250.5);
      expect(report.series, hasLength(2));
      expect(report.products.single.productName, 'Croissant');
    });

    test('parses orders report with pagination and rows', () {
      final report = OrdersReport.fromJson(sampleOrdersJson());
      expect(report.summary.totalOrders, 25);
      expect(report.pagination.page, 1);
      expect(report.pagination.totalPages, 2);
      expect(report.pagination.hasNext, isTrue);
      expect(report.rows.single.fulfillments.single.department, 'bakery');
    });

    test('parses inventory levels snapshot without date range', () {
      final report = InventoryLevelsReport.fromJson(
        sampleInventoryLevelsJson(),
      );
      expect(report.meta.range, isNull);
      expect(report.rows.single.name, 'Bread Flour');
      expect(report.rows.single.stockStatus, 'Low stock');
      expect(report.rows.single.valuationEtb, 160);
    });

    test('parses overview report sections', () {
      final overview = OverviewReport.fromJson(sampleOverviewJson());
      expect(overview.sales.summary.totalSales, 1250.5);
      expect(overview.orders.recent.single.orderNumber, 'ORD-001');
      expect(overview.waiters.top.single.waiterName, 'Amina Yusuf');
      expect(overview.inventoryLevels.attention.single.name, 'Bread Flour');
      expect(overview.production.products.single.netFinishedQuantity, 19);
      expect(overview.activity.rows.single.action, 'inventory.receipt_recorded');
    });
  });

  group('Addis Ababa formatting and view adapters', () {
    test('formats money, quantities, percentages, and Addis time', () {
      expect(formatEtb(1250.5), 'ETB 1250.50');
      expect(formatQuantity(12.0), '12');
      expect(formatQuantity(2.5), '2.5');
      expect(formatPercent(0.6667), '66.7%');
      expect(formatCompactCurrency(1500), 'ETB 1.5K');
      final utc = DateTime.utc(2026, 12, 19, 22, 30);
      expect(formatReportDateTime(utc), '2026-12-20 01:30');
      expect(formatReportDate(utc), '2026-12-20');
    });

    test('sales view exposes metrics, chart, breakdowns, and notes', () {
      final view = salesReportToView(SalesReport.fromJson(sampleSalesJson()));
      expect(view.metrics.first.label, 'Total sales (issued)');
      expect(view.metrics.first.value, 'ETB 1250.50');
      expect(view.chart?.points, hasLength(2));
      expect(view.chart?.points.first.label, '12-01');
      expect(view.breakdowns.map((item) => item.title), contains('By department'));
      expect(view.rows.single.first, 'Croissant');
      expect(view.notes, isNotEmpty);
    });

    test('inventory levels view is a snapshot with valuation notes', () {
      final view = inventoryLevelsReportToView(
        InventoryLevelsReport.fromJson(sampleInventoryLevelsJson()),
      );
      expect(view.meta.range, isNull);
      expect(view.metrics.map((metric) => metric.label), contains('Low stock'));
      expect(view.rows.single, contains('Bread Flour'));
      expect(
        view.notes.join(' '),
        contains('current snapshot and are not filtered by a date range'),
      );
    });
  });
}
