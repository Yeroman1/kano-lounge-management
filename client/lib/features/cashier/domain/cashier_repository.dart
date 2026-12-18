import '../../orders/domain/order_models.dart';
import 'cashier_models.dart';

abstract class CashierRepository {
  bool get isConfigured;

  Future<CashierQueuePage> listQueue(
    OrderDepartment department,
    CashierQueueQuery query,
  );

  Future<List<CashierStockItem>> listStock(OrderDepartment department);

  Future<CashierTransactionPage> listTransactions(
    OrderDepartment department, {
    int page = 1,
    int pageSize = 20,
  });

  Future<CashierTask> updateFulfillmentStatus(
    String orderId,
    OrderDepartment department,
    String status,
  );

  Future<CashierTask> updateItemStatus(
    String orderId,
    OrderDepartment department,
    String itemId,
    String status,
  );

  Future<CashierIssueResult> issueFulfillment(
    String orderId,
    OrderDepartment department, {
    required String idempotencyKey,
    required List<CashierIssueItemInput> items,
  });
}
