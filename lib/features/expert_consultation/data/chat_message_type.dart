import '../domain/consultation.dart';

// Audio step 1: Use the same type mapping for socket events and saved chats.
ConsultationMessageType readChatMessageType(Map<Object?, Object?> payload) {
  final type =
      payload['messageType'] ??
      payload['message_type'] ??
      payload['messagetype'] ??
      payload['type'];
  return switch (type?.toString().trim().toLowerCase()) {
    'audio' || 'voice' => ConsultationMessageType.audio,
    'image' => ConsultationMessageType.image,
    _ => ConsultationMessageType.text,
  };
}
