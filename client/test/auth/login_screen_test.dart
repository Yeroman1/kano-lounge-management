import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/app/app.dart';
import 'package:kano_lounge_client/features/auth/application/auth_providers.dart';
import 'package:kano_lounge_client/features/auth/domain/app_role.dart';
import 'package:kano_lounge_client/features/auth/domain/auth_failures.dart';

import '../support/fakes.dart';

Future<FakeAuthRepository> _pumpLogin(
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
  testWidgets('renders Kano branding and login fields', (tester) async {
    await _pumpLogin(tester);

    expect(find.text('Kano Lounge'), findsOneWidget);
    expect(find.text('Sign in to your workspace'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
  });

  testWidgets('validates empty and malformed credentials', (tester) async {
    final repository = await _pumpLogin(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your email address.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);
    expect(repository.signInCalls, 0);

    await tester.enterText(find.byType(TextFormField).at(0), 'not-an-email');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret123');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(repository.signInCalls, 0);
  });

  testWidgets('shows a safe error for invalid credentials', (tester) async {
    final repository = await _pumpLogin(
      tester,
      repository: FakeAuthRepository(
        signInFailure: const AuthFailure(
          'Invalid email or password.',
          code: 'INVALID_CREDENTIALS',
        ),
      ),
    );

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'waiter@kano.local',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'wrong-password');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Invalid email or password.'), findsOneWidget);
    expect(find.text('Sign in to your workspace'), findsOneWidget);
    expect(repository.signInCalls, 1);
  });

  testWidgets('successful login routes to the role dashboard', (tester) async {
    await _pumpLogin(
      tester,
      repository: FakeAuthRepository(
        signInResult: testProfile(role: AppRole.waiter),
      ),
    );

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'waiter@kano.local',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'secret123');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Waiter Dashboard'), findsOneWidget);
  });

  testWidgets('expired session is reported on the login screen', (
    tester,
  ) async {
    await _pumpLogin(
      tester,
      repository: FakeAuthRepository(
        restoreFailure: const SessionExpiredFailure(),
      ),
    );

    expect(find.text('Sign in to your workspace'), findsOneWidget);
    expect(find.textContaining('expired'), findsOneWidget);
  });

  testWidgets('unconfigured builds disable the form and show a notice', (
    tester,
  ) async {
    await _pumpLogin(
      tester,
      repository: FakeAuthRepository(isConfigured: false),
    );

    expect(
      find.textContaining('Authentication is not configured'),
      findsOneWidget,
    );

    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });
}
