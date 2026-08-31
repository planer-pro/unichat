import 'package:flutter/material.dart';

/// One Dark-flavoured syntax highlighting, implemented from scratch (the
/// `highlight`/`highlighting` pub packages do not resolve on Dart 3).
///
/// A single-pass state-machine scanner: it tracks strings (with escapes),
/// line/block comments and triple-quoted strings, so `//` inside a string is
/// not a comment and a quote at the start of a line cannot read out of
/// bounds. Every token comes out classified and is styled from the palette
/// below.
class CodeHighlighter {
  // One Dark palette — hue-separated so the classes are easy to tell apart.
  static const Color keywordColor = Color(0xFFC678DD); // purple, bold
  static const Color stringColor = Color(0xFF98C379); // green
  static const Color numberColor = Color(0xFFD19A66); // orange
  static const Color functionColor = Color(0xFF61AFEF); // blue
  static const Color typeColor = Color(0xFFE5C07B); // yellow
  static const Color builtinColor = Color(0xFF56B6C2); // cyan
  static const Color commentColor = Color(0xFF5C6370); // grey, italic
  static const Color defaultColor = Color(0xFFABB2BF); // light grey

  static List<TextSpan> highlight(
    String code,
    String language,
    TextStyle baseStyle,
  ) {
    final lang = Language.forName(language);
    final tokens = _scan(code, lang);

    // Merge runs of the same kind into single spans.
    final spans = <TextSpan>[];
    var kind = _TokKind.text;
    final buffer = StringBuffer();
    for (final token in tokens) {
      if (token.kind != kind && buffer.isNotEmpty) {
        spans.add(_styledSpan(kind, buffer.toString(), baseStyle));
        buffer.clear();
      }
      kind = token.kind;
      buffer.write(token.text);
    }
    if (buffer.isNotEmpty) {
      spans.add(_styledSpan(kind, buffer.toString(), baseStyle));
    }
    return spans.isEmpty ? [TextSpan(text: code, style: baseStyle)] : spans;
  }

  static TextSpan _styledSpan(_TokKind kind, String text, TextStyle base) {
    switch (kind) {
      case _TokKind.keyword:
        return TextSpan(
          text: text,
          style: base.copyWith(color: keywordColor, fontWeight: FontWeight.bold),
        );
      case _TokKind.string:
        return TextSpan(text: text, style: base.copyWith(color: stringColor));
      case _TokKind.number:
        return TextSpan(text: text, style: base.copyWith(color: numberColor));
      case _TokKind.comment:
        return TextSpan(
          text: text,
          style: base.copyWith(color: commentColor, fontStyle: FontStyle.italic),
        );
      case _TokKind.function:
        return TextSpan(text: text, style: base.copyWith(color: functionColor));
      case _TokKind.type:
        return TextSpan(text: text, style: base.copyWith(color: typeColor));
      case _TokKind.builtin:
        return TextSpan(text: text, style: base.copyWith(color: builtinColor));
      case _TokKind.markupTag:
        return TextSpan(
          text: text,
          style: base.copyWith(color: keywordColor, fontWeight: FontWeight.bold),
        );
      default:
        return TextSpan(text: text, style: base);
    }
  }
}

enum _TokKind { text, keyword, string, number, comment, function, type, builtin, markupTag }

class _Tok {
  final String text;
  final _TokKind kind;

  const _Tok(this.text, this.kind);
}

bool _isDigit(String c) =>
    c.codeUnitAt(0) >= 0x30 && c.codeUnitAt(0) <= 0x39;

bool _isIdentStart(String c) {
  final u = c.codeUnitAt(0);
  return (u >= 0x41 && u <= 0x5A) || // A-Z
      (u >= 0x61 && u <= 0x7A) || // a-z
      u == 0x5F || // _
      u == 0x24; // $
}

bool _isIdentPart(String c) => _isIdentStart(c) || _isDigit(c);

