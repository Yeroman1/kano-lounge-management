import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/app/app.dart';
import 'package:kano_lounge_client/features/auth/application/auth_providers.dart';
import 'package:kano_lounge_client/features/auth/domain/app_role.dart';
import 'package:kano_lounge_client/features/inventory/application/inventory_providers.dart';
import 'package:kano_lounge_client/features/menu/application/menu_providers.dart';
import 'package:kano_lounge_client/features/production/application/production_providers.dart';
import 'package:kano_lounge_client/features/production/domain/production_models.dart';
import 'package:kano_lounge_client/features/recipes/application/recipe_providers.dart';

import '../support/fakes.dart';
import '../support/menu_fakes.dart';
import '../support/phase6_fakes.dart';

void main() {
  testWidgets('baker overview shows pending work and low-stock warnings', (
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

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            FakeAuthRepository(restoreResult: baker),
          ),
          menuRepositoryProvider.overrideWithValue(
            FakeMenuRepository(categories: [category], products: [product]),
          ),
          productionRepositoryProvider.overrideWithValue(
            FakeProductionRepository(batches: [testBatch(bakerId: baker.id)]),
          ),
          recipeRepositoryProvider.overrideWithValue(
            FakeRecipeRepository(recipes: {product.id: testRecipe()}),
          ),
          inventoryRepositoryProvider.overrideWithValue(
            FakeInventoryRepository(
              ingredients: [
                testIngredient(quantityOnHand: 1, lowStockThreshold: 5),
              ],
            ),
          ),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Baker Dashboard'), findsOneWidget);
    expect(find.text('Pending batches'), findsOneWidget);
    expect(find.text('Ingredient warnings'), findsOneWidget);
    expect(find.text('Bread Flour'), findsOneWidget);
    expect(find.text('Recent production activity'), findsOneWidget);
    expect(find.textContaining('BATCH-000001'), findsOneWidget);
  });

  testWidgets('baker history displays completed batch details', (tester) async {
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

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            FakeAuthRepository(restoreResult: baker),
          ),
          menuRepositoryProvider.overrideWithValue(
            FakeMenuRepository(categories: [category], products: [product]),
          ),
          productionRepositoryProvider.overrideWithValue(
            FakeProductionRepository(
              batches: [
                testBatch(
                  bakerId: baker.id,
                  status: ProductionBatchStatus.completed,
                  actualQuantity: 9,
                  wastageQuantity: 1,
                ),
              ],
            ),
          ),
          recipeRepositoryProvider.overrideWithValue(
            FakeRecipeRepository(recipes: {product.id: testRecipe()}),
          ),
          inventoryRepositoryProvider.overrideWithValue(
            FakeInventoryRepository(ingredients: [testIngredient()]),
          ),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Production history').first);
    await tester.pumpAndSettle();

    expect(find.text('Production history'), findsOneWidget);
    expect(find.text('BATCH-000001'), findsOneWidget);
    expect(find.text('Fresh Bread'), findsOneWidget);
    expect(find.text('9 unit'), findsOneWidget);
    expect(find.text('1 unit'), findsOneWidget);
    expect(find.text('Baker One'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
  });
}
