import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'env_config.dart';

/// Exposes the initialized [SupabaseClient] once Supabase credentials are
/// provided via `--dart-define`. Returns `null` when running unconfigured.
final supabaseClientProvider = Provider<SupabaseClient?>((ref) {
  if (!EnvConfig.isSupabaseConfigured) {
    return null;
  }
  return Supabase.instance.client;
});

