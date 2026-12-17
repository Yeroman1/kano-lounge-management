import '../domain/auth_failures.dart';
import '../domain/auth_repository.dart';
import '../domain/employee_profile.dart';

/// Fallback used when Supabase credentials are not configured in the build.
///
/// The app still renders the login screen with a configuration notice instead
/// of crashing on `Supabase.instance`.
class DisabledAuthRepository implements AuthRepository {
  const DisabledAuthRepository();

  @override
  bool get isConfigured => false;

  @override
  Stream<AuthSessionEvent> get sessionChanges =>
      Stream<AuthSessionEvent>.empty();

  @override
  Future<EmployeeProfile?> restoreSession() async => null;

  @override
  Future<EmployeeProfile> signIn({
    required String email,
    required String password,
  }) async {
    throw const SupabaseNotConfiguredFailure();
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<EmployeeProfile> fetchProfile() async {
    throw const SupabaseNotConfiguredFailure();
  }
}
