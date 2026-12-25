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

/// Raw binary HTTP response, used by report exports.
class ApiBinaryResponse {
  const ApiBinaryResponse({
    required this.bytes,
    required this.contentType,
    this.filename,
    this.format,
    this.rowCount,
    this.truncated = false,
  });

  final List<int> bytes;
  final String contentType;
  final String? filename;
  final String? format;
  final int? rowCount;
  final bool truncated;
}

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

  Future<ApiBinaryResponse> getBytes(
    String path, {
    String? accessToken,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final headers = _buildHeaders(accessToken: accessToken);
    headers['Accept'] = '*/*';
    final response = await _httpClient
        .get(uri, headers: headers)
        .timeout(AppConstants.apiTimeout);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final normalizedHeaders = <String, String>{
        for (final entry in response.headers.entries)
          entry.key.toLowerCase(): entry.value,
      };
      final disposition = normalizedHeaders['content-disposition'];
      String? filename;
      if (disposition != null) {
        final match = RegExp(r'filename="?([^";]+)"?').firstMatch(disposition);
        filename = match?.group(1);
      }
      return ApiBinaryResponse(
        bytes: response.bodyBytes,
        contentType:
            normalizedHeaders['content-type'] ?? 'application/octet-stream',
        filename: filename,
        format: normalizedHeaders['x-report-format'],
        rowCount: int.tryParse(normalizedHeaders['x-report-row-count'] ?? ''),
        truncated: normalizedHeaders['x-report-truncated'] == 'true',
      );
    }

    Map<String, dynamic> decoded = const <String, dynamic>{};
    if (response.body.isNotEmpty) {
      try {
        final parsed = jsonDecode(response.body);
        if (parsed is Map<String, dynamic>) {
          decoded = parsed;
        }
      } catch (_) {
        decoded = const <String, dynamic>{};
      }
    }
    final errorPayload = decoded['error'] as Map<String, dynamic>?;
    throw AppException(
      (errorPayload?['message'] as String?) ?? 'Request failed.',
      code: (errorPayload?['code'] as String?) ?? 'HTTP_ERROR',
      statusCode: response.statusCode,
    );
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
