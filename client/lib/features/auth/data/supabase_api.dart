import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/network/api_client.dart';
import '../domain/auth_failures.dart';

/// Authenticated HTTP wrapper for the Express API.
///
/// Attaches the current Supabase access token, transparently refreshes it once
/// on a 401, and retries the request. If refresh fails the session is treated
/// as expired so the caller can route back to login.
class SupabaseApi {
  SupabaseApi({required this.authClient, required this.apiClient});

  final SupabaseClient authClient;
  final ApiClient apiClient;

  String? get _accessToken => authClient.auth.currentSession?.accessToken;

  Future<Map<String, dynamic>> get(String path) {
    return _withToken((token) => apiClient.get(path, accessToken: token));
  }

  Future<Map<String, dynamic>> post(String path, {Map<String, dynamic>? body}) {
    return _withToken(
      (token) => apiClient.post(path, body: body, accessToken: token),
    );
  }

  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic>? body,
  }) {
    return _withToken(
      (token) => apiClient.patch(path, body: body, accessToken: token),
    );
  }

  Future<Map<String, dynamic>> put(String path, {Map<String, dynamic>? body}) {
    return _withToken(
      (token) => apiClient.put(path, body: body, accessToken: token),
    );
  }

  Future<Map<String, dynamic>> putBytes(
    String path, {
    required List<int> bytes,
    required String contentType,
  }) {
    return _withToken(
      (token) => apiClient.putBytes(
        path,
        bytes: bytes,
        contentType: contentType,
        accessToken: token,
      ),
    );
  }

  Future<Map<String, dynamic>> delete(String path) {
    return _withToken((token) => apiClient.delete(path, accessToken: token));
  }

  Future<ApiBinaryResponse> getBytes(String path) {
    return _withToken((token) => apiClient.getBytes(path, accessToken: token));
  }

  Future<T> _withToken<T>(
    Future<T> Function(String token) send,
  ) async {
    final token = _accessToken;
    if (token == null) {
      throw const SessionExpiredFailure();
    }

    try {
      return await send(token);
    } on AppException catch (error) {
      if (error.statusCode != 401) {
        rethrow;
      }

      final refreshed = await _refreshSession();
      if (!refreshed) {
        throw const SessionExpiredFailure();
      }

      final retryToken = _accessToken;
      if (retryToken == null) {
        throw const SessionExpiredFailure();
      }

      return send(retryToken);
    }
  }

  Future<bool> _refreshSession() async {
    try {
      final response = await authClient.auth.refreshSession();
      return response.session != null;
    } on AuthException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
