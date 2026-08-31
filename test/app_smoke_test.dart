import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:unichat/app.dart';
import 'package:unichat/providers/chat_provider.dart';
import 'package:unichat/providers/config_provider.dart';
import 'package:unichat/providers/history_provider.dart';

import 'fakes.dart';

void main() {
  testWidgets('renders the UniChat home screen', (tester) async {
    SharedPreferences.setMockInitialValues({'legacy_keys_imported': true});
    await tester.pumpWidget(ProviderScope(
      overrides: [
        storageServiceProvider.overrideWithValue(FakeMessageStore()),
        conversationStoreProvider.overrideWithValue(FakeConversationStore()),
        modelCatalogServiceProvider.overrideWithValue(NoopCatalogService()),
      ],
      child: const App(),
    ));
    await tester.pumpAndSettle();

    expect(find.text('UniChat'), findsOneWidget);
    expect(find.text('GLM (BigModel) · glm-5.3'), findsOneWidget);
    expect(find.text('Start a conversation'), findsOneWidget);
    expect(find.byIcon(Icons.send_rounded), findsOneWidget);
  });

  testWidgets('sending a message streams the reply into the chat state',
      (tester) async {
    SharedPreferences.setMockInitialValues({'legacy_keys_imported': true});
    final store = FakeMessageStore();
    final api = ScriptedChatApi(() => Stream.fromIterable(['Hello', ' world']));
    final container = ProviderContainer(overrides: [
      apiServiceProvider.overrideWithValue(api),
      storageServiceProvider.overrideWithValue(store),
      conversationStoreProvider.overrideWithValue(FakeConversationStore()),
      modelCatalogServiceProvider.overrideWithValue(NoopCatalogService()),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const App(),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'hi');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    final state = container.read(chatProvider);
    expect(state.messages, hasLength(2));
    expect(state.messages.first.content, 'hi');
    expect(state.messages.last.content, 'Hello world');
    expect(state.status, ChatStatus.idle);
    expect(store.getMessages(), hasLength(2));
  });
}
