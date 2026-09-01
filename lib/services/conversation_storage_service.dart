import 'package:hive_flutter/hive_flutter.dart';

import 'package:unichat/models/chat_attachment.dart';
import 'package:unichat/models/conversation.dart';
import 'package:unichat/services/hive_recovery.dart';

/// Storage abstraction for archived chats so tests can substitute an
/// in-memory implementation.
abstract class ConversationStore {
  List<Conversation> getAll();

  Future<void> save(Conversation conversation);

  Future<Conversation?> remove(String id);

  Future<void> clear();
}

/// Hive-backed archive of past chats (box `conversations`). The currently
/// open chat lives in the `chat_history` box instead — see
/// [ChatStorageService].
class ConversationStorageService implements ConversationStore {
  static const String _boxName = 'conversations';

  static ConversationStorageService? _instance;

  /// Opens the conversations box. Must run once at startup, after
  /// [ChatStorageService.init] (which initializes Hive itself).
  static Future<ConversationStorageService> init() async {
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(ConversationAdapter());
    }
    if (!Hive.isAdapterRegistered(2)) {
      Hive.registerAdapter(ChatAttachmentAdapter());
    }
    await openBoxRecoverably<Conversation>(_boxName);
    return _instance ??= ConversationStorageService();
  }

  Box<Conversation> get _box => Hive.box<Conversation>(_boxName);

  @override
  List<Conversation> getAll() {
    final conversations = _box.values.toList();
    conversations.sort((a, b) => b.updatedAtMillis.compareTo(a.updatedAtMillis));
    return conversations;
  }

  @override
  Future<void> save(Conversation conversation) async {
    await _box.put(conversation.id, conversation);
  }

  @override
  Future<Conversation?> remove(String id) async {
    final conversation = _box.get(id);
    await _box.delete(id);
    return conversation;
  }

  @override
  Future<void> clear() async {
    await _box.clear();
  }
}
