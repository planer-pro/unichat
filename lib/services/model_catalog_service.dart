import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:unichat/config/providers.dart';

/// Where the models shown to the user came from.
enum ModelSource { fresh, cached, fallback }

class ModelCatalogState {
  final AppProvider provider;
  final List<ModelInfo> models;
  final ModelSource source;
  final DateTime? fetchedAt;
  final bool loading;
  final String? error;

  const ModelCatalogState({
    required this.provider,
    required this.models,
    this.source = ModelSource.fallback,
    this.fetchedAt,
    this.loading = false,
    this.error,
  });

  ModelCatalogState copyWith({
    List<ModelInfo>? models,
    ModelSource? source,
    DateTime? fetchedAt,
    bool? loading,
    String? error,
  }) {
    return ModelCatalogState(
      provider: provider,
      models: models ?? this.models,
      source: source ?? this.source,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      loading: loading ?? this.loading,
      error: error,
    );
  }
}

class CachedModels {
  final List<ModelInfo> models;
  final DateTime fetchedAt;

  const CachedModels({required this.models, required this.fetchedAt});
}

/// Fetches the list of available models from a provider API and keeps a
/// SharedPreferences cache (with a TTL) plus the static fallback list from
/// [ProviderDefinition].
class ModelCatalogService {
  static const Duration ttl = Duration(hours: 24);

  final Dio _dio;

  ModelCatalogService({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
            ));

  static String _cacheKey(AppProvider provider) =>
      'model_cache_${provider.name}';

  /// Fetches the model list over the network. Throws on any failure.
  /// [apiKey] is required for providers whose /models endpoint is not public.
  Future<List<ModelInfo>> fetch(AppProvider provider, {String? apiKey}) async {
    final def = ProviderCatalog.of(provider);
    final headers = <String, String>{};
    if (def.modelsRequireAuth) {
      if (apiKey == null || apiKey.isEmpty) {
        throw Exception('API key for ${def.label} is not set');
      }
      headers['Authorization'] = 'Bearer $apiKey';
    }

    final response = await _dio.get<dynamic>(
      def.modelsUrl,
      options: Options(headers: headers, responseType: ResponseType.json),
    );
    final data = response.data;
    final decoded = data is String ? jsonDecode(data) : data;
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Unexpected model list response');
    }
    final entries = decoded['data'];
    if (entries is! List) {
      throw Exception('Unexpected model list response');
    }

    final models = <ModelInfo>[];
    for (final entry in entries) {
      if (entry is! Map<String, dynamic>) continue;
      final model = _parseModel(provider, entry);
      if (model != null) models.add(model);
    }
    if (models.isEmpty) {
      throw Exception('Provider returned an empty model list');
    }

    models.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return models;
  }

  ModelInfo? _parseModel(AppProvider provider, Map<String, dynamic> entry) {
    final id = entry['id'];
    if (id is! String || id.isEmpty) return null;

    if (provider == AppProvider.openrouter) {
      // Keep text-only chat models: drop vision/audio/image/modality variants
      // and anything the provider has deprecated.
      final architecture = entry['architecture'];
      if (architecture is Map<String, dynamic>) {
        final modality = architecture['modality'];
        if (modality is! String || modality != 'text->text') return null;
      }
      if (entry['deprecated'] == true) return null;

      final name = entry['name'];
      final contextLength = entry['context_length'];
      return ModelInfo(
        id: id,
        name: name is String && name.isNotEmpty ? name : id,
        contextLength:
            contextLength is int && contextLength > 0 ? contextLength : null,
      );
    }

    // GLM returns only {id, object, created, owned_by} — synthesize a name.
    return ModelInfo(
      id: id,
      name: _glmDisplayName(id),
      contextLength: null,
    );
  }

  static String _glmDisplayName(String id) {
    final parts = id.split('-');
    final buffer = StringBuffer();
    for (final part in parts) {
      if (part.isEmpty) continue;
      if (buffer.isNotEmpty) buffer.write(' ');
      buffer.write(part.toUpperCase());
    }
    return buffer.toString();
  }

  /// Reads the cached list; returns null when nothing usable is cached.
  Future<CachedModels?> readCache(AppProvider provider) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey(provider));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final fetchedAt = decoded['fetchedAt'];
      final entries = decoded['models'];
      if (fetchedAt is! int || entries is! List) return null;

      final models = <ModelInfo>[];
      for (final entry in entries) {
        if (entry is! Map<String, dynamic>) continue;
        final id = entry['id'];
        final name = entry['name'];
        if (id is! String || id.isEmpty) continue;
        final contextLength = entry['contextLength'];
        models.add(ModelInfo(
          id: id,
          name: name is String && name.isNotEmpty ? name : id,
          contextLength:
              contextLength is int && contextLength > 0 ? contextLength : null,
        ));
      }
      if (models.isEmpty) return null;
      return CachedModels(
        models: models,
        fetchedAt: DateTime.fromMillisecondsSinceEpoch(fetchedAt),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> writeCache(AppProvider provider, List<ModelInfo> models) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = jsonEncode({
        'fetchedAt': DateTime.now().millisecondsSinceEpoch,
        'models': [
          for (final m in models)
            {'id': m.id, 'name': m.name, 'contextLength': m.contextLength},
        ],
      });
      await prefs.setString(_cacheKey(provider), payload);
    } catch (_) {
      // Cache write failures are non-fatal.
    }
  }
}
