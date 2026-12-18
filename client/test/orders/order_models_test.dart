import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/features/orders/domain/order_models.dart';

void main() {
  test('parses an order and derives readiness and totals', () {
    final order = CustomerOrder.fromJson({
      'id': 'order-1',
      'orderNumber': 'ORD-0001',
      'waiterId': 'waiter-1',
      'waiterName': 'Waiter One',
      'tableReference': 'Table 4',
      'notes': 'Serve warm',
      'status': 'ready',
      'totalAmount': '91.00',
      'currency': 'ETB',
      'createdAt': '2026-12-13T10:00:00.000Z',
      'updatedAt': '2026-12-13T10:05:00.000Z',
      'collectedAt': null,
      'servedAt': null,
      'cancelledAt': null,
      'fulfillments': [
        {
          'id': 'fulfillment-1',
          'department': 'bakery',
          'status': 'ready',
          'handledById': null,
          'handledByName': null,
          'issuedAt': null,
          'createdAt': '2026-12-13T10:00:00.000Z',
          'updatedAt': '2026-12-13T10:05:00.000Z',
          'items': [
            {
              'id': 'item-1',
              'fulfillmentId': 'fulfillment-1',
              'productId': 'product-1',
              'productName': 'Fresh Bread',
              'categoryName': 'Bread',
              'department': 'bakery',
              'unitOfMeasure': 'unit',
              'unitPrice': '35.50',
              'quantity': '2',
              'issuedQuantity': '1',
              'lineTotal': '71.00',
              'status': 'ready',
              'imageUrl': 'https://example.test/bread.jpg',
              'note': 'Slice it',
              'createdAt': '2026-12-13T10:00:00.000Z',
              'updatedAt': '2026-12-13T10:05:00.000Z',
            },
          ],
        },
      ],
      'items': [
        {
          'id': 'item-1',
          'fulfillmentId': 'fulfillment-1',
          'productId': 'product-1',
          'productName': 'Fresh Bread',
          'categoryName': 'Bread',
          'department': 'bakery',
          'unitOfMeasure': 'unit',
          'unitPrice': '35.50',
          'quantity': '2',
          'issuedQuantity': '1',
          'lineTotal': '71.00',
          'status': 'ready',
          'imageUrl': 'https://example.test/bread.jpg',
          'note': 'Slice it',
          'createdAt': '2026-12-13T10:00:00.000Z',
          'updatedAt': '2026-12-13T10:05:00.000Z',
        },
      ],
    });

    expect(order.orderNumber, 'ORD-0001');
    expect(order.totalLabel, 'ETB 91.00');
    expect(order.itemCountLabel, '1 item');
    expect(order.totalQuantity, 2);
    expect(order.canCollect, isTrue);
    expect(order.canServe, isFalse);
    expect(order.displayStatusLabel, 'Ready');
    expect(order.items.single.note, 'Slice it');
    expect(order.items.single.issuedQuantity, 1);
    expect(order.items.single.outstandingQuantity, 1);
    expect(order.items.single.isFullyIssued, isFalse);
    expect(
      order.items.single.imageUrl,
      'https://example.test/bread.jpg',
    );
    expect(order.fulfillments.single.department, OrderDepartment.bakery);
  });

  test('shows partially ready while departments are still working', () {
    final order = CustomerOrder(
      id: 'order-2',
      orderNumber: 'ORD-0002',
      waiterId: 'waiter-1',
      waiterName: 'Waiter One',
      tableReference: 'Table 2',
      notes: null,
      status: OrderStatus.inProgress,
      totalAmount: 20,
      currency: 'ETB',
      createdAt: DateTime(2026, 12, 13),
      updatedAt: DateTime(2026, 12, 13),
      collectedAt: null,
      servedAt: null,
      cancelledAt: null,
      fulfillments: const [
        OrderFulfillment(
          id: 'fulfillment-1',
          department: OrderDepartment.bakery,
          status: OrderFulfillmentStatus.ready,
          handledById: null,
          handledByName: null,
          issuedAt: null,
          createdAt: null,
          updatedAt: null,
          items: [],
        ),
        OrderFulfillment(
          id: 'fulfillment-2',
          department: OrderDepartment.drinks,
          status: OrderFulfillmentStatus.preparing,
          handledById: null,
          handledByName: null,
          issuedAt: null,
          createdAt: null,
          updatedAt: null,
          items: [],
        ),
      ],
      items: const [],
    );

    expect(order.hasPartiallyReady, isTrue);
    expect(order.displayStatusLabel, 'Partially ready');
    expect(order.canCollect, isFalse);
  });

  test('does not allow collection until all active departments are ready', () {
    final order = CustomerOrder(
      id: 'order-3',
      orderNumber: 'ORD-0003',
      waiterId: 'waiter-1',
      waiterName: null,
      tableReference: null,
      notes: null,
      status: OrderStatus.ready,
      totalAmount: 0,
      currency: 'ETB',
      createdAt: null,
      updatedAt: null,
      collectedAt: null,
      servedAt: null,
      cancelledAt: null,
      fulfillments: const [
        OrderFulfillment(
          id: 'fulfillment-1',
          department: OrderDepartment.bakery,
          status: OrderFulfillmentStatus.ready,
          handledById: null,
          handledByName: null,
          issuedAt: null,
          createdAt: null,
          updatedAt: null,
          items: [],
        ),
        OrderFulfillment(
          id: 'fulfillment-2',
          department: OrderDepartment.drinks,
          status: OrderFulfillmentStatus.pending,
          handledById: null,
          handledByName: null,
          issuedAt: null,
          createdAt: null,
          updatedAt: null,
          items: [],
        ),
      ],
      items: const [],
    );

    expect(order.canCollect, isFalse);
  });

  test('builds list query parameters and idempotency keys', () {
    const query = OrderListQuery(
      view: OrderListView.history,
      search: ' Table 4 ',
      page: 2,
      pageSize: 25,
    );

    expect(query.toQueryParameters(), {
      'view': 'history',
      'page': '2',
      'pageSize': '25',
      'search': 'Table 4',
    });

    final keys = {
      for (var index = 0; index < 100; index++) newOrderIdempotencyKey(),
    };
    expect(keys, hasLength(100));
    expect(keys.every((key) => key.length >= 8), isTrue);
  });

  test('canCancel is true only for open orders with pending fulfillments', () {
    final openPending = CustomerOrder(
      id: 'order-4',
      orderNumber: 'ORD-0004',
      waiterId: 'waiter-1',
      waiterName: null,
      tableReference: 'Table 3',
      notes: null,
      status: OrderStatus.open,
      totalAmount: 100,
      currency: 'ETB',
      createdAt: null,
      updatedAt: null,
      collectedAt: null,
      servedAt: null,
      cancelledAt: null,
      fulfillments: const [
        OrderFulfillment(
          id: 'fulfillment-1',
          department: OrderDepartment.bakery,
          status: OrderFulfillmentStatus.pending,
          handledById: null,
          handledByName: null,
          issuedAt: null,
          createdAt: null,
          updatedAt: null,
          items: [],
        ),
      ],
      items: const [],
    );

    expect(openPending.canCancel, isTrue);

    final openPreparing = CustomerOrder(
      id: 'order-5',
      orderNumber: 'ORD-0005',
      waiterId: 'waiter-1',
      waiterName: null,
      tableReference: 'Table 3',
      notes: null,
      status: OrderStatus.open,
      totalAmount: 100,
      currency: 'ETB',
      createdAt: null,
      updatedAt: null,
      collectedAt: null,
      servedAt: null,
      cancelledAt: null,
      fulfillments: const [
        OrderFulfillment(
          id: 'fulfillment-1',
          department: OrderDepartment.bakery,
          status: OrderFulfillmentStatus.preparing,
          handledById: null,
          handledByName: null,
          issuedAt: null,
          createdAt: null,
          updatedAt: null,
          items: [],
        ),
      ],
      items: const [],
    );

    expect(openPreparing.canCancel, isFalse);
  });
}
