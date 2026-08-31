/// Provider catalog: everything the app knows about the supported chat API
/// providers (GLM / BigModel and OpenRouter). Both speak the OpenAI-compatible
/// `chat/completions` protocol, so they differ only by endpoints, auth
/// headers, env variable and the built-in fallback model list.
library;

enum AppProvider { glm, openrouter }

class ModelInfo {
  final String id;
  final String name;
  final int? contextLength;

  const ModelInfo({
    required this.id,
    required this.name,
    this.contextLength,
  });
}

class ProviderDefinition {
  final AppProvider id;
  final String label;

  /// POST target for chat completions.
  final String chatUrl;

  /// GET target for the model list.
  final String modelsUrl;

  /// Alternative POST target billed against a GLM Coding Plan subscription
  /// instead of the pay-as-you-go balance. Null when the provider has no
  /// such channel.
  final String? codingChatUrl;

  final String defaultModel;
  final String envKey;

  /// Endpoint used to live-check an API key (sent with the Bearer header).
  /// Defaults to [modelsUrl] when null; OpenRouter overrides it because its
  /// models endpoint is public and would accept any key.
  final String? keyCheckUrl;

  /// Static list used when the network and the cache are both unavailable.
  final List<ModelInfo> fallbackModels;

  /// Whether the models endpoint requires an Authorization header.
  final bool modelsRequireAuth;

  const ProviderDefinition({
    required this.id,
    required this.label,
    required this.chatUrl,
    required this.modelsUrl,
    required this.defaultModel,
    this.codingChatUrl,
    required this.envKey,
    this.keyCheckUrl,
    required this.fallbackModels,
    this.modelsRequireAuth = false,
  });

  String get keyValidationUrl => keyCheckUrl ?? modelsUrl;

  Map<String, String> authHeaders(String apiKey) {
    final headers = <String, String>{
      'Authorization': 'Bearer $apiKey',
      'Content-Type': 'application/json',
    };
    if (id == AppProvider.openrouter) {
      // Optional attribution headers recommended by OpenRouter.
      headers['HTTP-Referer'] = 'https://github.com/unichat-app';
      headers['X-Title'] = 'UniChat';
    }
    return headers;
  }
}

const String glmDefaultModel = 'glm-5.3';
const String openRouterDefaultModel = 'z-ai/glm-5.3';

const List<ModelInfo> glmFallbackModels = [
  ModelInfo(id: 'glm-5.3', name: 'GLM 5.3'),
  ModelInfo(id: 'glm-5.3-flash', name: 'GLM 5.3 Flash'),
  ModelInfo(id: 'glm-5.2', name: 'GLM 5.2'),
  ModelInfo(id: 'glm-5.1', name: 'GLM 5.1'),
  ModelInfo(id: 'glm-5', name: 'GLM 5'),
  ModelInfo(id: 'glm-5-turbo', name: 'GLM 5 Turbo'),
  ModelInfo(id: 'glm-4.7', name: 'GLM 4.7'),
  ModelInfo(id: 'glm-4.6', name: 'GLM 4.6'),
  ModelInfo(id: 'glm-4.5', name: 'GLM 4.5'),
  ModelInfo(id: 'glm-4.5-air', name: 'GLM 4.5 Air'),
];

const List<ModelInfo> openRouterFallbackModels = [
  ModelInfo(id: 'z-ai/glm-5.3', name: 'GLM 5.3 (Z.ai)'),
  ModelInfo(id: 'z-ai/glm-5.3-flash', name: 'GLM 5.3 Flash (Z.ai)'),
  ModelInfo(id: 'z-ai/glm-5.2', name: 'GLM 5.2 (Z.ai)'),
  ModelInfo(id: 'z-ai/glm-5.2:free', name: 'GLM 5.2 Free (Z.ai)'),
  ModelInfo(id: 'openai/gpt-5.6-luna', name: 'GPT 5.6 Luna (OpenAI)'),
  ModelInfo(id: 'openai/gpt-5.5', name: 'GPT 5.5 (OpenAI)'),
  ModelInfo(id: 'openai/gpt-5.4', name: 'GPT 5.4 (OpenAI)'),
  ModelInfo(id: 'openai/gpt-5.1', name: 'GPT 5.1 (OpenAI)'),
  ModelInfo(id: 'openai/gpt-5-mini', name: 'GPT 5 Mini (OpenAI)'),
  ModelInfo(id: 'anthropic/claude-opus-5', name: 'Claude Opus 5 (Anthropic)'),
  ModelInfo(id: 'anthropic/claude-sonnet-5', name: 'Claude Sonnet 5 (Anthropic)'),
  ModelInfo(id: 'anthropic/claude-haiku-4.5', name: 'Claude Haiku 4.5 (Anthropic)'),
  ModelInfo(id: 'google/gemini-3.7-flash', name: 'Gemini 3.7 Flash (Google)'),
  ModelInfo(id: 'google/gemini-3.5-flash', name: 'Gemini 3.5 Flash (Google)'),
  ModelInfo(id: 'google/gemini-2.5-pro', name: 'Gemini 2.5 Pro (Google)'),
  ModelInfo(id: 'deepseek/deepseek-v4-pro', name: 'DeepSeek V4 Pro'),
  ModelInfo(id: 'deepseek/deepseek-chat', name: 'DeepSeek Chat'),
  ModelInfo(id: 'x-ai/grok-4.6', name: 'Grok 4.6 (xAI)'),
  ModelInfo(id: 'x-ai/grok-4.5', name: 'Grok 4.5 (xAI)'),
  ModelInfo(id: 'qwen/qwen3.8-max', name: 'Qwen 3.8 Max (Alibaba)'),
  ModelInfo(id: 'moonshotai/kimi-k3', name: 'Kimi K3 (Moonshot)'),
  ModelInfo(id: 'minimax/minimax-m3', name: 'MiniMax M3'),
  ModelInfo(id: 'meta-llama/llama-4-maverick', name: 'Llama 4 Maverick (Meta)'),
  ModelInfo(id: 'mistralai/mistral-large-2512', name: 'Mistral Large 2512'),
];

class ProviderCatalog {
  static const Map<AppProvider, ProviderDefinition> _definitions = {
    AppProvider.glm: ProviderDefinition(
      id: AppProvider.glm,
      label: 'GLM (BigModel)',
      chatUrl: 'https://open.bigmodel.cn/api/paas/v4/chat/completions',
      modelsUrl: 'https://open.bigmodel.cn/api/paas/v4/models',
      codingChatUrl:
          'https://open.bigmodel.cn/api/coding/paas/v4/chat/completions',
      defaultModel: glmDefaultModel,
      envKey: 'GLM_API_KEY',
      fallbackModels: glmFallbackModels,
      modelsRequireAuth: true,
    ),
    AppProvider.openrouter: ProviderDefinition(
      id: AppProvider.openrouter,
      label: 'OpenRouter',
      chatUrl: 'https://openrouter.ai/api/v1/chat/completions',
      modelsUrl: 'https://openrouter.ai/api/v1/models',
      defaultModel: openRouterDefaultModel,
      envKey: 'OPENROUTER_API_KEY',
      keyCheckUrl: 'https://openrouter.ai/api/v1/auth/key',
      fallbackModels: openRouterFallbackModels,
    ),
  };

  static ProviderDefinition of(AppProvider provider) =>
      _definitions[provider]!;

  static List<ProviderDefinition> get all =>
      List.unmodifiable(_definitions.values);
}
