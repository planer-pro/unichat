import 'package:hive/hive.dart';

import 'package:unichat/models/chat_attachment.dart';

part 'chat_message.g.dart';

@HiveType(typeId: 0)
class ChatMessage {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String content;

  @HiveField(2)
  final bool isUser;

  @HiveField(3)
  final int timestampMillis;

  @HiveField(4)
  final bool isStreaming;

  @HiveField(5)
  final bool isEditable;

  @HiveField(6)
  final List<String>? codeBlocks;

  /// Files attached to this message (append-only field 7 — older records
  /// simply read back as null).
  @HiveField(7)
  final List<ChatAttachment>? attachments;

  ChatMessage({
    required this.id,
    required this.content,
    required this.isUser,
    DateTime? timestamp,
    int? timestampMillis,
    this.isStreaming = false,
    this.isEditable = false,
    this.codeBlocks,
    this.attachments,
  })  : timestampMillis = timestampMillis ??
            timestamp?.millisecondsSinceEpoch ??
            DateTime.now().millisecondsSinceEpoch;

  DateTime get timestamp => DateTime.fromMillisecondsSinceEpoch(timestampMillis);

  ChatMessage copyWith({
    String? id,
    String? content,
    bool? isUser,
    bool? isStreaming,
    bool? isEditable,
    List<String>? codeBlocks,
    List<ChatAttachment>? attachments,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      content: content ?? this.content,
      isUser: isUser ?? this.isUser,
      // Preserve the original timestamp across streaming updates.
      timestampMillis: timestampMillis,
      isStreaming: isStreaming ?? this.isStreaming,
      isEditable: isEditable ?? this.isEditable,
      codeBlocks: codeBlocks ?? this.codeBlocks,
      attachments: attachments ?? this.attachments,
    );
  }

  factory ChatMessage.createUser({
    required String id,
    required String content,
    List<ChatAttachment>? attachments,
  }) {
    return ChatMessage(
      id: id,
      content: content,
      isUser: true,
      isEditable: true,
      attachments: attachments,
    );
  }

  factory ChatMessage.createAssistant({
    required String id,
    required String content,
    bool isStreaming = false,
  }) {
    return ChatMessage(
      id: id,
      content: content,
      isUser: false,
      isStreaming: isStreaming,
    );
  }

  factory ChatMessage.toStreaming({
    required String id,
    required String content,
  }) {
    return ChatMessage(
      id: id,
      content: content,
      isUser: false,
      isStreaming: true,
    );
  }
}