/// Scans [source] into classified tokens.
List<_Tok> _scan(String source, Language lang) {
  final tokens = <_Tok>[];
  final plain = StringBuffer();

  void flush() {
    if (plain.isNotEmpty) {
      tokens.add(_Tok(plain.toString(), _TokKind.text));
      plain.clear();
    }
  }

  var i = 0;
  while (i < source.length) {
    final ch = source[i];

    // Line comment (`//`, `#` or `--` depending on the language).
    final lineComment = lang.lineComment;
    if (lineComment != null && source.startsWith(lineComment, i)) {
      flush();
      final start = i;
      while (i < source.length && source[i] != '\n') {
        i++;
      }
      tokens.add(_Tok(source.substring(start, i), _TokKind.comment));
      continue;
    }

    // Block comment (`/* … */`, `<!-- … -->`).
    final blockStart = lang.blockCommentStart;
    if (blockStart != null && source.startsWith(blockStart, i)) {
      final close = source.indexOf(lang.blockCommentEnd!, i + blockStart.length);
      final stop = close == -1 ? source.length : close + lang.blockCommentEnd!.length;
      flush();
      tokens.add(_Tok(source.substring(i, stop), _TokKind.comment));
      i = stop;
      continue;
    }

    // Triple-quoted strings (Python).
    if (lang.tripleQuotes &&
        (source.startsWith('"""', i) || source.startsWith("'''", i))) {
      final quote = source.substring(i, i + 3);
      final close = source.indexOf(quote, i + 3);
      final stop = close == -1 ? source.length : close + 3;
      flush();
      tokens.add(_Tok(source.substring(i, stop), _TokKind.string));
      i = stop;
      continue;
    }

    // Single-line / template strings with escape handling.
    if (ch == '"' || ch == "'" || (ch == '`' && lang.backtickStrings)) {
      final start = i;
      final quote = ch;
      i++;
      while (i < source.length) {
        final c = source[i];
        if (c == r'\') {
          i += 2; // skip the escaped character
          continue;
        }
        if (c == quote) {
          i++;
          break;
        }
        if (c == '\n' && !lang.multilineStrings) break; // unterminated
        i++;
      }
      if (i > source.length) i = source.length;
      flush();
      tokens.add(_Tok(source.substring(start, i), _TokKind.string));
      continue;
    }

    // Numbers — but not when the digits continue an identifier (`foo1`).
    if (_isDigit(ch) &&
        (plain.isEmpty || !_isIdentPart(plain.toString()[plain.length - 1]))) {
      final start = i;
      final digits = StringBuffer();
      i++;
      digits.write(ch);
      while (i < source.length) {
        final c = source[i];
        final hexMode = digits.length > 1 &&
            (digits.toString().startsWith('0x') ||
                digits.toString().startsWith('0X'));
        final ok = _isDigit(c) ||
            c == '.' ||
            c == '_' ||
            ((c == 'x' || c == 'X') && digits.toString() == '0') ||
            (hexMode && RegExp('[0-9a-fA-F]').hasMatch(c));
        if (!ok) break;
        digits.write(c);
        i++;
      }
      flush();
      tokens.add(_Tok(source.substring(start, i), _TokKind.number));
      continue;
    }

    // Identifiers / keywords / calls / types.
    if (_isIdentStart(ch)) {
      final start = i;
      i++;
      while (i < source.length && _isIdentPart(source[i])) {
        i++;
      }
      final word = source.substring(start, i);

      // What follows: `(` → function call, `:` → css/yaml key.
      var j = i;
      while (j < source.length && (source[j] == ' ' || source[j] == '\t')) {
        j++;
      }
      final isCall = j < source.length && source[j] == '(';
      final isKey = lang.colonKeys && j < source.length && source[j] == ':';

      var kind = _TokKind.text;
      if (lang.keywords.contains(word)) {
        kind = _TokKind.keyword;
      } else if (lang.builtins.contains(word)) {
        kind = _TokKind.builtin;
      } else if (isCall) {
        kind = _TokKind.function;
      } else if (lang.types.contains(word) ||
          (lang.uppercaseTypes && _startsWithUpper(word))) {
        kind = _TokKind.type;
      } else if (isKey) {
        kind = _TokKind.builtin;
      }

      if (kind == _TokKind.text) {
        plain.write(word);
      } else {
        flush();
        tokens.add(_Tok(word, kind));
      }
      continue;
    }

    // Markup tag names (`<div`, `</div`).
    if (lang.markupTags && ch == '<') {
      var j = i + 1;
      if (j < source.length && source[j] == '/') j++;
      if (j < source.length && _isIdentStart(source[j])) {
        plain.write(source.substring(i, j));
        flush();
        final start = j;
        while (j < source.length && _isIdentPart(source[j])) {
          j++;
        }
        tokens.add(_Tok(source.substring(start, j), _TokKind.markupTag));
        i = j;
        continue;
      }
    }

    plain.write(ch);
    i++;
  }

  flush();
  return tokens;
}

