import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unichat/widgets/code_highlighter.dart';

/// Finds the style of the merged span containing [needle].
TextStyle? styleOf(List<TextSpan> spans, String needle) {
  for (final span in spans) {
    if (span.text != null && span.text!.contains(needle)) return span.style;
  }
  return null;
}

void main() {
  const base = TextStyle(fontFamily: 'monospace');

  List<TextSpan> highlight(String code, String language) =>
      CodeHighlighter.highlight(code, language, base);

  test('a quote at the start of a line does not crash (old RangeError bug)',
      () {
    expect(() => highlight("'hello'", 'python'), returnsNormally);
    expect(() => highlight("it's fine", 'dart'), returnsNormally);
    expect(
      () => highlight('\n\n  "leading quote after blank line"', 'js'),
      returnsNormally,
    );
  });

  test('// inside a string is not a comment', () {
    final spans = highlight("var url = 'http://example.com//path';", 'dart');

    final urlStyle = styleOf(spans, 'http://example.com//path');
    expect(urlStyle?.color, CodeHighlighter.stringColor);
    // No fragment of the URL may be painted as a comment.
    final commentSpans = spans
        .where((s) => s.style?.color == CodeHighlighter.commentColor)
        .toList();
    expect(commentSpans, isEmpty);
  });

  test('Python triple-quoted strings are one string token', () {
    final spans = highlight('"""hello\nworld"""', 'python');

    final triple = styleOf(spans, 'hello');
    expect(triple?.color, CodeHighlighter.stringColor);
    // The closing quotes belong to the same string span (merged run).
    final stringText = spans
        .map((s) => s.text ?? '')
        .where((t) => t.contains('hello'))
        .join();
    expect(stringText, contains('"""'));
  });

  test('keywords, strings and numbers use distinct palette colors', () {
    final spans = highlight('const name = "Ada" + 42;', 'dart');

    expect(styleOf(spans, 'const')?.color, CodeHighlighter.keywordColor);
    expect(styleOf(spans, '"Ada"')?.color, CodeHighlighter.stringColor);
    expect(styleOf(spans, '42')?.color, CodeHighlighter.numberColor);
  });

  test('an identifier followed by "(" is styled as a function call', () {
    final spans = highlight('void main() { print(x); }', 'dart');

    // `print` is in the dart builtin table, `main` is a plain call.
    expect(styleOf(spans, 'main')?.color, CodeHighlighter.functionColor);
    expect(styleOf(spans, 'print')?.color, CodeHighlighter.builtinColor);
  });

  test('line and block comments are styled as comments', () {
    final spans = highlight('int x = 1; // trailing\n/* block */', 'dart');

    expect(styleOf(spans, '// trailing')?.color, CodeHighlighter.commentColor);
    expect(styleOf(spans, '/* block */')?.color, CodeHighlighter.commentColor);
  });

  test('unknown languages fall back to plain text styling', () {
    final spans = highlight('some_value = another_value;', 'klingon');

    for (final span in spans) {
      expect(span.style?.color, isNull, reason: '${span.text} was colored');
    }
  });

  test('digits inside identifiers are not numbers', () {
    final spans = highlight('var foo1 = 7;', 'dart');

    // Plain text keeps the base style (no color of its own).
    expect(styleOf(spans, 'foo1')?.color, isNull);
    expect(styleOf(spans, '7')?.color, CodeHighlighter.numberColor);
  });

  test('highlighting preserves the full source text', () {
    const code = 'def f(x):\n  return "s\\n" # comment\n';
    final spans = highlight(code, 'python');
    final joined = spans.map((s) => s.text ?? '').join();
    expect(joined, code);
  });

  test('HTML tag names are styled as tags', () {
    final spans = highlight('<div class="a">x</div>', 'html');

    expect(styleOf(spans, 'div')?.color, CodeHighlighter.keywordColor);
  });
}
