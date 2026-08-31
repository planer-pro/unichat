import 'dart:async';
import 'dart:convert';

/// Transforms a raw byte stream of Server-Sent Events into the decoded
/// payload of each `data:` field.
///
/// Correctly handles the failure modes of naive per-chunk parsing:
///  * UTF-8 multibyte characters split across network chunks (the chunked
///    [utf8.decoder] buffers incomplete sequences),
///  * `data:` lines split across chunks ([LineSplitter] buffers partial
///    lines),
///  * CRLF line endings,
///  * multiple `data:` lines belonging to one event (joined with `\n` per
///    the SSE spec),
///  * comment lines (`:` prefix) and non-data fields (`event:`, `id:`,
///    `retry:`), which are ignored,
///  * the `[DONE]` sentinel, which closes the stream.
class SseDataDecoder extends StreamTransformerBase<List<int>, String> {
  const SseDataDecoder();

  @override
  Stream<String> bind(Stream<List<int>> stream) async* {
    final dataLines = <String>[];

    await for (final line in stream
        .transform(utf8.decoder)
        .transform(const LineSplitter())) {
      if (line.isEmpty) {
        // Blank line: end of the current event.
        if (dataLines.isNotEmpty) {
          yield dataLines.join('\n');
          dataLines.clear();
        }
        continue;
      }
      if (line.startsWith(':')) continue; // comment / keep-alive

      final colon = line.indexOf(':');
      final field = colon == -1 ? line : line.substring(0, colon);
      var value = colon == -1 ? '' : line.substring(colon + 1);
      if (value.startsWith(' ')) value = value.substring(1);

      if (field != 'data') continue; // event:, id:, retry: — ignored

      if (value == '[DONE]') {
        if (dataLines.isNotEmpty) {
          yield dataLines.join('\n');
          dataLines.clear();
        }
        return;
      }
      if (value.isNotEmpty) dataLines.add(value);
    }
    // Stream ended without a trailing blank line — flush the last event.
    if (dataLines.isNotEmpty) {
      yield dataLines.join('\n');
    }
  }
}
