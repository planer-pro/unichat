import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:unichat/models/conversation.dart';
import 'package:unichat/providers/history_provider.dart';

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _formatDate(DateTime date) {
  final hh = date.hour.toString().padLeft(2, '0');
  final mm = date.minute.toString().padLeft(2, '0');
  return '${_months[date.month - 1]} ${date.day}, $hh:$mm';
}

/// Left slide-out with archived chats: tap a chat to load it, Delete next to
/// it to drop it, and "Clear history" at the bottom to wipe the archive.
class ChatHistoryDrawer extends ConsumerWidget {
  const ChatHistoryDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final chats = ref.watch(historyProvider).chats;

    return Drawer(
      backgroundColor: theme.colorScheme.surface,
      width: 320,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                'Chat history',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                chats.isEmpty
                    ? 'Archived chats appear here'
                    : '${chats.length} saved ${chats.length == 1 ? 'chat' : 'chats'}',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: chats.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No saved chats yet.\nPress "+" in the toolbar to\narchive the current chat.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: chats.length,
                      itemBuilder: (context, index) {
                        final chat = chats[index];
                        return _ChatListTile(chat: chat);
                      },
                    ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(12),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                  side: BorderSide(
                    color: theme.colorScheme.error.withValues(alpha: 0.5),
                  ),
                ),
                onPressed: chats.isEmpty
                    ? null
                    : () => _confirmClearHistory(context, ref),
                icon: const Icon(Icons.delete_forever, size: 20),
                label: const Text('Clear history'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static void _confirmClearHistory(BuildContext context, WidgetRef ref) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear all chat history?'),
        content: const Text(
          'Every archived chat will be deleted. The chat currently on screen '
          'stays.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () {
              Navigator.pop(dialogContext);
              ref.read(historyProvider.notifier).clearHistory();
            },
            child: const Text('Delete all'),
          ),
        ],
      ),
    );
  }
}

class _ChatListTile extends ConsumerWidget {
  final Conversation chat;

  const _ChatListTile({required this.chat});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    return ListTile(
      dense: true,
      title: Text(
        chat.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 14),
      ),
      subtitle: Text(
        _formatDate(chat.updatedAt),
        style: TextStyle(
          fontSize: 12,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: IconButton(
        icon: Icon(
          Icons.delete_outline,
          size: 20,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        tooltip: 'Delete',
        onPressed: () {
          ref.read(historyProvider.notifier).deleteConversation(chat.id);
        },
      ),
      onTap: () {
        // Close the drawer first so the swap is visible behind it.
        Navigator.pop(context);
        ref.read(historyProvider.notifier).openConversation(chat.id);
      },
    );
  }
}
