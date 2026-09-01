import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:unichat/config/providers.dart';
import 'package:unichat/l10n/app_strings.dart';
import 'package:unichat/services/model_catalog_service.dart';

/// Live application configuration: active provider, per-provider API keys and
/// model selection, UI font sizes, UI language and the (auto-refreshed)
/// model catalogs.
class AppConfig {
  static const double minFontSize = 12;
  static const double maxFontSize = 24;
  static const double defaultMessageFontSize = 16;
  static const double defaultCodeFontSize = 15;

  final AppProvider provider;
  final String glmModel;
  final String openRouterModel;
  final String glmApiKey;
  final String openRouterApiKey;
  final double messageFontSize;
  final double codeFontSize;
  final AppLanguage language;
  final Map<AppProvider, ModelCatalogState> catalogs;

  const AppConfig({
    this.provider = AppProvider.glm,
    this.glmModel = glmDefaultModel,
    this.openRouterModel = openRouterDefaultModel,
    this.glmApiKey = '',
    this.openRouterApiKey = '',
    this.messageFontSize = defaultMessageFontSize,
    this.codeFontSize = defaultCodeFontSize,
    this.language = AppLanguage.english,
    this.catalogs = const {},
  });

  String get model => provider == AppProvider.glm ? glmModel : openRouterModel;

  ProviderDefinition get definition => ProviderCatalog.of(provider);

  /// API key of the active provider (entered in Settings).
  String get apiKey => provider == AppProvider.glm ? glmApiKey : openRouterApiKey;

  bool get isKeyConfigured => apiKey.isNotEmpty;

  /// Strings for the selected UI language.
  AppStrings get strings => AppStrings(language);

  String apiKeyOf(AppProvider provider) =>
      provider == AppProvider.glm ? glmApiKey : openRouterApiKey;

  AppConfig copyWith({
    AppProvider? provider,
    String? glmModel,
    String? openRouterModel,
    String? glmApiKey,
    String? openRouterApiKey,
    double? messageFontSize,
    double? codeFontSize,
    AppLanguage? language,
    Map<AppProvider, ModelCatalogState>? catalogs,
  }) {
    return AppConfig(
      provider: provider ?? this.provider,
      glmModel: glmModel ?? this.glmModel,
      openRouterModel: openRouterModel ?? this.openRouterModel,
      glmApiKey: glmApiKey ?? this.glmApiKey,
      openRouterApiKey: openRouterApiKey ?? this.openRouterApiKey,
      messageFontSize: messageFontSize ?? this.messageFontSize,
      codeFontSize: codeFontSize ?? this.codeFontSize,
      language: language ?? this.language,
      catalogs: catalogs ?? this.catalogs,
    );
  }
}

class ConfigNotifier extends StateNotifier<AppConfig> {
  final ModelCatalogService _catalog;
  final Set<AppProvider> _refreshing = {};

  ConfigNotifier(this._catalog) : super(const AppConfig()) {
    unawaited(_loadPrefs().then((_) => _autoRefreshAll()));
  }

