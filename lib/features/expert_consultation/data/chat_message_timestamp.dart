typedef ChatMessageTimestamp = ({DateTime sentAt, DateTime? serverClockTime});

final _utcOffset = RegExp(r'[+-]\d{2}(?::?\d{2})?$');

ChatMessageTimestamp? readChatMessageTimestamp(Map<Object?, Object?> data) {
  final raw =
      data['timestamp'] ??
      data['created_at'] ??
      data['createdAt'] ??
      data['time'] ??
      data['sent_at'] ??
      data['sentAt'];
  final text = raw?.toString().trim() ?? '';
  final epoch = num.tryParse(text);
  if (epoch != null && epoch.isFinite) {
    final milliseconds = epoch.abs() < 1000000000000 ? epoch * 1000 : epoch;
    if (milliseconds.abs() > 8640000000000000) return null;
    return (
      sentAt: DateTime.fromMillisecondsSinceEpoch(milliseconds.toInt()),
      serverClockTime: null,
    );
  }

  final sentAt = DateTime.tryParse(text);
  if (sentAt == null) return null;

  // Chat time step 1: Keep the original instant for ordering. Read the
  // timestamp's clock fields separately so a zone offset cannot shift them.
  final clockText = sentAt.isUtc
      ? text.replaceFirst(_utcOffset, 'Z')
      : '${text}Z';
  return (
    sentAt: sentAt,
    serverClockTime: DateTime.tryParse(clockText) ?? sentAt,
  );
}
