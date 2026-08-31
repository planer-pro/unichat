import 'package:json_annotation/json_annotation.dart';

part 'api_models.g.dart';

/// Request body for the OpenAI-compatible `chat/completions` endpoint used by
/// both GLM (BigModel) and OpenRouter.
@JsonSerializable()
class ChatCompletionRequest {
  final String model;
  final List<ApiChatMessage> messages;

  @JsonKey(includeIfNull: false)
  final bool? stream;

  ChatCompletionRequest({
    required this.model,
    required this.messages,
    this.stream,
  });

  Map<String, dynamic> toJson() => _$ChatCompletionRequestToJson(this);
}

/// A single message exchanged with the API. [content] is nullable because
/// OpenRouter reasoning models legitimately emit `content: null` deltas.
@JsonSerializable()
class ApiChatMessage {
  final String role;
  final String? content;

  ApiChatMessage({
    required this.role,
    this.content,
  });

  factory ApiChatMessage.fromJson(Map<String, dynamic> json) =>
      _$ApiChatMessageFromJson(json);

  Map<String, dynamic> toJson() => _$ApiChatMessageToJson(this);
}

@JsonSerializable()
class ChatCompletionResponse {
  final String? id;
  final String? object;
  final int? created;
  final String? model;
  final List<ChatChoice>? choices;
  final TokenUsage? usage;

  ChatCompletionResponse({
    this.id,
    this.object,
    this.created,
    this.model,
    this.choices,
    this.usage,
  });

  factory ChatCompletionResponse.fromJson(Map<String, dynamic> json) =>
      _$ChatCompletionResponseFromJson(json);

  List<ChatChoice> get choiceList => choices ?? const <ChatChoice>[];
}

@JsonSerializable()
class ChatChoice {
  final int index;
  final ApiChatMessage message;

  @JsonKey(name: 'finish_reason')
  final String? finishReason;

  ChatChoice({
    required this.index,
    required this.message,
    this.finishReason,
  });

  factory ChatChoice.fromJson(Map<String, dynamic> json) =>
      _$ChatChoiceFromJson(json);
}

@JsonSerializable()
class TokenUsage {
  @JsonKey(name: 'prompt_tokens')
  final int promptTokens;

  @JsonKey(name: 'completion_tokens')
  final int completionTokens;

  @JsonKey(name: 'total_tokens')
  final int totalTokens;

  TokenUsage({
    this.promptTokens = 0,
    this.completionTokens = 0,
    this.totalTokens = 0,
  });

  factory TokenUsage.fromJson(Map<String, dynamic> json) =>
      _$TokenUsageFromJson(json);
}

/// Error envelope: `{"error": {"code": ..., "message": ..., "type": ...}}`.
/// BigModel omits `type` and sends `code` as either int or String, so every
/// field is nullable and [code] is kept as a plain [Object].
@JsonSerializable()
class ApiErrorResponse {
  final ApiError? error;

  ApiErrorResponse({this.error});

  factory ApiErrorResponse.fromJson(Map<String, dynamic> json) =>
      _$ApiErrorResponseFromJson(json);
}

@JsonSerializable()
class ApiError {
  final String? message;
  final String? type;
  final Object? code;

  ApiError({this.message, this.type, this.code});

  factory ApiError.fromJson(Map<String, dynamic> json) =>
      _$ApiErrorFromJson(json);
}
