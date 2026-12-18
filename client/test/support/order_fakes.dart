import 'dart:math';

import 'package:kano_lounge_client/features/orders/domain/order_models.dart';
import 'package:kano_lounge_client/features/orders/domain/order_repository.dart';

OrderItem testOrderItem({
  String id = 'item-1',
  String fulfillmentId = 'fulfillment-1',
  String productId = 'product-1',
  String productName = 'Fresh Bread',
  String categoryName = 'Bread',
  OrderDepartment department = OrderDepartment.bakery,
  String unitOfMeasure = 'unit',
  double unitPrice = 35.5,
  double quantity = 2,
  double issuedQuantity = 0,
  OrderFulfillmentStatus status = OrderFulfillmentStatus.pending,
  String? note,
  String? imageUrl,
}) {
  return OrderItem(
    id: id,
    fulfillmentId: fulfillmentId,
    productId: productId,
    productName: productName,
    categoryName: categoryName,
    department: department,
    unitOfMeasure: unitOfMeasure,
    unitPrice: unitPrice,
    quantity: quantity,
    issuedQuantity: issuedQuantity,
    lineTotal: unitPrice * quantity,
    status: status,
    note: note,
    createdAt: DateTime(2026, 12, 13, 10),
    updatedAt: DateTime(2026, 12, 13, 10),
    imageUrl: imageUrl,
  );
}

OrderFulfillment testFulfillment({
  String id = 'fulfillment-1',
  OrderDepartment department = OrderDepartment.bakery,
  OrderFulfillmentStatus status = OrderFulfillmentStatus.pending,
  String? handledByName,
  List<OrderItem>? items,
}) {
  return OrderFulfillment(
    id: id,
    department: department,
    status: status,
    handledById: null,
    handledByName: handledByName,
    issuedAt: null,
    createdAt: DateTime(2026, 12, 13, 10),
    updatedAt: DateTime(2026, 12, 13, 10),
    items: items ?? [testOrderItem(fulfillmentId: id, status: status)],
  );
}

CustomerOrder testOrder({
  String id = 'order-1',
  String orderNumber = 'ORD-0001',
  String waiterId = 'waiter-id',
  String? waiterName = 'Waiter One',
  String? tableReference = 'Table 4',
  String? notes,
  OrderStatus status = OrderStatus.open,
  List<OrderFulfillment>? fulfillments,
  List<OrderItem>? items,
  double? totalAmount,
}) {
  final orderFulfillments =
      fulfillments ??
      [testFulfillment(status: _fulfillmentStatusForOrder(status))];
  final orderItems =
      items ??
      orderFulfillments
          .expand((fulfillment) => fulfillment.items)
          .toList(growable: false);
  return CustomerOrder(
    id: id,
    orderNumber: orderNumber,
    waiterId: waiterId,
    waiterName: waiterName,
    tableReference: tableReference,
    notes: notes,
    status: status,
    totalAmount:
        totalAmount ?? orderItems.fold(0, (sum, item) => sum + item.lineTotal),
    currency: 'ETB',
    createdAt: DateTime(2026, 12, 13, 10),
    updatedAt: DateTime(2026, 12, 13, 10),
    collectedAt: status == OrderStatus.collected || status == OrderStatus.served
        ? DateTime(2026, 12, 13, 10, 15)
        : null,
    servedAt: status == OrderStatus.served
        ? DateTime(2026, 12, 13, 10, 25)
        : null,
    cancelledAt: null,
    fulfillments: orderFulfillments,
    items: orderItems,
  );
}

OrderFulfillmentStatus _fulfillmentStatusForOrder(OrderStatus status) {
  return switch (status) {
    OrderStatus.open => OrderFulfillmentStatus.pending,
    OrderStatus.inProgress => OrderFulfillmentStatus.preparing,
    OrderStatus.ready ||
    OrderStatus.collected ||
    OrderStatus.served => OrderFulfillmentStatus.ready,
    OrderStatus.cancelled => OrderFulfillmentStatus.cancelled,
  };
}

