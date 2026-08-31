import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Central accessor for environment variables.
///
/// Values are resolved from two sources (later wins):
///  1. the `.env` asset bundled with the app (see pubspec `assets:`),
///  2. `~/.config/unichat/env` — a user-writable override file that makes it
///     possible to rotate API keys without rebuilding the package.
class EnvService {
  static const String _userEnvRelativePath = '.config/unichat/env';

  static final Map<String, String> _userEnv = {};
  static bool _initialized = false;

  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      await dotenv.load(fileName: '.env');
    } catch (_) {
      // Missing .env asset is not fatal: keys may come from the user file.
    }

    try {
      final home = Platform.environment['HOME'];
      if (home != null) {
        final file = File('$home/$_userEnvRelativePath');
        if (await file.exists()) {
          await _loadUserFile(file);
        }
      }
    } catch (_) {
      // Desktop-only convenience; ignore any IO problems.
    }
  }

  static Future<void> _loadUserFile(File file) async {
    final lines = await file.readAsLines();
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final eq = line.indexOf('=');
      if (eq <= 0) continue;
      final key = line.substring(0, eq).trim();
      var value = line.substring(eq + 1).trim();
      if (value.length >= 2) {
        final first = value[0];
        final last = value[value.length - 1];
        if ((first == '"' && last == '"') || (first == "'" && last == "'")) {
          value = value.substring(1, value.length - 1);
        }
      }
      _userEnv[key] = value;
    }
  }

  /// Returns the value for [key] or an empty string when not configured.
  static String get(String key) => _userEnv[key] ?? _fromDotenv(key);

  /// `dotenv.env` throws [NotInitializedError] when the asset failed to load
  /// (or in tests that never loaded it) — treat that as "not configured"
  /// instead of crashing every key lookup.
  static String _fromDotenv(String key) {
    try {
      return dotenv.env[key] ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Visible for tests.
  static void resetForTest() {
    _userEnv.clear();
    _initialized = false;
  }
}