bool _startsWithUpper(String word) =>
    word.isNotEmpty && word.codeUnitAt(0) >= 0x41 && word.codeUnitAt(0) <= 0x5A;

/// Per-language tables: keywords, builtins, types and comment/string syntax.
class Language {
  final Set<String> keywords;
  final Set<String> builtins;
  final Set<String> types;
  final String? lineComment;
  final String? blockCommentStart;
  final String? blockCommentEnd;
  final bool tripleQuotes;
  final bool backtickStrings;
  final bool multilineStrings;
  final bool markupTags;
  final bool colonKeys;
  final bool uppercaseTypes;

  const Language({
    this.keywords = const {},
    this.builtins = const {},
    this.types = const {},
    this.lineComment,
    this.blockCommentStart,
    this.blockCommentEnd,
    this.tripleQuotes = false,
    this.backtickStrings = false,
    this.multilineStrings = false,
    this.markupTags = false,
    this.colonKeys = false,
    this.uppercaseTypes = true,
  });

  static Language forName(String name) {
    final id = name.trim().toLowerCase();
    return _languages[id] ?? _languages[id.split('-').first] ?? const Language();
  }
}

// ---------------------------------------------------------------------------
// Keyword tables

const _cFamilyControl = {
  'if', 'else', 'for', 'while', 'do', 'switch', 'case', 'break', 'continue',
  'return', 'try', 'catch', 'finally', 'throw', 'new', 'true', 'false',
  'null', 'import', 'export', 'from',
};

const _dartKeywords = {
  ..._cFamilyControl,
  'abstract', 'as', 'assert', 'async', 'await', 'base', 'class', 'const',
  'covariant', 'deferred', 'dynamic', 'enum', 'extends', 'extension',
  'external', 'factory', 'final', 'get', 'hide', 'implements', 'in',
  'interface', 'is', 'late', 'library', 'mixin', 'on', 'operator', 'part',
  'required', 'rethrow', 'sealed', 'set', 'show', 'static', 'super', 'sync',
  'this', 'typedef', 'var', 'void', 'with', 'yield',
};

const _dartBuiltins = {'print', 'debugPrint', 'setState'};

const _dartTypes = {
  'int', 'double', 'num', 'bool', 'String', 'List', 'Map', 'Set', 'Object',
  'Future', 'Stream', 'Iterable', 'StringBuffer', 'Duration', 'DateTime',
  'Exception', 'Error', 'dynamic', 'void',
};

const _pythonKeywords = {
  'and', 'as', 'assert', 'async', 'await', 'break', 'class', 'continue',
  'def', 'del', 'elif', 'else', 'except', 'False', 'finally', 'for', 'from',
  'global', 'if', 'import', 'in', 'is', 'lambda', 'None', 'nonlocal', 'not',
  'or', 'pass', 'raise', 'return', 'True', 'try', 'while', 'with', 'yield',
  'match', 'case',
};

