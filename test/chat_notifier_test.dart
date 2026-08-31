import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:unichat/config/providers.dart';
import 'package:unichat/providers/chat_provider.dart';
import 'package:unichat/providers/config_provider.dart';

import 'fakes.dart';

void main() {
  setUp(() {
    // The legacy-import flag keeps tests away from the developer's real
    // ~/.config/unichat/env during the one-time key migration.
    SharedPreferences.setMockInitialValues({
      'legacy_keys_imported': true,
    });
  });

  late Stream<String> Function() behavior;
  late ScriptedChatApi api;
  late FakeMessageStore store;
  late ProviderContainer container;

  setUp(() {
    behavior = () => Stream.fromIterable(['Hello', ' world']);
    // Indirection through the local variable so tests can reassign
    // [behavior] to change what subsequent requests return.
    api = ScriptedChatApi(() => behavior());
    store = FakeMessageStore();
    container = ProviderContainer(overrides: [
      apiServiceProvider.overrideWithValue(api),
      storageServiceProvider.overrideWithValue(store),
      modelCatalogServiceProvider.overrideWithValue(NoopCatalogService()),
    ]);
    addTearDown(container.dispose);
  });

  ChatNotifier notifier() => container.read(chatProvider.notifier);

  test('sendMessage streams and persists a full exchange', () async {
    await notifier().sendMessage('hi');
    await pumpEventQueue();

    final state = container.read(chatProvider);
    expect(state.messages, hasLength(2));
    expect(state.messages.first.isUser, isTrue);
    expect(state.messages.first.content, 'hi');
    expect(state.messages.last.content, 'Hello world');
    expect(state.messages.last.isStreaming, isFalse);
    expect(state.status, ChatStatus.idle);
    expect(state.errorMessage, isNull);

    expect(store.getMessages(), hasLength(2));
    expect(api.requests, hasLength(1));
    expect(api.requests.single.provider, AppProvider.glm);
    expect(api.requests.single.model, 'glm-5.3');
  });

  test('an empty streamed reply is not kept', () async {
    behavior = () => const Stream.empty();

    await notifier().sendMessage('hi');
    await pumpEventQueue();

    final state = container.read(chatProvider);
    expect(state.messages, hasLength(1)); // only the user message
    expect(state.status, ChatStatus.idle);
    expect(store.getMessages(), hasLength(1));
  });

  test('stream error drops the empty placeholder and sets error status',
      () async {
    behavior = () => Stream.error(Exception('boom'));

    await notifier().sendMessage('hi');
    await pumpEventQueue();

    final state = container.read(chatProvider);
    expect(state.status, ChatStatus.error);
    expect(state.errorMessage, contains('boom'));
    expect(state.messages, hasLength(1));
    expect(store.getMessages(), hasLength(1));
  });

  test('partial content is kept when the stream fails mid-way', () async {
    behavior = () async* {
      yield 'par';
      yield 'tial';
      throw Exception('boom');
    };

    await notifier().sendMessage('hi');
    await pumpEventQueue();

    final state = container.read(chatProvider);
    expect(state.status, ChatStatus.error);
    expect(state.messages, hasLength(2));
    expect(state.messages.last.content, 'partial');
    expect(state.messages.last.isStreaming, isFalse);
    expect(store.getMessages().map((m) => m.content), contains('partial'));
  });

  test('retryLastMessage replaces the previous answer exactly once',
      () async {
    await notifier().sendMessage('hi');
    await pumpEventQueue();
    expect(container.read(chatProvider).messages.last.content, 'Hello world');

    behavior = () => Stream.fromIterable(['second answer']);
    await notifier().retryLastMessage();
    await pumpEventQueue();

    final state = container.read(chatProvider);
    expect(api.requests, hasLength(2));
    expect(state.messages, hasLength(2));
    expect(state.messages.last.content, 'second answer');
    expect(store.getMessages(), hasLength(2));
  });

  test('saveEdit truncates the conversation after the edited message',
      () async {
    await notifier().sendMessage('one');
    await pumpEventQueue();
    behavior = () => Stream.fromIterable(['answer 2']);
    await notifier().sendMessage('two');
    await pumpEventQueue();
    expect(container.read(chatProvider).messages, hasLength(4));

    final editedUserId = container.read(chatProvider).messages[2].id;
    behavior = () => Stream.fromIterable(['answer 3']);

    await notifier().saveEdit(editedUserId, 'two (edited)');
    await pumpEventQueue();

    final state = container.read(chatProvider);
    expect(state.messages, hasLength(4));
    expect(state.messages[2].content, 'two (edited)');
    expect(state.messages[3].content, 'answer 3');
    expect(
      state.messages.where((m) => m.content == 'answer 2'),
      isEmpty,
    );
    expect(store.getMessages(), hasLength(4));
    expect(state.editingMessageId, isNull);
  });

  test('clearChat empties state and storage', () async {
    await notifier().sendMessage('hi');
    await pumpEventQueue();
    expect(store.getMessages(), isNotEmpty);

    await notifier().clearChat();

    final state = container.read(chatProvider);
    expect(state.messages, isEmpty);
    expect(state.errorMessage, isNull);
    expect(store.getMessages(), isEmpty);
  });
}
