import 'package:hive/hive.dart';

import 'package:unichat/models/chat_message.dart';

part 'conversation.g.dart';

/// An archived chat: a snapshot of a conversation moved out of the current
/// chat (see `chat_history` box semantics) via the "New chat" button.
@HiveType(typeId: 1)
class Conversation {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String title;

  @HiveField(2)
  final int createdAtMillis;

  @HiveField(3)
  final int updatedAtMillis;

  @HiveField(4)
  final List<ChatMessage> messages;

  Conversation({
    required this.id,
    required this.title,
    required this.messages,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? createdAtMillis,
    int? updatedAtMillis,
  })  : createdAtMillis = createdAtMillis ??
            createdAt?.millisecondsSinceEpoch ??
            DateTime.now().millisecondsSinceEpoch,
        updatedAtMillis = updatedAtMillis ??
            updatedAt?.millisecondsSinceEpoch ??
            DateTime.now().millisecondsSinceEpoch;

  DateTime get updatedAt => DateTime.fromMillisecondsSinceEpoch(updatedAtMillis);
}