const _pythonBuiltins = {
  'print', 'len', 'range', 'str', 'int', 'float', 'list', 'dict', 'set',
  'tuple', 'bool', 'open', 'type', 'isinstance', 'super', 'zip',
  'enumerate', 'map', 'filter', 'reduce', 'sum', 'min', 'max', 'abs',
  'sorted', 'any', 'all', 'format', 'input', 'repr', 'bytes', 'frozenset',
  'round', 'hash', 'id', 'iter', 'next', 'object',
};

const _jsKeywords = {
  ..._cFamilyControl,
  'var', 'let', 'const', 'function', 'class', 'extends', 'super', 'this',
  'typeof', 'instanceof', 'in', 'of', 'delete', 'yield', 'async', 'await',
  'default', 'undefined', 'static', 'get', 'set',
};

const _jsBuiltins = {
  'console', 'window', 'document', 'JSON', 'Math', 'Date', 'Promise',
  'Array', 'Object', 'String', 'Number', 'Boolean', 'RegExp', 'Error',
  'Map', 'Set', 'Symbol', 'fetch', 'setTimeout', 'setInterval', 'require',
  'module', 'exports', 'alert',
};

const _javaKeywords = {
  ..._cFamilyControl,
  'public', 'private', 'protected', 'static', 'final', 'abstract', 'class',
  'interface', 'extends', 'implements', 'enum', 'package', 'this', 'super',
  'instanceof', 'synchronized', 'volatile', 'transient', 'native',
  'strictfp', 'throws', 'void', 'byte', 'short', 'long', 'float', 'double',
  'char', 'boolean',
};

const _javaBuiltins = {
  'System', 'out', 'println', 'Integer', 'Double', 'Float', 'Long',
  'Boolean', 'Character', 'Object', 'Class', 'Math', 'Arrays', 'List',
  'ArrayList', 'HashMap', 'HashSet', 'Map', 'Set', 'Optional', 'Scanner',
  'Thread', 'Runnable', 'StringBuilder',
};

const _goKeywords = {
  ..._cFamilyControl,
  'func', 'package', 'type', 'struct', 'interface', 'map', 'chan', 'go',
  'select', 'defer', 'range', 'fallthrough', 'nil', 'var', 'const',
};

const _goBuiltins = {
  'make', 'new', 'len', 'cap', 'append', 'copy', 'delete', 'panic',
  'recover', 'print', 'println', 'fmt',
};

const _goTypes = {
  'string', 'int', 'int8', 'int16', 'int32', 'int64', 'uint', 'uint8',
  'uint32', 'uint64', 'byte', 'rune', 'float32', 'float64', 'bool',
  'error', 'any',
};

const _cKeywords = {
  ..._cFamilyControl,
  'struct', 'union', 'enum', 'typedef', 'static', 'extern', 'const',
  'inline', 'virtual', 'override', 'public', 'private', 'protected',
  'class', 'namespace', 'using', 'template', 'sizeof', 'goto', 'nullptr',
  'operator',
};

const _cBuiltins = {
  'printf', 'scanf', 'malloc', 'free', 'memcpy', 'memset', 'std', 'cout',
  'cin', 'endl', 'vector',
};

const _cTypes = {
  'int', 'char', 'float', 'double', 'long', 'short', 'unsigned', 'void',
  'bool', 'size_t', 'auto',
};

const _csharpKeywords = {
  ..._cFamilyControl,
  'using', 'namespace', 'public', 'private', 'protected', 'internal',
  'static', 'readonly', 'class', 'struct', 'interface', 'enum', 'virtual',
  'override', 'abstract', 'sealed', 'this', 'base', 'foreach', 'lock',
  'ref', 'out', 'is', 'as', 'typeof', 'var', 'async', 'await', 'get',
  'set', 'value', 'void',
};