  Future<void> _loadPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await importLegacyKeysOnce(prefs);
      final providerName = prefs.getString('active_provider');
      AppProvider provider = AppProvider.glm;
      for (final candidate in AppProvider.values) {
        if (candidate.name == providerName) provider = candidate;
      }
      if (!mounted) return; // provider disposed while loading
      state = state.copyWith(
        provider: provider,
        glmModel: prefs.getString('model_glm') ?? glmDefaultModel,
        openRouterModel:
            prefs.getString('model_openrouter') ?? openRouterDefaultModel,
        glmApiKey: prefs.getString('api_key_glm') ?? '',
        openRouterApiKey: prefs.getString('api_key_openrouter') ?? '',
        messageFontSize: _clampFontSize(
          prefs.getDouble('font_message'),
          AppConfig.defaultMessageFontSize,
        ),
        codeFontSize: _clampFontSize(
          prefs.getDouble('font_code'),
          AppConfig.defaultCodeFontSize,
        ),
        language: _languageOf(prefs.getString('language')),
      );
    } catch (_) {
      // Defaults stay in place when preferences are unavailable.
    }
  }

  static double _clampFontSize(double? value, double fallback) {
    if (value == null || value.isNaN) return fallback;
    return value.clamp(
      AppConfig.minFontSize,
      AppConfig.maxFontSize,
    ).toDouble();
  }

  static AppLanguage _languageOf(String? stored) =>
      stored == 'ru' ? AppLanguage.russian : AppLanguage.english;

  /// One-time import of API keys from the removed env-file mechanism
  /// (`~/.config/unichat/env`, then the project `.env`) into preferences,
  /// so an upgrade never loses working keys. Runs at most once. The path
  /// parameters exist for tests.
  @visibleForTesting
  static Future<void> importLegacyKeysOnce(
    SharedPreferences prefs, {
    String? userEnvPath,
    String? projectEnvPath,
  }) async {
    if (prefs.getBool('legacy_keys_imported') ?? false) return;
    try {
      final legacy = <String, String>{};
      final home = Platform.environment['HOME'];
      final userPath =
          userEnvPath ?? (home == null ? null : '$home/.config/unichat/env');
      if (userPath != null) {
        _readLegacyEnvFile(File(userPath), legacy);
      }
      // Dev fallback: the project .env next to the executable / in cwd.
      _readLegacyEnvFile(File(projectEnvPath ?? '.env'), legacy);

      final glm = prefs.getString('api_key_glm');
      if ((glm == null || glm.isEmpty) &&
          (legacy['GLM_API_KEY'] ?? '').isNotEmpty) {
        await prefs.setString('api_key_glm', legacy['GLM_API_KEY']!);
      }
      final or = prefs.getString('api_key_openrouter');
      if ((or == null || or.isEmpty) &&
          (legacy['OPENROUTER_API_KEY'] ?? '').isNotEmpty) {
        await prefs.setString(
            'api_key_openrouter', legacy['OPENROUTER_API_KEY']!);
      }
      // Mark done only after a completed pass — a failure midway must leave
      // the flag unset so the next start retries the import.
      await prefs.setBool('legacy_keys_imported', true);
    } catch (_) {
      // Import is best-effort; the user can always paste keys in Settings.
    }
  }

  static void _readLegacyEnvFile(File file, Map<String, String> into) {
    // A missing legacy file is the normal case, not an error — the import
    // must keep going and read the other source.
    List<String> lines;
    try {
      lines = file.readAsLinesSync();
    } catch (_) {
      return;
    }
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final eq = line.indexOf('=');
      if (eq <= 0) continue;
      var value = line.substring(eq + 1).trim();
      if (value.length >= 2) {
        final first = value[0];
        final last = value[value.length - 1];
        if ((first == '"' && last == '"') ||
            (first == "'" && last == "'")) {
          value = value.substring(1, value.length - 1);
        }
      }
      if (value.isNotEmpty) into[line.substring(0, eq).trim()] = value;
    }
  }

  /// Background refresh for every provider on startup: the cached/fallback
  /// list is shown immediately and swapped for the fresh one when it lands.
  void _autoRefreshAll() {
    for (final provider in AppProvider.values) {
      unawaited(_refreshCatalog(provider));
    }
  }

  Future<void> _refreshCatalog(AppProvider provider) async {
    if (_refreshing.contains(provider)) return;
    _refreshing.add(provider);
    try {
      final cached = await _catalog.readCache(provider);
      if (cached != null) {
        _setCatalog(
          provider,
          ModelCatalogState(
            provider: provider,
            models: cached.models,
            source: ModelSource.cached,
            fetchedAt: cached.fetchedAt,
            loading: true,
          ),
        );
      } else {
        _setCatalog(
          provider,
          ModelCatalogState(
            provider: provider,
            models: ProviderCatalog.of(provider).fallbackModels,
            source: ModelSource.fallback,
            loading: true,
          ),
        );
      }

      final fresh =
          await _catalog.fetch(provider, apiKey: state.apiKeyOf(provider));
      await _catalog.writeCache(provider, fresh);
      _setCatalog(
        provider,
        ModelCatalogState(
          provider: provider,
          models: fresh,
          source: ModelSource.fresh,
          fetchedAt: DateTime.now(),
        ),
      );
    } catch (e) {
      // Keep whatever list is already shown, just record the failure.
      final current = state.catalogs[provider];
      _setCatalog(
        provider,
        (current ??
                ModelCatalogState(
                  provider: provider,
                  models: ProviderCatalog.of(provider).fallbackModels,
                ))
            .copyWith(loading: false, error: 'Refresh failed: $e'),
      );
    } finally {
      _refreshing.remove(provider);
    }
  }

  void _setCatalog(AppProvider provider, ModelCatalogState catalog) {
    if (!mounted) return; // background refresh outlived the provider
    state = state.copyWith(catalogs: {...state.catalogs, provider: catalog});
  }

  Future<void> setProvider(AppProvider provider) async {
    if (state.provider == provider) return;
    state = state.copyWith(provider: provider);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('active_provider', provider.name);
    } catch (_) {}

    // Refresh when the shown list is stale, missing or from the fallback.
    final catalog = state.catalogs[provider];
    final stale = catalog == null ||
        catalog.source == ModelSource.fallback ||
        catalog.fetchedAt == null ||
        DateTime.now().difference(catalog.fetchedAt!) >
            ModelCatalogService.ttl;
    if (stale) {
      unawaited(_refreshCatalog(provider));
    }
  }

  Future<void> setModel(String modelId) async {
    if (state.provider == AppProvider.glm) {
      state = state.copyWith(glmModel: modelId);
    } else {
      state = state.copyWith(openRouterModel: modelId);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        state.provider == AppProvider.glm ? 'model_glm' : 'model_openrouter',
        modelId,
      );
    } catch (_) {}
  }

  /// Manual refresh triggered from the model picker.
  Future<void> refreshModels(AppProvider provider) =>
      _refreshCatalog(provider);

  /// Stores the API key of [provider] (the Settings field edits the active
  /// provider) and refreshes its model catalog — GLM /models needs the key.
  Future<void> setApiKey(AppProvider provider, String apiKey) async {
    final trimmed = apiKey.trim();
    state = provider == AppProvider.glm
        ? state.copyWith(glmApiKey: trimmed)
        : state.copyWith(openRouterApiKey: trimmed);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        provider == AppProvider.glm ? 'api_key_glm' : 'api_key_openrouter',
        trimmed,
      );
    } catch (_) {}
    unawaited(_refreshCatalog(provider));
  }

  Future<void> setMessageFontSize(double size) async {
    state = state.copyWith(
      messageFontSize: _clampFontSize(size, state.messageFontSize),
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('font_message', state.messageFontSize);
    } catch (_) {}
  }

  Future<void> setCodeFontSize(double size) async {
    state = state.copyWith(
      codeFontSize: _clampFontSize(size, state.codeFontSize),
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('font_code', state.codeFontSize);
    } catch (_) {}
  }

  /// UI language (Settings dropdown). Everything watching [configProvider]
  /// re-renders in the new language immediately.
  Future<void> setLanguage(AppLanguage language) async {
    state = state.copyWith(language: language);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('language', language == AppLanguage.russian ? 'ru' : 'en');
    } catch (_) {}
  }
}

final modelCatalogServiceProvider = Provider<ModelCatalogService>((ref) {
  return ModelCatalogService();
});

final configProvider =
    StateNotifierProvider<ConfigNotifier, AppConfig>((ref) {
  return ConfigNotifier(ref.watch(modelCatalogServiceProvider));
});
