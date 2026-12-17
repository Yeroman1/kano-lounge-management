import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/auth_failures.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_state.dart';

/// Owns the authentication lifecycle: restore, sign in, sign out, and reacting
/// to Supabase session changes.
class AuthController extends StateNotifier<AuthState> {
  AuthController(this._repository) : super(const AuthState.initializing()) {
    _subscription = _repository.sessionChanges.listen(_onSessionEvent);
    _restore();
  }

  final AuthRepository _repository;
  StreamSubscription<AuthSessionEvent>? _subscription;
  bool _refreshingProfile = false;

  Future<void> _restore() async {
    try {
      final profile = await _repository.restoreSession();
      if (!mounted) return;
      state = profile == null
          ? const AuthState.unauthenticated()
          : AuthState.authenticated(profile);
    } on AuthFailure catch (error) {
      if (!mounted) return;
      state = AuthState.unauthenticated(errorMessage: error.message);
    } catch (_) {
      if (!mounted) return;
      state = const AuthState.unauthenticated(
        errorMessage: 'Unable to restore your session. Please sign in again.',
      );
    }
  }

  Future<void> signIn(String email, String password) async {
    if (state.status == AuthStatus.authenticating) {
      return;
    }

    state = const AuthState.authenticating();

    try {
      final profile = await _repository.signIn(
        email: email,
        password: password,
      );
      if (!mounted) return;
      state = AuthState.authenticated(profile);
    } on AuthFailure catch (error) {
      if (!mounted) return;
      state = AuthState.unauthenticated(errorMessage: error.message);
    } catch (_) {
      if (!mounted) return;
      state = const AuthState.unauthenticated(
        errorMessage: 'Unable to sign in. Please try again.',
      );
    }
  }

  Future<void> signOut() async {
    try {
      await _repository.signOut();
    } finally {
      if (mounted) {
        state = const AuthState.unauthenticated();
      }
    }
  }

  /// Re-reads the trusted role/profile from the backend (e.g. after a token
  /// refresh or when the admin changes this user's role).
  Future<void> refreshProfile() async {
    if (_refreshingProfile || state.profile == null) {
      return;
    }

    _refreshingProfile = true;
    try {
      final profile = await _repository.fetchProfile();
      if (mounted) {
        state = AuthState.authenticated(profile);
      }
    } on AuthFailure catch (error) {
      if (mounted) {
        state = AuthState.unauthenticated(errorMessage: error.message);
      }
    } catch (_) {
      // Transient/network failure: keep the current authenticated state.
    } finally {
      _refreshingProfile = false;
    }
  }

  void _onSessionEvent(AuthSessionEvent event) {
    switch (event) {
      case AuthSessionEvent.signedOut:
        if (mounted && state.status == AuthStatus.authenticated) {
          state = const AuthState.unauthenticated();
        }
      case AuthSessionEvent.tokenRefreshed:
        refreshProfile();
      case AuthSessionEvent.signedIn:
        break;
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
