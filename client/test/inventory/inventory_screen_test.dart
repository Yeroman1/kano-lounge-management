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
