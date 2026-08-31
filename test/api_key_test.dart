import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:unichat/config/providers.dart';
import 'package:unichat/providers/config_provider.dart';
import 'package:unichat/services/api_key_validator.dart';

import 'fakes.dart';

/// Adapter answering every request with a fixed status — no network.
class _StatusAdapter implements HttpClientAdapter {
  _StatusAdapter(this.status);

  final int status;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<dynamic>? cancelFuture,
  ) async {
    lastRequest = options;
    return ResponseBody.fromString('{}', status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

ApiKeyValidator _validator(int status) => ApiKeyValidator(
      dio: Dio()..httpClientAdapter = _StatusAdapter(status),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'legacy_keys_imported': true});
  });

  group('key format precheck', () {
    test('accepts a well-formed GLM key', () {
      expect(
        ApiKeyValidator.hasValidFormat(
          AppProvider.glm,
          '${List.filled(32, 'a').join()}.AbCdEf0123456789',
        ),
        isTrue,
      );
    });

    test('rejects malformed keys', () {
      expect(ApiKeyValidator.hasValidFormat(AppProvider.glm, 'nope'), isFalse);
      expect(ApiKeyValidator.hasValidFormat(AppProvider.glm, ''), isFalse);
      expect(
        ApiKeyValidator.hasValidFormat(
            AppProvider.openrouter, 'sk-or-v1-short'),
        isFalse,
      );
      expect(
        ApiKeyValidator.hasValidFormat(
          AppProvider.openrouter,
          'sk-or-v1-${List.filled(64, 'f').join()}',
        ),
        isTrue,
      );
    });
  });

  group('live validation', () {
    test('empty key is missing without a network call', () async {
      expect(
        await _validator(200).validate(AppProvider.glm, '  '),
        ApiKeyVerdict.missing,
      );
    });

    test('malformed key fails the format precheck', () async {
      expect(
        await _validator(200).validate(AppProvider.glm, 'garbage'),
        ApiKeyVerdict.invalidFormat,
      );
    });

    test('200 response means valid and carries the Bearer header', () async {
      final adapter = _StatusAdapter(200);
      final validator = ApiKeyValidator(dio: Dio()..httpClientAdapter = adapter);
      // 64 hex chars so the format precheck passes.
      final hex = List.filled(64, 'a').join();
      final verdict = await validator.validate(
        AppProvider.openrouter,
        'sk-or-v1-$hex',
      );

      expect(verdict, ApiKeyVerdict.valid);
      expect(
        adapter.lastRequest?.headers['Authorization'],
        'Bearer sk-or-v1-$hex',
      );
      // OpenRouter keys are checked against the dedicated auth endpoint.
      expect(
        adapter.lastRequest?.uri.toString(),
        'https://openrouter.ai/api/v1/auth/key',
      );
    });

    test('401 response means invalid', () async {
      final hex = List.filled(64, 'a').join();
      expect(
        await _validator(401)
            .validate(AppProvider.openrouter, 'sk-or-v1-$hex'),
        ApiKeyVerdict.invalid,
      );
    });

    test('500 response is a network error, not a key verdict', () async {
      final hex = List.filled(64, 'a').join();
      expect(
        await _validator(500)
            .validate(AppProvider.openrouter, 'sk-or-v1-$hex'),
        ApiKeyVerdict.networkError,
      );
    });
  });

  group('ConfigNotifier', () {
    test('setApiKey stores per-provider and refreshes the catalog', () async {
      final catalog = NoopCatalogService();
      final container = ProviderContainer(
        overrides: [modelCatalogServiceProvider.overrideWithValue(catalog)],
      );
      addTearDown(container.dispose);
      // Reading the notifier starts the async prefs load — settle it first.
      final notifier = container.read(configProvider.notifier);
      await pumpEventQueue();
      final fetchesBefore = catalog.fetches.length;

      final glmKey = '${List.filled(32, 'b').join()}.AbCdEf0123456789';
      await notifier.setApiKey(AppProvider.glm, '  $glmKey  ');

      expect(container.read(configProvider).glmApiKey, glmKey);
      expect(container.read(configProvider).apiKey, glmKey);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('api_key_glm'), glmKey);

      // The key immediately triggered a background catalog refresh.
      await pumpEventQueue();
      expect(catalog.fetches.length, greaterThan(fetchesBefore));
      expect(
        catalog.fetches.map((f) => f.apiKey),
        contains(glmKey),
      );
    });

    test('font sizes are clamped to the allowed range and persisted',
        () async {
      final container = ProviderContainer(
        overrides: [
          modelCatalogServiceProvider.overrideWithValue(NoopCatalogService()),
        ],
      );
      addTearDown(container.dispose);
      // Reading the notifier starts the async prefs load — settle it before
      // mutating, otherwise the load overwrites the setters.
      final notifier = container.read(configProvider.notifier);
      await pumpEventQueue();

      await notifier.setMessageFontSize(99);
      await notifier.setCodeFontSize(1);

      expect(
        container.read(configProvider).messageFontSize,
        AppConfig.maxFontSize,
      );
      expect(
        container.read(configProvider).codeFontSize,
        AppConfig.minFontSize,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getDouble('font_message'), AppConfig.maxFontSize);
      expect(prefs.getDouble('font_code'), AppConfig.minFontSize);
    });

    test('prefs keys and font sizes are loaded at startup', () async {
      SharedPreferences.setMockInitialValues({
        'legacy_keys_imported': true,
        'api_key_openrouter': 'stored-or-key',
        'font_message': 20.0,
        'font_code': 13.0,
      });
      final container = ProviderContainer(
        overrides: [
          modelCatalogServiceProvider.overrideWithValue(NoopCatalogService()),
        ],
      );
      addTearDown(container.dispose);
      // Reading the provider creates the notifier and starts the prefs load.
      container.read(configProvider.notifier);
      await pumpEventQueue();

      final config = container.read(configProvider);
      expect(config.openRouterApiKey, 'stored-or-key');
      expect(config.messageFontSize, 20.0);
      expect(config.codeFontSize, 13.0);
    });
  });

  group('legacy env import', () {
    test('a missing project .env does not abort the user-env import', () async {
      // Regression: the fallback read threw after the user file was parsed
      // and the whole import silently produced nothing.
      SharedPreferences.setMockInitialValues({});
      final dir = await Directory.systemTemp.createTemp('unichat_test');
      addTearDown(() => dir.delete(recursive: true));
      File('${dir.path}/env').writeAsStringSync(
        'GLM_API_KEY=${List.filled(32, 'd').join()}.AbCdEf0123456789\n',
      );

      final prefs = await SharedPreferences.getInstance();
      await ConfigNotifier.importLegacyKeysOnce(
        prefs,
        userEnvPath: '${dir.path}/env',
        projectEnvPath: '${dir.path}/no-such-dotenv',
      );

      expect(
        prefs.getString('api_key_glm'),
        '${List.filled(32, 'd').join()}.AbCdEf0123456789',
      );
      expect(prefs.getBool('legacy_keys_imported'), isTrue);
    });

    test('imports missing keys once and never overwrites existing ones',
        () async {
      // Re-arm the one-time import (the global setUp marks it done).
      SharedPreferences.setMockInitialValues({});
      final dir = await Directory.systemTemp.createTemp('unichat_test');
      addTearDown(() => dir.delete(recursive: true));
      final userEnv = File('${dir.path}/env')
        ..writeAsStringSync(
          '# user override\nGLM_API_KEY="glmlglmlglmlglmlglmlglmlglmlglm.Kl3456789012345"\n'
              'OPENROUTER_API_KEY=sk-or-v1-${List.filled(64, 'c').join()}\n',
        );
      final projectEnv = File('${dir.path}/dotenv')
        ..writeAsStringSync('GLM_API_KEY=other-glm-key\n');

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          'api_key_glm', 'already-set');

      await ConfigNotifier.importLegacyKeysOnce(
        prefs,
        userEnvPath: userEnv.path,
        projectEnvPath: projectEnv.path,
      );

      // Existing value wins; the missing OpenRouter key is filled in.
      expect(prefs.getString('api_key_glm'), 'already-set');
      expect(
        prefs.getString('api_key_openrouter'),
        'sk-or-v1-${List.filled(64, 'c').join()}',
      );

      // Second run is a no-op (the flag is set) — new files are ignored.
      File('${dir.path}/env').writeAsStringSync(
        'GLM_API_KEY=changed\nOPENROUTER_API_KEY=changed\n',
      );
      await ConfigNotifier.importLegacyKeysOnce(
        prefs,
        userEnvPath: userEnv.path,
        projectEnvPath: projectEnv.path,
      );
      expect(prefs.getString('api_key_glm'), 'already-set');
      expect(
        prefs.getString('api_key_openrouter'),
        isNot('changed'),
      );
    });
  });
}