const _csharpBuiltins = {
  'Console', 'WriteLine', 'ReadLine', 'Int32', 'Double', 'Boolean',
  'Object', 'Math', 'List', 'Dictionary', 'HashSet', 'Task', 'String',
};

const _kotlinKeywords = {
  ..._cFamilyControl,
  'fun', 'val', 'class', 'object', 'data', 'sealed', 'companion', 'init',
  'constructor', 'vararg', 'when', 'by', 'lazy', 'lateinit', 'override',
  'open', 'internal', 'suspend', 'inline', 'reified', 'it', 'is', 'in',
  'out', 'as',
};

const _kotlinBuiltins = {
  'println', 'print', 'listOf', 'mapOf', 'setOf', 'mutableListOf',
  'arrayOf', 'forEach', 'sumOf',
};

const _kotlinTypes = {
  'Int', 'Long', 'Short', 'Byte', 'Double', 'Float', 'Char', 'Boolean',
  'String', 'List', 'Map', 'Set', 'Array', 'Any', 'Unit', 'Nothing',
  'Pair',
};

const _rustKeywords = {
  ..._cFamilyControl,
  'fn', 'let', 'mut', 'const', 'static', 'struct', 'enum', 'trait', 'impl',
  'match', 'use', 'pub', 'mod', 'crate', 'self', 'super', 'as', 'ref',
  'move', 'async', 'await', 'dyn', 'where', 'unsafe', 'loop',
};

const _rustBuiltins = {
  'println', 'print', 'vec', 'format', 'panic', 'assert', 'Some', 'None',
  'Ok', 'Err', 'unwrap', 'expect',
};

const _rustTypes = {
  'i8', 'i16', 'i32', 'i64', 'i128', 'u8', 'u16', 'u32', 'u64', 'u128',
  'usize', 'isize', 'f32', 'f64', 'bool', 'char', 'str', 'String', 'Vec',
  'Option', 'Result', 'Box', 'Rc', 'Arc', 'HashMap',
};

const _phpKeywords = {
  ..._cFamilyControl,
  'function', 'class', 'interface', 'trait', 'extends', 'implements',
  'public', 'private', 'protected', 'static', 'const', 'clone', 'elseif',
  'foreach', 'namespace', 'use', 'require', 'include', 'echo', 'array',
  'isset', 'unset', 'global', ' instanceof',
};

const _phpBuiltins = {
  'count', 'strlen', 'implode', 'explode', 'array_map', 'array_filter',
  'array_merge', 'in_array',
};

const _rubyKeywords = {
  'def', 'end', 'class', 'module', 'if', 'elsif', 'else', 'unless', 'case',
  'when', 'while', 'until', 'for', 'do', 'begin', 'rescue', 'ensure',
  'raise', 'return', 'yield', 'break', 'next', 'require',
  'require_relative', 'attr_accessor', 'attr_reader', 'attr_writer',
  'self', 'super', 'true', 'false', 'nil', 'and', 'or', 'not', 'then',
};

const _rubyBuiltins = {'puts', 'print', 'p', 'gets', 'lambda', 'proc'};

const _bashKeywords = {
  'if', 'then', 'else', 'elif', 'fi', 'for', 'while', 'until', 'do', 'done',
  'case', 'esac', 'function', 'return', 'local', 'export', 'readonly',
  'declare', 'shift', 'exit', 'source', 'alias', 'in',
};

const _bashBuiltins = {
  'echo', 'printf', 'read', 'cd', 'ls', 'pwd', 'cat', 'grep', 'sed', 'awk',
  'cut', 'sort', 'uniq', 'head', 'tail', 'find', 'xargs', 'chmod', 'chown',
  'mkdir', 'rmdir', 'rm', 'cp', 'mv', 'ln', 'tar', 'zip', 'unzip', 'curl',
  'wget', 'ssh', 'scp', 'git', 'sudo', 'apt', 'apt-get', 'npm', 'node',
  'python', 'pip', 'docker', 'systemctl',
};

