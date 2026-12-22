class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final Map<String, String>? validationErrors;
  final dynamic details;

  const ApiException({
    required this.message,
    this.statusCode,
    this.validationErrors,
    this.details,
  });

  /// Plain text that is safe to show to the user. Screens print exceptions
  /// directly, so status codes and class names must stay out of it.
  @override
  String toString() {
    final fields = validationErrors;
    if (fields == null || fields.isEmpty) return message;
    final problems = fields.entries.map((e) {
      final label = _fieldLabel(e.key);
      return e.value.toLowerCase().contains(label.toLowerCase())
          ? e.value
          : '$label: ${e.value}';
    }).join('; ');
    return message.startsWith('Validation failed') ? problems : '$message ($problems)';
  }

  /// "phoneNumber" -> "Phone number"
  static String _fieldLabel(String key) {
    final words = key
        .split('.')
        .last
        .replaceAllMapped(RegExp('[A-Z]'), (m) => ' ${m[0]!.toLowerCase()}')
        .trim();
    return words.isEmpty ? key : words[0].toUpperCase() + words.substring(1);
  }
}

class NetworkException extends ApiException {
  const NetworkException({
    required super.message,
    super.details,
  }) : super(statusCode: null);
}

class UnauthorizedException extends ApiException {
  const UnauthorizedException({
    required super.message,
    super.validationErrors,
    super.details,
  }) : super(statusCode: 401);
}

class ValidationException extends ApiException {
  const ValidationException({
    required super.message,
    required Map<String, String> super.validationErrors,
    super.statusCode = 400,
    super.details,
  });
}

class ServerException extends ApiException {
  const ServerException({
    required super.message,
    super.statusCode = 500,
    super.details,
  });
}
