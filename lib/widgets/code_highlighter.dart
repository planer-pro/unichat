import 'package:flutter/material.dart';

class CodeHighlighter {
  static List<TextSpan> highlight(String code, String language, TextStyle baseStyle) {
    final keywords = _getKeywords(language);
    final builtIns = _getBuiltIns(language);

    final spans = <TextSpan>[];
    final lines = code.split('\n');

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (i > 0) spans.add(const TextSpan(text: '\n'));

      // Skip comment lines
      final trimmedLine = line.trimLeft();
      if (trimmedLine.startsWith('//') || trimmedLine.startsWith('#') || trimmedLine.startsWith('/*')) {
        spans.add(TextSpan(
          text: line,
          style: baseStyle.copyWith(color: const Color(0xFF6A9955)),
        ));
        continue;
      }

      // Highlight the line
      spans.addAll(_highlightLine(line, keywords, builtIns, baseStyle));
    }

    return spans;
  }

  static List<TextSpan> _highlightLine(String line, Set<String> keywords, Set<String> builtIns, TextStyle baseStyle) {
    final spans = <TextSpan>[];

    // Split by common delimiters while keeping them
    final tokens = _tokenize(line);

    for (final token in tokens) {
      if (token.isEmpty) {
        spans.add(TextSpan(text: token, style: baseStyle));
        continue;
      }

      // Check for strings
      if ((token.startsWith('"') && token.endsWith('"')) ||
          (token.startsWith("'") && token.endsWith("'"))) {
        spans.add(TextSpan(
          text: token,
          style: baseStyle.copyWith(color: const Color(0xFFCE9178)),
        ));
        continue;
      }

      // Check for numbers
      if (RegExp(r'^\d+\.?\d*$').hasMatch(token)) {
        spans.add(TextSpan(
          text: token,
          style: baseStyle.copyWith(color: const Color(0xFFB5CEA8)),
        ));
        continue;
      }

      // Check for keywords
      if (keywords.contains(token)) {
        spans.add(TextSpan(
          text: token,
          style: baseStyle.copyWith(
            color: const Color(0xFF569CD6),
            fontWeight: FontWeight.bold,
          ),
        ));
        continue;
      }

      // Check for built-ins
      if (builtIns.contains(token)) {
        spans.add(TextSpan(
          text: token,
          style: baseStyle.copyWith(color: const Color(0xFF4EC9B0)),
        ));
        continue;
      }

      // Check for types (capitalized)
      if (RegExp(r'^[A-Z]\w*$').hasMatch(token)) {
        spans.add(TextSpan(
          text: token,
          style: baseStyle.copyWith(color: const Color(0xFFDCDCAA)),
        ));
        continue;
      }

      // Default style
      spans.add(TextSpan(text: token, style: baseStyle));
    }

    return spans;
  }

  static List<String> _tokenize(String line) {
    final tokens = <String>[];
    final buffer = StringBuffer();
    bool inString = false;
    String? stringChar;

    for (var i = 0; i < line.length; i++) {
      final char = line[i];

      if (!inString && (char == '"' || char == "'")) {
        if (buffer.isNotEmpty) {
          tokens.add(buffer.toString());
          buffer.clear();
        }
        inString = true;
        stringChar = char;
        buffer.write(char);
      } else if (inString && char == stringChar && line[i - 1] != '\\') {
        buffer.write(char);
        tokens.add(buffer.toString());
        buffer.clear();
        inString = false;
      } else if (!inString && RegExp(r'[\s\{\}\[\]\(\);,<>+\-*/=]').hasMatch(char)) {
        if (buffer.isNotEmpty) {
          tokens.add(buffer.toString());
          buffer.clear();
        }
        // Add all characters including spaces and tabs
        tokens.add(char);
      } else {
        buffer.write(char);
      }
    }

    if (buffer.isNotEmpty) {
      tokens.add(buffer.toString());
    }

    return tokens;
  }

  static Set<String> _getKeywords(String language) {
    const common = {
      'if', 'else', 'elif', 'for', 'while', 'do', 'switch', 'case', 'break',
      'continue', 'return', 'function', 'def', 'class', 'var', 'let', 'const',
      'true', 'false', 'null', 'void', 'async', 'await', 'try', 'catch',
      'finally', 'throw', 'new', 'this', 'super', 'extends', 'import',
      'export', 'from', 'as', 'in', 'is', 'not', 'and', 'or', 'yield',
    };

    switch (language.toLowerCase()) {
      case 'dart':
        return {
          ...common,
          'final', 'static', 'abstract', 'interface', 'enum', 'typedef',
          'mixin', 'late', 'required', 'factory', 'get', 'set', 'library',
          'part', 'of', 'show', 'hide', 'on', 'sync', 'rethrow', 'assert',
        };
      case 'python':
      case 'py':
        return {
          'if', 'else', 'elif', 'for', 'while', 'def', 'class', 'return',
          'True', 'False', 'None', 'and', 'or', 'not', 'in', 'is', 'lambda',
          'yield', 'with', 'as', 'import', 'from', 'try', 'except', 'finally',
          'raise', 'pass', 'break', 'continue', 'global', 'nonlocal', 'async',
          'await',
        };
      case 'javascript':
      case 'js':
      case 'typescript':
      case 'ts':
        return {
          ...common,
          'typeof', 'instanceof', 'void', 'delete', 'in', 'of', 'const',
          'debugger',
        };
      case 'java':
        return {
          ...common,
          'package', 'import', 'byte', 'short', 'long', 'float', 'double',
          'char', 'boolean', 'instanceof', 'strictfp', 'transient', 'volatile',
          'native', 'synchronized',
        };
      case 'go':
      case 'golang':
        return {
          ...common,
          'func', 'var', 'const', 'type', 'struct', 'interface', 'map',
          'chan', 'go', 'select', 'defer', 'range', 'package', 'import',
        };
      default:
        return common;
    }
  }

  static Set<String> _getBuiltIns(String language) {
    switch (language.toLowerCase()) {
      case 'dart':
        return {
          'print', 'debugPrint', 'setState', 'StatelessWidget', 'StatefulWidget',
          'BuildContext', 'Widget', 'Container', 'Column', 'Row', 'Text',
          'Icon', 'SizedBox', 'Padding', 'Center', 'ListView', 'Future',
          'Stream', 'FutureBuilder', 'StreamBuilder', 'Map', 'List', 'Set',
          'String', 'int', 'double', 'bool', 'void', 'dynamic', 'Object',
          'Duration', 'Color', 'Colors', 'TextStyle', 'TextAlign', 'MainAxisAlignment',
        };
      case 'python':
      case 'py':
        return {
          'print', 'len', 'range', 'str', 'int', 'float', 'list', 'dict',
          'set', 'tuple', 'bool', 'open', 'read', 'write', 'append',
          'extend', 'insert', 'remove', 'pop', 'sort', 'sorted', 'map',
          'filter', 'reduce', 'sum', 'min', 'max', 'abs', 'any', 'all',
        };
      case 'javascript':
      case 'js':
        return {
          'console', 'log', 'window', 'document', 'JSON', 'Array', 'Object',
          'String', 'Number', 'Boolean', 'Math', 'Date', 'RegExp', 'Error',
          'Promise', 'async', 'await', 'fetch', 'setTimeout', 'setInterval',
        };
      case 'java':
        return {
          'System', 'out', 'println', 'String', 'Integer', 'Double', 'Float',
          'Long', 'Boolean', 'Character', 'Object', 'Class', 'Math', 'Arrays',
          'List', 'ArrayList', 'HashMap', 'HashSet', 'Scanner', 'BufferedReader',
        };
      default:
        return {
          'print', 'log', 'console', 'len', 'str', 'int', 'float', 'list',
          'map', 'filter', 'reduce',
        };
    }
  }
}
