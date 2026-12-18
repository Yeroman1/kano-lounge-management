import '../../../core/errors/app_exception.dart';
import '../../auth/data/supabase_api.dart';
import '../../orders/domain/order_models.dart';
import '../domain/cashier_models.dart';
import '../domain/cashier_repository.dart';

class SupabaseCashierRepository implements CashierRepository {
  SupabaseCashierRepository(this._api);

  final SupabaseApi _api;

  @override
  bool get isConfigured => true;

  @override
  Future<CashierQueuePage> listQueue(
    OrderDepartment department,
    CashierQueueQuery query,
  ) async {
    final uri = Uri(
      path: '/orders/department/queue',
      queryParameters: query.toQueryParameters(department),
    );
    final payload = await _api.get(uri.toString());
    return CashierQueuePage.fromJson(payload);
  }

  @override
  Future<List<CashierStockItem>> listStock(OrderDepartment department) async {
    final uri = Uri(
      path: '/orders/department/stock',
      queryParameters: {'department': department.wireValue},
    );
    final payload = await _api.get(uri.toString());
    final rows = payload['stock'];
    if (rows is! List) {
      throw const AppException(
        'Unexpected department stock response.',
        code: 'CASHIER_STOCK_PARSE_FAILED',
      );
    }
    return rows
        .whereType<Map<String, dynamic>>()
        .map(CashierStockItem.fromJson)
        .toList(growable: false);
  }

  @override
  Future<CashierTransactionPage> listTransactions(
    OrderDepartment department, {
    int page = 1,
    int pageSize = 20,
  }) async {
    final uri = Uri(
      path: '/orders/department/transactions',
      queryParameters: {
        'department': department.wireValue,
        'page': '$page',
        'pageSize': '$pageSize',
      },
    );
    final payload = await _api.get(uri.toString());
    return CashierTransactionPage.fromJson(payload);
  }

  @override
  Future<CashierTask> updateFulfillmentStatus(
    String orderId,
    OrderDepartment department,
    String status,
  ) async {
    final payload = await _api.patch(
      '/orders/$orderId/fulfillments/${department.wireValue}',
      body: {'status': status},
    );
    return _parseTask(payload);
  }

  @override
  Future<CashierTask> updateItemStatus(
    String orderId,
    OrderDepartment department,
    String itemId,
    String status,
  ) async {
    final payload = await _api.patch(
      '/orders/$orderId/fulfillments/${department.wireValue}/items/$itemId',
      body: {'status': status},
    );
    return _parseTask(payload);
  }

  @override
  Future<CashierIssueResult> issueFulfillment(
    String orderId,
    OrderDepartment department, {
    required String idempotencyKey,
    required List<CashierIssueItemInput> items,
  }) async {
    final payload = await _api.post(
      '/orders/$orderId/fulfillments/${department.wireValue}/issues',
      body: {
        'idempotencyKey': idempotencyKey,
        'items': items.map((item) => item.toJson()).toList(growable: false),
      },
    );
    return CashierIssueResult.fromJson(payload);
  }

  CashierTask _parseTask(Map<String, dynamic> payload) {
    final task = payload['task'];
    if (task is! Map<String, dynamic>) {
      throw const AppException(
        'Unexpected department task response.',
        code: 'CASHIER_TASK_PARSE_FAILED',
      );
    }
    return CashierTask.fromJson(task);
  }
}
