import 'dart:convert';

import 'package:hive/hive.dart';

part 'chat_attachment.g.dart';

/// A file attached to a chat message. Either the plain-text content is
/// inlined (text files, folded into the outgoing prompt) or the raw bytes
/// are kept as base64 (images, sent as multimodal `image_url` parts).
@HiveType(typeId: 2)
class ChatAttachment {
  /// Size limits applied when attaching: images up to 5 MB, text up to 200 KB.
  static const int maxImageBytes = 5 * 1024 * 1024;
  static const int maxTextBytes = 200 * 1024;

  static const Map<String, String> imageMimes = {
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'gif': 'image/gif',
    'webp': 'image/webp',
    'bmp': 'image/bmp',
  };

  /// Everything else is treated as plain text.
  static const Map<String, String> textMimes = {
    'txt': 'text/plain',
    'md': 'text/markdown',
    'csv': 'text/csv',
    'json': 'application/json',
    'xml': 'application/xml',
    'html': 'text/html',
    'css': 'text/css',
    'yaml': 'text/yaml',
    'yml': 'text/yaml',
    'toml': 'text/plain',
    'log': 'text/plain',
    'dart': 'text/x-dart',
    'py': 'text/x-python',
    'js': 'text/javascript',
    'ts': 'text/typescript',
    'java': 'text/x-java',
    'kt': 'text/x-kotlin',
    'rs': 'text/rust',
    'go': 'text/x-go',
    'rb': 'text/x-ruby',
    'php': 'text/x-php',
    'c': 'text/x-c',
    'h': 'text/x-c',
    'cpp': 'text/x-c++',
    'sh': 'text/x-shellscript',
    'sql': 'application/sql',
  };

  @HiveField(0)
  final String name;

  @HiveField(1)
  final String mime;

  @HiveField(2)
  final String? textContent;

  @HiveField(3)
  final String? base64Content;

  const ChatAttachment({
    required this.name,
    required this.mime,
    this.textContent,
    this.base64Content,
  });

  bool get isImage =>
      mime.startsWith('image/') &&
      base64Content != null &&
      base64Content!.isNotEmpty;

  static String extensionOf(String name) {
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  static bool isImageName(String name) =>
      imageMimes.containsKey(extensionOf(name));

  static bool isSupportedName(String name) =>
      isImageName(name) || textMimes.containsKey(extensionOf(name));

  /// Builds an attachment from raw file bytes: images keep their bytes as
  /// base64, everything else is decoded as UTF-8 text.
  factory ChatAttachment.fromBytes({
    required String name,
    required List<int> bytes,
  }) {
    final ext = extensionOf(name);
    if (imageMimes.containsKey(ext)) {
      return ChatAttachment(
        name: name,
        mime: imageMimes[ext]!,
        base64Content: base64Encode(bytes),
      );
    }
    return ChatAttachment(
      name: name,
      mime: textMimes[ext] ?? 'text/plain',
      textContent: utf8.decode(bytes, allowMalformed: true),
    );
  }
}
