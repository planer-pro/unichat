import 'dart:convert';

import 'package:hive/hive.dart';

part 'chat_attachment.g.dart';

/// A file attached to a chat message. Any file type can be attached; what
/// happens to it depends on its content, not its name:
///
/// - images (by extension **or** magic bytes) — raw bytes kept as base64,
///   sent as multimodal `image_url` parts;
/// - valid UTF-8 text up to [maxTextBytes] — inlined and folded into the
///   outgoing prompt;
/// - everything else (PDF, ZIP, …) — metadata only ([byteSize] + mime);
///   the chat/completions API has no channel for arbitrary binaries, so the
///   model just gets a note that the file exists.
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

  /// Known text/code extensions — used for the mime type and the code-fence
  /// language, never to reject files.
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

  /// Size of the original file in bytes — the only thing kept for
  /// binary attachments whose content cannot be sent.
  @HiveField(4)
  final int? byteSize;

  const ChatAttachment({
    required this.name,
    required this.mime,
    this.textContent,
    this.base64Content,
    this.byteSize,
  });

  bool get isImage =>
      mime.startsWith('image/') &&
      base64Content != null &&
      base64Content!.isNotEmpty;

  /// True when neither content could be taken — the model only sees a note.
  bool get isBinaryNote =>
      (base64Content == null || base64Content!.isEmpty) &&
      (textContent == null || textContent!.isEmpty);

  static String extensionOf(String name) {
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  static bool isImageName(String name) =>
      imageMimes.containsKey(extensionOf(name));

  /// Image format from magic bytes; null when the bytes are not an image —
  /// catches screenshots and renamed files with no usable extension.
  static String? imageMimeOfBytes(List<int> bytes) {
    if (bytes.length < 12) return null;
    if (bytes[0] == 0x89 && bytes[1] == 0x50 &&
        bytes[2] == 0x4E && bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return 'image/jpeg';
    }
    if (bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46) {
      return 'image/gif';
    }
    if (bytes[0] == 0x42 && bytes[1] == 0x4D) return 'image/bmp';
    if (bytes[0] == 0x52 && bytes[1] == 0x49 &&
        bytes[2] == 0x46 && bytes[3] == 0x46 &&
        bytes[8] == 0x57 && bytes[9] == 0x45 &&
        bytes[10] == 0x42 && bytes[11] == 0x50) {
      return 'image/webp';
    }
    return null;
  }

  /// Builds an attachment from raw file bytes (any file type). Pass
  /// [bytes] = null for a file that was deliberately not read (too large to
  /// be anything but a metadata note) together with its [fileSize].
  factory ChatAttachment.fromBytes({
    required String name,
    List<int>? bytes,
    int? fileSize,
  }) {
    final ext = extensionOf(name);

    // Image: by extension, or sniffed from content.
    if (bytes != null && bytes.isNotEmpty) {
      final imageMime = imageMimes[ext] ?? imageMimeOfBytes(bytes);
      if (imageMime != null) {
        return ChatAttachment(
          name: name,
          mime: imageMime,
          base64Content: base64Encode(bytes),
          byteSize: fileSize ?? bytes.length,
        );
      }
    }

    // Text: valid UTF-8 within the fold limit. Strict decoding — binary
    // garbage must never reach the prompt.
    if (bytes != null && bytes.isNotEmpty && bytes.length <= maxTextBytes) {
      try {
        final text = utf8.decode(bytes);
        return ChatAttachment(
          name: name,
          mime: textMimes[ext] ?? 'text/plain',
          textContent: text,
          byteSize: fileSize ?? bytes.length,
        );
      } catch (_) {
        // Invalid UTF-8 → falls through to the binary note.
      }
    }

    // Anything else travels as a note only.
    return ChatAttachment(
      name: name,
      mime: textMimes[ext] ?? 'application/octet-stream',
      byteSize: fileSize ?? bytes?.length ?? 0,
    );
  }
}
