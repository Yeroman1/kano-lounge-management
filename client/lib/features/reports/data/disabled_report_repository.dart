import '../../../core/errors/app_exception.dart';
import '../domain/report_models.dart';
import '../domain/report_repository.dart';

class DisabledReportRepository implements ReportRepository {
  const DisabledReportRepository();

  Never _disabled() {
    throw const AppException(
      'Reporting is not configured.',
      code: 'REPORTING_NOT_CONFIGURED',
    );
  }

  @override
  bool get isConfigured => false;

  @override
  Future<OverviewReport> getOverview(ReportQuery query) async => _disabled();

  @override
  Future<SalesReport> getSales(ReportQuery query) async => _disabled();

  @override
  Future<OrdersReport> getOrders(ReportQuery query) async => _disabled();

  @override
  Future<ProductsReport> getProducts(ReportQuery query) async => _disabled();

  @override
  Future<WaitersReport> getWaiters(ReportQuery query) async => _disabled();

  @override
  Future<WaiterTransactionsReport> getWaiterTransactions(
    ReportQuery query,
  ) async => _disabled();

  @override
  Future<InventoryLevelsReport> getInventoryLevels(ReportQuery query) async =>
      _disabled();

  @override
  Future<InventoryMovementsReport> getInventoryMovements(
    ReportQuery query,
  ) async => _disabled();

  @override
  Future<InventoryReceiptsReport> getInventoryReceipts(
    ReportQuery query,
  ) async => _disabled();

  @override
  Future<ProductionReport> getProduction(ReportQuery query) async => _disabled();

  @override
  Future<ActivityReport> getActivity(ReportQuery query) async => _disabled();

  @override
  Future<ReportDownload> exportReport(
    ReportKey report,
    ReportQuery query, {
    String format = 'csv',
  }) async => _disabled();
}
