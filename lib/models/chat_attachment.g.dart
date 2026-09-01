// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'chat_attachment.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class ChatAttachmentAdapter extends TypeAdapter<ChatAttachment> {
  @override
  final int typeId = 2;

  @override
  ChatAttachment read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return ChatAttachment(
      name: fields[0] as String,
      mime: fields[1] as String,
      textContent: fields[2] as String?,
      base64Content: fields[3] as String?,
      byteSize: fields[4] as int?,
    );
  }

  @override
  void write(BinaryWriter writer, ChatAttachment obj) {
    writer
      ..writeByte(5)
      ..writeByte(0)
      ..write(obj.name)
      ..writeByte(1)
      ..write(obj.mime)
      ..writeByte(2)
      ..write(obj.textContent)
      ..writeByte(3)
      ..write(obj.base64Content)
      ..writeByte(4)
      ..write(obj.byteSize);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatAttachmentAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
