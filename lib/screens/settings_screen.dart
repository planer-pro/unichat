import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:unichat/config/providers.dart';
import 'package:unichat/providers/config_provider.dart';
import 'package:unichat/screens/model_picker_screen.dart';
import 'package:unichat/services/env_service.dart';
import 'package:unichat/services/model_catalog_service.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final config = ref.watch(configProvider);
    final catalog = config.catalogs[config.provider];

    final currentModel = _findModelName(catalog, config.model);

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        elevation: 0,
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _sectionTitle(theme, 'Provider'),
          Card(
            color: theme.colorScheme.surface,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SegmentedButton<AppProvider>(
                    segments: [
                      for (final def in ProviderCatalog.all)
                        ButtonSegment(
                          value: def.id,
                          label: Text(def.label),
                        ),
                    ],
                    selected: {config.provider},
                    onSelectionChanged: (selection) => ref
                        .read(configProvider.notifier)
                        .setProvider(selection.first),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        config.isKeyConfigured
                            ? Icons.key
                            : Icons.key_off,
                        size: 18,
                        color: config.isKeyConfigured
                            ? Colors.green
                            : Colors.orange,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          config.isKeyConfigured
                              ? 'API key configured (${config.definition.envKey})'
                              : 'API key missing — set '
                                  '${config.definition.envKey} in .env or '
                                  '~/.config/unichat/env',
                          style: TextStyle(
                            fontSize: 13,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          _sectionTitle(theme, 'Model'),
          Card(
            color: theme.colorScheme.surface,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.smart_toy_outlined),
                  title: const Text('Current model'),
                  subtitle: Text(
                    currentModel,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: catalog?.loading == true
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.chevron_right),
                  onTap: () async {
                    final selected = await Navigator.push<String>(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            ModelPickerScreen(provider: config.provider),
                      ),
                    );
                    if (selected != null) {
                      await ref
                          .read(configProvider.notifier)
                          .setModel(selected);
                    }
                  },
                ),
                if (catalog != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Row(
                      children: [
                        Icon(
                          _sourceIcon(catalog.source),
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _sourceLabel(catalog),
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.refresh, size: 18),
                          tooltip: 'Refresh model list',
                          onPressed: catalog.loading
                              ? null
                              : () => ref
                                  .read(configProvider.notifier)
                                  .refreshModels(config.provider),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _sectionTitle(theme, 'About'),
          Card(
            color: theme.colorScheme.surface,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildInfoRow('Version', '2.0.0', theme),
                  const SizedBox(height: 12),
                  _buildInfoRow(
                      'Provider', config.definition.label, theme),
                  const SizedBox(height: 12),
                  _buildInfoRow('Model', config.model, theme),
                  const SizedBox(height: 12),
                  _buildInfoRow(
                    'Keys',
                    EnvService.get(config.definition.envKey).isEmpty
                        ? 'not set'
                        : 'from .env / ~/.config/unichat/env',
                    theme,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _findModelName(ModelCatalogState? catalog, String id) {
    if (catalog == null) return id;
    for (final model in catalog.models) {
      if (model.id == id) return model.name;
    }
    return id;
  }

  static IconData _sourceIcon(ModelSource source) {
    switch (source) {
      case ModelSource.fresh:
        return Icons.cloud_done_outlined;
      case ModelSource.cached:
        return Icons.offline_bolt_outlined;
      case ModelSource.fallback:
        return Icons.folder_off_outlined;
    }
  }

  static String _sourceLabel(ModelCatalogState catalog) {
    switch (catalog.source) {
      case ModelSource.fresh:
        return 'Updated just now';
      case ModelSource.cached:
        final age = catalog.fetchedAt == null
            ? null
            : DateTime.now().difference(catalog.fetchedAt!);
        if (age == null) return 'Cached list';
        final hours = age.inHours;
        return hours > 0 ? 'Cached · $hours h ago' : 'Cached · just now';
      case ModelSource.fallback:
        return 'Built-in list (offline)';
    }
  }

  Widget _sectionTitle(ThemeData theme, String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, ThemeData theme) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
          ),
        ),
        Flexible(
          child: Text(
            value,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}
