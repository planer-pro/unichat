import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:unichat/models/chat_attachment.dart';
import 'package:unichat/l10n/app_strings.dart';
import 'package:unichat/models/chat_message.dart';
import 'package:unichat/providers/config_provider.dart';
import 'package:unichat/widgets/markdown_message.dart';
import 'package:unichat/widgets/message_actions.dart';

class MessageBubble extends ConsumerWidget {
  final ChatMessage message;
  final VoidCallback? onCopy;
  final VoidCallback? onEdit;

  const MessageBubble({
    super.key,
    required this.message,
    this.onCopy,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final config = ref.watch(configProvider);
    final isUser = message.isUser;
    final strings = config.strings;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        decoration: BoxDecoration(
          color: isUser ? theme.colorScheme.primary : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.attachments?.isNotEmpty ?? false)
                    _AttachmentStrip(attachments: message.attachments!),
                  if (message.content.isNotEmpty)
                    MarkdownMessage(
                      content: message.content,
                      isUser: isUser,
                      messageFontSize: config.messageFontSize,
                      codeFontSize: config.codeFontSize,
                    ),
                  if (message.isStreaming)
                    const Padding(
                      padding: EdgeInsets.only(top: 8.0),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Colors.white70,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    _formatTime(message.timestamp, strings),
                    style: TextStyle(
                      color: isUser
                          ? Colors.white70
                          : theme.colorScheme.onSurface.withValues(alpha: 0.6),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            if (message.content.isNotEmpty && !message.isStreaming)
              MessageActions(
                isUser: isUser,
                strings: strings,
                onCopy: onCopy,
                onEdit: onEdit,
              ),
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime timestamp, AppStrings strings) {
    final now = DateTime.now();
    final difference = now.difference(timestamp);

    if (difference.inSeconds < 60) {
      return strings.justNow;
    } else if (difference.inMinutes < 60) {
      return strings.minutesAgo(difference.inMinutes);
    } else if (difference.inHours < 24) {
      return strings.hoursAgo(difference.inHours);
    } else {
      return '${timestamp.day}/${timestamp.month}/${timestamp.year}';
    }
  }
}

/// Thumbnails for image attachments and file chips for text attachments,
/// shown above the message text.
class _AttachmentStrip extends StatelessWidget {
  final List<ChatAttachment> attachments;

  const _AttachmentStrip({required this.attachments});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final attachment in attachments)
            if (attachment.isImage && attachment.base64Content != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(
                  base64Decode(attachment.base64Content!),
                  width: 140,
                  height: 140,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => _fileChip(
                    theme,
                    Icons.broken_image_outlined,
                    attachment.name,
                  ),
                ),
              )
            else
              _fileChip(
                theme,
                attachment.isImage
                    ? Icons.image_outlined
                    : Icons.description_outlined,
                attachment.name,
              ),
        ],
      ),
    );
  }

  Widget _fileChip(ThemeData theme, IconData icon, String name) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: theme.colorScheme.onSurface.withValues(alpha: 0.15),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              name,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
