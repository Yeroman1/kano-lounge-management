import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../config/env_config.dart';
import '../constants/app_constants.dart';
import '../errors/app_exception.dart';

final apiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient(baseUrl: EnvConfig.apiBaseUrl);
  ref.onDispose(client.dispose);
  return client;
});

/// Lightweight HTTP client for communicating with the Express.js backend.
class ApiClient {
  ApiClient({required this.baseUrl, http.Client? httpClient})
    : _httpClient = httpClient ?? http.Client();

  final String baseUrl;
  final http.Client _httpClient;

  Future<Map<String, dynamic>> get(String path, {String? accessToken}) async {
    final uri = Uri.parse('$baseUrl$path');
    final response = await _httpClient
        .get(uri, headers: _buildHeaders(accessToken: accessToken))
        .timeout(AppConstants.apiTimeout);

    return _decodeResponse(response);
  }

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    String? accessToken,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final response = await _httpClient
        .post(
          uri,
          headers: _buildHeaders(accessToken: accessToken),
          body: jsonEncode(body ?? const <String, dynamic>{}),
        )
        .timeout(AppConstants.apiTimeout);

    return _decodeResponse(response);
  }

  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic>? body,
    String? accessToken,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final response = await _httpClient
        .patch(
          uri,
          headers: _buildHeaders(accessToken: accessToken),
          body: jsonEncode(body ?? const <String, dynamic>{}),
        )
        .timeout(AppConstants.apiTimeout);

    return _decodeResponse(response);
  }

  Future<Map<String, dynamic>> put(
    String path, {
    Map<String, dynamic>? body,
    String? accessToken,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final response = await _httpClient
        .put(
          uri,
          headers: _buildHeaders(accessToken: accessToken),
          body: jsonEncode(body ?? const <String, dynamic>{}),
        )
        .timeout(AppConstants.apiTimeout);

    return _decodeResponse(response);
  }

  Future<Map<String, dynamic>> putBytes(
    String path, {
    required List<int> bytes,
    required String contentType,
    String? accessToken,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final response = await _httpClient
        .put(
          uri,
          headers: _buildHeaders(
            accessToken: accessToken,
            contentType: contentType,
          ),
          body: bytes,
        )
        .timeout(AppConstants.apiTimeout);

    return _decodeResponse(response);
  }

  Future<Map<String, dynamic>> delete(
    String path, {
    String? accessToken,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final response = await _httpClient
        .delete(uri, headers: _buildHeaders(accessToken: accessToken))
        .timeout(AppConstants.apiTimeout);

    return _decodeResponse(response);
  }

  Map<String, String> _buildHeaders({
    String? accessToken,
    String contentType = 'application/json',
  }) {
    return {
      'Accept': 'application/json',
      'Content-Type': contentType,
      if (accessToken != null && accessToken.isNotEmpty)
        'Authorization': 'Bearer $accessToken',
    };
  }

  Map<String, dynamic> _decodeResponse(http.Response response) {
    final decoded = response.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(response.body) as Map<String, dynamic>;

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }

    final errorPayload = decoded['error'] as Map<String, dynamic>?;
    throw AppException(
      (errorPayload?['message'] as String?) ?? 'Request failed.',
      code: (errorPayload?['code'] as String?) ?? 'HTTP_ERROR',
      statusCode: response.statusCode,
    );
  }

  void dispose() {
    _httpClient.close();
  }
}
