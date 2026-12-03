/// Compile-time environment configuration supplied via `--dart-define`.
///
/// Only public Supabase credentials (`SUPABASE_URL`, `SUPABASE_ANON_KEY`)
/// belong in the Flutter client. Never expose `SUPABASE_SERVICE_ROLE_KEY`.
class EnvConfig {
  const EnvConfig._();

  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:4000/api/v1',
  );

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty &&
      !supabaseUrl.contains('your-project-ref') &&
      supabaseAnonKey.isNotEmpty &&
      !supabaseAnonKey.contains('your-supabase-anon-key');
}

