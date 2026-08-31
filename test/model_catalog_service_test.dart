import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:unichat/config/providers.dart';
import 'package:unichat/services/env_service.dart';
import 'package:unichat/services/model_catalog_service.dart';

/// Dio adapter serving a canned JSON body — no network involved.
class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.body);

  final String body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<dynamic>? cancelFuture,
  ) async {
    return ResponseBody.fromString(body, 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

ModelCatalogService _service(String body) =>
    ModelCatalogService(dio: Dio()..httpClientAdapter = _StubAdapter(body));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    EnvService.resetForTest();
    dotenv.testLoad(fileInput: '');
  });

  group('fetch (OpenRouter)', () {
    test('keeps only live text->text models, sorted by name', () async {
      final payload = jsonEncode({
        'data': [
          {
            'id': 'z/model',
            'name': 'Zeta',
            'architecture': {'modality': 'text->text'},
            'context_length': 128000,
          },
          {
            'id': 'v/model',
            'name': 'Vision',
            'architecture': {'modality': 'text+image->text'},
            'context_length': 64000,
          },
          {
            'id': 'd/model',
            'name': 'Dead',
            'architecture': {'modality': 'text->text'},
            'deprecated': true,
          },
          {
            'id': 'a/model',
            'name': 'alpha',
            'architecture': {'modality': 'text->text'},
          },
          {
            'id': 'n/model',
            'name': '',
            'architecture': {'modality': 'text->text'},
          },
        ],
      });

      final models = await _service(payload).fetch(AppProvider.openrouter);

      expect(models.map((m) => m.id).toList(), ['a/model', 'n/model', 'z/model']);
      expect(models.first.contextLength, isNull);
      expect(models.last.contextLength, 128000);
      expect(models[1].name, 'n/model'); // empty name falls back to the id
    });

    test('rejects an empty model list', () async {
      await expectLater(
        _service(jsonEncode({'data': []})).fetch(AppProvider.openrouter),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('fetch (GLM)', () {
    test('requires an API key', () async {
      await expectLater(
        _service(jsonEncode({'data': []})).fetch(AppProvider.glm),
        throwsA(isA<Exception>()),
      );
    });

    test('synthesizes display names from ids', () async {
      dotenv.testLoad(fileInput: 'GLM_API_KEY=test-key');
      final payload = jsonEncode({
        'data': [
          {'id': 'glm-5.3', 'object': 'model', 'owned_by': 'zhipu'},
          {'id': 'glm-4.5-air', 'object': 'model', 'owned_by': 'zhipu'},
        ],
      });

      final models = await _service(payload).fetch(AppProvider.glm);

      expect(models.map((m) => m.name).toList(), ['GLM 4.5 AIR', 'GLM 5.3']);
      expect(models.every((m) => m.contextLength == null), isTrue);
    });
  });

  group('cache', () {
    test('writeCache/readCache round-trips models and timestamp', () async {
      const original = [
        ModelInfo(id: 'a', name: 'A', contextLength: 42),
        ModelInfo(id: 'b', name: 'B'),
      ];
      final service = ModelCatalogService();
      await service.writeCache(AppProvider.glm, original);

      final cached = await service.readCache(AppProvider.glm);

      expect(cached, isNotNull);
      expect(cached!.models.map((m) => m.id).toList(), ['a', 'b']);
      expect(cached.models.first.contextLength, 42);
      expect(cached.models.last.contextLength, isNull);
      expect(
        cached.fetchedAt.difference(DateTime.now()).abs().inSeconds,
        lessThan(60),
      );
    });

    test('readCache returns null when nothing is stored', () async {
      expect(
        await ModelCatalogService().readCache(AppProvider.openrouter),
        isNull,
      );
    });

    test('readCache tolerates corrupt payloads', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('model_cache_openrouter', 'not json');
      expect(
        await ModelCatalogService().readCache(AppProvider.openrouter),
        isNull,
      );
    });
  });
}
