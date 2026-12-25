import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/app/app.dart';
import 'package:kano_lounge_client/features/auth/application/auth_providers.dart';
import 'package:kano_lounge_client/features/auth/domain/app_role.dart';
import 'package:kano_lounge_client/features/inventory/application/inventory_providers.dart';
import 'package:kano_lounge_client/features/inventory/domain/inventory_models.dart';

import '../support/fakes.dart';
import '../support/phase6_fakes.dart';

void main() {
  testWidgets('admin manages ingredients and views stock movement history', (
    tester,
  ) async {
    final admin = testProfile(role: AppRole.admin);
    final authRepository = FakeAuthRepository(restoreResult: admin);
    final inventoryRepository = FakeInventoryRepository(
      ingredients: [testIngredient()],
      movements: [testMovement()],
    );
    addTearDown(authRepository.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepository),
          inventoryRepositoryProvider.overrideWithValue(inventoryRepository),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Manage ingredients'));
    await tester.pumpAndSettle();

    expect(find.text('Ingredient management'), findsOneWidget);
    expect(find.text('Bread Flour'), findsOneWidget);
    expect(find.text('20 kg on hand'), findsOneWidget);
    expect(find.text('Add ingredient'), findsOneWidget);

    await tester.tap(find.byTooltip('Ingredient actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Movement history'));
    await tester.pumpAndSettle();

    expect(find.text('Bread Flour movements'), findsOneWidget);
    expect(find.text('Purchase in'), findsOneWidget);
    expect(find.text('+10 • balance 20 • Admin One'), findsOneWidget);

    await tester.tap(find.byType(ModalBarrier).last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add ingredient'));
    await tester.pumpAndSettle();

    expect(find.text('Add ingredient'), findsWidgets);
    await tester.enterText(find.byType(TextFormField).first, 'Caster Sugar');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(inventoryRepository.lastCreate?.name, 'Caster Sugar');
    expect(
      inventoryRepository.lastCreate?.departmentScope,
      IngredientScope.bakery,
    );
  });

  testWidgets('admin records a receipt from the inventory dashboard', (
    tester,
  ) async {
    final admin = testProfile(role: AppRole.admin);
    final authRepository = FakeAuthRepository(restoreResult: admin);
    final inventoryRepository = FakeInventoryRepository(
      ingredients: [
        testIngredient(
          categoryId: 'category-1',
          categoryName: 'Flour',
          averageUnitCostEtb: 45,
          stockValueEtb: 900,
        ),
      ],
      categories: [testCategory()],
      movements: [testMovement()],
    );
    addTearDown(authRepository.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepository),
          inventoryRepositoryProvider.overrideWithValue(inventoryRepository),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Inventory dashboard'));
    await tester.pumpAndSettle();

    expect(find.text('Inventory management'), findsOneWidget);
    expect(find.text('Stock valuation'), findsOneWidget);

    await tester.tap(find.text('Stock receiving'));
    await tester.pumpAndSettle();

    expect(find.text('Stock receiving'), findsOneWidget);
    await tester.tap(find.text('New receipt'));
    await tester.pumpAndSettle();

    expect(find.text('Record stock receipt'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), '12');
    await tester.enterText(find.byType(TextFormField).at(1), 'Kano Millers');
    await tester.enterText(find.byType(TextFormField).at(2), '540');
    await tester.tap(find.text('Record receipt'));
    await tester.pumpAndSettle();

    expect(inventoryRepository.lastReceiptIngredientId, 'ingredient-1');
    expect(inventoryRepository.lastReceiptInput?.quantity, 12);
    expect(inventoryRepository.lastReceiptInput?.supplierName, 'Kano Millers');
    expect(inventoryRepository.lastReceiptInput?.totalCostEtb, 540);
    expect(
      inventoryRepository.lastReceiptInput?.idempotencyKey.length,
      greaterThanOrEqualTo(8),
    );
    expect(find.textContaining('Bread Flour'), findsWidgets);
  });

  testWidgets('admin creates a category and reverses a stock movement', (
    tester,
  ) async {
    final admin = testProfile(role: AppRole.admin);
    final authRepository = FakeAuthRepository(restoreResult: admin);
    final inventoryRepository = FakeInventoryRepository(
      ingredients: [testIngredient()],
      movements: [testMovement(reason: 'Initial delivery')],
    );
    addTearDown(authRepository.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepository),
          inventoryRepositoryProvider.overrideWithValue(inventoryRepository),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Inventory dashboard'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Categories'));
    await tester.pumpAndSettle();
    expect(find.text('Inventory categories'), findsOneWidget);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Dry Goods');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(inventoryRepository.lastCategoryCreate?.name, 'Dry Goods');
    expect(
      inventoryRepository.lastCategoryCreate?.departmentScope,
      IngredientScope.bakery,
    );

    await tester.tap(find.byTooltip('Back to inventory'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Movements'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Movements'));
    await tester.pumpAndSettle();
    expect(find.text('Stock movements'), findsOneWidget);
    expect(find.textContaining('Purchase in'), findsOneWidget);

    await tester.tap(find.text('Reverse'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Wrong delivery');
    await tester.tap(find.text('Reverse movement'));
    await tester.pumpAndSettle();

    expect(inventoryRepository.lastReversedMovementId, 'movement-1');
    expect(inventoryRepository.lastReversalReason, 'Wrong delivery');
    expect(
      inventoryRepository.lastReversalKey?.length,
      greaterThanOrEqualTo(8),
    );
  });

  testWidgets('admin records wastage from finished stock', (tester) async {
    final admin = testProfile(role: AppRole.admin);
    final authRepository = FakeAuthRepository(restoreResult: admin);
    final inventoryRepository = FakeInventoryRepository(
      ingredients: [testIngredient()],
      productStock: [testProductStock()],
    );
    addTearDown(authRepository.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepository),
          inventoryRepositoryProvider.overrideWithValue(inventoryRepository),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Bakery finished stock'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bakery finished stock'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Adjust finished stock'));
    await tester.pumpAndSettle();
    expect(find.text('Adjust Fresh Bread'), findsOneWidget);
    await tester.tap(find.text('Adjustment').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wastage').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '2');
    await tester.enterText(find.byType(TextFormField).last, 'Damaged');
    await tester.tap(find.text('Record wastage'));
    await tester.pumpAndSettle();

    expect(inventoryRepository.lastAdjustedProductId, 'product-1');
    expect(inventoryRepository.lastAdjustmentInput?.quantity, 2);
    expect(inventoryRepository.lastAdjustmentInput?.mode, AdjustmentMode.delta);
    expect(
      inventoryRepository.lastAdjustmentInput?.type,
      AdjustmentType.wastage,
    );
    expect(
      inventoryRepository.lastAdjustmentInput?.idempotencyKey.length,
      greaterThanOrEqualTo(8),
    );
  });

  testWidgets('baker sees ingredient stock read-only', (tester) async {
    final baker = testProfile(
      id: 'baker-1',
      fullName: 'Baker One',
      role: AppRole.baker,
    );
    final authRepository = FakeAuthRepository(restoreResult: baker);
    final inventoryRepository = FakeInventoryRepository(
      ingredients: [testIngredient()],
    );
    addTearDown(authRepository.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepository),
          inventoryRepositoryProvider.overrideWithValue(inventoryRepository),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ingredient stock'));
    await tester.pumpAndSettle();

    expect(find.text('Ingredients'), findsOneWidget);
    expect(find.text('Bread Flour'), findsOneWidget);
    expect(find.text('Add ingredient'), findsNothing);
    expect(find.text('Purchase'), findsNothing);
    expect(find.text('Adjust'), findsNothing);

    await tester.tap(find.byTooltip('Ingredient actions'));
    await tester.pumpAndSettle();

    expect(find.text('Movement history'), findsOneWidget);
    expect(find.text('Edit ingredient'), findsNothing);
    expect(find.text('Record purchase'), findsNothing);
    expect(find.text('Adjust stock'), findsNothing);
  });
}
