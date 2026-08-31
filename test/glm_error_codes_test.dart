import 'package:flutter_test/flutter_test.dart';

import 'package:unichat/services/glm_error_codes.dart';

void main() {
  test('maps known codes — string or int — to English', () {
    expect(localizedGlmError('1113'), contains('balance'));
    expect(localizedGlmError(1301), contains('flagged'));
    expect(localizedGlmError(' 1211 '), contains('not exist'));
  });

  test('returns null for unknown or missing codes', () {
    expect(localizedGlmError('9999'), isNull);
    expect(localizedGlmError(null), isNull);
    // OpenRouter-style HTTP codes must never hit the GLM table.
    expect(localizedGlmError(401), isNull);
    expect(localizedGlmError('402'), isNull);
  });
}
