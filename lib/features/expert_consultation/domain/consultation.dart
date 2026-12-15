/// Both consultation types share the same signaling session.
enum ConsultationType { chat, voice }

enum ConsultationPhase {
  connecting,
  waiting,
  joiningAudio,
  active,
  ended,
  failed;

  bool get isFinished => this == ended || this == failed;
}

/// Validated form values shared by chat signaling and the voice request.
/// Dates and times use the reference app's birth profile formats.
class ConsultationDetails {
  const ConsultationDetails({
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.dateOfBirth,
    required this.timeOfBirth,
    this.location = '',
  });

  final String name;
  final double latitude;
  final double longitude;
  final String dateOfBirth;
  final String timeOfBirth;
  final String location;

  Map<String, String> get requestFields => {
    'user_name': name,
    'name': name,
    'lat': latitude.toString(),
    'lon': longitude.toString(),
    if (location.isNotEmpty) 'location': location,
    'dob': dateOfBirth,
    'tob': timeOfBirth,
  };

  String get chatIntroduction => [
    'User Information',
    'Name: $name',
    'Date of Birth: $dateOfBirth',
    'Time of Birth: $timeOfBirth',
    if (location.isNotEmpty) 'Location: $location',
    'Latitude: $latitude',
    'Longitude: $longitude',
  ].join('\n');
}

class PujaExpert {
  const PujaExpert({
    required this.id,
    required this.name,
    this.imageUrl = '',
    bool canChat = true,
    bool canCall = true,
    this.isBusy = false,
    this.chatEnabled = true,
    this.voiceEnabled = true,
    this.chatRate,
    this.voiceRate,
  }) : chatOnline = canChat,
       voiceOnline = canCall;

  final String id;
  final String name;
  final String imageUrl;
  final bool chatOnline;
  final bool voiceOnline;
  final bool isBusy;
  final bool chatEnabled;
  final bool voiceEnabled;
  final num? chatRate;
  final num? voiceRate;

  bool get canChat => chatEnabled && chatOnline && !isBusy;
  bool get canCall => voiceEnabled && voiceOnline && !isBusy;

  String availabilityFor(ConsultationType type) {
    if (isBusy) return 'Busy';
    return (type == ConsultationType.chat ? canChat : canCall)
        ? 'Online'
        : 'Offline';
  }

  PujaExpert withStatus(ExpertStatusUpdate update) => PujaExpert(
    id: id,
    name: name,
    imageUrl: imageUrl,
    canChat: update.chatOnline ?? chatOnline,
    canCall: update.voiceOnline ?? voiceOnline,
    isBusy: update.busy ?? isBusy,
    chatEnabled: chatEnabled,
    voiceEnabled: voiceEnabled,
    chatRate: chatRate,
    voiceRate: voiceRate,
  );

  num? rateFor(ConsultationType type) =>
      type == ConsultationType.chat ? chatRate : voiceRate;
}

/// A socket event can update one channel while leaving the other untouched.
class ExpertStatusUpdate {
  const ExpertStatusUpdate({
    required this.expertId,
    this.chatOnline,
    this.voiceOnline,
    this.busy,
  });

  final String expertId;
  final bool? chatOnline;
  final bool? voiceOnline;
  final bool? busy;

  ExpertStatusUpdate merge(ExpertStatusUpdate newer) => ExpertStatusUpdate(
    expertId: expertId,
    chatOnline: newer.chatOnline ?? chatOnline,
    voiceOnline: newer.voiceOnline ?? voiceOnline,
    busy: newer.busy ?? busy,
  );
}

class ExpertProfile {
  const ExpertProfile({
    required this.expert,
    this.about,
    this.yearsOfExperience,
    this.rating,
    this.reviewCount,
    this.languages = const [],
    this.specialties = const [],
    this.reviews = const [],
  });

  final PujaExpert expert;
  final String? about;
  final int? yearsOfExperience;
  final num? rating;
  final int? reviewCount;
  final List<String> languages;
  final List<String> specialties;
  final List<ExpertReview> reviews;
}

class ExpertReview {
  const ExpertReview({required this.comment, this.author, this.rating});

  final String comment;
  final String? author;
  final num? rating;
}

enum MessageDelivery { sending, confirmed, unconfirmed, failed }

enum ConsultationMessageType { text, image, audio }

class ConsultationMessage {
  const ConsultationMessage({
    required this.id,
    required this.content,
    required this.isMine,
    this.type = ConsultationMessageType.text,
    this.delivery = MessageDelivery.confirmed,
    this.sentAt,
    DateTime? serverClockTime,
  }) : _serverClockTime = serverClockTime;

  final String id;
  final String content;
  final bool isMine;
  final ConsultationMessageType type;
  final MessageDelivery delivery;
  final DateTime? sentAt;
  final DateTime? _serverClockTime;

  bool get isImage => type == ConsultationMessageType.image;

  DateTime? get displayTime => _serverClockTime ?? sentAt?.toLocal();

  ConsultationMessage withDelivery(MessageDelivery delivery) =>
      ConsultationMessage(
        id: id,
        content: content,
        isMine: isMine,
        type: type,
        delivery: delivery,
        sentAt: sentAt,
        serverClockTime: _serverClockTime,
      );
}

/// The server can send some credentials while ringing and the rest on answer.
class VoiceCredentials {
  const VoiceCredentials({this.appId, this.channel, this.token, this.uid});

  final String? appId;
  final String? channel;
  final String? token;
  final int? uid;

  bool get hasChannel => appId != null && channel != null;

  VoiceCredentials merge(VoiceCredentials newer) => VoiceCredentials(
    appId: newer.appId ?? appId,
    channel: newer.channel ?? channel,
    token: newer.token ?? token,
    uid: newer.uid ?? uid,
  );
}

String? nonEmptyText(Object? value) {
  if (value is! String && value is! num) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}
