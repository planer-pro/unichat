import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:unichat/models/chat_message.dart';
import 'package:unichat/models/conversation.dart';
import 'package:unichat/providers/chat_provider.dart';
import 'package:unichat/services/chat_storage_service.dart';
import 'package:unichat/services/conversation_storage_service.dart';

class HistoryState {
  final List<Conversation> chats;

  const HistoryState({this.chats = const []});
}

/// Orchestrates the archive of past chats (the drawer) and the currently
/// open chat: "new chat" archives what is on screen, opening an archived
/// chat archives the current one first, so nothing is ever lost.
class HistoryNotifier extends StateNotifier<HistoryState> {
  final ConversationStore _store;
  final ChatNotifier _chatNotifier;
  final MessageStore _messageStore;

  HistoryNotifier({
    required ConversationStore store,
    required ChatNotifier chatNotifier,
    required MessageStore messageStore,
  })  : _store = store,
        _chatNotifier = chatNotifier,
        _messageStore = messageStore,
        super(const HistoryState()) {
    _reload();
  }

  void _reload() {
    state = HistoryState(chats: _store.getAll());
  }

  /// Archives the current chat under a title derived from its first user
  /// message. Does nothing when the current chat is empty.
  Future<void> _archiveCurrent() async {
    final messages = _chatNotifier.state.messages;
    if (messages.isEmpty) return;

    final now = DateTime.now();
    await _store.save(Conversation(
      id: 'conv-${now.microsecondsSinceEpoch}',
      title: _deriveTitle(messages),
      createdAtMillis: messages.first.timestampMillis,
      updatedAtMillis: now.millisecondsSinceEpoch,
      messages: messages,
    ));
  }

  static String _deriveTitle(List<ChatMessage> messages) {
    for (final message in messages) {
      if (!message.isUser) continue;
      final text = message.content.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (text.isEmpty) continue;
      return text.length <= 48 ? text : '${text.substring(0, 48)}…';
    }
    final date = DateTime.now();
    final stub = '$date'.split(' ').first; // yyyy-mm-dd
    return 'Chat · $stub';
  }

  /// The "+" button: put the current chat into the history drawer and start
  /// a fresh empty one.
  Future<void> newChat() async {
    await _archiveCurrent();
    await _chatNotifier.clearChat();
    _reload();
  }

  /// Loads an archived chat into the main window. The chat currently on
  /// screen is archived first (so switching around never loses anything);
  /// the opened chat is removed from the archive while it is open.
  Future<void> openConversation(String id) async {
    await _archiveCurrent();
    final conversation = await _store.remove(id);
    if (conversation == null) {
      _reload();
      return;
    }
    await _chatNotifier.clearChat();
    await _messageStore.replaceAll(conversation.messages);
    await _chatNotifier.reloadMessages();
    _reload();
  }

  Future<void> deleteConversation(String id) async {
    await _store.remove(id);
    _reload();
  }

  Future<void> clearHistory() async {
    await _store.clear();
    _reload();
  }
}

final conversationStoreProvider = Provider<ConversationStore>((ref) {
  return ConversationStorageService();
});

final historyProvider =
    StateNotifierProvider<HistoryNotifier, HistoryState>((ref) {
  return HistoryNotifier(
    store: ref.watch(conversationStoreProvider),
    chatNotifier: ref.watch(chatProvider.notifier),
    messageStore: ref.watch(storageServiceProvider),
  );
});