const _sqlKeywords = {
  'SELECT', 'FROM', 'WHERE', 'AND', 'OR', 'NOT', 'NULL', 'IS', 'IN',
  'LIKE', 'BETWEEN', 'INSERT', 'INTO', 'VALUES', 'UPDATE', 'SET', 'DELETE',
  'CREATE', 'TABLE', 'ALTER', 'DROP', 'INDEX', 'VIEW', 'JOIN', 'INNER',
  'LEFT', 'RIGHT', 'OUTER', 'FULL', 'ON', 'AS', 'ORDER', 'BY', 'GROUP',
  'HAVING', 'LIMIT', 'OFFSET', 'DISTINCT', 'UNION', 'ALL', 'EXISTS',
  'CASE', 'WHEN', 'THEN', 'ELSE', 'END', 'PRIMARY', 'KEY', 'FOREIGN',
  'REFERENCES', 'DEFAULT', 'CONSTRAINT', 'UNIQUE', 'CHECK',
};

const _sqlTypes = {
  'INT', 'INTEGER', 'BIGINT', 'SMALLINT', 'SERIAL', 'VARCHAR', 'CHAR',
  'TEXT', 'BOOLEAN', 'BOOL', 'DATE', 'TIMESTAMP', 'TIMESTAMPTZ', 'DECIMAL',
  'NUMERIC', 'REAL', 'FLOAT', 'DOUBLE', 'PRECISION', 'JSON', 'JSONB',
  'UUID', 'BYTEA',
};

const _jsonKeywords = {'true', 'false', 'null'};

const _yamlKeywords = {'true', 'false', 'null', 'yes', 'no', 'on', 'off'};

const _cssKeywords = {
  'important', 'media', 'keyframes', 'import', 'from', 'to', 'and', 'not',
  'only', 'supports', '@media', '@import',
};

