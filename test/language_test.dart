import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:unichat/l10n/app_strings.dart';
import 'package:unichat/providers/config_provider.dart';
import 'package:unichat/screens/settings_screen.dart';

import 'fakes.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'legacy_keys_imported': true});
  });

  group('AppStrings', () {
    test('switches every key surface between the languages', () {
      const en = AppStrings(AppLanguage.english);
      const ru = AppStrings(AppLanguage.russian);

      expect(en.settings, 'Settings');
      expect(ru.settings, 'Настройки');
      expect(en.chatHistory, 'Chat history');
      expect(ru.chatHistory, 'История чатов');
      expect(en.savedChats(1), '1 saved chat');
      expect(en.savedChats(3), '3 saved chats');
      expect(ru.savedChats(1), '1 сохранённый чат');
      expect(ru.savedChats(3), '3 сохранённых чата');
      expect(ru.savedChats(5), '5 сохранённых чатов');
      expect(ru.savedChats(11), '11 сохранённых чатов');
      expect(ru.savedChats(21), '21 сохранённый чат');
    });

    test('formats dates in the locale order', () {
      const en = AppStrings(AppLanguage.english);
      const ru = AppStrings(AppLanguage.russian);
      final date = DateTime(2026, 9, 1, 9, 5);
      expect(en.chatDate(date), 'Sep 1, 09:05');
      expect(ru.chatDate(date), '1 сен, 09:05');
    });
  });

  group('ConfigNotifier', () {
    test('setLanguage persists and switches the strings', () async {
      final container = ProviderContainer(
        overrides: [
          modelCatalogServiceProvider.overrideWithValue(NoopCatalogService()),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(configProvider.notifier);
      await pumpEventQueue();

      expect(container.read(configProvider).strings.settings, 'Settings');

      await notifier.setLanguage(AppLanguage.russian);
      expect(
        container.read(configProvider).strings.settings,
        'Настройки',
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('language'), 'ru');

      await notifier.setLanguage(AppLanguage.english);
      expect(prefs.getString('language'), 'en');
    });

    test('the stored language is restored at startup', () async {
      SharedPreferences.setMockInitialValues({
        'legacy_keys_imported': true,
        'language': 'ru',
      });
      final container = ProviderContainer(
        overrides: [
          modelCatalogServiceProvider.overrideWithValue(NoopCatalogService()),
        ],
      );
      addTearDown(container.dispose);
      container.read(configProvider.notifier);
      await pumpEventQueue();

      expect(container.read(configProvider).language, AppLanguage.russian);
    });
  });

  testWidgets('the Settings dropdown switches the UI language', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          modelCatalogServiceProvider.overrideWithValue(NoopCatalogService()),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Provider'), findsOneWidget);

    await tester.tap(find.text('English').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Русский').last);
    await tester.pumpAndSettle();

    expect(find.text('Настройки'), findsOneWidget);
    expect(find.text('Провайдер'), findsOneWidget);
    expect(find.text('Settings'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('language'), 'ru');
  });
}
