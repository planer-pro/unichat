import 'package:flutter/material.dart';

import 'package:unichat/l10n/app_strings.dart';

class EditMessageDialog extends StatefulWidget {
  final String initialContent;
  final AppStrings strings;

  const EditMessageDialog({
    super.key,
    required this.initialContent,
    required this.strings,
  });

  @override
  State<EditMessageDialog> createState() => _EditMessageDialogState();
}

class _EditMessageDialogState extends State<EditMessageDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialContent);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleSave() {
    if (_controller.text.trim().isNotEmpty) {
      Navigator.of(context).pop(_controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      backgroundColor: theme.colorScheme.surface,
      title: Text(widget.strings.editMessageTitle),
      content: SizedBox(
        width: double.maxFinite,
        child: TextField(
          controller: _controller,
          maxLines: null,
          minLines: 3,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'Edit your message...',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            filled: true,
            fillColor: theme.colorScheme.surfaceContainerHighest,
          ),
          style: TextStyle(
            color: theme.colorScheme.onSurface,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.strings.cancel),
        ),
        TextButton(
          onPressed: _handleSave,
          style: TextButton.styleFrom(
            foregroundColor: theme.colorScheme.primary,
          ),
          child: Text(widget.strings.save),
        ),
      ],
    );
  }
}
