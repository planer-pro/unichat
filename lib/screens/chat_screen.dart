import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:unichat/models/chat_attachment.dart';
import 'package:unichat/models/chat_message.dart';
import 'package:unichat/providers/chat_provider.dart';
import 'package:unichat/providers/config_provider.dart';
import 'package:unichat/providers/history_provider.dart';
import 'package:unichat/screens/settings_screen.dart';
import 'package:unichat/widgets/chat_history_drawer.dart';
import 'package:unichat/widgets/chat_input_field.dart';
import 'package:unichat/widgets/edit_message_dialog.dart';
import 'package:unichat/widgets/message_bubble.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  late final TextEditingController _textController;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController();
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _handleSend(String text, List<ChatAttachment> attachments) {
    ref
        .read(chatProvider.notifier)
        .sendMessage(text, attachments: attachments);
    _scrollToBottom();
  }

  Future<void> _showErrorDialog(String error) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Text(ref.read(configProvider).strings.error),
        content: Text(error),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              ref.read(chatProvider.notifier).clearError();
            },
            child: Text(ref.read(configProvider).strings.ok),
          ),
        ],
      ),
    );
  }

  Future<void> _handleCopy(String messageId) async {
    await ref.read(chatProvider.notifier).copyMessage(messageId);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ref.read(configProvider).strings.copiedToClipboard),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _handleEdit(ChatMessage message) async {
    final result = await showDialog<String>(
      context: context,
      builder: (context) => EditMessageDialog(
        initialContent: message.content,
        strings: ref.read(configProvider).strings,
      ),
    );

    if (result != null && mounted) {
      await ref.read(chatProvider.notifier).saveEdit(message.id, result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatProvider);
    final config = ref.watch(configProvider);
    final isLoading = chatState.status == ChatStatus.sending;
    final colorScheme = Theme.of(context).colorScheme;

    // Error dialog: fires exactly once per error change (no stacking).
    ref.listen(chatProvider.select((s) => s.errorMessage), (previous, next) {
      if (next != null) _showErrorDialog(next);
    });

    // Scroll only when the message count changes, not on every stream chunk.
    ref.listen(chatProvider.select((s) => s.messages.length), (previous, next) {
      if (next != previous) _scrollToBottom();
    });

    return Scaffold(
      backgroundColor: colorScheme.surface,
      drawer: const ChatHistoryDrawer(),
      appBar: AppBar(
        backgroundColor: colorScheme.surface,
        elevation: 0,
        title: GestureDetector(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const SettingsScreen()),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'UniChat',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              Text(
                '${config.definition.label} · ${config.model}',
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurfaceVariant,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const SettingsScreen()),
            ),
            tooltip: config.strings.settingsTooltip,
          ),
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () =>
                ref.read(historyProvider.notifier).newChat(),
            tooltip: config.strings.newChatTooltip,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: chatState.messages.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.chat_bubble_outline,
                          size: 64,
                          color: colorScheme.onSurface.withValues(alpha: 0.3),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          config.strings.startConversation,
                          style: TextStyle(
                            fontSize: 18,
                            color:
                                colorScheme.onSurface.withValues(alpha: 0.7),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          config.strings.sendToBegin,
                          style: TextStyle(
                            fontSize: 14,
                            color:
                                colorScheme.onSurface.withValues(alpha: 0.5),
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.only(bottom: 8),
                    itemCount: chatState.messages.length,
                    itemBuilder: (context, index) {
                      final message = chatState.messages[index];
                      return MessageBubble(
                        message: message,
                        onCopy: () => _handleCopy(message.id),
                        onEdit: message.isUser ? () => _handleEdit(message) : null,
                      );
                    },
                  ),
          ),
          if (chatState.editingMessageId != null)
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: colorScheme.surface,
              child: Row(
                children: [
                  const Icon(Icons.edit, size: 16),
                  const SizedBox(width: 8),
                  Text(config.strings.editingMessage),
                  const Spacer(),
                  TextButton(
                    onPressed: () =>
                        ref.read(chatProvider.notifier).cancelEdit(),
                    child: Text(config.strings.cancel),
                  ),
                ],
              ),
            ),
          ChatInputField(
            controller: _textController,
            onSend: _handleSend,
            isLoading: isLoading,
          ),
        ],
      ),
    );
  }
}
