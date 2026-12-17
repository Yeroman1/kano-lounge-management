import 'employee_profile.dart';

/// Session lifecycle events derived from Supabase Auth.
enum AuthSessionEvent { signedIn, signedOut, tokenRefreshed }

/// Abstraction over Supabase Auth + the Express `/me` profile lookup.
///
/// Keeping this interface small lets controllers and widgets be tested without
/// a live Supabase project.
abstract class AuthRepository {
  bool get isConfigured;

  Stream<AuthSessionEvent> get sessionChanges;

  Future<EmployeeProfile?> restoreSession();

  Future<EmployeeProfile> signIn({
    required String email,
    required String password,
  });

  Future<void> signOut();

  Future<EmployeeProfile> fetchProfile();
}
