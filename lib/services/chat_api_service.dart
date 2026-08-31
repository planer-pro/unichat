import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import 'package:unichat/config/providers.dart';
import 'package:unichat/models/api_models.dart';
import 'package:unichat/models/chat_message.dart';
import 'package:unichat/services/sse_decoder.dart';

/// Error carrying the provider's real error text whenever it could be
/// extracted from the response body.
class ChatApiException implements Exception {
  final int? statusCode;
  final String message;
  final bool isRateLimit;

  const ChatApiException(
    this.message, {
    this.statusCode,
    this.isRateLimit = false,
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
    while (true) {
      try {
        final response = await _dio.post<dynamic>(
          def.chatUrl,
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
        final message = await _extractErrorMessage(e);
        final rateLimit =
            e.response?.statusCode == 429 || _mentionsRateLimit(message);
        if (rateLimit && attempt < _maxRetries) {
          attempt++;
          // 2s, 4s, 8s
          await Future<void>.delayed(Duration(milliseconds: 1000 * (1 << attempt)));
          continue;
        }
        throw ChatApiException(
          message,
          statusCode: e.response?.statusCode,
          isRateLimit: rateLimit,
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

    final Response<ResponseBody> response;
    try {
      response = await _dio.post<ResponseBody>(
        def.chatUrl,
        data: request.toJson(),
        options: Options(
          responseType: ResponseType.stream,
          headers: def.authHeaders(apiKey),
        ),
      );
    } on DioException catch (e) {
      final message = await _extractErrorMessage(e);
      throw ChatApiException(
        message,
        statusCode: e.response?.statusCode,
        isRateLimit:
            e.response?.statusCode == 429 || _mentionsRateLimit(message),
      );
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
          final message = error['message']?.toString();
          if (message != null && message.isNotEmpty) {
            throw ChatApiException('API Error: $message');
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
      throw ChatApiException(await _extractErrorMessage(e),
          statusCode: e.response?.statusCode);
    }
  }

  static bool _mentionsRateLimit(String message) {
    final lower = message.toLowerCase();
    return lower.contains('too many requests') ||
        lower.contains('rate limit') ||
        lower.contains('rate_limit');
  }

  /// Pulls the human-readable error text out of a [DioException]. Works for
  /// plain JSON responses and for `ResponseType.stream` error bodies alike.
  Future<String> _extractErrorMessage(DioException e) async {
    final data = e.response?.data;

    if (data is Map<String, dynamic>) {
      final message = _messageFromJson(data);
      if (message != null) return message;
    } else if (data is ResponseBody) {
      try {
        final text =
            await data.stream.cast<List<int>>().transform(utf8.decoder).join();
        if (text.isNotEmpty) {
          try {
            final json = jsonDecode(text);
            if (json is Map<String, dynamic>) {
              final message = _messageFromJson(json);
              if (message != null) return message;
            }
          } on FormatException {
            // Not JSON — fall through to the raw body.
          }
          return text;
        }
      } catch (_) {
        // Body could not be read; fall through to the generic message.
      }
    } else if (data is String && data.isNotEmpty) {
      return data;
    }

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

  static String? _messageFromJson(Map<String, dynamic> json) {
    final error = json['error'];
    if (error is Map<String, dynamic>) {
      final message = error['message']?.toString();
      if (message != null && message.isNotEmpty) return message;
    }
    final bare = json['message'];
    if (bare is String && bare.isNotEmpty) return bare;
    return null;
  }
}
