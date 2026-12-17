import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'env_config.dart';
import 'supabase_bootstrap.dart';

/// Exposes the initialized [SupabaseClient] once Supabase credentials are
/// provided via `--dart-define`. Returns `null` when running unconfigured or
/// when initialization failed.
final supabaseClientProvider = Provider<SupabaseClient?>((ref) {
  if (!EnvConfig.isSupabaseConfigured || !SupabaseBootstrap.initialized) {
    return null;
  }
  return Supabase.instance.client;
});
