import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:unichat/config/providers.dart';
import 'package:unichat/services/env_service.dart';
import 'package:unichat/services/model_catalog_service.dart';

/// Live application configuration: active provider, per-provider model
/// selection and the (auto-refreshed) model catalogs.
class AppConfig {
  final AppProvider provider;
  final String glmModel;
  final String openRouterModel;
  final Map<AppProvider, ModelCatalogState> catalogs;

  const AppConfig({
    this.provider = AppProvider.glm,
    this.glmModel = glmDefaultModel,
    this.openRouterModel = openRouterDefaultModel,
    this.catalogs = const {},
  });

  String get model => provider == AppProvider.glm ? glmModel : openRouterModel;

  ProviderDefinition get definition => ProviderCatalog.of(provider);

  bool get isKeyConfigured => EnvService.get(definition.envKey).isNotEmpty;

  AppConfig copyWith({
    AppProvider? provider,
    String? glmModel,
    String? openRouterModel,
    Map<AppProvider, ModelCatalogState>? catalogs,
  }) {
    return AppConfig(
      provider: provider ?? this.provider,
      glmModel: glmModel ?? this.glmModel,
      openRouterModel: openRouterModel ?? this.openRouterModel,
      catalogs: catalogs ?? this.catalogs,
    );
  }
}

class ConfigNotifier extends StateNotifier<AppConfig> {
  final ModelCatalogService _catalog;
  final Set<AppProvider> _refreshing = {};

  ConfigNotifier(this._catalog) : super(const AppConfig()) {
    _loadPrefs();
    _autoRefreshAll();
  }

  Future<void> _loadPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final providerName = prefs.getString('active_provider');
      AppProvider provider = AppProvider.glm;
      for (final candidate in AppProvider.values) {
        if (candidate.name == providerName) provider = candidate;
      }
      state = state.copyWith(
        provider: provider,
        glmModel: prefs.getString('model_glm') ?? glmDefaultModel,
        openRouterModel:
            prefs.getString('model_openrouter') ?? openRouterDefaultModel,
      );
    } catch (_) {
      // Defaults stay in place when preferences are unavailable.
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

      final fresh = await _catalog.fetch(provider);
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
}

final modelCatalogServiceProvider = Provider<ModelCatalogService>((ref) {
  return ModelCatalogService();
});

final configProvider =
    StateNotifierProvider<ConfigNotifier, AppConfig>((ref) {
  return ConfigNotifier(ref.watch(modelCatalogServiceProvider));
});
