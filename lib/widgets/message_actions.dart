import 'package:flutter/material.dart';

import 'package:unichat/l10n/app_strings.dart';

class MessageActions extends StatelessWidget {
  final bool isUser;
  final AppStrings strings;
  final VoidCallback? onCopy;
  final VoidCallback? onEdit;

  const MessageActions({
    super.key,
    required this.isUser,
    required this.strings,
    this.onCopy,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Wrap(
        spacing: 4,
        children: [
          if (onCopy != null)
            _buildActionButton(
              icon: Icons.copy,
              tooltip: strings.copy,
              onPressed: onCopy!,
            ),
          if (isUser && onEdit != null)
            _buildActionButton(
              icon: Icons.edit_outlined,
              tooltip: strings.edit,
              onPressed: onEdit!,
            ),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: Colors.white70,
              ),
              const SizedBox(width: 4),
              Text(
                tooltip,
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
