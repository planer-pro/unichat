import 'package:dio/dio.dart';

import 'package:unichat/config/providers.dart';

/// Outcome of checking an API key.
enum ApiKeyVerdict {
  /// Nothing entered yet.
  missing,

  /// Entered, but does not match the provider's key shape.
  invalidFormat,

  /// Provider rejected the key (401/403).
  invalid,

  /// Could not reach the provider — says nothing about the key itself.
  networkError,

  /// Provider accepted the key.
  valid,
}

/// Checks API keys: a format precheck plus one cheap authenticated request
/// against the provider's key-validation endpoint.
class ApiKeyValidator {
  final Dio _dio;

  ApiKeyValidator({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
            ));

  static final RegExp _glmFormat = RegExp(r'^[a-f0-9]{32}\.[A-Za-z0-9]{16}$');
  static final RegExp _openRouterFormat = RegExp(r'^sk-or-v1-[a-f0-9]{64}$');

  /// Instant offline check against the provider's key shape.
  static bool hasValidFormat(AppProvider provider, String key) {
    final trimmed = key.trim();
    if (trimmed.isEmpty) return false;
    return provider == AppProvider.glm
        ? _glmFormat.hasMatch(trimmed)
        : _openRouterFormat.hasMatch(trimmed);
  }

  /// Live check. Empty/malformed keys fail instantly without network access;
  /// everything else sends one authenticated GET and looks at the status.
  Future<ApiKeyVerdict> validate(AppProvider provider, String key) async {
    final trimmed = key.trim();
    if (trimmed.isEmpty) return ApiKeyVerdict.missing;
    if (!hasValidFormat(provider, trimmed)) return ApiKeyVerdict.invalidFormat;

    final def = ProviderCatalog.of(provider);
    try {
      final response = await _dio.get<dynamic>(
        def.keyValidationUrl,
        options: Options(
          headers: {'Authorization': 'Bearer $trimmed'},
          responseType: ResponseType.json,
          validateStatus: (status) => true,
        ),
      );
      final status = response.statusCode;
      if (status != null && status >= 200 && status < 300) {
        return ApiKeyVerdict.valid;
      }
      if (status == 401 || status == 403) return ApiKeyVerdict.invalid;
      return ApiKeyVerdict.networkError;
    } on DioException {
      return ApiKeyVerdict.networkError;
    }
  }
}
