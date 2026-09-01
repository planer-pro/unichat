import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:unichat/config/providers.dart';
import 'package:unichat/l10n/app_strings.dart';
import 'package:unichat/providers/config_provider.dart';
import 'package:unichat/screens/model_picker_screen.dart';
import 'package:unichat/services/api_key_validator.dart';
import 'package:unichat/services/model_catalog_service.dart';

final apiKeyValidatorProvider = Provider<ApiKeyValidator>((ref) {
  return ApiKeyValidator();
});

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final config = ref.watch(configProvider);
    final strings = config.strings;
    final catalog = config.catalogs[config.provider];

    final currentModel = _findModelName(catalog, config.model);

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        elevation: 0,
        title: Text(
          strings.settings,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _sectionTitle(theme, strings.provider),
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
                  const SizedBox(height: 16),
                  _ApiKeyField(provider: config.provider),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          _sectionTitle(theme, strings.language),
          Card(
            color: theme.colorScheme.surface,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: DropdownButtonFormField<AppLanguage>(
                initialValue: config.language,
                decoration: InputDecoration(
                  labelText: strings.language,
                  prefixIcon: const Icon(Icons.translate_outlined, size: 20),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: const [
                  DropdownMenuItem(
                    value: AppLanguage.english,
                    child: Text('English'),
                  ),
                  DropdownMenuItem(
                    value: AppLanguage.russian,
                    child: Text('Русский'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    ref.read(configProvider.notifier).setLanguage(value);
                  }
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
          _sectionTitle(theme, strings.model),
          Card(
            color: theme.colorScheme.surface,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.smart_toy_outlined),
                  title: Text(strings.currentModel),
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
                            _sourceLabel(catalog, strings),
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.refresh, size: 18),
                          tooltip: strings.refreshModelList,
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
          _sectionTitle(theme, strings.appearance),
          Card(
            color: theme.colorScheme.surface,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: [
                  _FontSizeSlider(
                    icon: Icons.chat_bubble_outline,
                    label: strings.messageTextSize,
                    value: config.messageFontSize,
                    onChanged: (value) => ref
                        .read(configProvider.notifier)
                        .setMessageFontSize(value),
                  ),
                  const Divider(height: 1),
                  _FontSizeSlider(
                    icon: Icons.code,
                    label: strings.codeTextSize,
                    value: config.codeFontSize,
                    onChanged: (value) => ref
                        .read(configProvider.notifier)
                        .setCodeFontSize(value),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          _sectionTitle(theme, strings.about),
          Card(
            color: theme.colorScheme.surface,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildInfoRow(strings.version, '2.1.0', theme),
                  const SizedBox(height: 12),
                  _buildInfoRow(
                      strings.provider, config.definition.label, theme),
                  const SizedBox(height: 12),
                  _buildInfoRow(strings.model, config.model, theme),
                  const SizedBox(height: 12),
                  _buildInfoRow(
                    strings.apiKeyLabel,
                    config.isKeyConfigured
                        ? strings.keySetFor(config.definition.label)
                        : strings.keyNotSet,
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

  static String _sourceLabel(ModelCatalogState catalog, AppStrings strings) {
    switch (catalog.source) {
      case ModelSource.fresh:
        return strings.updatedJustNow;
      case ModelSource.cached:
        final age = catalog.fetchedAt == null
            ? null
            : DateTime.now().difference(catalog.fetchedAt!);
        if (age == null) return strings.cachedList;
        final hours = age.inHours;
        return hours > 0 ? strings.cachedHoursAgo(hours) : strings.cachedJustNow;
      case ModelSource.fallback:
        return strings.builtinListOffline;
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

/// One row of the Appearance section: icon + label + slider + current value.
class _FontSizeSlider extends StatelessWidget {
  final IconData icon;
  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  const _FontSizeSlider({
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 12),
        Expanded(
          child: Slider(
            value: value.clamp(
              AppConfig.minFontSize,
              AppConfig.maxFontSize,
            ),
            min: AppConfig.minFontSize,
            max: AppConfig.maxFontSize,
            divisions:
                (AppConfig.maxFontSize - AppConfig.minFontSize).round(),
            label: '${value.round()}',
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 28,
          child: Text(
            '${value.round()}',
            textAlign: TextAlign.end,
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

/// API-key input for one provider. The key is stored only through the
/// explicit Save/Delete buttons (Enter in the field also saves); the suffix
/// icon shows a live validation verdict: green check when the provider
/// accepts the key, red cross when it is missing/malformed/rejected,
/// spinner while checking.
class _ApiKeyField extends ConsumerStatefulWidget {
  final AppProvider provider;

  const _ApiKeyField({required this.provider});

  @override
  ConsumerState<_ApiKeyField> createState() => _ApiKeyFieldState();
}

class _ApiKeyFieldState extends ConsumerState<_ApiKeyField> {
  final TextEditingController _controller = TextEditingController();

  bool _obscured = true;
  bool _checking = false;
  ApiKeyVerdict? _verdict;
  AppProvider? _loadedProvider;
  String? _loadedKey;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Loads the stored key into the field whenever the active provider or the
  /// stored value itself changes (preferences land after the first build)
  /// and kicks off a live check so an already-configured provider shows its
  /// verdict. Unsaved edits survive: while the stored key stays the same the
  /// field is left alone. When the field already holds the new stored value
  /// the change came from our own Save — validation already runs there.
  void _syncWithProvider(String key) {
    final provider = widget.provider;
    final providerChanged = _loadedProvider != provider;
    if (!providerChanged && _loadedKey == key) return;
    _loadedProvider = provider;
    _loadedKey = key;
    if (!providerChanged && _controller.text == key) return;
    _controller.text = key;
    _verdict = null;
    _checking = key.trim().isNotEmpty;
    if (_checking) _validate();
  }

  Future<void> _submit() async {
    final value = _controller.text;
    // Saving an empty field must not silently delete the stored key — that
    // is what the Delete button is for.
    if (value.trim().isEmpty) {
      await _validate();
      return;
    }
    await ref.read(configProvider.notifier).setApiKey(widget.provider, value);
    await _validate();
    if (mounted) {
      final label = ProviderCatalog.of(widget.provider).label;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text(ref.read(configProvider).strings.keySaved(label)),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  /// Wipes the stored key for this provider and clears the field.
  Future<void> _delete() async {
    await ref.read(configProvider.notifier).setApiKey(widget.provider, '');
    if (!mounted) return;
    setState(() {
      _controller.clear();
      _checking = false;
      _verdict = ApiKeyVerdict.missing;
    });
    final label = ProviderCatalog.of(widget.provider).label;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ref.read(configProvider).strings.keyDeleted(label)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _validate() async {
    final value = _controller.text;
    if (value.trim().isEmpty) {
      setState(() {
        _checking = false;
        _verdict = ApiKeyVerdict.missing;
      });
      return;
    }

    setState(() {
      _checking = true;
      _verdict = null;
    });
    final verdict = await ref
        .read(apiKeyValidatorProvider)
        .validate(widget.provider, value);
    if (!mounted || _controller.text != value) return;
    setState(() {
      _checking = false;
      _verdict = verdict;
    });
  }

  (IconData, Color, String) _statusVisual(String label, AppStrings strings) {
    final theme = Theme.of(context);
    if (_checking) {
      return (Icons.more_horiz, theme.colorScheme.onSurfaceVariant,
          strings.checkingKey);
    }
    final verdict = _verdict;
    if (verdict == ApiKeyVerdict.valid) {
      return (Icons.check_circle, Colors.green, strings.keyWorks);
    }
    if (verdict == ApiKeyVerdict.invalid) {
      return (Icons.cancel, Colors.red, strings.keyRejected(label));
    }
    if (verdict == ApiKeyVerdict.invalidFormat) {
      return (Icons.cancel, Colors.red, strings.keyBadFormat(label));
    }
    if (verdict == ApiKeyVerdict.networkError) {
      return (Icons.wifi_off, theme.colorScheme.onSurfaceVariant,
          strings.keyNetworkError(label));
    }
    // No verdict yet and not checking: verdict depends on whether a key is set.
    if (_controller.text.trim().isEmpty) {
      return (Icons.cancel, Colors.red, strings.keyNotSetFor(label));
    }
    return (Icons.help_outline, theme.colorScheme.onSurfaceVariant, '');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final config = ref.watch(configProvider);
    final strings = config.strings;
    _syncWithProvider(config.apiKeyOf(widget.provider));

    final label = ProviderCatalog.of(widget.provider).label;
    final (icon, color, caption) = _statusVisual(label, strings);
    final storedKey = config.apiKeyOf(widget.provider);
    final canSave = _controller.text.trim().isNotEmpty && !_checking;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          controller: _controller,
          obscureText: _obscured,
          autofillHints: const [],
          decoration: InputDecoration(
            labelText: strings.providerKeyField(label),
            hintText: strings.keyFieldHint,
            prefixIcon: const Icon(Icons.key_outlined, size: 20),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_checking)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Icon(icon, size: 20, color: color),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    _obscured ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                    size: 20,
                  ),
                  tooltip: _obscured ? strings.showKey : strings.hideKey,
                  onPressed: () => setState(() => _obscured = !_obscured),
                ),
              ],
            ),
            border: const OutlineInputBorder(),
            isDense: true,
          ),
          style: const TextStyle(fontSize: 14),
          onChanged: (_) {
            // Typing invalidates the previous verdict and re-enables Save.
            // The key itself is stored only through the Save/Delete buttons.
            setState(() {
              _verdict = null;
              _checking = false;
            });
          },
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                caption,
                style: TextStyle(
                  fontSize: 12,
                  color: color.withValues(alpha: 0.9),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            FilledButton.tonalIcon(
              onPressed: canSave ? _submit : null,
              icon: const Icon(Icons.save_outlined, size: 18),
              label: Text(strings.saveKey),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: storedKey.isEmpty ? null : _delete,
              style: OutlinedButton.styleFrom(
                foregroundColor: theme.colorScheme.error,
              ),
              icon: const Icon(Icons.delete_outline, size: 18),
              label: Text(strings.deleteKey),
            ),
          ],
        ),
      ],
    );
  }
}
