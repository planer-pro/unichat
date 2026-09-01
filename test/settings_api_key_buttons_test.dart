import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:unichat/providers/config_provider.dart';
import 'package:unichat/screens/settings_screen.dart';
import 'package:unichat/services/api_key_validator.dart';

import 'fakes.dart';

/// Adapter answering every request with 200 — validation never hits the
/// network from this test.
class _OkAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<dynamic>? cancelFuture,
  ) async {
    return ResponseBody.fromString('{}', 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

const glmKey = 'a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6.AbCdEf0123456789';
const glmLabel = 'GLM (BigModel)';

Future<void> _pumpSettings(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        modelCatalogServiceProvider.overrideWithValue(NoopCatalogService()),
        apiKeyValidatorProvider.overrideWithValue(
          ApiKeyValidator(dio: Dio()..httpClientAdapter = _OkAdapter()),
        ),
      ],
      child: const MaterialApp(home: SettingsScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

/// The Settings screen has exactly one key field; read it through its
/// controller because the text is obscured (bullets on screen).
String fieldText(WidgetTester tester) =>
    tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text;

bool saveEnabled(WidgetTester tester) =>
    tester.widget<FilledButton>(find.bySubtype<FilledButton>()).enabled;

bool deleteEnabled(WidgetTester tester) =>
    tester.widget<OutlinedButton>(find.bySubtype<OutlinedButton>()).enabled;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'legacy_keys_imported': true});
  });

  testWidgets('Save key persists the typed key', (tester) async {
    await _pumpSettings(tester);

    await tester.enterText(find.byType(TextFormField), glmKey);
    await tester.pump();
    await tester.tap(find.text('Save key'));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('api_key_glm'), glmKey);
    expect(fieldText(tester), glmKey);
    expect(find.text('$glmLabel key saved'), findsOneWidget);
    // With a key stored, Delete becomes available.
    expect(deleteEnabled(tester), isTrue);
    // Let the SnackBar dismiss so no timer is left pending.
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Delete key wipes the stored key and the field', (tester) async {
    SharedPreferences.setMockInitialValues({
      'legacy_keys_imported': true,
      'api_key_glm': glmKey,
    });
    await _pumpSettings(tester);

    // The stored key is loaded into the field on start.
    expect(fieldText(tester), glmKey);

    await tester.tap(find.text('Delete key'));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('api_key_glm'), '');
    expect(fieldText(tester), '');
    expect(find.text('$glmLabel key deleted'), findsOneWidget);
    expect(deleteEnabled(tester), isFalse);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Save stays disabled for an empty field', (tester) async {
    await _pumpSettings(tester);

    expect(saveEnabled(tester), isFalse);
    expect(deleteEnabled(tester), isFalse);
  });

  testWidgets('typing does not persist the key without Save', (tester) async {
    await _pumpSettings(tester);

    await tester.enterText(find.byType(TextFormField), glmKey);
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('api_key_glm'), isNull);
  });
}
