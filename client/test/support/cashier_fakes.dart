import 'package:kano_lounge_client/features/cashier/domain/cashier_models.dart';
import 'package:kano_lounge_client/features/cashier/domain/cashier_repository.dart';
import 'package:kano_lounge_client/features/orders/domain/order_models.dart';

import 'order_fakes.dart';

class FakeCashierRepository implements CashierRepository {
  FakeCashierRepository({
    required this.department,
    required this.task,
    List<CashierStockItem>? stock,
    List<CashierTransaction>? transactions,
  }) : stock = stock ?? const <CashierStockItem>[],
       transactions = transactions ?? const <CashierTransaction>[];

  final OrderDepartment department;
  CashierTask task;
  final List<CashierStockItem> stock;
  final List<CashierTransaction> transactions;

  String? lastFulfillmentStatus;
  String? lastItemId;
  String? lastItemStatus;
  String? lastIssueKey;
  List<CashierIssueItemInput> lastIssueItems = const [];

  @override
  bool get isConfigured => true;

  @override
  Future<CashierQueuePage> listQueue(
    OrderDepartment department,
    CashierQueueQuery query,
  ) async {
    return CashierQueuePage(
      tasks: [task],
      page: query.page,
      pageSize: query.pageSize,
      total: 1,
      totalPages: 1,
    );
  }

  @override
  Future<List<CashierStockItem>> listStock(OrderDepartment department) async {
    return stock;
  }

  @override
  Future<CashierTransactionPage> listTransactions(
    OrderDepartment department, {
    int page = 1,
    int pageSize = 20,
  }) async {
    return CashierTransactionPage(
      transactions: transactions,
      page: page,
      pageSize: pageSize,
      total: transactions.length,
      totalPages: transactions.isEmpty ? 0 : 1,
    );
  }

  @override
  Future<CashierTask> updateFulfillmentStatus(
    String orderId,
    OrderDepartment department,
    String status,
  ) async {
    lastFulfillmentStatus = status;
    final fulfillmentStatus = OrderFulfillmentStatus.fromWire(status);
    task = _replaceTask(
      fulfillmentStatus: fulfillmentStatus,
      itemStatus: fulfillmentStatus,
    );
    return task;
  }

  @override
  Future<CashierTask> updateItemStatus(
    String orderId,
    OrderDepartment department,
    String itemId,
    String status,
  ) async {
    lastItemId = itemId;
    lastItemStatus = status;
    final nextStatus = OrderFulfillmentStatus.fromWire(status);
    final items = task.fulfillment.items
        .map(
          (item) =>
              item.id == itemId ? _replaceItem(item, status: nextStatus) : item,
        )
        .toList(growable: false);
    final anyPreparing = items.any(
      (item) => item.status == OrderFulfillmentStatus.preparing,
    );
    final allReady = items.every(
      (item) =>
          item.status == OrderFulfillmentStatus.ready ||
          item.status == OrderFulfillmentStatus.issued,
    );
    task = _replaceTask(
      fulfillmentStatus: allReady
          ? OrderFulfillmentStatus.ready
          : anyPreparing
          ? OrderFulfillmentStatus.preparing
          : OrderFulfillmentStatus.pending,
      items: items,
    );
    return task;
  }

  @override
  Future<CashierIssueResult> issueFulfillment(
    String orderId,
    OrderDepartment department, {
    required String idempotencyKey,
    required List<CashierIssueItemInput> items,
  }) async {
    lastIssueKey = idempotencyKey;
    lastIssueItems = items;
    final issuedIds = {for (final item in items) item.orderItemId};
    final updatedItems = task.fulfillment.items
        .map((item) {
          if (!issuedIds.contains(item.id)) {
            return item;
          }
          return _replaceItem(
            item,
            status: OrderFulfillmentStatus.issued,
            issuedQuantity: item.quantity,
          );
        })
        .toList(growable: false);
    task = _replaceTask(
      fulfillmentStatus: OrderFulfillmentStatus.issued,
      items: updatedItems,
    );
    return CashierIssueResult(
      issueId: 'issue-1',
      fulfillmentId: task.fulfillment.id,
      totalAmount: items.fold(
        0,
        (total, item) =>
            total +
            (task.fulfillment.items
                    .firstWhere((row) => row.id == item.orderItemId)
                    .unitPrice *
                item.quantity),
      ),
      currency: 'ETB',
      fulfillmentStatus: OrderFulfillmentStatus.issued,
      idempotent: false,
    );
  }

  CashierTask _replaceTask({
    OrderFulfillmentStatus? fulfillmentStatus,
    OrderFulfillmentStatus? itemStatus,
    List<OrderItem>? items,
  }) {
    final nextItems =
        items ??
        task.fulfillment.items
            .map(
              (item) => itemStatus == null
                  ? item
                  : _replaceItem(item, status: itemStatus),
            )
            .toList(growable: false);
    return CashierTask(
      order: task.order,
      fulfillment: OrderFulfillment(
        id: task.fulfillment.id,
        department: task.fulfillment.department,
        status: fulfillmentStatus ?? task.fulfillment.status,
        handledById: task.fulfillment.handledById,
        handledByName: task.fulfillment.handledByName,
        issuedAt: task.fulfillment.issuedAt,
        createdAt: task.fulfillment.createdAt,
        updatedAt: task.fulfillment.updatedAt,
        items: nextItems,
      ),
    );
  }

  OrderItem _replaceItem(
    OrderItem item, {
    OrderFulfillmentStatus? status,
    double? issuedQuantity,
  }) {
    return OrderItem(
      id: item.id,
      fulfillmentId: item.fulfillmentId,
      productId: item.productId,
      productName: item.productName,
      categoryName: item.categoryName,
      department: item.department,
      unitOfMeasure: item.unitOfMeasure,
      unitPrice: item.unitPrice,
      quantity: item.quantity,
      issuedQuantity: issuedQuantity ?? item.issuedQuantity,
      lineTotal: item.lineTotal,
      status: status ?? item.status,
      note: item.note,
      createdAt: item.createdAt,
      updatedAt: item.updatedAt,
      imageUrl: item.imageUrl,
    );
  }
}

CashierTask testCashierTask({
  OrderDepartment department = OrderDepartment.bakery,
  OrderFulfillmentStatus fulfillmentStatus = OrderFulfillmentStatus.pending,
  List<OrderItem>? items,
}) {
  final order = testOrder();
  final fulfillment = testFulfillment(
    department: department,
    status: fulfillmentStatus,
    items: items,
  );
  return CashierTask(
    order: CashierOrderSummary(
      id: order.id,
      orderNumber: order.orderNumber,
      waiterId: order.waiterId,
      waiterName: order.waiterName,
      tableReference: order.tableReference,
      notes: order.notes,
      status: order.status,
      totalAmount: order.totalAmount,
      currency: order.currency,
      createdAt: order.createdAt,
      updatedAt: order.updatedAt,
    ),
    fulfillment: fulfillment,
  );
}
