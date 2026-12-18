import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/app/app.dart';
import 'package:kano_lounge_client/features/auth/application/auth_providers.dart';
import 'package:kano_lounge_client/features/auth/domain/app_role.dart';
import 'package:kano_lounge_client/features/menu/application/menu_providers.dart';
import 'package:kano_lounge_client/features/menu/domain/menu_models.dart';
import 'package:kano_lounge_client/features/orders/application/order_providers.dart';
import 'package:kano_lounge_client/features/orders/domain/order_models.dart';

import '../support/fakes.dart';
import '../support/menu_fakes.dart';
import '../support/order_fakes.dart';

void main() {
  Future<void> pumpApp(
    WidgetTester tester, {
    required FakeOrderRepository orders,
    FakeMenuRepository? menu,
  }) async {
    final waiter = testProfile(
      id: 'waiter-id',
      fullName: 'Waiter One',
      role: AppRole.waiter,
    );
    final authRepository = FakeAuthRepository(restoreResult: waiter);
    addTearDown(authRepository.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepository),
          orderRepositoryProvider.overrideWithValue(orders),
          if (menu != null) menuRepositoryProvider.overrideWithValue(menu),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('waiter dashboard lists active orders and opens details', (
    tester,
  ) async {
    final orders = FakeOrderRepository(
      orders: [testOrder(status: OrderStatus.ready, tableReference: 'Table 4')],
    );

    await pumpApp(tester, orders: orders);

    expect(find.text('Hello, Waiter One'), findsOneWidget);
    expect(find.text('ORD-0001'), findsOneWidget);
    expect(find.textContaining('Table 4'), findsWidgets);

    await tester.tap(find.text('ORD-0001'));
    await tester.pumpAndSettle();

    expect(find.text('Department progress'), findsOneWidget);
    expect(find.textContaining('Fresh Bread'), findsWidgets);
    expect(find.text('Ready for collection'), findsOneWidget);
  });

  testWidgets('waiter collects a ready order and then serves it', (
    tester,
  ) async {
    final order = testOrder(
      status: OrderStatus.ready,
      fulfillments: [testFulfillment(status: OrderFulfillmentStatus.ready)],
    );
    final orders = FakeOrderRepository(orders: [order]);

    await pumpApp(tester, orders: orders);
    await tester.tap(find.text('ORD-0001'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mark collected'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(orders.collectCalled, isTrue);
    expect(find.text('Ready to serve'), findsOneWidget);

    await tester.tap(find.text('Mark served'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(orders.serveCalled, isTrue);
    expect(find.text('This order has been served.'), findsOneWidget);
  });

  testWidgets('waiter history route shows served orders only', (tester) async {
    final orders = FakeOrderRepository(
      orders: [
        testOrder(orderNumber: 'ORD-ACTIVE', status: OrderStatus.open),
        testOrder(
          id: 'order-2',
          orderNumber: 'ORD-SERVED',
          status: OrderStatus.served,
        ),
      ],
    );

    await pumpApp(tester, orders: orders);
    await tester.tap(find.text('Order history'));
    await tester.pumpAndSettle();

    expect(find.text('ORD-SERVED'), findsOneWidget);
    expect(find.text('ORD-ACTIVE'), findsNothing);
  });

  testWidgets('waiter creates an order from the central menu', (tester) async {
    final menu = FakeMenuRepository(
      products: [testMenuProduct(name: 'Fresh Bread')],
    );
    final orders = FakeOrderRepository(
      createdOrder: testOrder(
        id: 'order-9',
        orderNumber: 'ORD-0009',
        tableReference: 'Table 7',
      ),
    );

    await pumpApp(tester, orders: orders, menu: menu);
    await tester.tap(find.text('New order'));
    await tester.pumpAndSettle();

    expect(find.text('Fresh Bread'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'Table 7');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.text('Review order'), findsOneWidget);
    await tester.tap(find.text('Review order'));
    await tester.pumpAndSettle();

    expect(find.text('Order summary'), findsOneWidget);
    await tester.tap(find.text('Place order'));
    await tester.pumpAndSettle();

    expect(orders.lastCreate, isNotNull);
    expect(orders.lastCreate!.tableReference, 'Table 7');
    expect(orders.lastCreate!.items.single.productId, 'product-1');
    expect(orders.lastCreate!.items.single.quantity, 1);
    expect(find.text('ORD-0009'), findsWidgets);
  });

  testWidgets(
    'waiter can filter menu products by category when creating an order',
    (tester) async {
      final breadCategory = testMenuCategory(
        id: 'cat-bread',
        name: 'Bread',
        department: MenuDepartment.bakery,
      );
      final drinksCategory = testMenuCategory(
        id: 'cat-drinks',
        name: 'Hot Drinks',
        department: MenuDepartment.drinks,
      );
      final menu = FakeMenuRepository(
        categories: [breadCategory, drinksCategory],
        products: [
          testMenuProduct(
            id: 'prod-bread',
            name: 'Butter Croissant',
            category: breadCategory,
          ),
          testMenuProduct(
            id: 'prod-coffee',
            name: 'Cappuccino',
            category: drinksCategory,
          ),
        ],
      );
      final orders = FakeOrderRepository();

      await pumpApp(tester, orders: orders, menu: menu);
      await tester.tap(find.text('New order'));
      await tester.pumpAndSettle();

      expect(find.text('Butter Croissant'), findsOneWidget);
      expect(find.text('Cappuccino'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Hot Drinks'));
      await tester.pumpAndSettle();

      expect(find.text('Cappuccino'), findsOneWidget);
      expect(find.text('Butter Croissant'), findsNothing);
    },
  );

  testWidgets('waiter can cancel an untouched open order', (tester) async {
    final orders = FakeOrderRepository(
      orders: [
        testOrder(
          status: OrderStatus.open,
          fulfillments: [
            testFulfillment(status: OrderFulfillmentStatus.pending),
          ],
        ),
      ],
    );

    await pumpApp(tester, orders: orders);
    await tester.tap(find.text('ORD-0001'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cancel order'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Cancel order'));
    await tester.pumpAndSettle();

    expect(orders.cancelCalled, isTrue);
    expect(find.text('This order was cancelled.'), findsOneWidget);
  });
}