const Map<String, Language> _languages = {
  'dart': Language(
    keywords: _dartKeywords,
    builtins: _dartBuiltins,
    types: _dartTypes,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
    multilineStrings: true,
  ),
  'python': Language(
    keywords: _pythonKeywords,
    builtins: _pythonBuiltins,
    types: {'self', 'cls'},
    lineComment: '#',
    tripleQuotes: true,
    multilineStrings: true,
    uppercaseTypes: false,
  ),
  'py': Language(
    keywords: _pythonKeywords,
    builtins: _pythonBuiltins,
    types: {'self', 'cls'},
    lineComment: '#',
    tripleQuotes: true,
    multilineStrings: true,
    uppercaseTypes: false,
  ),
  'javascript': Language(
    keywords: _jsKeywords,
    builtins: _jsBuiltins,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
    backtickStrings: true,
    multilineStrings: true,
  ),
  'js': Language(
    keywords: _jsKeywords,
    builtins: _jsBuiltins,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
    backtickStrings: true,
    multilineStrings: true,
  ),
  'jsx': Language(
    keywords: _jsKeywords,
    builtins: _jsBuiltins,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
    backtickStrings: true,
    multilineStrings: true,
  ),
  'node': Language(
    keywords: _jsKeywords,
    builtins: _jsBuiltins,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
    backtickStrings: true,
    multilineStrings: true,
  ),
  'typescript': Language(
    keywords: {..._jsKeywords, 'type', 'interface', 'enum', 'namespace',
      'declare', 'readonly', 'keyof', 'infer'},
    builtins: _jsBuiltins,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
    backtickStrings: true,
    multilineStrings: true,
  ),
  'ts': Language(
    keywords: {..._jsKeywords, 'type', 'interface', 'enum', 'namespace',
      'declare', 'readonly', 'keyof', 'infer'},
    builtins: _jsBuiltins,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
    backtickStrings: true,
    multilineStrings: true,
  ),
  'tsx': Language(
    keywords: {..._jsKeywords, 'type', 'interface', 'enum', 'namespace',
      'declare', 'readonly', 'keyof', 'infer'},
    builtins: _jsBuiltins,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
    backtickStrings: true,
    multilineStrings: true,
  ),
  'java': Language(
    keywords: _javaKeywords,
    builtins: _javaBuiltins,
    types: _cTypes,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
  ),
  'go': Language(
    keywords: _goKeywords,
    builtins: _goBuiltins,
    types: _goTypes,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
  ),
  'golang': Language(
    keywords: _goKeywords,
    builtins: _goBuiltins,
    types: _goTypes,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
  ),
  'c': Language(
    keywords: _cKeywords,
    builtins: _cBuiltins,
    types: _cTypes,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
  ),
  'cpp': Language(
    keywords: _cKeywords,
    builtins: _cBuiltins,
    types: _cTypes,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
  ),
  'c++': Language(
    keywords: _cKeywords,
    builtins: _cBuiltins,
    types: _cTypes,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
  ),
  'csharp': Language(
    keywords: _csharpKeywords,
    builtins: _csharpBuiltins,
    types: _cTypes,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
  ),
  'cs': Language(
    keywords: _csharpKeywords,
    builtins: _csharpBuiltins,
    types: _cTypes,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
  ),
  'kotlin': Language(
    keywords: _kotlinKeywords,
    builtins: _kotlinBuiltins,
    types: _kotlinTypes,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
  ),
  'rust': Language(
    keywords: _rustKeywords,
    builtins: _rustBuiltins,
    types: _rustTypes,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
  ),
  'php': Language(
    keywords: _phpKeywords,
    builtins: _phpBuiltins,
    lineComment: '//',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
  ),
  'ruby': Language(
    keywords: _rubyKeywords,
    builtins: _rubyBuiltins,
    lineComment: '#',
    uppercaseTypes: false,
  ),
  'rb': Language(
    keywords: _rubyKeywords,
    builtins: _rubyBuiltins,
    lineComment: '#',
    uppercaseTypes: false,
  ),
  'bash': Language(
    keywords: _bashKeywords,
    builtins: _bashBuiltins,
    lineComment: '#',
    uppercaseTypes: false,
  ),
  'sh': Language(
    keywords: _bashKeywords,
    builtins: _bashBuiltins,
    lineComment: '#',
    uppercaseTypes: false,
  ),
  'shell': Language(
    keywords: _bashKeywords,
    builtins: _bashBuiltins,
    lineComment: '#',
    uppercaseTypes: false,
  ),
  'zsh': Language(
    keywords: _bashKeywords,
    builtins: _bashBuiltins,
    lineComment: '#',
    uppercaseTypes: false,
  ),
  'sql': Language(
    keywords: _sqlKeywords,
    types: _sqlTypes,
    lineComment: '--',
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
    uppercaseTypes: false,
  ),
  'json': Language(
    keywords: _jsonKeywords,
    uppercaseTypes: false,
  ),
  'yaml': Language(
    keywords: _yamlKeywords,
    lineComment: '#',
    colonKeys: true,
    uppercaseTypes: false,
  ),
  'yml': Language(
    keywords: _yamlKeywords,
    lineComment: '#',
    colonKeys: true,
    uppercaseTypes: false,
  ),
  'toml': Language(
    keywords: {'true', 'false'},
    lineComment: '#',
    colonKeys: true,
    uppercaseTypes: false,
  ),
  'html': Language(
    blockCommentStart: '<!--',
    blockCommentEnd: '-->',
    markupTags: true,
    uppercaseTypes: false,
  ),
  'xml': Language(
    blockCommentStart: '<!--',
    blockCommentEnd: '-->',
    markupTags: true,
    uppercaseTypes: false,
  ),
  'css': Language(
    keywords: _cssKeywords,
    blockCommentStart: '/*',
    blockCommentEnd: '*/',
    colonKeys: true,
    uppercaseTypes: false,
  ),
};
