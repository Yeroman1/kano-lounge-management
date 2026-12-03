class AppException implements Exception {
  const AppException(
    this.message, {
    this.code = 'UNKNOWN_ERROR',
    this.statusCode,
  });

  final String message;
  final String code;
  final int? statusCode;

  @override
  String toString() => 'AppException($code, statusCode: $statusCode): $message';
}

