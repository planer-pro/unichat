import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:path/path.dart' as p;

import 'package:unichat/services/hive_recovery.dart';

/// IEEE CRC-32, the checksum Hive puts at the end of every frame — a handmade
/// frame needs a valid one to reach value parsing instead of being treated as
/// a truncated file.
int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = (crc >> 1) ^ ((crc & 1) != 0 ? 0xEDB88320 : 0);
    }
  }
  return crc ^ 0xFFFFFFFF;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory home;

  setUp(() async {
    home = await Directory.systemTemp.createTemp('unichat_hive_test');
    Hive.init(home.path);
    // The recovery helper asks path_provider where the boxes live; point the
    // platform channel at the temp home so no real file is touched.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async =>
          call.method == 'getApplicationDocumentsDirectory' ? home.path : null,
    );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    await Hive.close();
    try {
      await home.delete(recursive: true);
    } catch (_) {}
  });

  test('a corrupt box file is moved aside and a fresh box opens', () async {
    // A frame with a valid CRC whose value is a list holding an element of an
    // unregistered object typeId — the exact shape that once kept the app from
    // opening. Hive recovers truncated files on its own; this one it throws on.
    final payload = <int>[
      0x01, 0x01, 0x78, // utf8 string key "x"
      0x0A, 0x01, 0x00, 0x00, 0x00, // list value with one element
      0x63, // element typeId 99 — never registered
    ];
    final bytes = BytesBuilder();
    final head = Uint8List(4)
      ..buffer.asByteData().setUint32(0, payload.length + 8, Endian.little);
    bytes.add(head);
    bytes.add(payload);
    final crc = Uint8List(4)
      ..buffer
          .asByteData()
          .setUint32(0, _crc32(bytes.toBytes()), Endian.little);
    bytes.add(crc);
    await File(p.join(home.path, 'chat_history.hive')).writeAsBytes(bytes.toBytes());

    final box = await openBoxRecoverably<int>('chat_history');

    expect(box.isEmpty, isTrue);
    expect(
      await File(p.join(home.path, 'chat_history.hive.corrupt')).exists(),
      isTrue,
      reason: 'the unreadable file must be kept for inspection, not deleted',
    );
    // The recovered box is usable.
    await box.put('k', 42);
    expect(box.get('k'), 42);
  });

  test('a healthy box round-trips through the same helper untouched', () async {
    final original = await openBoxRecoverably<String>('conversations');
    await original.put('id', 'hello');
    await original.close();

    final reopened = await openBoxRecoverably<String>('conversations');
    expect(reopened.get('id'), 'hello');
    expect(
      await File(p.join(home.path, 'conversations.hive.corrupt')).exists(),
      isFalse,
    );
  });
}
