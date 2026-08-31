import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import 'package:unichat/config/providers.dart';
import 'package:unichat/models/api_models.dart';
import 'package:unichat/models/chat_message.dart';
import 'package:unichat/services/glm_error_codes.dart';
import 'package:unichat/services/sse_decoder.dart';

/// Error carrying the provider's real error text whenever it could be
/// extracted from the response body. GLM business error codes (see
/// [glm_error_codes]) are translated to English; [glmCode] keeps the
/// original code so callers can branch on it.
class ChatApiException implements Exception {
  final int? statusCode;
  final String message;
  final bool isRateLimit;
  final String? glmCode;

  const ChatApiException(
    this.message, {
    this.statusCode,
    this.isRateLimit = false,
    this.glmCode,
  });

  @override
  String toString() => message;
}

/// Provider-aware chat completions client for GLM (BigModel) and OpenRouter.
/// Both use the OpenAI-compatible protocol, so only endpoints and auth
/// headers differ (see [ProviderDefinition]).
class ChatApiService {
  static const int _maxRetries = 3;

  final Dio _dio;

  ChatApiService({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 30),
              receiveTimeout: const Duration(seconds: 120),
            )) {
    _dio.options.headers['Content-Type'] = 'application/json';
  }

  void _ensureKey(String apiKey, ProviderDefinition def) {
    if (apiKey.isEmpty) {
      throw ChatApiException(
        'API key is not configured. Set ${def.envKey} in .env '
        'or in ~/.config/unichat/env.',
      );
    }
  }

  List<ApiChatMessage> _toApiMessages(List<ChatMessage> messages) {
    // Drop empty assistant placeholders so the provider never receives a
    // blank trailing message.
    return [
      for (final msg in messages)
        if (!(msg.isUser == false && msg.content.trim().isEmpty))
          ApiChatMessage(
            role: msg.isUser ? 'user' : 'assistant',
            content: msg.content,
          ),
    ];
  }

  /// Non-streaming completion with retry/backoff on rate limiting.
  Future<ChatCompletionResponse> sendMessage({
    required AppProvider provider,
    required String model,
    required String apiKey,
    required List<ChatMessage> messages,
  }) async {
    final def = ProviderCatalog.of(provider);
    _ensureKey(apiKey, def);

    final request = ChatCompletionRequest(
      model: model,
      messages: _toApiMessages(messages),
    );

    var attempt = 0;
    var url = def.chatUrl;
    while (true) {
      try {
        final response = await _dio.post<dynamic>(
          url,
          data: request.toJson(),
          options: Options(headers: def.authHeaders(apiKey)),
        );
        final data = response.data;
        final decoded = data is String ? jsonDecode(data) : data;
        if (decoded is! Map<String, dynamic>) {
          throw const ChatApiException('Unexpected API response format');
        }
        return ChatCompletionResponse.fromJson(decoded);
      } on ChatApiException {
        rethrow;
      } on DioException catch (e) {
        final failure = await _extractFailure(e, provider: provider);
        final fallbackUrl = _codingFallbackUrl(def, url, failure);
        if (fallbackUrl != null) {
          url = fallbackUrl;
          continue;
        }
        final rateLimit = _isRateLimit(failure, e);
        if (rateLimit && attempt < _maxRetries) {
          attempt++;
          // 2s, 4s, 8s
          await Future<void>.delayed(Duration(milliseconds: 1000 * (1 << attempt)));
          continue;
        }
        throw ChatApiException(
          failure.message,
          statusCode: e.response?.statusCode,
          isRateLimit: rateLimit,
          glmCode: failure.glmCode,
        );
      }
    }
  }

  /// Streaming completion: yields content deltas as they arrive.
  Stream<String> sendMessageStream({
    required AppProvider provider,
    required String model,
    required String apiKey,
    required List<ChatMessage> messages,
  }) async* {
    final def = ProviderCatalog.of(provider);
    _ensureKey(apiKey, def);

    final request = ChatCompletionRequest(
      model: model,
      messages: _toApiMessages(messages),
      stream: true,
    );

    Response<ResponseBody> response;
    var url = def.chatUrl;
    while (true) {
      try {
        response = await _dio.post<ResponseBody>(
          url,
          data: request.toJson(),
          options: Options(
            responseType: ResponseType.stream,
            headers: def.authHeaders(apiKey),
          ),
        );
        break;
      } on DioException catch (e) {
        final failure = await _extractFailure(e, provider: provider);
        final fallbackUrl = _codingFallbackUrl(def, url, failure);
        if (fallbackUrl != null) {
          url = fallbackUrl;
          continue;
        }
        throw ChatApiException(
          failure.message,
          statusCode: e.response?.statusCode,
          isRateLimit: _isRateLimit(failure, e),
          glmCode: failure.glmCode,
        );
      }
    }

    final body = response.data;
    if (body == null) {
      throw const ChatApiException('Empty response from the API');
    }

    try {
      await for (final payload
          in body.stream.cast<List<int>>().transform(const SseDataDecoder())) {
        Map<String, dynamic>? decoded;
        try {
          final json = jsonDecode(payload);
          if (json is Map<String, dynamic>) decoded = json;
        } on FormatException {
          // Skip non-JSON payloads (keep-alives and the like).
          continue;
        }
        if (decoded == null) continue;

        // Some providers report mid-stream errors as a data event.
        final error = decoded['error'];
        if (error is Map<String, dynamic>) {
          final localized = provider == AppProvider.glm
              ? localizedGlmError(error['code'])
              : null;
          final message = localized ?? error['message']?.toString();
          if (message != null && message.isNotEmpty) {
            throw ChatApiException(
              localized != null ? message : 'API Error: $message',
              glmCode: error['code']?.toString(),
            );
          }
        }

        final choices = decoded['choices'];
        if (choices is! List || choices.isEmpty) continue;
        final choice = choices[0];
        if (choice is! Map<String, dynamic>) continue;
        final delta = choice['delta'];
        if (delta is Map<String, dynamic>) {
          final content = delta['content'];
          if (content is String && content.isNotEmpty) yield content;
        }
      }
    } on DioException catch (e) {
      final failure = await _extractFailure(e, provider: provider);
      throw ChatApiException(
        failure.message,
        statusCode: e.response?.statusCode,
        glmCode: failure.glmCode,
      );
    }
  }

  static bool _mentionsRateLimit(String message) {
    final lower = message.toLowerCase();
    return lower.contains('too many requests') ||
        lower.contains('rate limit') ||
        lower.contains('rate_limit');
  }

  /// True when retrying after backoff could plausibly succeed: GLM reports
  /// many non-retryable conditions (arrears, expired plans, quota caps) with
  /// HTTP 429, so only its genuine rate-limit codes count.
  static bool _isRateLimit(_Failure failure, DioException e) =>
      glmRetryableCodes.contains(failure.glmCode) ||
      (failure.glmCode == null &&
          (e.response?.statusCode == 429 ||
              _mentionsRateLimit(failure.message)));

  /// URL of the GLM coding endpoint when the pay-as-you-go endpoint just
  /// reported arrears (code 1113) and a coding endpoint exists that has not
  /// been tried yet — GLM Coding Plan subscriptions are billed there.
  static String? _codingFallbackUrl(
    ProviderDefinition def,
    String currentUrl,
    _Failure failure,
  ) {
    if (failure.glmCode != glmCodeArrears) return null;
    final coding = def.codingChatUrl;
    if (coding == null || currentUrl == coding) return null;
    return coding;
  }

  /// Pulls the user-facing error text out of a [DioException]. Works for
  /// plain JSON responses and for `ResponseType.stream` error bodies alike.
  /// GLM error bodies are localized to English via their business code.
  Future<_Failure> _extractFailure(
    DioException e, {
    AppProvider? provider,
  }) async {
    final data = e.response?.data;

    if (data is Map<String, dynamic>) {
      final failure = _failureFromJson(data, provider);
      if (failure != null) return failure;
    } else if (data is ResponseBody) {
      try {
        final text =
            await data.stream.cast<List<int>>().transform(utf8.decoder).join();
        if (text.isNotEmpty) {
          try {
            final json = jsonDecode(text);
            if (json is Map<String, dynamic>) {
              final failure = _failureFromJson(json, provider);
              if (failure != null) return failure;
            }
          } on FormatException {
            // Not JSON — fall through to the raw body.
          }
          return _Failure(text);
        }
      } catch (_) {
        // Body could not be read; fall through to the generic message.
      }
    } else if (data is String && data.isNotEmpty) {
      return _Failure(data);
    }

    return _Failure(_genericMessage(e));
  }

  static String _genericMessage(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Connection timeout. Check your internet connection.';
      case DioExceptionType.connectionError:
        return 'Network error: could not reach the server.';
      default:
        final status = e.response?.statusCode;
        final reason = e.response?.statusMessage ?? e.message ?? 'unknown';
        return status == null
            ? 'Network error: $reason'
            : 'API error $status: $reason';
    }
  }

  static _Failure? _failureFromJson(
    Map<String, dynamic> json,
    AppProvider? provider,
  ) {
    final error = json['error'];
    if (error is Map<String, dynamic>) {
      final code = provider == AppProvider.glm
          ? error['code']?.toString().trim()
          : null;
      if (code != null) {
        final localized = localizedGlmError(code);
        if (localized != null) return _Failure(localized, glmCode: code);
        final raw = error['message']?.toString();
        if (raw != null && raw.isNotEmpty) {
          return _Failure(raw, glmCode: code);
        }
      }
      final message = error['message']?.toString();
      if (message != null && message.isNotEmpty) return _Failure(message);
    }
    final bare = json['message'];
    if (bare is String && bare.isNotEmpty) return _Failure(bare);
    return null;
  }
}

/// Extracted failure details: the user-facing message plus, for GLM errors,
/// the business error code the message was derived from.
class _Failure {
  const _Failure(this.message, {this.glmCode});

  final String message;
  final String? glmCode;
}
