import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'package:unichat/models/chat_attachment.dart';

typedef SendWithAttachments = void Function(
  String text,
  List<ChatAttachment> attachments,
);

/// Message input with an attach-file button next to send. Picked files show
/// up as chips above the field and travel with the message; images go out as
/// multimodal parts, text files are folded into the prompt.
class ChatInputField extends StatefulWidget {
  final TextEditingController controller;
  final SendWithAttachments onSend;
  final bool isLoading;

  const ChatInputField({
    super.key,
    required this.controller,
    required this.onSend,
    this.isLoading = false,
  });

  @override
  State<ChatInputField> createState() => _ChatInputFieldState();
}

class _ChatInputFieldState extends State<ChatInputField> {
  final List<ChatAttachment> _attachments = [];
  bool _picking = false;

  Future<void> _pickFiles() async {
    if (_picking || widget.isLoading) return;
    setState(() => _picking = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        type: FileType.custom,
        allowedExtensions: [
          ...ChatAttachment.imageMimes.keys,
          ...ChatAttachment.textMimes.keys,
        ],
      );
      final files = result?.files ?? const <PlatformFile>[];
      final picked = <ChatAttachment>[];
      final rejected = <String>[];

      for (final file in files) {
        if (file.size > ChatAttachment.maxImageBytes) {
          rejected.add('${file.name} (over 5 MB)');
          continue;
        }
        if (!ChatAttachment.isImageName(file.name) &&
            file.size > ChatAttachment.maxTextBytes) {
          rejected.add('${file.name} (over 200 KB)');
          continue;
        }
        final bytes = file.bytes ?? await _readFileBytes(file.path);
        if (bytes == null) {
          rejected.add(file.name);
          continue;
        }
        picked.add(ChatAttachment.fromBytes(name: file.name, bytes: bytes));
      }

      if (!mounted) return;
      setState(() => _attachments.addAll(picked));
      if (rejected.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Skipped: ${rejected.join(', ')}'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  static Future<List<int>?> _readFileBytes(String? path) async {
    if (path == null) return null;
    try {
      return File(path).readAsBytes();
    } catch (_) {
      return null;
    }
  }

  void _handleSubmit() {
    if (widget.isLoading) return;
    final text = widget.controller.text;
    if (text.trim().isEmpty && _attachments.isEmpty) return;

    widget.onSend(text, List<ChatAttachment>.unmodifiable(_attachments));
    widget.controller.clear();
    setState(_attachments.clear);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canSend = !widget.isLoading &&
        (widget.controller.text.trim().isNotEmpty ||
            _attachments.isNotEmpty);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 4,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_attachments.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (var i = 0; i < _attachments.length; i++)
                      _buildChip(theme, _attachments[i], i),
                  ],
                ),
              ),
            Row(
              children: [
                Expanded(
                  // TextInputAction.send makes Enter submit via onSubmitted
                  // while Shift+Enter inserts a newline — one mechanism, no
                  // double send and no FocusNode to manage.
                  child: TextField(
                    controller: widget.controller,
                    maxLines: null,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _handleSubmit(),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Type a message... (Enter to send, '
                          'Shift+Enter for new line)',
                      hintStyle: TextStyle(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.5),
                        fontSize: 14,
                      ),
                      filled: true,
                      fillColor: theme.colorScheme.onSurface
                          .withValues(alpha: 0.04),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide(
                          color: theme.colorScheme.primary,
                          width: 2,
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _attachButton(theme),
                const SizedBox(width: 8),
                _sendButton(theme, canSend),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChip(ThemeData theme, ChatAttachment attachment, int index) {
    return InputChip(
      avatar: Icon(
        attachment.isImage
            ? Icons.image_outlined
            : Icons.description_outlined,
        size: 16,
        color: theme.colorScheme.onSurfaceVariant,
      ),
      label: Text(
        attachment.name,
        style: const TextStyle(fontSize: 12),
      ),
      onPressed: widget.isLoading ? null : () {},
      onDeleted: widget.isLoading
          ? null
          : () => setState(() => _attachments.removeAt(index)),
      deleteIconColor: theme.colorScheme.onSurfaceVariant,
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _attachButton(ThemeData theme) {
    return Material(
      color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: (widget.isLoading || _picking) ? null : _pickFiles,
        child: Container(
          padding: const EdgeInsets.all(14),
          child: SizedBox(
            width: 20,
            height: 20,
            child: _picking
                ? CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                : Icon(
                    Icons.attach_file,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
          ),
        ),
      ),
    );
  }

  Widget _sendButton(ThemeData theme, bool enabled) {
    return Material(
      color: enabled
          ? theme.colorScheme.primary
          : theme.colorScheme.primary.withValues(alpha: 0.4),
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        // Always pressable — _handleSubmit itself guards the empty case, and
        // a tap handler that appears only after a rebuild feels dead in
        // fast typing.
        onTap: _handleSubmit,
        child: Container(
          padding: const EdgeInsets.all(14),
          child: widget.isLoading
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      theme.colorScheme.onPrimary,
                    ),
                  ),
                )
              : Icon(
                  Icons.send_rounded,
                  color: theme.colorScheme.onPrimary,
                ),
        ),
      ),
    );
  }
}
