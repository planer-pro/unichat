/// GLM (BigModel) reports failures as `{"error": {"code": "...", "message": "..."}}`
/// with the message written in Chinese. The app UI is English, so map the
/// documented business error codes (docs.bigmodel.cn/cn/faq/api-code) to
/// English text; unmapped codes keep the provider's raw message.
library;

/// The account is in arrears: no pay-as-you-go balance and no resource pack.
/// A GLM Coding Plan subscription covers the coding endpoint instead
/// (`/api/coding/paas/v4`), so the caller can retry there.
const String glmCodeArrears = '1113';

/// GLM business codes where retrying after backoff can plausibly succeed.
/// Everything else (arrears, expired plans, quota caps) will keep failing.
const Set<String> glmRetryableCodes = {'1302', '1305'};

const Map<String, String> _glmErrorTexts = {
  '1000': 'Authentication failed. Check your API key.',
  '1001': 'The authentication header is missing. Check your API key.',
  '1003': 'The API token has expired. Generate a new one.',
  '1005': 'Two-factor authentication is enabled for this account; '
      'a secondary login is required.',
  '1113': 'Insufficient account balance. Top up at bigmodel.cn or use a '
      'GLM Coding Plan subscription.',
  '1200': 'The API call failed. Please retry.',
  '1210': 'Invalid API parameters. Please check the request.',
  '1211': 'This model does not exist. Check the model id.',
  '1212': 'This model does not support the requested call method.',
  '1213': 'A required parameter was not received correctly.',
  '1214': 'A request parameter is invalid. Please check the request.',
  '1215': 'Two mutually exclusive parameters were set at the same time.',
  '1220': 'You do not have access to this API.',
  '1221': 'This API has been retired.',
  '1222': 'This API does not exist.',
  '1230': 'The API call flow failed.',
  '1234': 'Network error on the provider side. Please contact support.',
  '1261': 'The prompt is too long for this model.',
  '1301': 'The content was flagged by the provider safety system. '
      'Please rephrase your message.',
  '1302': 'Rate limit reached. Please reduce the request frequency.',
  '1305': 'This model is currently overloaded. Please retry later.',
  '1308': 'A usage limit was reached. The quota resets automatically.',
  '1309': 'Your GLM Coding Plan subscription has expired. '
      'Renew it to continue.',
  '1310': 'The weekly or monthly usage limit was reached. '
      'The quota resets automatically.',
  '1311': 'Your current subscription plan does not include this model.',
  '1313': 'The account is rate-limited under the fair-use policy.',
  '1314': 'Your enterprise plan is no longer active. '
      'Contact your administrator.',
  '1315': 'This API key is restricted to enterprise coding plans. '
      'Create a regular API key.',
  '1316': 'The 5-hour usage limit was reached and the account balance is '
      'insufficient for overage. The quota resets automatically.',
  '1317': 'The 7-day usage limit was reached and the account balance is '
      'insufficient for overage. The quota resets automatically.',
  '1318': 'The 5-hour usage limit and the sub-account monthly cap were '
      'reached. Contact your administrator.',
  '1319': 'The 7-day usage limit and the sub-account monthly cap were '
      'reached. Contact your administrator.',
  '1320': 'The 5-hour usage limit and the enterprise monthly cap were '
      'reached. The quota resets automatically.',
  '1321': 'The 7-day usage limit and the enterprise monthly cap were '
      'reached. The quota resets automatically.',
};

/// English text for a GLM business error [code], or null when the code is
/// missing or not in the table. Accepts the code as sent by the provider —
/// usually a string, sometimes an int.
String? localizedGlmError(Object? code) {
  if (code == null) return null;
  return _glmErrorTexts[code.toString().trim()];
}
