import '../../auth/domain/auth_failures.dart';
import '../../orders/domain/order_models.dart';
import '../domain/cashier_models.dart';
import '../domain/cashier_repository.dart';

class DisabledCashierRepository implements CashierRepository {
  const DisabledCashierRepository();

  @override
  bool get isConfigured => false;

  Never _disabled() => throw const SupabaseNotConfiguredFailure();

  @override
  Future<CashierQueuePage> listQueue(
    OrderDepartment department,
    CashierQueueQuery query,
  ) async => _disabled();

  @override
  Future<List<CashierStockItem>> listStock(OrderDepartment department) async =>
      _disabled();

  @override
  Future<CashierTransactionPage> listTransactions(
    OrderDepartment department, {
    int page = 1,
    int pageSize = 20,
  }) async => _disabled();

  @override
  Future<CashierTask> updateFulfillmentStatus(
    String orderId,
    OrderDepartment department,
    String status,
  ) async => _disabled();

  @override
  Future<CashierTask> updateItemStatus(
    String orderId,
    OrderDepartment department,
    String itemId,
    String status,
  ) async => _disabled();

  @override
  Future<CashierIssueResult> issueFulfillment(
    String orderId,
    OrderDepartment department, {
    required String idempotencyKey,
    required List<CashierIssueItemInput> items,
  }) async => _disabled();
}
