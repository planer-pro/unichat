import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:unichat/providers/config_provider.dart';
import 'package:unichat/widgets/code_highlighter.dart';
import 'package:markdown/markdown.dart' as md;

/// Renders one chat message as markdown. Font sizes (message text / code text)
/// come from Settings and scale every style in this sheet.
class MarkdownMessage extends StatelessWidget {
  final String content;
  final bool isUser;
  final double messageFontSize;
  final double codeFontSize;

  const MarkdownMessage({
    super.key,
    required this.content,
    required this.isUser,
    this.messageFontSize = 16,
    this.codeFontSize = 15,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final messageColor = isUser ? Colors.white : theme.colorScheme.onSurface;

    return MarkdownBody(
      data: content,
      selectable: true,
      builders: {
        'code': CodeHighlighterBuilder(codeFontSize: codeFontSize),
      },
      styleSheet: MarkdownStyleSheet(
        code: TextStyle(
          backgroundColor: const Color(0xFF222833),
          fontFamily: 'monospace',
          color: const Color(0xFF61AFEF),
          fontSize: codeFontSize,
          fontWeight: FontWeight.w500,
          height: 1.4,
        ),
        codeblockDecoration: BoxDecoration(
          color: const Color(0xFF14181F),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFF2A3244), width: 1),
        ),
        codeblockPadding: const EdgeInsets.all(12),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : theme.colorScheme.onSurface,
          fontStyle: FontStyle.italic,
          fontSize: messageFontSize,
        ),
        blockquoteDecoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: isUser
                  ? Colors.white30
                  : theme.colorScheme.onSurface.withValues(alpha: 0.3),
              width: 4,
            ),
          ),
        ),
        blockquotePadding: const EdgeInsets.symmetric(horizontal: 12),
        listBullet: TextStyle(
          color: isUser ? Colors.white70 : theme.colorScheme.onSurface,
          fontSize: messageFontSize,
        ),
        h1: TextStyle(
          color: messageColor,
          fontSize: messageFontSize * 1.5,
          fontWeight: FontWeight.bold,
        ),
        h2: TextStyle(
          color: messageColor,
          fontSize: messageFontSize * 1.3,
          fontWeight: FontWeight.bold,
        ),
        h3: TextStyle(
          color: messageColor,
          fontSize: messageFontSize * 1.15,
          fontWeight: FontWeight.bold,
        ),
        h4: TextStyle(
          color: messageColor,
          fontSize: messageFontSize,
          fontWeight: FontWeight.bold,
        ),
        h5: TextStyle(
          color: messageColor,
          fontSize: messageFontSize * 0.92,
          fontWeight: FontWeight.bold,
        ),
        h6: TextStyle(
          color: messageColor,
          fontSize: messageFontSize * 0.85,
          fontWeight: FontWeight.bold,
        ),
        p: TextStyle(color: messageColor, fontSize: messageFontSize),
        a: const TextStyle(
          color: Color(0xFF61AFEF),
          decoration: TextDecoration.underline,
        ),
        strong: TextStyle(
          color: messageColor,
          fontWeight: FontWeight.bold,
        ),
        em: TextStyle(
          color: messageColor,
          fontStyle: FontStyle.italic,
        ),
      ),
    );
  }
}

/// Builds code blocks (with header + copy button) and inline code spans.
class CodeHighlighterBuilder extends MarkdownElementBuilder {
  final double codeFontSize;

  CodeHighlighterBuilder({required this.codeFontSize});

  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    final language =
        element.attributes['class']?.replaceFirst('language-', '') ?? '';
    final code = element.textContent;

    if (!code.contains('\n')) {
      // Inline code.
      return Text.rich(
        TextSpan(
          children: CodeHighlighter.highlight(
            code,
            language,
            TextStyle(
              fontFamily: 'monospace',
              fontSize: codeFontSize,
              color: const Color(0xFF61AFEF),
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
    }

    // Code block: header (language + copy) above a horizontally scrollable
    // highlighted body, visually distinct from the bubble background.
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF14181F),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF2A3244), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
            decoration: const BoxDecoration(
              color: Color(0xFF1B2130),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(9),
                topRight: Radius.circular(9),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  language.isNotEmpty ? language.toUpperCase() : 'CODE',
                  style: const TextStyle(
                    color: Color(0xFF7D8590),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
                _CopyButton(code: code),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Text.rich(
                TextSpan(
                  children: CodeHighlighter.highlight(
                    code,
                    language,
                    TextStyle(
                      fontFamily: 'monospace',
                      fontSize: codeFontSize,
                      color: CodeHighlighter.defaultColor,
                      height: 1.5,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Copy button with real press feedback: a Material/InkWell ripple and a
/// green "Copied" confirmation that replaces label and icon for 1.5 s.
/// Label text follows the configured UI language.
class _CopyButton extends ConsumerStatefulWidget {
  final String code;

  const _CopyButton({required this.code});

  @override
  ConsumerState<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends ConsumerState<_CopyButton> {
  bool _copied = false;
  Timer? _resetTimer;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  void _copy() {
    Clipboard.setData(ClipboardData(text: widget.code));
    setState(() => _copied = true);
    _resetTimer?.cancel();
    _resetTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(configProvider).strings;
    final color =
        _copied ? const Color(0xFF98C379) : const Color(0xFF7D8590);

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        hoverColor: Colors.white.withValues(alpha: 0.06),
        splashColor: Colors.white.withValues(alpha: 0.12),
        highlightColor: Colors.white.withValues(alpha: 0.10),
        onTap: _copy,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _copied ? Icons.check : Icons.copy,
                size: 15,
                color: color,
              ),
              const SizedBox(width: 5),
              Text(
                _copied ? strings.copied : strings.copy,
                style: TextStyle(color: color, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
