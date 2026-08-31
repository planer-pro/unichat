import 'dart:async';

import 'package:unichat/config/providers.dart';
import 'package:unichat/models/chat_message.dart';
import 'package:unichat/models/conversation.dart';
import 'package:unichat/services/chat_api_service.dart';
import 'package:unichat/services/chat_storage_service.dart';
import 'package:unichat/services/conversation_storage_service.dart';
import 'package:unichat/services/model_catalog_service.dart';

/// In-memory [MessageStore] recording everything the notifier persists.
class FakeMessageStore implements MessageStore {
  final List<ChatMessage> _messages = [];

  @override
  List<ChatMessage> getMessages() => List.of(_messages);

  @override
  Future<void> saveMessage(ChatMessage message) async {
    _messages.removeWhere((m) => m.id == message.id);
    _messages.add(message);
  }

  @override
  Future<void> replaceAll(List<ChatMessage> messages) async {
    _messages
      ..clear()
      ..addAll(messages);
  }

  @override
  Future<void> clearMessages() async {
    _messages.clear();
  }
}

/// In-memory [ConversationStore]; `getAll` sorts by update time, newest
/// first, exactly like the Hive implementation.
class FakeConversationStore implements ConversationStore {
  final Map<String, Conversation> _conversations = {};

  @override
  List<Conversation> getAll() {
    final list = _conversations.values.toList()
      ..sort((a, b) => b.updatedAtMillis.compareTo(a.updatedAtMillis));
    return list;
  }

  @override
  Future<void> save(Conversation conversation) async {
    _conversations[conversation.id] = conversation;
  }

  @override
  Future<Conversation?> remove(String id) async => _conversations.remove(id);

  @override
  Future<void> clear() async {
    _conversations.clear();
  }
}

/// Catalog service that never touches the network or SharedPreferences;
/// records which providers were fetched (and with which key).
class NoopCatalogService extends ModelCatalogService {
  final List<({AppProvider provider, String? apiKey})> fetches = [];

  @override
  Future<List<ModelInfo>> fetch(AppProvider provider, {String? apiKey}) async {
    fetches.add((provider: provider, apiKey: apiKey));
    return ProviderCatalog.of(provider).fallbackModels;
  }

  @override
  Future<CachedModels?> readCache(AppProvider provider) async => null;

  @override
  Future<void> writeCache(AppProvider provider, List<ModelInfo> models) async {}
}

/// [ChatApiService] stand-in that records every request and replays scripted
/// streams without any network access.
class ScriptedChatApi extends ChatApiService {
  ScriptedChatApi(this.behavior);

  Stream<String> Function() behavior;

  final requests =
      <({AppProvider provider, String model, String apiKey, List<ChatMessage> messages})>[];

  @override
  Stream<String> sendMessageStream({
    required AppProvider provider,
    required String model,
    required String apiKey,
    required List<ChatMessage> messages,
  }) {
    requests.add((
      provider: provider,
      model: model,
      apiKey: apiKey,
      messages: List.of(messages),
    ));
    return behavior();
  }
}
