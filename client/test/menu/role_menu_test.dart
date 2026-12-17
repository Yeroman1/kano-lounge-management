import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/app/app.dart';
import 'package:kano_lounge_client/features/auth/application/auth_providers.dart';
import 'package:kano_lounge_client/features/auth/domain/app_role.dart';
import 'package:kano_lounge_client/features/menu/application/menu_providers.dart';

import '../support/fakes.dart';
import '../support/menu_fakes.dart';

void main() {
  testWidgets('waiter sees a read-only menu with no management controls', (
    tester,
  ) async {
    final waiter = testProfile(
      id: 'waiter-id',
      fullName: 'Waiter One',
      role: AppRole.waiter,
    );
    final category = testMenuCategory();
    final product = testMenuProduct(category: category);
    final authRepository = FakeAuthRepository(restoreResult: waiter);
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

    expect(find.text('View menu'), findsOneWidget);
    await tester.tap(find.text('View menu'));
    await tester.pumpAndSettle();

    expect(find.text('Waiter menu'), findsOneWidget);
    expect(find.text('Fresh Bread'), findsOneWidget);
    expect(find.text('ETB 35.50'), findsOneWidget);
    expect(find.text('Add product'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.byType(Switch), findsNothing);
  });
}
