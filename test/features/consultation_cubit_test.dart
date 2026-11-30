import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:puja_experts/features/expert_consultation/application/consultation_cubit.dart';
import 'package:puja_experts/features/expert_consultation/data/consultation_signaling.dart';
import 'package:puja_experts/features/expert_consultation/data/voice_audio.dart';
import 'package:puja_experts/features/expert_consultation/domain/consultation.dart';

void main() {
  const expert = PujaExpert(id: 'expert-1', name: 'Puja Expert');
  late _Signaling signaling;
  late _Audio audio;
  late ConsultationCubit cubit;

  setUp(() {
    signaling = _Signaling();
    audio = _Audio();
  });

  Future<void> start(
    ConsultationType type, {
    ConsultationDetails? details,
  }) async {
    cubit = ConsultationCubit(
      type: type,
      expert: expert,
      signaling: signaling,
      audio: audio,
      readAccessToken: () async => 'test-token',
      details: details,
    );
    addTearDown(cubit.close);
    await cubit.start();
  }

  test(
    'chat uses server session ID and confirms the echoed message once',
    () async {
      await start(ConsultationType.chat);
      expect(signaling.requested, ConsultationType.chat);
      signaling.push(SignalType.answered, {
        'callId': 'session-a',
        'maximum_minutes': '2',
      });
      expect(cubit.state.phase, ConsultationPhase.active);
      expect(cubit.state.seconds, 120);
      final deliveryUnconfirmed = cubit.stream.firstWhere(
        (state) => state.messages.any(
          (message) => message.delivery == MessageDelivery.unconfirmed,
        ),
      );
      expect(await cubit.sendMessage('Hello'), isTrue);
      await deliveryUnconfirmed;
      expect(signaling.sentSessionId, 'session-a');

      final sent = cubit.state.messages.single;
      expect(sent.delivery, MessageDelivery.unconfirmed);
      signaling.push(SignalType.message, {
        'call_id': 'session-a',
        'sender': 'user',
        'message': 'Hello',
        'client_message_id': sent.id,
      });
      expect(cubit.state.messages.single.delivery, MessageDelivery.confirmed);

      signaling.push(SignalType.ended, {'call_id': 'other-session'});
      expect(cubit.state.phase, ConsultationPhase.active);
      signaling.push(SignalType.ended, {'call_id': 'session-a'});
      expect(cubit.state.phase, ConsultationPhase.ended);
      expect(await cubit.sendMessage('Goodbye'), isFalse);
      expect(signaling.ended, isEmpty);
    },
  );

  test(
    'voice merges incomplete credentials and leaves audio on remote end',
    () async {
      await start(ConsultationType.voice);
      signaling.push(SignalType.initiated, {
        'call_id': 'session-b',
        'agora_channel': '',
        'agora_data': {'agora_app_id': 'app-id'},
      });
      final active = cubit.stream.firstWhere(
        (state) => state.phase == ConsultationPhase.active,
      );
      signaling.push(SignalType.answered, {
        'call_id': 'session-b',
        'agora_data': {
          'agora_channel': 'room',
          'agora_token': 'audio-token',
          'agora_uid': '42',
        },
      });
      await active;
      expect(audio.credentials?.appId, 'app-id');
      expect(audio.credentials?.channel, 'room');
      expect(audio.credentials?.token, 'audio-token');
      expect(audio.credentials?.uid, 42);

      await cubit.setMuted(true);
      expect(cubit.state.muted, isTrue);
      signaling.push(SignalType.ended, {'call_id': 'session-b'});
      expect(cubit.state.phase, ConsultationPhase.ended);
      expect(audio.closed, isTrue);
    },
  );

  test('a request error without session ID shows the backend reason', () async {
    await start(ConsultationType.chat);
    signaling.push(SignalType.failed, {
      'message': 'Astrologer is busy. Try again later.',
    });
    expect(cubit.state.phase, ConsultationPhase.failed);
    expect(cubit.state.statusMessage, 'Puja Expert is busy. Try again later.');
  });

  test('initiate payload includes a mode and the signed-in display name', () {
    final connection = ConsultationSocket(url: 'https://example.com');
    addTearDown(connection.close);
    final adapter = SocketConsultationSignaling(
      connection: connection,
      userId: 'user-1',
      expertId: 'expert-1',
      userName: ' Devotee ',
    );
    expect(adapter.initiationPayload(ConsultationType.chat, rate: null), {
      'user_id': 'user-1',
      'astrologer_id': 'expert-1',
      'call_type': 'chat',
      'call_mode': 'paid',
      'user_name': 'Devotee',
      'name': 'Devotee',
    });
    expect(adapter.initiationPayload(ConsultationType.voice, rate: 0), {
      'user_id': 'user-1',
      'astrologer_id': 'expert-1',
      'call_type': 'voice',
      'call_mode': 'free',
      'user_name': 'Devotee',
      'name': 'Devotee',
    });
  });

  test('the form fields reach the request for chat and voice', () {
    const details = ConsultationDetails(
      name: 'Guest',
      latitude: -33.8688,
      longitude: 151.2093,
      location: 'Sydney, Australia',
      dateOfBirth: '07/08/1994',
      timeOfBirth: '09:15 PM',
    );
    final connection = ConsultationSocket(url: 'https://example.com');
    addTearDown(connection.close);
    final adapter = SocketConsultationSignaling(
      connection: connection,
      userId: 'user-1',
      expertId: 'expert-1',
      userName: 'Account name',
      details: details,
    );
    for (final type in ConsultationType.values) {
      final payload = adapter.initiationPayload(type, rate: 15);
      expect(payload['call_type'], type.name);
      expect(payload['call_mode'], 'paid');
      expect(payload['user_name'], 'Guest');
      expect(payload['name'], 'Guest');
      expect(payload['lat'], '-33.8688');
      expect(payload['lon'], '151.2093');
      expect(payload['location'], 'Sydney, Australia');
      expect(payload['dob'], '07/08/1994');
      expect(payload['tob'], '09:15 PM');
    }
  });

  testWidgets(
    'connected chat sends the profile once and keeps socket messages working',
    (tester) async {
      const details = ConsultationDetails(
        name: 'Guest',
        latitude: 28.6139,
        longitude: 77.209,
        location: 'Delhi, India',
        dateOfBirth: '01/01/2000',
        timeOfBirth: '12:00 AM',
      );
      await start(ConsultationType.chat, details: details);
      expect(signaling.sentMessages, isEmpty);
      signaling.push(SignalType.answered, {'call_id': 'profile-session'});
      await tester.pump(const Duration(seconds: 1));
      expect(signaling.sentMessages.map((message) => message.content), [
        details.chatIntroduction,
      ]);
      expect(signaling.sentSessionId, 'profile-session');
      expect(
        signaling.sentMessages.single.content,
        contains('Location: Delhi, India'),
      );

      signaling.push(SignalType.answered, {'call_id': 'profile-session'});
      signaling.push(SignalType.connected);
      await tester.pump(const Duration(seconds: 2));
      expect(signaling.sentMessages, hasLength(1));
      expect(await cubit.sendMessage('Please help with the Puja'), isTrue);
      expect(signaling.sentMessages.last.content, 'Please help with the Puja');
      signaling.push(SignalType.message, {
        'call_id': 'profile-session',
        'sender': 'astrologer',
        'message': 'How can I help?',
      });
      expect(cubit.state.messages.last.content, 'How can I help?');
      cubit.end();
      expect(signaling.ended, ['profile-session']);
      await tester.pump();
      expect(audio.closed, isTrue);
    },
  );

  test('network loss disables sends and reconnect does not redial', () async {
    await start(ConsultationType.chat);
    signaling.push(SignalType.answered, {'call_id': 'session-c'});
    signaling.isConnected = false;
    signaling.push(SignalType.disconnected);
    expect(await cubit.sendMessage('Keep this draft'), isFalse);
    expect(cubit.state.messages, isEmpty);

    signaling.isConnected = true;
    signaling.push(SignalType.connected);
    expect(cubit.state.canSend, isTrue);
    expect(signaling.requestCount, 1);
    cubit.end();
    expect(signaling.ended, ['session-c']);
  });

  test('denied microphone access avoids starting a voice session', () async {
    audio.allowMicrophone = false;
    await start(ConsultationType.voice);
    expect(cubit.state.phase, ConsultationPhase.failed);
    expect(signaling.requestCount, 0);
  });
}

