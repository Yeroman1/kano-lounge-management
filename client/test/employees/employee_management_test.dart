import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/app/app.dart';
import 'package:kano_lounge_client/features/auth/application/auth_providers.dart';
import 'package:kano_lounge_client/features/auth/domain/app_role.dart';
import 'package:kano_lounge_client/features/employees/application/employee_providers.dart';

import '../support/fakes.dart';

void main() {
  testWidgets('admin lists employees without any account creation controls', (
    tester,
  ) async {
    final admin = testProfile(
      id: 'admin-id',
      fullName: 'Admin One',
      email: 'admin@kano.local',
      role: AppRole.admin,
    );
    final waiter = testProfile(
      id: 'waiter-id',
      fullName: 'Waiter One',
      email: 'waiter@kano.local',
      role: AppRole.waiter,
    );

    final authRepository = FakeAuthRepository(restoreResult: admin);
    final employeeRepository = FakeEmployeeRepository(
      employees: [admin, waiter],
    );
    addTearDown(authRepository.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(authRepository),
          employeeRepositoryProvider.overrideWithValue(employeeRepository),
        ],
        child: const KanoApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Admin Dashboard'), findsOneWidget);
    await tester.tap(find.text('Manage employees'));
    await tester.pumpAndSettle();

    expect(find.text('Employee management'), findsOneWidget);
    expect(find.text('Admin One'), findsOneWidget);
    expect(find.text('Waiter One'), findsOneWidget);
    expect(find.text('You'), findsOneWidget);

    expect(find.text('Add employee'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);

    await tester.tap(find.byTooltip('Employee actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deactivate').last);
    await tester.pumpAndSettle();

    expect(employeeRepository.setStatusCalled, isTrue);
  });
}
