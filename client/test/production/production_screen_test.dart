import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/app/app.dart';
import 'package:kano_lounge_client/features/auth/application/auth_providers.dart';
import 'package:kano_lounge_client/features/auth/domain/app_role.dart';
import 'package:kano_lounge_client/features/inventory/application/inventory_providers.dart';
import 'package:kano_lounge_client/features/menu/application/menu_providers.dart';
import 'package:kano_lounge_client/features/production/application/production_providers.dart';
import 'package:kano_lounge_client/features/recipes/application/recipe_providers.dart';

import '../support/fakes.dart';
import '../support/menu_fakes.dart';
import '../support/phase6_fakes.dart';

void main() {
  testWidgets('baker starts, edits consumption, and completes a batch', (
    tester,
  ) async {
    final baker = testProfile(
      id: 'baker-1',
      fullName: 'Baker One',
      role: AppRole.baker,
    );
    final category = testMenuCategory();
    final product = testMenuProduct(
      category: category,
      trackFinishedStock: true,
    );
    final active = testRecipeVersion(items: [testRecipeItem(quantity: 0.5)]);
    final batch = testBatch(bakerId: baker.id);
    final authRepository = FakeAuthRepository(restoreResult: baker);
    final menuRepository = FakeMenuRepository(
      categories: [category],
      products: [product],
    );
    final productionRepository = FakeProductionRepository(batches: [batch]);
    final recipeRepository = FakeRecipeRepository(
      recipes: {product.id: testRecipe(activeVersion: active)},
      versions: {
        'recipe-1': [active],
      },
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepository),
          menuRepositoryProvider.overrideWithValue(menuRepository),
          productionRepositoryProvider.overrideWithValue(productionRepository),
          recipeRepositoryProvider.overrideWithValue(recipeRepository),
          inventoryRepositoryProvider.overrideWithValue(
            FakeInventoryRepository(ingredients: [testIngredient()]),
          ),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Production batches'));
    await tester.pumpAndSettle();

    expect(find.text('Bakery production'), findsOneWidget);
    expect(find.text('BATCH-000001'), findsOneWidget);
    expect(find.text('Planned: 10 unit'), findsOneWidget);

    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();

    expect(productionRepository.startedId, batch.id);
    expect(find.text('In progress'), findsOneWidget);

    await tester.tap(find.text('Consumption'));
    await tester.pumpAndSettle();

    expect(find.text('Production consumption'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(productionRepository.lastConsumptions?.single.quantityUsed, 5);
    expect(find.text('Bread Flour • 5 kg'), findsOneWidget);

    await tester.ensureVisible(find.text('Complete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Complete'));
    await tester.pumpAndSettle();

    expect(find.text('Complete BATCH-000001'), findsOneWidget);
    await tester.tap(find.text('Complete').last);
    await tester.pumpAndSettle();

    expect(productionRepository.completedId, batch.id);
    expect(productionRepository.lastActual, 10);
    expect(productionRepository.lastWastage, 0);
    expect(find.text('Actual: 10 unit'), findsOneWidget);
    expect(find.text('Wastage: 0 unit'), findsOneWidget);
  });

  testWidgets('baker creates a batch and prefills scaled consumption', (
    tester,
  ) async {
    final baker = testProfile(
      id: 'baker-1',
      fullName: 'Baker One',
      role: AppRole.baker,
    );
    final category = testMenuCategory();
    final product = testMenuProduct(
      category: category,
      trackFinishedStock: true,
    );
    final active = testRecipeVersion(items: [testRecipeItem(quantity: 0.5)]);
    final authRepository = FakeAuthRepository(restoreResult: baker);
    final menuRepository = FakeMenuRepository(
      categories: [category],
      products: [product],
    );
    final productionRepository = FakeProductionRepository();
    final recipeRepository = FakeRecipeRepository(
      recipes: {product.id: testRecipe(activeVersion: active)},
      versions: {
        'recipe-1': [active],
      },
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepository),
          menuRepositoryProvider.overrideWithValue(menuRepository),
          productionRepositoryProvider.overrideWithValue(productionRepository),
          recipeRepositoryProvider.overrideWithValue(recipeRepository),
          inventoryRepositoryProvider.overrideWithValue(
            FakeInventoryRepository(ingredients: [testIngredient()]),
          ),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Production batches'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('New batch'));
    await tester.pumpAndSettle();

    expect(find.text('New production batch'), findsOneWidget);
    await tester.tap(find.text('Product'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fresh Bread').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '8');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(productionRepository.createCalled, isTrue);
    expect(productionRepository.createdRecipeVersionId, 'version-1');
    expect(productionRepository.batches.single.plannedQuantity, 8);
    expect(productionRepository.lastConsumptions?.single.quantityUsed, 4);
    expect(find.text('BATCH-000001'), findsOneWidget);
  });

  testWidgets('baker edits a draft batch planned quantity', (tester) async {
    final baker = testProfile(
      id: 'baker-1',
      fullName: 'Baker One',
      role: AppRole.baker,
    );
    final category = testMenuCategory();
    final product = testMenuProduct(
      category: category,
      trackFinishedStock: true,
    );
    final batch = testBatch(bakerId: baker.id);
    final authRepository = FakeAuthRepository(restoreResult: baker);
    final productionRepository = FakeProductionRepository(batches: [batch]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepository),
          menuRepositoryProvider.overrideWithValue(
            FakeMenuRepository(categories: [category], products: [product]),
          ),
          productionRepositoryProvider.overrideWithValue(productionRepository),
          recipeRepositoryProvider.overrideWithValue(FakeRecipeRepository()),
          inventoryRepositoryProvider.overrideWithValue(
            FakeInventoryRepository(ingredients: [testIngredient()]),
          ),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Production batches'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    expect(find.text('Edit BATCH-000001'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, '12');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(productionRepository.updatedId, batch.id);
    expect(productionRepository.lastUpdatePlanned, 12);
  });
}