class _Signaling implements ConsultationSignaling {
  final _events = StreamController<ConsultationSignal>.broadcast(sync: true);
  final ended = <String?>[];
  final sentMessages = <ConsultationMessage>[];
  ConsultationType? requested;
  int requestCount = 0;
  String? sentSessionId;

  @override
  bool isConnected = false;

  @override
  Stream<ConsultationSignal> get events => _events.stream;

  void push(SignalType type, [Map<String, dynamic> data = const {}]) =>
      _events.add(ConsultationSignal(type, data));

  @override
  Future<bool> connect() async => isConnected = true;

  @override
  void start(ConsultationType type, {required num? rate}) {
    requested = type;
    requestCount++;
  }

  @override
  Future<MessageDelivery> send({
    required String sessionId,
    required ConsultationMessage message,
    required String accessToken,
  }) async {
    sentSessionId = sessionId;
    sentMessages.add(message);
    return MessageDelivery.unconfirmed;
  }

  @override
  void typing(String sessionId, {required bool isTyping}) {}

  @override
  void end(String? sessionId) => ended.add(sessionId);

  @override
  Future<void> close() => _events.close();
}

class _Audio implements VoiceAudio {
  VoiceCredentials? credentials;
  bool allowMicrophone = true;
  bool closed = false;

  @override
  Future<bool> requestPermission() async => allowMicrophone;

  @override
  Future<void> join(
    VoiceCredentials credentials, {
    required void Function(bool present) onExpertPresence,
    required void Function() onConnectionFailed,
  }) async {
    this.credentials = credentials;
    onExpertPresence(true);
  }

  @override
  Future<void> setMuted(bool value) async {}

  @override
  Future<void> setSpeaker(bool value) async {}

  @override
  Future<void> close() async => closed = true;
}
