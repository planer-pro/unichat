import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:unichat/models/chat_attachment.dart';
import 'package:unichat/providers/config_provider.dart';

typedef SendWithAttachments = void Function(
  String text,
  List<ChatAttachment> attachments,
);

/// Message input with an attach-file button next to send. Picked files show
/// up as chips above the field and travel with the message; images go out as
/// multimodal parts, text files are folded into the prompt.
///
/// Ctrl+V pastes from the system clipboard: an image (screenshot) becomes an
/// attachment, plain text is inserted at the cursor.
class ChatInputField extends ConsumerStatefulWidget {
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
  ConsumerState<ChatInputField> createState() => _ChatInputFieldState();
}

class _ChatInputFieldState extends ConsumerState<ChatInputField> {
  final List<ChatAttachment> _attachments = [];
  bool _picking = false;

  Future<void> _pickFiles() async {
    if (_picking || widget.isLoading) return;
    setState(() => _picking = true);
    try {
      // Any file type is accepted; what travels to the model is decided by
      // content in ChatAttachment.fromBytes.
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        type: FileType.any,
      );
      final files = result?.files ?? const <PlatformFile>[];
      final picked = <ChatAttachment>[];
      final rejected = <String>[];

      for (final file in files) {
        if (ChatAttachment.isImageName(file.name) &&
            file.size > ChatAttachment.maxImageBytes) {
          rejected.add('${file.name} (over 5 MB)');
          continue;
        }
        // Read only what can still become an image or folded text; a large
        // non-image becomes a metadata note without reading it at all.
        List<int>? bytes;
        if (file.size <= ChatAttachment.maxImageBytes) {
          bytes = file.bytes ?? await _readFileBytes(file.path);
          if (bytes == null) {
            rejected.add(file.name);
            continue;
          }
        }
        picked.add(ChatAttachment.fromBytes(
          name: file.name,
          bytes: bytes,
          fileSize: file.size,
        ));
      }

      if (!mounted) return;
      setState(() => _attachments.addAll(picked));
      if (rejected.isNotEmpty) {
        _showSnackBar(
            ref.read(configProvider).strings.skippedFiles(rejected.join(', ')));
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  /// Ctrl+V: a clipboard image becomes an attachment; otherwise the text is
  /// inserted at the cursor like a normal paste.
  Future<void> _pasteFromClipboard() async {
    if (widget.isLoading) return;
    final strings = ref.read(configProvider).strings;

    final image = await _readClipboardImage();
    if (image != null) {
      if (image.length > ChatAttachment.maxImageBytes) {
        if (mounted) {
          _showSnackBar(strings.skippedFiles('clipboard image (over 5 MB)'));
        }
        return;
      }
      final now = DateTime.now();
      String two(int n) => n.toString().padLeft(2, '0');
      final name = 'screenshot_'
          '${now.year}-${two(now.month)}-${two(now.day)}_'
          '${two(now.hour)}-${two(now.minute)}-${two(now.second)}.png';
      if (!mounted) return;
      setState(() => _attachments
          .add(ChatAttachment.fromBytes(name: name, bytes: image)));
      return;
    }

    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text != null && text.isNotEmpty) {
      _insertAtCursor(text);
    } else if (mounted && !_clipboardImageToolAvailable) {
      // Neither probe tool exists, so an image on the clipboard cannot be
      // detected — tell the user instead of silently doing nothing.
      _showSnackBar(strings.clipboardImageUnsupported);
    }
  }

  /// Reads a PNG image from the system clipboard via wl-paste (Wayland) or
  /// xclip (X11). Returns null when the clipboard holds no image.
  static Future<Uint8List?> _readClipboardImage() async {
    const probes = [
      ['wl-paste', '-t', 'image/png'],
      ['xclip', '-selection', 'clipboard', '-t', 'image/png', '-o'],
    ];
    for (final probe in probes) {
      ProcessResult result;
      try {
        result = await Process.run(
          probe.first,
          probe.sublist(1),
          stdoutEncoding: null,
          stderrEncoding: null,
        );
      } catch (_) {
        continue; // tool not installed
      }
      if (result.exitCode != 0) continue;
      final bytes = result.stdout;
      if (bytes is! List<int> || bytes.isEmpty) continue;
      final data = Uint8List.fromList(bytes);
      // PNG magic — guards against error text coming back as bytes.
      if (data.length > 8 &&
          data[0] == 0x89 &&
          data[1] == 0x50 &&
          data[2] == 0x4E &&
          data[3] == 0x47) {
        return data;
      }
    }
    return null;
  }

  static bool _clipboardImageToolAvailable = false;

  @override
  void initState() {
    super.initState();
    _detectClipboardTool();
  }

  Future<void> _detectClipboardTool() async {
    for (final tool in const ['wl-paste', 'xclip']) {
      try {
        final result = await Process.run('which', [tool]);
        if (result.exitCode == 0) {
          _clipboardImageToolAvailable = true;
          return;
        }
      } catch (_) {}
    }
    _clipboardImageToolAvailable = false;
  }

  /// Inserts [text] at the caret (or replaces the current selection),
  /// exactly where the cursor stands.
  void _insertAtCursor(String text) {
    final value = widget.controller.value;
    var selection = value.selection;
    if (!selection.isValid) {
      selection = TextSelection.collapsed(offset: value.text.length);
    }
    final start = selection.start.clamp(0, value.text.length);
    final end = selection.end.clamp(start, value.text.length);
    final newText = value.text.replaceRange(start, end, text);
    widget.controller.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: start + text.length),
    );
    setState(() {});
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

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = ref.watch(configProvider).strings;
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
            // Ctrl+V is handled here so an image on the clipboard becomes an
            // attachment instead of being swallowed by the text field.
            CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.keyV, control: true):
                    _pasteFromClipboard,
              },
              child: Row(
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
                        hintText: strings.typeMessageHint,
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
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChip(ThemeData theme, ChatAttachment attachment, int index) {
    return InputChip(
      avatar: Icon(
        attachment.isImage ? Icons.image_outlined : Icons.description_outlined,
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
