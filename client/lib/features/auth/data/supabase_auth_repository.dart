import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/auth_failures.dart';
import '../domain/auth_repository.dart';
import '../domain/employee_profile.dart';
import 'supabase_api.dart';

/// Supabase Auth implementation of [AuthRepository].
///
/// Login/logout are performed directly against Supabase Auth. The operational
/// role is always loaded from the Express `GET /api/v1/me` endpoint.
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._api);

  final SupabaseApi _api;

  @override
  bool get isConfigured => true;

  @override
  Stream<AuthSessionEvent> get sessionChanges async* {
    await for (final event in _api.authClient.auth.onAuthStateChange) {
      switch (event.event) {
        case AuthChangeEvent.signedIn:
          yield AuthSessionEvent.signedIn;
        case AuthChangeEvent.signedOut:
          yield AuthSessionEvent.signedOut;
        case AuthChangeEvent.tokenRefreshed:
          yield AuthSessionEvent.tokenRefreshed;
        default:
          break;
      }
    }
  }

  @override
  Future<EmployeeProfile?> restoreSession() async {
    if (_api.authClient.auth.currentSession == null) {
      return null;
    }

    try {
      return await _loadProfile();
    } on AuthFailure {
      await signOut();
      rethrow;
    }
  }

  @override
  Future<EmployeeProfile> signIn({
    required String email,
    required String password,
  }) async {
    try {
      await _api.authClient.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
    } on AuthException catch (error) {
      throw _mapSignInError(error);
    } catch (_) {
      throw const AuthFailure(
        'Unable to sign in. Please try again.',
        code: 'SIGN_IN_FAILED',
      );
    }

    try {
      return await _loadProfile();
    } on AuthFailure {
      await signOut();
      rethrow;
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _api.authClient.auth.signOut();
    } catch (_) {
      // Local UI state is cleared by the controller regardless.
    }
  }

  @override
  Future<EmployeeProfile> fetchProfile() async {
    try {
      return await _loadProfile();
    } on AuthFailure {
      await signOut();
      rethrow;
    }
  }

  Future<EmployeeProfile> _loadProfile() async {
    try {
      final payload = await _api.get('/me');
      final user = payload['user'];
      if (user is! Map<String, dynamic>) {
        throw const AuthFailure(
          'Your profile could not be read. Contact an administrator.',
          code: 'PROFILE_PARSE_FAILED',
        );
      }
      return EmployeeProfile.fromJson(user);
    } on AppException catch (error) {
      throw _mapProfileFailure(error);
    } on FormatException {
      throw const AuthFailure(
        'Your profile could not be read. Contact an administrator.',
        code: 'PROFILE_PARSE_FAILED',
      );
    }
  }

  AuthFailure _mapProfileFailure(AppException error) {
    switch (error.code) {
      case 'ACCOUNT_INACTIVE':
        return const AccountInactiveFailure();
      case 'ACCOUNT_NOT_PROVISIONED':
        return const AccountNotProvisionedFailure();
      case 'INVALID_TOKEN':
        return const SessionExpiredFailure();
      default:
        return AuthFailure(
          'Unable to load your profile. Please sign in again.',
          code: error.code,
        );
    }
  }

  AuthFailure _mapSignInError(AuthException error) {
    final message = error.message.toLowerCase();

    if (message.contains('invalid login credentials')) {
      return const AuthFailure(
        'Invalid email or password.',
        code: 'INVALID_CREDENTIALS',
      );
    }

    if (message.contains('banned') || message.contains('deactivated')) {
      return const AccountInactiveFailure();
    }

    if (message.contains('email not confirmed')) {
      return const AuthFailure(
        'This account is not confirmed. Contact an administrator.',
        code: 'EMAIL_NOT_CONFIRMED',
      );
    }

    if (error.statusCode == '429' ||
        message.contains('rate limit') ||
        message.contains('too many')) {
      return const AuthFailure(
        'Too many sign-in attempts. Please try again later.',
        code: 'TOO_MANY_ATTEMPTS',
      );
    }

    return const AuthFailure(
      'Unable to sign in. Please check your details and try again.',
      code: 'SIGN_IN_FAILED',
    );
  }
}
