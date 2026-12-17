import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kano_lounge_client/features/auth/application/auth_providers.dart';
import 'package:kano_lounge_client/features/auth/domain/app_role.dart';
import 'package:kano_lounge_client/features/auth/domain/auth_failures.dart';
import 'package:kano_lounge_client/features/auth/domain/auth_repository.dart';
import 'package:kano_lounge_client/features/auth/domain/auth_state.dart';

import '../support/fakes.dart';

ProviderContainer _containerFor(FakeAuthRepository repository) {
  return ProviderContainer(
    overrides: [authRepositoryProvider.overrideWithValue(repository)],
  );
}

void main() {
  group('AuthController', () {
    test('restores an existing session into an authenticated state', () async {
      final repository = FakeAuthRepository(
        restoreResult: testProfile(role: AppRole.baker),
      );
      final container = _containerFor(repository);
      addTearDown(repository.dispose);
      addTearDown(container.dispose);

      container.read(authControllerProvider);
      await pumpEventQueue();

      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.authenticated);
      expect(state.profile?.role, AppRole.baker);
    });

    test('starts unauthenticated when there is no stored session', () async {
      final repository = FakeAuthRepository();
      final container = _containerFor(repository);
      addTearDown(repository.dispose);
      addTearDown(container.dispose);

      container.read(authControllerProvider);
      await pumpEventQueue();

      expect(
        container.read(authControllerProvider).status,
        AuthStatus.unauthenticated,
      );
    });

    test('successful sign-in loads the trusted role', () async {
      final repository = FakeAuthRepository(
        signInResult: testProfile(role: AppRole.drinksCashier),
      );
      final container = _containerFor(repository);
      addTearDown(repository.dispose);
      addTearDown(container.dispose);

      container.read(authControllerProvider);
      await pumpEventQueue();

      await container
          .read(authControllerProvider.notifier)
          .signIn('cashier@kano.local', 'secret123');

      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.authenticated);
      expect(state.profile?.role, AppRole.drinksCashier);
      expect(repository.signInCalls, 1);
    });

    test(
      'invalid credentials keep the user unauthenticated with safe message',
      () async {
        final repository = FakeAuthRepository(
          signInFailure: const AuthFailure(
            'Invalid email or password.',
            code: 'INVALID_CREDENTIALS',
          ),
        );
        final container = _containerFor(repository);
        addTearDown(repository.dispose);
        addTearDown(container.dispose);

        container.read(authControllerProvider);
        await pumpEventQueue();

        await container
            .read(authControllerProvider.notifier)
            .signIn('waiter@kano.local', 'wrong-password');

        final state = container.read(authControllerProvider);
        expect(state.status, AuthStatus.unauthenticated);
        expect(state.profile, isNull);
        expect(state.errorMessage, 'Invalid email or password.');
      },
    );

    test('sign-out clears the session', () async {
      final repository = FakeAuthRepository(
        restoreResult: testProfile(role: AppRole.waiter),
      );
      final container = _containerFor(repository);
      addTearDown(repository.dispose);
      addTearDown(container.dispose);

      container.read(authControllerProvider);
      await pumpEventQueue();
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.authenticated,
      );

      await container.read(authControllerProvider.notifier).signOut();
      await pumpEventQueue();

      expect(repository.signedOut, isTrue);
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.unauthenticated,
      );
    });

    test('inactive account during restore is surfaced and cleared', () async {
      final repository = FakeAuthRepository(
        restoreFailure: const AccountInactiveFailure(),
      );
      final container = _containerFor(repository);
      addTearDown(repository.dispose);
      addTearDown(container.dispose);

      container.read(authControllerProvider);
      await pumpEventQueue();

      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.errorMessage, contains('deactivated'));
    });

    test('expired session during restore is surfaced', () async {
      final repository = FakeAuthRepository(
        restoreFailure: const SessionExpiredFailure(),
      );
      final container = _containerFor(repository);
      addTearDown(repository.dispose);
      addTearDown(container.dispose);

      container.read(authControllerProvider);
      await pumpEventQueue();

      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.errorMessage, contains('expired'));
    });

    test('token refresh re-reads the trusted role from the backend', () async {
      final repository = FakeAuthRepository(
        restoreResult: testProfile(role: AppRole.waiter),
      );
      final container = _containerFor(repository);
      addTearDown(repository.dispose);
      addTearDown(container.dispose);

      container.read(authControllerProvider);
      await pumpEventQueue();
      expect(
        container.read(authControllerProvider).profile?.role,
        AppRole.waiter,
      );

      repository.fetchResult = testProfile(role: AppRole.bakeryCashier);
      repository.emit(AuthSessionEvent.tokenRefreshed);
      await pumpEventQueue();

      expect(
        container.read(authControllerProvider).profile?.role,
        AppRole.bakeryCashier,
      );
    });
  });
}
