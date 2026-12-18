import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/app/app.dart';
import 'package:kano_lounge_client/features/auth/application/auth_providers.dart';
import 'package:kano_lounge_client/features/auth/domain/app_role.dart';
import 'package:kano_lounge_client/features/cashier/application/cashier_providers.dart';
import 'package:kano_lounge_client/features/cashier/domain/cashier_models.dart';
import 'package:kano_lounge_client/features/orders/domain/order_models.dart';

import '../support/cashier_fakes.dart';
import '../support/fakes.dart';
import '../support/order_fakes.dart';

void main() {
  Future<void> pumpCashier(
    WidgetTester tester, {
    required AppRole role,
    required FakeCashierRepository repository,
  }) async {
    final auth = FakeAuthRepository(
      restoreResult: testProfile(fullName: 'Counter User', role: role),
    );
    addTearDown(auth.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          cashierRepositoryProvider.overrideWithValue(repository),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('bakery cashier progresses readiness and issues items', (
    tester,
  ) async {
    final repository = FakeCashierRepository(
      department: OrderDepartment.bakery,
      task: testCashierTask(
        items: [
          testOrderItem(
            id: 'bread-item',
            department: OrderDepartment.bakery,
            productName: 'Fresh Bread',
            quantity: 2,
          ),
        ],
      ),
    );

    await pumpCashier(
      tester,
      role: AppRole.bakeryCashier,
      repository: repository,
    );

    expect(find.text('Bakery Cashier Dashboard'), findsOneWidget);
    expect(find.text('ORD-0001'), findsOneWidget);
    expect(find.text('Start preparing'), findsOneWidget);

    await tester.tap(find.text('Start preparing'));
    await tester.pumpAndSettle();
    expect(repository.lastFulfillmentStatus, 'preparing');
    expect(find.text('Mark all ready'), findsOneWidget);

    await tester.tap(find.text('Mark all ready'));
    await tester.pumpAndSettle();
    expect(find.text('Issue items'), findsOneWidget);

    await tester.tap(find.text('Issue items'));
    await tester.pumpAndSettle();
    expect(find.text('Issue ORD-0001'), findsOneWidget);
    expect(find.text('Outstanding 2 unit'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Issue items'),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.lastIssueKey, isNotNull);
    expect(repository.lastIssueItems.single.orderItemId, 'bread-item');
    expect(repository.lastIssueItems.single.quantity, 2);
  });

  testWidgets('drinks cashier prepares drinks item by item', (tester) async {
    final repository = FakeCashierRepository(
      department: OrderDepartment.drinks,
      task: testCashierTask(
        department: OrderDepartment.drinks,
        items: [
          testOrderItem(
            id: 'juice-item',
            fulfillmentId: 'fulfillment-drinks',
            productId: 'juice',
            productName: 'Mango Juice',
            department: OrderDepartment.drinks,
            quantity: 1,
            unitPrice: 25,
          ),
          testOrderItem(
            id: 'tea-item',
            fulfillmentId: 'fulfillment-drinks',
            productId: 'tea',
            productName: 'Mint Tea',
            department: OrderDepartment.drinks,
            quantity: 1,
            unitPrice: 30,
          ),
        ],
      ),
    );

    await pumpCashier(
      tester,
      role: AppRole.drinksCashier,
      repository: repository,
    );

    expect(find.text('Drinks Cashier Dashboard'), findsOneWidget);
    expect(find.text('Start'), findsNWidgets(2));
    expect(find.text('Mark each drink ready before issuing.'), findsOneWidget);

    await tester.tap(find.text('Start').first);
    await tester.pumpAndSettle();
    expect(repository.lastItemId, 'juice-item');
    expect(repository.lastItemStatus, 'preparing');
    expect(find.text('Mark ready'), findsOneWidget);

    await tester.tap(find.text('Mark ready'));
    await tester.pumpAndSettle();
    expect(repository.lastItemStatus, 'ready');
    expect(find.text('Start'), findsOneWidget);

    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark ready'));
    await tester.pumpAndSettle();

    expect(find.text('Issue ready items'), findsOneWidget);
  });

  testWidgets('stock and transaction tabs render department data', (
    tester,
  ) async {
    final repository = FakeCashierRepository(
      department: OrderDepartment.drinks,
      task: testCashierTask(department: OrderDepartment.drinks),
      stock: const [
        CashierStockItem(
          itemType: CashierStockItemType.ingredient,
          id: 'milk',
          name: 'Milk',
          department: OrderDepartment.drinks,
          departmentScope: 'drinks',
          unitOfMeasure: 'liter',
          quantityOnHand: 1,
          lowStockThreshold: 2,
          isLowStock: true,
        ),
      ],
      transactions: [
        CashierTransaction(
          id: 'issue-1',
          orderId: 'order-1',
          orderNumber: 'ORD-0001',
          fulfillmentId: 'fulfillment-drinks',
          department: OrderDepartment.drinks,
          waiterId: 'waiter-id',
          waiterName: 'Waiter One',
          issuedById: 'cashier-id',
          issuedByName: 'Counter User',
          totalAmount: 25,
          currency: 'ETB',
          createdAt: DateTime(2026, 12, 15, 10),
          items: const [
            CashierTransactionItem(
              id: 'line-1',
              orderItemId: 'juice-item',
              productId: 'juice',
              productName: 'Mango Juice',
              unitOfMeasure: 'glass',
              unitPrice: 25,
              quantityIssued: 1,
              lineTotal: 25,
            ),
          ],
        ),
      ],
    );

    await pumpCashier(
      tester,
      role: AppRole.drinksCashier,
      repository: repository,
    );

    await tester.tap(find.text('Stock'));
    await tester.pumpAndSettle();
    expect(find.text('Milk'), findsOneWidget);
    expect(find.text('Low stock'), findsOneWidget);
    expect(find.text('1 low stock'), findsOneWidget);

    await tester.tap(find.text('Transactions'));
    await tester.pumpAndSettle();
    expect(find.text('ORD-0001'), findsOneWidget);
    expect(find.text('ETB 25.00'), findsOneWidget);
  });
}
