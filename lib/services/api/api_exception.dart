class ApiException implements Exception {
  const ApiException({
    required this.code,
    required this.message,
    this.statusCode,
    this.details = const [],
  });

  final String code;
  final String message;
  final int? statusCode;
  final List<Object?> details;

  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() =>
      'ApiException($code${statusCode == null ? '' : ', $statusCode'}): $message';
}
