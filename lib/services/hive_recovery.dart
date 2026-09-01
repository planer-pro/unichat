import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Opens a Hive box that must not keep the app from starting. A corrupt box
/// file (a frame half-written when the process was killed, an entry saved by
/// an older build with unknown typeIds, …) makes `Hive.openBox` throw — if
/// that escaped `main()` the app would die before any window appeared. Here
/// the broken file is renamed to `<box>.hive.corrupt` (kept for inspection)
/// and a fresh empty box is opened in its place.
Future<Box<T>> openBoxRecoverably<T>(String name) async {
  Box<T>? opened;
  Object? openError;
  // Hive's _openBox also mirrors every failure into an orphaned completer
  // future nobody awaits — that copy surfaces as an unhandled zone error.
  // Keep it inside this guarded zone; the real one is handled below.
  await runZonedGuarded(
    () async {
      try {
        opened = await Hive.openBox<T>(name);
      } catch (error) {
        openError = error;
      }
    },
    (error, stackTrace) {},
  );
  final box = opened;
  if (box != null) return box;

  debugPrint(
    'unichat: box "$name" is unreadable ($openError); starting a fresh one',
  );
  try {
    // Hive.initFlutter points the boxes at the documents directory; the
    // failed open left no box in the registry, so the file can be moved.
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, '$name.hive'));
    if (await file.exists()) {
      await file.rename(p.join(dir.path, '$name.hive.corrupt'));
    }
  } catch (_) {
    // Moving the file failed (locked, gone, …) — fall back to Hive's own
    // delete so the retry still opens an empty box.
    try {
      await Hive.deleteBoxFromDisk(name);
    } catch (_) {}
  }
  return Hive.openBox<T>(name);
}
