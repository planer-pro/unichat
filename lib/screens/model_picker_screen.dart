import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:unichat/config/providers.dart';
import 'package:unichat/providers/config_provider.dart';
import 'package:unichat/services/model_catalog_service.dart';

/// Full-screen searchable model picker for one provider.
class ModelPickerScreen extends ConsumerStatefulWidget {
  final AppProvider provider;

  const ModelPickerScreen({super.key, required this.provider});

  @override
  ConsumerState<ModelPickerScreen> createState() => _ModelPickerScreenState();
}

class _ModelPickerScreenState extends ConsumerState<ModelPickerScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final config = ref.watch(configProvider);
    final catalog = config.catalogs[widget.provider];
    final models = catalog?.models ?? const <ModelInfo>[];
    final currentModel =
        widget.provider == AppProvider.glm ? config.glmModel : config.openRouterModel;

    final filtered = _query.isEmpty
        ? models
        : [
            for (final m in models)
              if (m.id.toLowerCase().contains(_query) ||
                  m.name.toLowerCase().contains(_query))
                m,
          ];

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        elevation: 0,
        title: Text(
          'Select model · ${ProviderCatalog.of(widget.provider).label}',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        actions: [
          if (catalog?.loading == true)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh list',
              onPressed: () => ref
                  .read(configProvider.notifier)
                  .refreshModels(widget.provider),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              onChanged: (value) => setState(() => _query = value.toLowerCase()),
              decoration: InputDecoration(
                hintText: 'Search ${models.length} models...',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                filled: true,
                fillColor: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.3),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        ),
      ),
      body: catalog == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _SourceBanner(catalog: catalog),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Text(
                            'No models match "$_query"',
                            style: TextStyle(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      : ListView.builder(
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final model = filtered[index];
                            final selected = model.id == currentModel;
                            return ListTile(
                              dense: true,
                              leading: Icon(
                                selected
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_off,
                                color: selected
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                              title: Text(
                                model.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                model.contextLength != null
                                    ? '${model.id} · ${(model.contextLength! / 1000).round()}k context'
                                    : model.id,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              onTap: () => Navigator.pop(context, model.id),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}

class _SourceBanner extends StatelessWidget {
  final ModelCatalogState catalog;

  const _SourceBanner({required this.catalog});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (catalog.error != null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        color: theme.colorScheme.errorContainer,
        child: Text(
          catalog.error!,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            color: theme.colorScheme.onErrorContainer,
          ),
        ),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Text(
        switch (catalog.source) {
          ModelSource.fresh => 'Live list from the provider',
          ModelSource.cached => 'Cached list (offline)',
          ModelSource.fallback => 'Built-in fallback list (offline)',
        },
        style: TextStyle(
          fontSize: 12,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
