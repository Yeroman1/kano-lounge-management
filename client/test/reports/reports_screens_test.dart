import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/app/app.dart';
import 'package:kano_lounge_client/core/errors/app_exception.dart';
import 'package:kano_lounge_client/features/auth/application/auth_providers.dart';
import 'package:kano_lounge_client/features/auth/domain/app_role.dart';
import 'package:kano_lounge_client/features/dashboard/presentation/admin_dashboard_screen.dart';
import 'package:kano_lounge_client/features/reports/application/report_providers.dart';
import 'package:kano_lounge_client/features/reports/domain/report_models.dart';
import 'package:kano_lounge_client/features/reports/presentation/report_detail_screen.dart';
import 'package:kano_lounge_client/features/reports/presentation/reports_hub_screen.dart';

import '../support/fakes.dart';
import '../support/report_fakes.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  required FakeReportRepository repository,
  FakeReportFileSaver? saver,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        reportRepositoryProvider.overrideWithValue(repository),
        reportFileSaverProvider.overrideWithValue(
          saver ?? FakeReportFileSaver(),
        ),
      ],
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('admin dashboard renders overview metrics and refreshes by preset', (
    tester,
  ) async {
    final repository = FakeReportRepository(
      overview: OverviewReport.fromJson(sampleOverviewJson()),
    );
    await _pump(tester, const AdminDashboardScreen(), repository: repository);

    expect(find.text('Admin Dashboard'), findsOneWidget);
    expect(find.text('Manage employees'), findsOneWidget);
    expect(find.text('Sales (issued)'), findsOneWidget);
    expect(find.text('ETB 1250.50'), findsOneWidget);
    expect(find.text('Sales trend'), findsOneWidget);
    expect(find.text('Inventory needing attention'), findsOneWidget);
    expect(find.text('Bread Flour'), findsOneWidget);
    expect(find.text('Croissant'), findsOneWidget);
    expect(repository.overviewQueries.last.preset, 'this_month');

    await tester.tap(find.widgetWithText(ChoiceChip, 'Today'));
    await tester.pumpAndSettle();

    expect(repository.overviewQueries.last.preset, 'today');
  });

  testWidgets('admin dashboard shows an error state when reporting is disabled', (
    tester,
  ) async {
    final repository = FakeReportRepository(
      overviewError: const AppException(
        'Reporting is not configured.',
        code: 'REPORTING_NOT_CONFIGURED',
      ),
    );
    await _pump(tester, const AdminDashboardScreen(), repository: repository);

    expect(find.text('Admin Dashboard'), findsOneWidget);
    expect(find.text('Manage employees'), findsOneWidget);
    expect(find.text('Unable to load dashboard'), findsOneWidget);
    expect(find.text('Reporting is not configured.'), findsOneWidget);
  });

  testWidgets('reports hub lists every admin report', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = FakeReportRepository();
    await _pump(tester, const ReportsHubScreen(), repository: repository);

    expect(find.text('Reports'), findsOneWidget);
    for (final report in ReportKey.values) {
      expect(find.text(report.label), findsOneWidget);
    }
  });

  testWidgets('sales report renders metrics and exports CSV and PDF', (
    tester,
  ) async {
    final repository = FakeReportRepository(
      sales: SalesReport.fromJson(sampleSalesJson()),
    );
    final saver = FakeReportFileSaver();
    await _pump(
      tester,
      const ReportDetailScreen(report: ReportKey.sales),
      repository: repository,
      saver: saver,
    );

    expect(find.text('Date range'), findsOneWidget);
    expect(find.text('Total sales (issued)'), findsOneWidget);
    expect(find.text('ETB 1250.50'), findsOneWidget);
    expect(find.text('Sales trend'), findsOneWidget);
    expect(find.text('Detailed rows'), findsOneWidget);
    expect(find.text('Croissant'), findsOneWidget);

    await tester.tap(find.text('CSV'));
    await tester.pumpAndSettle();
    expect(repository.exportCalls.single.format, 'csv');
    expect(repository.exportCalls.single.query.preset, 'this_month');
    expect(saver.saved.single.filename, 'kano-lounge-sales.csv');
    expect(find.textContaining('Exported kano-lounge-sales.csv'), findsOneWidget);

    await tester.tap(find.text('PDF'));
    await tester.pumpAndSettle();
    expect(repository.exportCalls.last.format, 'pdf');
    expect(saver.saved.last.format, 'pdf');
  });

  testWidgets('orders report pagination requests the next page', (tester) async {
    final repository = FakeReportRepository(
      orders: OrdersReport.fromJson(sampleOrdersJson()),
    );
    await _pump(
      tester,
      const ReportDetailScreen(report: ReportKey.orders),
      repository: repository,
    );

    expect(find.text('Page 1 of 2 · 25 rows'), findsOneWidget);
    expect(find.text('ORD-001'), findsOneWidget);
    expect(repository.ordersQueries.last.page, 1);

    await tester.scrollUntilVisible(
      find.byTooltip('Next page'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next page'));
    await tester.pumpAndSettle();

    expect(repository.ordersQueries.last.page, 2);
  });

  testWidgets('inventory levels omits date range from requests and exports', (
    tester,
  ) async {
    final repository = FakeReportRepository(
      inventoryLevels: InventoryLevelsReport.fromJson(
        sampleInventoryLevelsJson(),
      ),
    );
    final saver = FakeReportFileSaver();
    await _pump(
      tester,
      const ReportDetailScreen(report: ReportKey.inventoryLevels),
      repository: repository,
      saver: saver,
    );

    expect(find.text('Date range'), findsNothing);
    expect(find.text('Bread Flour'), findsOneWidget);
    expect(find.text('ETB 160.00'), findsOneWidget);
    final query = repository.inventoryLevelsQueries.last;
    expect(query.preset, isNull);
    expect(query.from, isNull);
    expect(query.to, isNull);

    await tester.tap(find.text('CSV'));
    await tester.pumpAndSettle();
    final exportQuery = repository.exportCalls.single.query;
    expect(exportQuery.preset, isNull);
    expect(exportQuery.from, isNull);
    expect(exportQuery.to, isNull);
    expect(saver.saved.single.filename, 'kano-lounge-inventory-levels.csv');
  });

  testWidgets('report detail shows error state and retries', (tester) async {
    final repository = FakeReportRepository(
      salesError: const AppException(
        'Reporting is not configured.',
        code: 'REPORTING_NOT_CONFIGURED',
      ),
    );
    await _pump(
      tester,
      const ReportDetailScreen(report: ReportKey.sales),
      repository: repository,
    );

    expect(find.text('Unable to load report'), findsOneWidget);
    expect(find.text('Reporting is not configured.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('admin navigates from dashboard to reports hub and detail', (
    tester,
  ) async {
    final authRepository = FakeAuthRepository(
      restoreResult: testProfile(role: AppRole.admin),
    );
    addTearDown(authRepository.dispose);
    final repository = FakeReportRepository(
      overview: OverviewReport.fromJson(sampleOverviewJson()),
      sales: SalesReport.fromJson(sampleSalesJson()),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepository),
          reportRepositoryProvider.overrideWithValue(repository),
          reportFileSaverProvider.overrideWithValue(FakeReportFileSaver()),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Admin Dashboard'), findsOneWidget);
    await tester.tap(find.text('Reports'));
    await tester.pumpAndSettle();
    expect(find.text('Reporting workspace'), findsOneWidget);
    expect(find.text('Sales'), findsOneWidget);

    await tester.tap(find.text('Sales'));
    await tester.pumpAndSettle();
    expect(find.text('Sales trend'), findsOneWidget);
    expect(find.text('ETB 1250.50'), findsOneWidget);
  });
}
