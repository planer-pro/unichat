import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:unichat/services/sse_decoder.dart';

Future<List<String>> decode(List<List<int>> chunks) =>
    Stream<List<int>>.fromIterable(chunks)
        .transform(const SseDataDecoder())
        .toList();

void main() {
  test('decodes a simple event', () async {
    final out = await decode([utf8.encode('data: {"a":1}\n\n')]);
    expect(out, ['{"a":1}']);
  });

  test('reassembles events split across network chunks', () async {
    final out = await decode([
      utf8.encode('data: {"content"'),
      utf8.encode(':"hello"}\n'),
      utf8.encode('\n'),
    ]);
    expect(out, ['{"content":"hello"}']);
  });

  test('buffers multibyte UTF-8 split mid-character', () async {
    final bytes = utf8.encode('data: héllo\n\n');
    // 'data: h' is 7 bytes; index 7..8 are the two bytes of 'é'.
    final out = await decode([bytes.sublist(0, 8), bytes.sublist(8)]);
    expect(out, ['héllo']);
  });

  test('handles CRLF line endings', () async {
    final out = await decode([utf8.encode('data: one\r\n\r\ndata: two\r\n\r\n')]);
    expect(out, ['one', 'two']);
  });

  test('joins multiple data lines of one event with newlines', () async {
    final out = await decode([utf8.encode('data: line1\ndata: line2\n\n')]);
    expect(out, ['line1\nline2']);
  });

  test('ignores comments and non-data fields', () async {
    final out = await decode(
        [utf8.encode(': keep-alive\nevent: chunk\nid: 7\ndata: payload\n\n')]);
    expect(out, ['payload']);
  });

  test('stops at the [DONE] sentinel', () async {
    final out =
        await decode([utf8.encode('data: a\n\ndata: [DONE]\ndata: never\n\n')]);
    expect(out, ['a']);
  });

  test('flushes a trailing event without a blank line', () async {
    final out = await decode([utf8.encode('data: tail')]);
    expect(out, ['tail']);
  });

  test('emits nothing for an empty stream', () async {
    final out = await decode(const []);
    expect(out, isEmpty);
  });
}
