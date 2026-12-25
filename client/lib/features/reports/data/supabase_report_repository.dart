import '../../../core/errors/app_exception.dart';
import '../../auth/data/supabase_api.dart';
import '../domain/report_models.dart';
import '../domain/report_repository.dart';

class SupabaseReportRepository implements ReportRepository {
  SupabaseReportRepository(this._api);

  final SupabaseApi _api;

  @override
  bool get isConfigured => true;

  String _path(String endpoint, ReportQuery query, {bool includePaging = true, bool includeDate = true}) {
    final params = query.toQueryParameters(
      includePaging: includePaging,
      includeDate: includeDate,
    );
    return Uri(
      path: '/reports/$endpoint',
      queryParameters: params.isEmpty ? null : params,
    ).toString();
  }

  Future<Map<String, dynamic>> _get(
    String endpoint,
    ReportQuery query,
  ) async {
    return _api.get(_path(endpoint, query));
  }

  @override
  Future<OverviewReport> getOverview(ReportQuery query) async {
    final payload = await _get('overview', query);
    try {
      return OverviewReport.fromJson(payload);
    } catch (_) {
      throw const AppException(
        'Unexpected overview report response.',
        code: 'REPORT_PARSE_FAILED',
      );
    }
  }

  @override
  Future<SalesReport> getSales(ReportQuery query) async {
    final payload = await _get('sales', query);
    try {
      return SalesReport.fromJson(payload);
    } catch (_) {
      throw const AppException(
        'Unexpected sales report response.',
        code: 'REPORT_PARSE_FAILED',
      );
    }
  }

  @override
  Future<OrdersReport> getOrders(ReportQuery query) async {
    final payload = await _get('orders', query);
    try {
      return OrdersReport.fromJson(payload);
    } catch (_) {
      throw const AppException(
        'Unexpected orders report response.',
        code: 'REPORT_PARSE_FAILED',
      );
    }
  }

  @override
  Future<ProductsReport> getProducts(ReportQuery query) async {
    final payload = await _get('products', query);
    try {
      return ProductsReport.fromJson(payload);
    } catch (_) {
      throw const AppException(
        'Unexpected products report response.',
        code: 'REPORT_PARSE_FAILED',
      );
    }
  }

  @override
  Future<WaitersReport> getWaiters(ReportQuery query) async {
    final payload = await _get('waiters', query);
    try {
      return WaitersReport.fromJson(payload);
    } catch (_) {
      throw const AppException(
        'Unexpected waiters report response.',
        code: 'REPORT_PARSE_FAILED',
      );
    }
  }

  @override
  Future<WaiterTransactionsReport> getWaiterTransactions(
    ReportQuery query,
  ) async {
    final payload = await _get('waiters/transactions', query);
    try {
      return WaiterTransactionsReport.fromJson(payload);
    } catch (_) {
      throw const AppException(
        'Unexpected waiter transactions response.',
        code: 'REPORT_PARSE_FAILED',
      );
    }
  }

  @override
  Future<InventoryLevelsReport> getInventoryLevels(ReportQuery query) async {
    final payload = await _get('inventory/levels', query);
    try {
      return InventoryLevelsReport.fromJson(payload);
    } catch (_) {
      throw const AppException(
        'Unexpected inventory levels response.',
        code: 'REPORT_PARSE_FAILED',
      );
    }
  }

  @override
  Future<InventoryMovementsReport> getInventoryMovements(
    ReportQuery query,
  ) async {
    final payload = await _get('inventory/movements', query);
    try {
      return InventoryMovementsReport.fromJson(payload);
    } catch (_) {
      throw const AppException(
        'Unexpected inventory movements response.',
        code: 'REPORT_PARSE_FAILED',
      );
    }
  }

  @override
  Future<InventoryReceiptsReport> getInventoryReceipts(
    ReportQuery query,
  ) async {
    final payload = await _get('inventory/receipts', query);
    try {
      return InventoryReceiptsReport.fromJson(payload);
    } catch (_) {
      throw const AppException(
        'Unexpected inventory receipts response.',
        code: 'REPORT_PARSE_FAILED',
      );
    }
  }

  @override
  Future<ProductionReport> getProduction(ReportQuery query) async {
    final payload = await _get('production', query);
    try {
      return ProductionReport.fromJson(payload);
    } catch (_) {
      throw const AppException(
        'Unexpected production report response.',
        code: 'REPORT_PARSE_FAILED',
      );
    }
  }

  @override
  Future<ActivityReport> getActivity(ReportQuery query) async {
    final payload = await _get('activity', query);
    try {
      return ActivityReport.fromJson(payload);
    } catch (_) {
      throw const AppException(
        'Unexpected activity report response.',
        code: 'REPORT_PARSE_FAILED',
      );
    }
  }

  @override
  Future<ReportDownload> exportReport(
    ReportKey report,
    ReportQuery query, {
    String format = 'csv',
  }) async {
    final params = query.toQueryParameters(
      includePaging: false,
      includeDate: report != ReportKey.inventoryLevels,
    );
    params['format'] = format;
    final path = Uri(
      path: '/reports/${report.wireValue}/export',
      queryParameters: params.isEmpty ? null : params,
    ).toString();
    final response = await _api.getBytes(path);
    final resolvedFormat = response.format ?? format;
    return ReportDownload(
      bytes: response.bytes,
      filename:
          response.filename ??
          'kano-lounge-${report.wireValue}.$resolvedFormat',
      contentType: response.contentType,
      format: resolvedFormat,
      rowCount: response.rowCount,
      truncated: response.truncated,
    );
  }
}
