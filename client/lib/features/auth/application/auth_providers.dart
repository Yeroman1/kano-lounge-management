import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_client_provider.dart';
import '../../../core/network/api_client.dart';
import '../data/disabled_auth_repository.dart';
import '../data/supabase_api.dart';
import '../data/supabase_auth_repository.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_state.dart';
import 'auth_controller.dart';

/// Authenticated API wrapper, or `null` when Supabase is not configured.
final supabaseApiProvider = Provider<SupabaseApi?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    return null;
  }

  return SupabaseApi(
    authClient: client,
    apiClient: ref.watch(apiClientProvider),
  );
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final api = ref.watch(supabaseApiProvider);
  if (api == null) {
    return const DisabledAuthRepository();
  }
  return SupabaseAuthRepository(api);
});

final authControllerProvider = StateNotifierProvider<AuthController, AuthState>(
  (ref) {
    return AuthController(ref.watch(authRepositoryProvider));
  },
);

final authConfiguredProvider = Provider<bool>((ref) {
  return ref.watch(authRepositoryProvider).isConfigured;
});
