import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/app/app.dart';
import 'package:kano_lounge_client/features/auth/application/auth_providers.dart';
import 'package:kano_lounge_client/features/auth/domain/app_role.dart';
import 'package:kano_lounge_client/features/inventory/application/inventory_providers.dart';
import 'package:kano_lounge_client/features/menu/application/menu_providers.dart';
import 'package:kano_lounge_client/features/recipes/application/recipe_providers.dart';
import 'package:kano_lounge_client/features/recipes/domain/recipe_models.dart';

import '../support/fakes.dart';
import '../support/menu_fakes.dart';
import '../support/phase6_fakes.dart';

void main() {
  testWidgets('admin creates a recipe for a bakery product', (tester) async {
    final admin = testProfile(role: AppRole.admin);
    final category = testMenuCategory();
    final product = testMenuProduct(
      category: category,
      trackFinishedStock: true,
    );
    final authRepository = FakeAuthRepository(restoreResult: admin);
    final menuRepository = FakeMenuRepository(
      categories: [category],
      products: [product],
    );
    final recipeRepository = FakeRecipeRepository();
    addTearDown(authRepository.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepository),
          menuRepositoryProvider.overrideWithValue(menuRepository),
          recipeRepositoryProvider.overrideWithValue(recipeRepository),
          inventoryRepositoryProvider.overrideWithValue(
            FakeInventoryRepository(ingredients: [testIngredient()]),
          ),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Manage recipes'));
    await tester.pumpAndSettle();

    expect(find.text('Recipe management'), findsOneWidget);
    expect(find.text('Fresh Bread'), findsOneWidget);
    expect(find.text('No recipe defined.'), findsOneWidget);

    await tester.tap(find.text('Create recipe'));
    await tester.pumpAndSettle();

    expect(recipeRepository.createRecipeCalled, isTrue);
    expect(find.text('Fresh Bread Recipe • no active version'), findsOneWidget);
  });

  testWidgets('admin activates a newer recipe version', (tester) async {
    final admin = testProfile(role: AppRole.admin);
    final category = testMenuCategory();
    final product = testMenuProduct(
      category: category,
      trackFinishedStock: true,
    );
    final active = testRecipeVersion(id: 'version-1', versionNumber: 1);
    final archived = testRecipeVersion(
      id: 'version-2',
      versionNumber: 2,
      status: RecipeVersionStatus.archived,
      notes: 'Stronger bake',
    );
    final recipe = testRecipe(activeVersion: active);
    final authRepository = FakeAuthRepository(restoreResult: admin);
    final menuRepository = FakeMenuRepository(
      categories: [category],
      products: [product],
    );
    final recipeRepository = FakeRecipeRepository(
      recipes: {product.id: recipe},
      versions: {
        recipe.id: [archived, active],
      },
    );
    addTearDown(authRepository.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepository),
          menuRepositoryProvider.overrideWithValue(menuRepository),
          recipeRepositoryProvider.overrideWithValue(recipeRepository),
          inventoryRepositoryProvider.overrideWithValue(
            FakeInventoryRepository(ingredients: [testIngredient()]),
          ),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Manage recipes'));
    await tester.pumpAndSettle();

    expect(find.text('Fresh Bread Recipe • v1 active'), findsOneWidget);

    await tester.tap(find.text('Manage'));
    await tester.pumpAndSettle();

    expect(find.text('Version 1'), findsOneWidget);
    expect(find.text('Version 2'), findsOneWidget);
    expect(find.text('Archived'), findsOneWidget);

    await tester.tap(find.text('Activate'));
    await tester.pumpAndSettle();

    expect(recipeRepository.activatedVersionId, 'version-2');
    expect(find.text('Version 2 activated.'), findsOneWidget);
  });
}
