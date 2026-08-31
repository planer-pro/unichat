import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:unichat/models/chat_attachment.dart';
import 'package:unichat/models/chat_message.dart';
import 'package:unichat/providers/config_provider.dart';
import 'package:unichat/services/chat_api_service.dart';
import 'package:unichat/services/chat_storage_service.dart';

enum ChatStatus { idle, sending, error }

class ChatState {
  final List<ChatMessage> messages;
  final ChatStatus status;
  final String? errorMessage;
  final String? editingMessageId;

  const ChatState({
    this.messages = const [],
    this.status = ChatStatus.idle,
    this.errorMessage,
    this.editingMessageId,
  });

  /// Sentinel letting callers explicitly clear the nullable fields
  /// (`copyWith(errorMessage: null)` would otherwise be a no-op).
  static const Object _unset = Object();

  ChatState copyWith({
    List<ChatMessage>? messages,
    ChatStatus? status,
    Object? errorMessage = _unset,
    Object? editingMessageId = _unset,
  }) {
    return ChatState(
      messages: messages ?? this.messages,
      status: status ?? this.status,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      editingMessageId: identical(editingMessageId, _unset)
          ? this.editingMessageId
          : editingMessageId as String?,
    );
  }
}

class ChatNotifier extends StateNotifier<ChatState> {
  final Ref _ref;
  final ChatApiService _apiService;
  final MessageStore _storage;

  String? _currentStreamingMessageId;
  final StringBuffer _streamBuffer = StringBuffer();
  StreamSubscription<String>? _streamSubscription;

  int _seq = 0;

  ChatNotifier({
    required Ref ref,
    required ChatApiService apiService,
    required MessageStore storage,
  })  : _ref = ref,
        _apiService = apiService,
        _storage = storage,
        super(const ChatState()) {
    _loadMessages();
  }

  /// Collision-free id even for messages created within the same millisecond.
  String _newId(String role) =>
      '${DateTime.now().microsecondsSinceEpoch}-${_seq++}-$role';

  Future<void> _loadMessages() async {
    try {
      final messages = _storage.getMessages();
      state = state.copyWith(messages: messages);
    } catch (e) {
      state = state.copyWith(
        status: ChatStatus.error,
        errorMessage: 'Failed to load messages: $e',
      );
    }
  }

  /// Public wrapper used by the history drawer after the message store was
  /// replaced behind the notifier's back (opening an archived conversation).
  Future<void> reloadMessages() => _loadMessages();

  /// Sends a user message and requests the assistant reply (streaming).
  /// [attachments] carries files picked next to the input field; a message
  /// may consist of attachments alone (e.g. just an image).
  Future<void> sendMessage(
    String content, {
    List<ChatAttachment>? attachments,
  }) async {
    final text = content.trim();
    final hasAttachments = attachments != null && attachments.isNotEmpty;
    if ((text.isEmpty && !hasAttachments) ||
        state.status == ChatStatus.sending) {
      return;
    }

    final userMessage = ChatMessage.createUser(
      id: _newId('user'),
      content: text,
      attachments: hasAttachments
          ? List<ChatAttachment>.unmodifiable(attachments)
          : null,
    );
    state = state.copyWith(
      messages: [...state.messages, userMessage],
      status: ChatStatus.sending,
      errorMessage: null,
    );
    await _storage.saveMessage(userMessage);

    await _requestAssistantReply();
  }

  /// Appends a streaming placeholder and subscribes to the API stream.
  /// Used by [sendMessage], [retryLastMessage] and [saveEdit], which are all
  /// responsible for having exactly one trailing user message before calling.
  Future<void> _requestAssistantReply() async {
    final id = _newId('assistant');
    _currentStreamingMessageId = id;
    _streamBuffer.clear();

    state = state.copyWith(
      messages: [
        ...state.messages,
        ChatMessage.toStreaming(id: id, content: ''),
      ],
    );

    final config = _ref.read(configProvider);
    final apiKey = config.apiKey;

    _streamSubscription?.cancel();
    _streamSubscription = _apiService
        .sendMessageStream(
      provider: config.provider,
      model: config.model,
      apiKey: apiKey,
      messages: state.messages,
    )
        .listen(
      (chunk) {
        _streamBuffer.write(chunk);
        final updated = [
          for (final msg in state.messages)
            if (msg.id == _currentStreamingMessageId)
              msg.copyWith(content: _streamBuffer.toString())
            else
              msg,
        ];
        state = state.copyWith(messages: updated);
      },
      onDone: () => _finalizeStream(),
      onError: (Object error) => _handleStreamError(error),
      cancelOnError: true,
    );
  }

