import 'package:hive_flutter/hive_flutter.dart';

import 'package:unichat/models/chat_message.dart';
import 'package:unichat/services/hive_recovery.dart';

/// Storage abstraction so tests can substitute an in-memory implementation.
abstract class MessageStore {
  List<ChatMessage> getMessages();
  Future<void> saveMessage(ChatMessage message);
  Future<void> replaceAll(List<ChatMessage> messages);
  Future<void> clearMessages();
}

/// Hive-backed chat history. The box survives restarts — history is only
/// cleared on an explicit user action.
class ChatStorageService implements MessageStore {
  static const String _chatBoxName = 'chat_history';

  static ChatStorageService? _instance;

  /// Initializes Hive and opens the history box. Must run once at startup.
  static Future<ChatStorageService> init() async {
    await Hive.initFlutter();
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(ChatMessageAdapter());
    }
    await openBoxRecoverably<ChatMessage>(_chatBoxName);
    return _instance ??= ChatStorageService();
  }

  Box<ChatMessage> get _box => Hive.box<ChatMessage>(_chatBoxName);

  @override
  List<ChatMessage> getMessages() {
    final messages = _box.values.toList();
    messages.sort((a, b) => a.timestampMillis.compareTo(b.timestampMillis));
    return messages;
  }

  @override
  Future<void> saveMessage(ChatMessage message) async {
    await _box.put(message.id, message);
  }

  @override
  Future<void> replaceAll(List<ChatMessage> messages) async {
    await _box.clear();
    await _box.putAll({for (final m in messages) m.id: m});
  }

  @override
  Future<void> clearMessages() async {
    await _box.clear();
  }
}
