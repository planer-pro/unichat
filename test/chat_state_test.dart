import 'package:flutter_test/flutter_test.dart';
import 'package:unichat/models/chat_message.dart';
import 'package:unichat/providers/chat_provider.dart';

void main() {
  group('ChatState.copyWith', () {
    test('passing null clears the nullable fields', () {
      const state = ChatState(errorMessage: 'boom', editingMessageId: 'm1');
      final cleared =
          state.copyWith(errorMessage: null, editingMessageId: null);
      expect(cleared.errorMessage, isNull);
      expect(cleared.editingMessageId, isNull);
    });

    test('omitted fields keep their values', () {
      const state = ChatState(errorMessage: 'boom', editingMessageId: 'm1');
      final next = state.copyWith(status: ChatStatus.sending);
      expect(next.errorMessage, 'boom');
      expect(next.editingMessageId, 'm1');
      expect(next.status, ChatStatus.sending);
    });

    test('replaces messages and error text when given', () {
      const state = ChatState(errorMessage: 'boom');
      final next = state.copyWith(messages: const [], errorMessage: 'other');
      expect(next.messages, isEmpty);
      expect(next.errorMessage, 'other');
    });
  });

  group('ChatMessage', () {
    test('copyWith preserves id and timestamp', () {
      final original = ChatMessage.createUser(id: 'u1', content: 'hi');
      final edited = original.copyWith(content: 'hi there');
      expect(edited.id, 'u1');
      expect(edited.timestampMillis, original.timestampMillis);
    });

    test('factories set the role flags', () {
      final user = ChatMessage.createUser(id: 'u', content: 'x');
      final assistant = ChatMessage.createAssistant(id: 'a', content: 'y');
      final streaming = ChatMessage.toStreaming(id: 's', content: '');

      expect(user.isUser, isTrue);
      expect(user.isEditable, isTrue);
      expect(assistant.isUser, isFalse);
      expect(assistant.isStreaming, isFalse);
      expect(streaming.isStreaming, isTrue);
      expect(streaming.isUser, isFalse);
    });
  });
}
