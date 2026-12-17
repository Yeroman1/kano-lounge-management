import 'employee_profile.dart';

enum AuthStatus { initializing, unauthenticated, authenticating, authenticated }

/// Immutable authentication state consumed by the router and login screen.
class AuthState {
  const AuthState._({required this.status, this.profile, this.errorMessage});

  const AuthState.initializing() : this._(status: AuthStatus.initializing);

  const AuthState.unauthenticated({String? errorMessage})
    : this._(status: AuthStatus.unauthenticated, errorMessage: errorMessage);

  const AuthState.authenticating() : this._(status: AuthStatus.authenticating);

  const AuthState.authenticated(EmployeeProfile profile)
    : this._(status: AuthStatus.authenticated, profile: profile);

  final AuthStatus status;
  final EmployeeProfile? profile;
  final String? errorMessage;

  bool get isAuthenticated =>
      status == AuthStatus.authenticated && profile != null;
}
