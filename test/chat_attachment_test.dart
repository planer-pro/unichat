import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:unichat/models/chat_attachment.dart';

void main() {
  // 1x1 transparent PNG.
  final pngBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  );

  test('an image without an extension is detected by magic bytes', () {
    final attachment =
        ChatAttachment.fromBytes(name: 'screenshot', bytes: pngBytes);
    expect(attachment.isImage, isTrue);
    expect(attachment.mime, 'image/png');
    expect(attachment.base64Content, base64Encode(pngBytes));
  });

  test('a text file without an extension is folded by content', () {
    final attachment = ChatAttachment.fromBytes(
      name: 'notes',
      bytes: utf8.encode('just plain text'),
    );
    expect(attachment.isImage, isFalse);
    expect(attachment.isBinaryNote, isFalse);
    expect(attachment.textContent, 'just plain text');
  });

  test('invalid UTF-8 becomes a binary note, not prompt text', () {
    final bytes = List<int>.filled(64, 0xFF); // never valid UTF-8
    final attachment = ChatAttachment.fromBytes(
      name: 'archive.zip',
      bytes: bytes,
      fileSize: 123456,
    );
    expect(attachment.isImage, isFalse);
    expect(attachment.isBinaryNote, isTrue);
    expect(attachment.textContent, isNull);
    expect(attachment.byteSize, 123456);
  });

  test('unreadable (huge) files still attach as metadata', () {
    final attachment = ChatAttachment.fromBytes(
      name: 'video.mp4',
      bytes: null,
      fileSize: 900000000,
    );
    expect(attachment.isBinaryNote, isTrue);
    expect(attachment.mime, 'application/octet-stream');
    expect(attachment.byteSize, 900000000);
  });

  test('valid UTF-8 above the fold limit degrades to a note', () {
    final big = 'a' * (ChatAttachment.maxTextBytes + 1);
    final attachment = ChatAttachment.fromBytes(
      name: 'huge.log',
      bytes: utf8.encode(big),
      fileSize: big.length,
    );
    expect(attachment.isBinaryNote, isTrue);
    expect(attachment.byteSize, big.length);
  });
}
