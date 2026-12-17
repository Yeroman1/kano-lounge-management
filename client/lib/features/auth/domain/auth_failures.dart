/// User-safe authentication failure.
///
/// Messages are intentionally generic and never expose tokens, internal errors,
/// or Supabase implementation details.
class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.code = 'AUTH_FAILURE'});

  final String message;
  final String code;

  @override
  String toString() => 'AuthFailure($code): $message';
}

class SessionExpiredFailure extends AuthFailure {
  const SessionExpiredFailure()
    : super(
        'Your session has expired. Please sign in again.',
        code: 'SESSION_EXPIRED',
      );
}

class AccountInactiveFailure extends AuthFailure {
  const AccountInactiveFailure()
    : super(
        'This account has been deactivated. Contact an administrator.',
        code: 'ACCOUNT_INACTIVE',
      );
}

class AccountNotProvisionedFailure extends AuthFailure {
  const AccountNotProvisionedFailure()
    : super(
        'This login has no employee profile. Contact an administrator.',
        code: 'ACCOUNT_NOT_PROVISIONED',
      );
}

class SupabaseNotConfiguredFailure extends AuthFailure {
  const SupabaseNotConfiguredFailure()
    : super(
        'Authentication is not configured in this build. Set SUPABASE_URL and '
        'SUPABASE_ANON_KEY via --dart-define.',
        code: 'SUPABASE_NOT_CONFIGURED',
      );
}
