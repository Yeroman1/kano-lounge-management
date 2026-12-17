import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/app/app.dart';
import 'package:kano_lounge_client/features/auth/application/auth_providers.dart';
import 'package:kano_lounge_client/features/auth/domain/app_role.dart';

import '../support/fakes.dart';

Future<FakeAuthRepository> _pumpApp(
  WidgetTester tester, {
  FakeAuthRepository? repository,
}) async {
  final fake = repository ?? FakeAuthRepository();
  addTearDown(fake.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(fake)],
      child: const KanoApp(),
    ),
  );
  await tester.pumpAndSettle();
  return fake;
}

void main() {
  const dashboards = <AppRole, String>{
    AppRole.admin: 'Admin Dashboard',
    AppRole.baker: 'Baker Dashboard',
    AppRole.bakeryCashier: 'Bakery Cashier Dashboard',
    AppRole.drinksCashier: 'Drinks Cashier Dashboard',
    AppRole.waiter: 'Waiter Dashboard',
  };

  for (final entry in dashboards.entries) {
    testWidgets(
      'a restored ${entry.key.wireValue} session routes to ${entry.value}',
      (tester) async {
        await _pumpApp(
          tester,
          repository: FakeAuthRepository(
            restoreResult: testProfile(role: entry.key),
          ),
        );

        expect(find.text(entry.value), findsOneWidget);
        expect(
          find.text('Manage employees'),
          entry.key == AppRole.admin ? findsOneWidget : findsNothing,
        );
      },
    );
  }

  testWidgets('unauthenticated users are routed to login', (tester) async {
    await _pumpApp(tester);
    expect(find.text('Sign in to your workspace'), findsOneWidget);
  });

  testWidgets('signing out from a dashboard returns to login', (tester) async {
    await _pumpApp(
      tester,
      repository: FakeAuthRepository(
        restoreResult: testProfile(role: AppRole.waiter),
      ),
    );

    expect(find.text('Waiter Dashboard'), findsOneWidget);

    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();

    expect(find.text('Sign in to your workspace'), findsOneWidget);
  });
}