  void _finalizeStream() {
    final id = _currentStreamingMessageId;
    if (id == null) return;

    final finalMessage = ChatMessage.createAssistant(
      id: id,
      content: _streamBuffer.toString(),
    );

    // An assistant bubble with no content at all is not worth keeping.
    final hasContent = finalMessage.content.trim().isNotEmpty;
    final updated = hasContent
        ? [
            for (final msg in state.messages)
              if (msg.id == id) finalMessage else msg,
          ]
        : [for (final msg in state.messages) if (msg.id != id) msg];

    state = state.copyWith(messages: updated, status: ChatStatus.idle);
    if (hasContent) {
      unawaited(_storage.saveMessage(finalMessage));
    } else {
      unawaited(_storage.replaceAll(updated));
    }

    _currentStreamingMessageId = null;
    _streamBuffer.clear();
  }

  Future<void> _handleStreamError(Object error) async {
    final id = _currentStreamingMessageId;
    _currentStreamingMessageId = null;
    final partial = _streamBuffer.toString();
    _streamBuffer.clear();

    var messages = state.messages;
    if (id != null) {
      if (partial.trim().isNotEmpty) {
        // Keep whatever streamed before the failure.
        final partialMessage = ChatMessage.createAssistant(id: id, content: partial);
        messages = [
          for (final msg in state.messages)
            if (msg.id == id) partialMessage else msg,
        ];
        await _storage.saveMessage(partialMessage);
      } else {
        messages = [for (final msg in state.messages) if (msg.id != id) msg];
        await _storage.replaceAll(messages);
      }
    }

    state = state.copyWith(
      messages: messages,
      status: ChatStatus.error,
      errorMessage: error.toString(),
    );
  }

  Future<void> copyMessage(String messageId) async {
    try {
      final message = state.messages.firstWhere((msg) => msg.id == messageId);
      if (message.content.isNotEmpty) {
        await Clipboard.setData(ClipboardData(text: message.content));
      }
    } catch (_) {
      // Message not found, ignore.
    }
  }

  Future<void> saveEdit(String messageId, String newContent) async {
    final text = newContent.trim();
    if (text.isEmpty || state.status == ChatStatus.sending) return;

    final index = state.messages.indexWhere((msg) => msg.id == messageId);
    if (index == -1) return;

    final messages = [
      ...state.messages.sublist(0, index),
      state.messages[index].copyWith(content: text),
    ];

    state = state.copyWith(
      messages: messages,
      editingMessageId: null,
      status: ChatStatus.sending,
      errorMessage: null,
    );
    await _storage.replaceAll(messages);

    await _requestAssistantReply();
  }

  void cancelEdit() {
    state = state.copyWith(editingMessageId: null);
  }

  Future<void> clearChat() async {
    await _streamSubscription?.cancel();
    _streamSubscription = null;
    _currentStreamingMessageId = null;
    _streamBuffer.clear();
    state = state.copyWith(messages: const [], errorMessage: null);
    await _storage.clearMessages();
  }

  /// Re-requests a reply for the last user message, dropping everything that
  /// followed it (failed empty placeholder, previous answer).
  Future<void> retryLastMessage() async {
    if (state.status == ChatStatus.sending) return;
    final lastUserIndex = state.messages.lastIndexWhere((m) => m.isUser);
    if (lastUserIndex == -1) return;

    final kept = state.messages.sublist(0, lastUserIndex + 1);
    state = state.copyWith(
      messages: kept,
      status: ChatStatus.sending,
      errorMessage: null,
    );
    await _storage.replaceAll(kept);

    await _requestAssistantReply();
  }

  void clearError() {
    state = state.copyWith(
      status: ChatStatus.idle,
      errorMessage: null,
    );
  }

  @override
  void dispose() {
    _streamSubscription?.cancel();
    super.dispose();
  }
}

final storageServiceProvider = Provider<MessageStore>((ref) {
  return ChatStorageService();
});

final apiServiceProvider = Provider<ChatApiService>((ref) {
  return ChatApiService();
});

final chatProvider = StateNotifierProvider<ChatNotifier, ChatState>((ref) {
  return ChatNotifier(
    ref: ref,
    apiService: ref.watch(apiServiceProvider),
    storage: ref.watch(storageServiceProvider),
  );
});
