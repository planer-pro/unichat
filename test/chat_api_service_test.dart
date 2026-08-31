import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unichat/config/providers.dart';
import 'package:unichat/models/chat_message.dart';
import 'package:unichat/services/chat_api_service.dart';

/// Adapter answering the standard endpoint from (status, body) and the GLM
/// coding endpoint from an optional second pair, counting calls per endpoint.
class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(
    this.status,
    this.body, {
    this.codingStatus,
    this.codingBody,
  });

  final int status;
  final String body;
  final int? codingStatus;
  final String? codingBody;

  int standardCalls = 0;
  int codingCalls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<dynamic>? cancelFuture,
  ) async {
    final url = options.uri.toString();
    final isCoding = url.contains('/coding/');
    final (int s, String b) = isCoding
        ? ((codingStatus ?? status), (codingBody ?? body))
        : (status, body);
    if (isCoding) {
      codingCalls++;
    } else {
      standardCalls++;
    }
    return ResponseBody.fromString(b, s, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

const arrearsBody =
    '{"error":{"code":"1113","message":"余额不足或无可用资源包,请充值。"}}';

const sseHello = 'data: {"choices":[{"index":0,"delta":{"content":"Hi"}}]}\n\n'
    'data: {"choices":[{"index":0,"delta":{"content":" there"}}]}\n\n'
    'data: [DONE]\n\n';

ChatApiService _service(_ScriptedAdapter adapter) =>
    ChatApiService(dio: Dio()..httpClientAdapter = adapter);

void main() {
  test('GLM arrears error is localized to English (both endpoints in arrears)',
      () async {
    final adapter = _ScriptedAdapter(429, arrearsBody,
        codingStatus: 429, codingBody: arrearsBody);

    ChatApiException? error;
    final chunks = <String>[];
    try {
      await for (final chunk in _service(adapter).sendMessageStream(
        provider: AppProvider.glm,
        model: 'glm-5.3-flash',
        apiKey: 'k',
        messages: [ChatMessage.createUser(id: '1', content: 'hi')],
      )) {
        chunks.add(chunk);
      }
    } on ChatApiException catch (e) {
      error = e;
    }

    expect(chunks, isEmpty);
    expect(error, isNotNull);
    expect(error!.glmCode, '1113');
    expect(error.message, contains('balance'));
    // The coding endpoint was tried as a fallback, exactly once.
    expect(adapter.standardCalls, 1);
    expect(adapter.codingCalls, 1);
  });

  test('arrears on the standard endpoint falls back to the coding endpoint',
      () async {
    final adapter = _ScriptedAdapter(429, arrearsBody, codingStatus: 200,
        codingBody: sseHello);

    final chunks = <String>[];
    await for (final chunk in _service(adapter).sendMessageStream(
      provider: AppProvider.glm,
      model: 'glm-5.3-flash',
      apiKey: 'k',
      messages: [ChatMessage.createUser(id: '1', content: 'hi')],
    )) {
      chunks.add(chunk);
    }

    expect(chunks, ['Hi', ' there']);
    expect(adapter.standardCalls, 1);
    expect(adapter.codingCalls, 1);
  });

  test('arrears is not retried with backoff on the non-streaming path',
      () async {
    final adapter = _ScriptedAdapter(429, arrearsBody,
        codingStatus: 429, codingBody: arrearsBody);

    ChatApiException? error;
    try {
      await _service(adapter).sendMessage(
        provider: AppProvider.glm,
        model: 'glm-5.3-flash',
        apiKey: 'k',
        messages: [ChatMessage.createUser(id: '1', content: 'hi')],
      );
    } on ChatApiException catch (e) {
      error = e;
    }

    expect(error, isNotNull);
    expect(error!.isRateLimit, isFalse);
    expect(error.glmCode, '1113');
    expect(adapter.standardCalls, 1, reason: 'no backoff retries on arrears');
  });

  test('OpenRouter error bodies keep their raw message', () async {
    final adapter = _ScriptedAdapter(
      401,
      '{"error":{"code":401,"message":"User not found"}}',
    );

    ChatApiException? error;
    try {
      await _service(adapter).sendMessage(
        provider: AppProvider.openrouter,
        model: 'z-ai/glm-5.3',
        apiKey: 'k',
        messages: [ChatMessage.createUser(id: '1', content: 'hi')],
      );
    } on ChatApiException catch (e) {
      error = e;
    }

    expect(error, isNotNull);
    expect(error!.message, 'User not found');
    expect(error.glmCode, isNull);
  });

  test('a GLM error event inside the SSE stream is localized', () async {
    const body =
        'data: {"error":{"code":"1301","message":"内容包含敏感信息"}}\n\n'
        'data: [DONE]\n\n';
    final adapter = _ScriptedAdapter(200, body);

    ChatApiException? error;
    final chunks = <String>[];
    try {
      await for (final chunk in _service(adapter).sendMessageStream(
        provider: AppProvider.glm,
        model: 'glm-5.3',
        apiKey: 'k',
        messages: [ChatMessage.createUser(id: '1', content: 'hi')],
      )) {
        chunks.add(chunk);
      }
    } on ChatApiException catch (e) {
      error = e;
    }

    expect(chunks, isEmpty);
    expect(error, isNotNull);
    expect(error!.message, contains('flagged'));
    expect(error.glmCode, '1301');
  });
}
