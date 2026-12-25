import 'report_models.dart';

class ReportDownload {
  const ReportDownload({
    required this.bytes,
    required this.filename,
    required this.contentType,
    required this.format,
    this.rowCount,
    this.truncated = false,
  });

  final List<int> bytes;
  final String filename;
  final String contentType;
  final String format;
  final int? rowCount;
  final bool truncated;
}

abstract class ReportRepository {
  bool get isConfigured;

  Future<OverviewReport> getOverview(ReportQuery query);

  Future<SalesReport> getSales(ReportQuery query);

  Future<OrdersReport> getOrders(ReportQuery query);

  Future<ProductsReport> getProducts(ReportQuery query);

  Future<WaitersReport> getWaiters(ReportQuery query);

  Future<WaiterTransactionsReport> getWaiterTransactions(ReportQuery query);

  Future<InventoryLevelsReport> getInventoryLevels(ReportQuery query);

  Future<InventoryMovementsReport> getInventoryMovements(ReportQuery query);

  Future<InventoryReceiptsReport> getInventoryReceipts(ReportQuery query);

  Future<ProductionReport> getProduction(ReportQuery query);

  Future<ActivityReport> getActivity(ReportQuery query);

  Future<ReportDownload> exportReport(
    ReportKey report,
    ReportQuery query, {
    String format = 'csv',
  });
}

abstract class ReportFileSaver {
  Future<String?> save({
    required String filename,
    required List<int> bytes,
    required String format,
  });
}