class FakeOrderRepository implements OrderRepository {
  FakeOrderRepository({List<CustomerOrder>? orders, this.createdOrder})
    : orders = [...?orders];

  final List<CustomerOrder> orders;
  CustomerOrder? createdOrder;
  CreateOrderInput? lastCreate;
  bool collectCalled = false;
  bool serveCalled = false;
  bool cancelCalled = false;
  String? lastCancelReason;

  @override
  bool get isConfigured => true;

  @override
  Future<OrderPage> listOrders(OrderListQuery query) async {
    final search = query.search?.toLowerCase();
    final statuses = query.view == OrderListView.active
        ? {
            OrderStatus.open,
            OrderStatus.inProgress,
            OrderStatus.ready,
            OrderStatus.collected,
          }
        : {OrderStatus.served, OrderStatus.cancelled};
    final filtered = orders
        .where((order) {
          if (!statuses.contains(order.status)) {
            return false;
          }
          if (search == null || search.isEmpty) {
            return true;
          }
          return order.orderNumber.toLowerCase().contains(search) ||
              (order.tableReference?.toLowerCase().contains(search) ?? false);
        })
        .toList(growable: false);

    final start = (query.page - 1) * query.pageSize;
    final end = min(start + query.pageSize, filtered.length);
    final pageOrders = start >= filtered.length
        ? const <CustomerOrder>[]
        : filtered.sublist(start, end);

    return OrderPage(
      orders: pageOrders,
      page: query.page,
      pageSize: query.pageSize,
      total: filtered.length,
      totalPages: filtered.isEmpty
          ? 0
          : (filtered.length / query.pageSize).ceil(),
    );
  }

  @override
  Future<CustomerOrder> getOrder(String id) async {
    return orders.firstWhere((order) => order.id == id);
  }

  @override
  Future<CustomerOrder> createOrder(CreateOrderInput input) async {
    lastCreate = input;
    final order = createdOrder ?? testOrder();
    orders.insert(0, order);
    return order;
  }

  @override
  Future<CustomerOrder> collectOrder(String id) async {
    collectCalled = true;
    return _updateStatus(id, OrderStatus.collected);
  }

  @override
  Future<CustomerOrder> serveOrder(String id) async {
    serveCalled = true;
    return _updateStatus(id, OrderStatus.served);
  }

  @override
  Future<CustomerOrder> cancelOrder(String id, {String? reason}) async {
    cancelCalled = true;
    lastCancelReason = reason;
    return _updateStatus(id, OrderStatus.cancelled);
  }

  CustomerOrder _updateStatus(String id, OrderStatus status) {
    final index = orders.indexWhere((order) => order.id == id);
    final current = orders[index];
    final updated = CustomerOrder(
      id: current.id,
      orderNumber: current.orderNumber,
      waiterId: current.waiterId,
      waiterName: current.waiterName,
      tableReference: current.tableReference,
      notes: current.notes,
      status: status,
      totalAmount: current.totalAmount,
      currency: current.currency,
      createdAt: current.createdAt,
      updatedAt: DateTime(2026, 12, 13, 10, 30),
      collectedAt:
          status == OrderStatus.collected || status == OrderStatus.served
          ? DateTime(2026, 12, 13, 10, 15)
          : current.collectedAt,
      servedAt: status == OrderStatus.served
          ? DateTime(2026, 12, 13, 10, 25)
          : current.servedAt,
      cancelledAt: status == OrderStatus.cancelled
          ? DateTime(2026, 12, 13, 10, 28)
          : current.cancelledAt,
      fulfillments: status == OrderStatus.cancelled
          ? current.fulfillments
                .map(
                  (f) => OrderFulfillment(
                    id: f.id,
                    department: f.department,
                    status: OrderFulfillmentStatus.cancelled,
                    handledById: f.handledById,
                    handledByName: f.handledByName,
                    issuedAt: f.issuedAt,
                    createdAt: f.createdAt,
                    updatedAt: f.updatedAt,
                    items: f.items,
                  ),
                )
                .toList(growable: false)
          : current.fulfillments,
      items: current.items,
    );
    orders[index] = updated;
    return updated;
  }
}
