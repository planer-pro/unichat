import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:unichat/providers/chat_provider.dart';
import 'package:unichat/providers/config_provider.dart';
import 'package:unichat/providers/history_provider.dart';

import 'fakes.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'legacy_keys_imported': true});
  });

  late ScriptedChatApi api;
  late FakeMessageStore messages;
  late FakeConversationStore conversations;
  late ProviderContainer container;

  setUp(() {
    api = ScriptedChatApi(() => Stream.fromIterable(['answer']));
    messages = FakeMessageStore();
    conversations = FakeConversationStore();
    container = ProviderContainer(overrides: [
      apiServiceProvider.overrideWithValue(api),
      storageServiceProvider.overrideWithValue(messages),
      conversationStoreProvider.overrideWithValue(conversations),
      modelCatalogServiceProvider.overrideWithValue(NoopCatalogService()),
    ]);
    addTearDown(container.dispose);
  });

  ChatNotifier chat() => container.read(chatProvider.notifier);
  HistoryNotifier history() => container.read(historyProvider.notifier);

  Future<void> exchange(String text) async {
    await chat().sendMessage(text);
    await pumpEventQueue();
  }

  test('newChat archives a non-empty chat and starts a fresh one', () async {
    await exchange('hello world');
    expect(chat().state.messages, hasLength(2));

    await history().newChat();

    final archived = conversations.getAll();
    expect(archived, hasLength(1));
    expect(archived.single.title, 'hello world');
    expect(archived.single.messages, hasLength(2));
    expect(chat().state.messages, isEmpty);
    expect(messages.getMessages(), isEmpty);
    expect(container.read(historyProvider).chats, hasLength(1));
  });

  test('newChat on an empty chat archives nothing', () async {
    await history().newChat();

    expect(conversations.getAll(), isEmpty);
    expect(container.read(historyProvider).chats, isEmpty);
  });

  test('long first user messages are truncated to a single-line title',
      () async {
    await exchange(
      'a very long question that certainly exceeds the forty-eight '
          'character limit used for chat titles in the history drawer',
    );
    await history().newChat();

    final title = conversations.getAll().single.title;
    expect(title.length, 49); // 48 characters + ellipsis
    expect(title, endsWith('…'));
    expect(title.contains('\n'), isFalse);
  });

  test('openConversation archives the current chat and restores the picked one',
      () async {
    await exchange('first chat');
    await history().newChat();
    final firstId = conversations.getAll().single.id;

    await exchange('second chat');
    await history().openConversation(firstId);

    // The chat that was on screen went to the archive…
    final archived = conversations.getAll();
    expect(archived, hasLength(1));
    expect(archived.single.title, 'second chat');
    // …and the picked conversation is now the open chat.
    expect(chat().state.messages, hasLength(2));
    expect(chat().state.messages.first.content, 'first chat');
    expect(messages.getMessages(), hasLength(2));
    expect(container.read(historyProvider).chats, hasLength(1));
  });

  test('deleteConversation removes only the targeted chat', () async {
    await exchange('one');
    await history().newChat();
    await exchange('two');
    await history().newChat();
    expect(container.read(historyProvider).chats, hasLength(2));

    final oldest = conversations.getAll().last; // sorted newest-first
    await history().deleteConversation(oldest.id);

    final remaining = container.read(historyProvider).chats;
    expect(remaining, hasLength(1));
    expect(remaining.single.id, isNot(oldest.id));
  });

  test('clearHistory wipes the whole archive', () async {
    await exchange('one');
    await history().newChat();
    await exchange('two');
    await history().newChat();
    expect(container.read(historyProvider).chats, hasLength(2));

    await history().clearHistory();

    expect(conversations.getAll(), isEmpty);
    expect(container.read(historyProvider).chats, isEmpty);
  });
}
