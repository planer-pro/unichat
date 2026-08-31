import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:unichat/widgets/code_highlighter.dart';
import 'package:markdown/markdown.dart' as md;

class MarkdownMessage extends StatelessWidget {
  final String content;
  final bool isUser;

  const MarkdownMessage({
    super.key,
    required this.content,
    required this.isUser,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return MarkdownBody(
      data: content,
      selectable: true,
      builders: {
        'code': CodeHighlighterBuilder(),
      },
      styleSheet: MarkdownStyleSheet(
        code: const TextStyle(
          backgroundColor: Color(0xFF2D2D2D),
          fontFamily: 'monospace',
          color: Color(0xFFD4D4D4),
          fontSize: 14,
          fontWeight: FontWeight.w500,
          height: 1.5,
        ),
        codeblockDecoration: BoxDecoration(
          color: const Color(0xFF1E1E1E),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: const Color(0xFF3E3E3E),
            width: 1,
          ),
        ),
        codeblockPadding: const EdgeInsets.all(12),
        blockquote: TextStyle(
          color: isUser ? Colors.white70 : theme.colorScheme.onSurface,
          fontStyle: FontStyle.italic,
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
        ),
        h1: TextStyle(
          color: isUser ? Colors.white : theme.colorScheme.onSurface,
          fontSize: 24,
          fontWeight: FontWeight.bold,
        ),
        h2: TextStyle(
          color: isUser ? Colors.white : theme.colorScheme.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
        h3: TextStyle(
          color: isUser ? Colors.white : theme.colorScheme.onSurface,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
        h4: TextStyle(
          color: isUser ? Colors.white : theme.colorScheme.onSurface,
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
        h5: TextStyle(
          color: isUser ? Colors.white : theme.colorScheme.onSurface,
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
        h6: TextStyle(
          color: isUser ? Colors.white : theme.colorScheme.onSurface,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
        p: TextStyle(
          color: isUser ? Colors.white : theme.colorScheme.onSurface,
          fontSize: 16,
        ),
        a: const TextStyle(
          color: Color(0xFF569CD6),
          decoration: TextDecoration.underline,
        ),
        strong: TextStyle(
          color: isUser ? Colors.white : theme.colorScheme.onSurface,
          fontWeight: FontWeight.bold,
        ),
        em: TextStyle(
          color: isUser ? Colors.white : theme.colorScheme.onSurface,
          fontStyle: FontStyle.italic,
        ),
      ),
    );
  }
}

class CodeHighlighterBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    final language = element.attributes['class']?.replaceFirst('language-', '') ?? '';
    final code = element.textContent;

    if (code.contains('\n')) {
      // Code block with copy button
      return Container(
        decoration: BoxDecoration(
          color: const Color(0xFF1E1E1E),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: const Color(0xFF3E3E3E),
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header with language label and copy button
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: const BoxDecoration(
                color: Color(0xFF2D2D2D),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(8),
                  topRight: Radius.circular(8),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    language.isNotEmpty ? language.toUpperCase() : 'CODE',
                    style: const TextStyle(
                      color: Color(0xFF858585),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: code));
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.copy,
                            size: 16,
                            color: Color(0xFF858585),
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Copy',
                            style: TextStyle(
                              color: Color(0xFF858585),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Code content
            Padding(
              padding: const EdgeInsets.all(12),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Text.rich(
                  TextSpan(
                    children: CodeHighlighter.highlight(
                      code,
                      language,
                      const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 14,
                        color: Color(0xFFD4D4D4),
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
    } else {
      // Inline code
      return Text.rich(
        TextSpan(
          children: CodeHighlighter.highlight(
            code,
            language,
            const TextStyle(
              fontFamily: 'monospace',
              fontSize: 14,
              color: Color(0xFF4EC9B0),
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
    }
  }
}
