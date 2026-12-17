import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/app/app.dart';
import 'package:kano_lounge_client/features/auth/application/auth_providers.dart';
import 'package:kano_lounge_client/features/auth/domain/app_role.dart';
import 'package:kano_lounge_client/features/menu/application/menu_providers.dart';
import 'package:kano_lounge_client/features/menu/domain/menu_models.dart';

import '../support/fakes.dart';
import '../support/menu_fakes.dart';

void main() {
  testWidgets('admin can browse the menu and open the product editor', (
    tester,
  ) async {
    final admin = testProfile(
      id: 'admin-id',
      fullName: 'Admin One',
      role: AppRole.admin,
    );
    final category = testMenuCategory();
    final product = testMenuProduct(category: category);
    final authRepository = FakeAuthRepository(restoreResult: admin);
    final menuRepository = FakeMenuRepository(
      categories: [category],
      products: [product],
    );
    addTearDown(authRepository.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepository),
          menuRepositoryProvider.overrideWithValue(menuRepository),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Manage menu'));
    await tester.pumpAndSettle();

    expect(find.text('Menu management'), findsOneWidget);
    expect(find.text('Fresh Bread'), findsOneWidget);
    expect(find.text('ETB 35.50'), findsOneWidget);
    expect(find.text('Add product'), findsOneWidget);

    await tester.tap(find.text('Add product'));
    await tester.pumpAndSettle();

    expect(find.text('Product name'), findsOneWidget);
    expect(find.text('Category'), findsOneWidget);
  });

  testWidgets('admin confirms product availability changes', (tester) async {
    final admin = testProfile(role: AppRole.admin);
    final category = testMenuCategory();
    final product = testMenuProduct(category: category);
    final authRepository = FakeAuthRepository(restoreResult: admin);
    final menuRepository = FakeMenuRepository(
      categories: [category],
      products: [product],
    );
    addTearDown(authRepository.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepository),
          menuRepositoryProvider.overrideWithValue(menuRepository),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Manage menu'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();

    expect(find.text('Mark product unavailable?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(menuRepository.products.first.isAvailable, isTrue);

    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark unavailable'));
    await tester.pumpAndSettle();

    expect(menuRepository.products.first.isAvailable, isFalse);

    await tester.tap(find.byTooltip('Manage categories'));
    await tester.pumpAndSettle();

    expect(find.text('Product categories'), findsOneWidget);
    expect(find.text('Bread'), findsOneWidget);
    expect(find.text('1 products'), findsOneWidget);
  });

  testWidgets('admin can sort and filter the central menu', (tester) async {
    final admin = testProfile(role: AppRole.admin);
    final bakery = testMenuCategory(
      id: 'bakery-category',
      name: 'Bread',
      department: MenuDepartment.bakery,
    );
    final drinks = testMenuCategory(
      id: 'drinks-category',
      name: 'Coffee Bar',
      department: MenuDepartment.drinks,
    );
    final bread = testMenuProduct(category: bakery, name: 'Fresh Bread');
    final coffee = testMenuProduct(
      category: drinks,
      id: 'product-2',
      name: 'Cappuccino',
    );
    final authRepository = FakeAuthRepository(restoreResult: admin);
    final menuRepository = FakeMenuRepository(
      categories: [bakery, drinks],
      products: [bread, coffee],
    );
    addTearDown(authRepository.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepository),
          menuRepositoryProvider.overrideWithValue(menuRepository),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Manage menu'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Name (A-Z)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Price (high to low)').last);
    await tester.pumpAndSettle();

    expect(menuRepository.lastQuery?.sortBy, 'price');
    expect(menuRepository.lastQuery?.sortDir, 'desc');

    await tester.tap(find.text('All categories').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Coffee Bar').last);
    await tester.pumpAndSettle();

    expect(menuRepository.lastQuery?.categoryId, drinks.id);
    expect(find.text('Cappuccino'), findsOneWidget);
    expect(find.text('Fresh Bread'), findsNothing);
  });

  testWidgets('admin can open product details and history', (tester) async {
    final admin = testProfile(role: AppRole.admin);
    final category = testMenuCategory();
    final product = testMenuProduct(category: category);
    final authRepository = FakeAuthRepository(restoreResult: admin);
    final menuRepository = FakeMenuRepository(
      categories: [category],
      products: [product],
    );
    addTearDown(authRepository.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepository),
          menuRepositoryProvider.overrideWithValue(menuRepository),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Manage menu'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Product actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit product'));
    await tester.pumpAndSettle();

    expect(find.text('Product details'), findsOneWidget);
    expect(find.text('product-1'), findsOneWidget);
    expect(find.text('Bread • Bakery'), findsOneWidget);

    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Operational department: Bakery'),
      300,
      scrollable: scrollable,
    );
    expect(find.text('Operational department: Bakery'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Product history'),
      300,
      scrollable: scrollable,
    );
    expect(find.text('Product history'), findsOneWidget);
  });
}
