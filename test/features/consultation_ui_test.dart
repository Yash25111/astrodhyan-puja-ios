import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:puja_experts/core/network/http_service.dart';
import 'package:puja_experts/core/storage/local_storage.dart';
import 'package:puja_experts/features/expert_consultation/application/consultation_cubit.dart';
import 'package:puja_experts/features/expert_consultation/data/consultation_signaling.dart';
import 'package:puja_experts/features/expert_consultation/data/expert_directory.dart';
import 'package:puja_experts/features/expert_consultation/data/voice_audio.dart';
import 'package:puja_experts/features/expert_consultation/domain/consultation.dart';
import 'package:puja_experts/features/expert_consultation/presentation/consultation_screen.dart';

void main() {
  testWidgets('the outgoing call shows the expert and can be cancelled', (
    tester,
  ) async {
    final session = _Session(ConsultationType.voice);
    addTearDown(session.close);
    await session.controller.start();
    await _pumpSession(tester, session);
    expect(find.text('Professional Puja Expert'), findsOneWidget);
    expect(find.text('Calling…'), findsOneWidget);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).appBar, isNull);
    expect(find.byIcon(Icons.call_end), findsOneWidget);
    expect(find.text('Aarav Sharma'), findsOneWidget);
    await tester.tap(find.byTooltip('Cancel request'));
    await tester.pumpAndSettle();
    expect(find.text('Done'), findsOneWidget);
    expect(session.signaling.ends, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('active voice shows HH:MM:SS and the audio controls', (
    tester,
  ) async {
    final session = _Session(ConsultationType.voice);
    addTearDown(session.close);
    await session.controller.start();
    session.signaling.push(SignalType.answered, {
      'call_id': 'voice-session',
      'maximum_minutes': 90,
      'agora_app_id': 'app',
      'agora_channel': 'room',
      'agora_uid': 1,
    });
    await _pumpSession(tester, session);
    expect(find.text('01:30:00'), findsOneWidget);
    expect(find.text('Voice connected'), findsOneWidget);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).appBar, isNull);
    await tester.tap(find.byTooltip('Mute'));
    await tester.pump();
    expect(session.audio.muted, isTrue);
    await tester.tap(find.byTooltip('Speaker'));
    await tester.pump();
    expect(session.audio.speaker, isTrue);
    session.signaling.push(SignalType.ended, {'call_id': 'voice-session'});
    await tester.pumpAndSettle();
    expect(session.audio.closed, isTrue);
    expect(find.text('Done'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'chat preserves a draft through reconnect and sends it afterwards',
    (tester) async {
      final session = _Session(ConsultationType.chat);
      addTearDown(session.close);
      await session.controller.start();
      session.signaling.push(SignalType.answered, {
        'call_id': 'chat-session',
        'maximum_minutes': 75,
      });
      session.signaling.push(SignalType.message, {
        'call_id': 'chat-session',
        'sender': 'expert',
        'message': 'Welcome. How can I help with your Puja?',
        'timestamp': '2026-11-23T10:30:00Z',
      });
      await _pumpSession(tester, session);
      expect(find.text('01:15:00'), findsOneWidget);
      expect(
        find.text('Welcome. How can I help with your Puja?'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byType(TextField),
        'I need help preparing for the Puja.',
      );
      session.signaling.push(SignalType.disconnected);
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'I need help preparing for the Puja.',
      );
      final buttons = tester.widgetList<IconButton>(find.byType(IconButton));
      expect(
        buttons
            .singleWhere((button) => button.tooltip == 'Send message')
            .onPressed,
        isNull,
      );
      session.signaling.push(SignalType.connected);
      await tester.pump();
      await tester.tap(find.byTooltip('Send message'));
      await tester.pump();
      expect(
        session.signaling.sent.single.content,
        'I need help preparing for the Puja.',
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      session.controller.end();
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'chat requests use the full calling layout and a hang-up control',
    (tester) async {
      final session = _Session(ConsultationType.chat);
      addTearDown(session.close);
      await session.controller.start();
      await _pumpSession(tester, session);
      expect(find.text('Requesting chat…'), findsOneWidget);
      expect(tester.widget<Scaffold>(find.byType(Scaffold)).appBar, isNull);
      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.byIcon(Icons.call_end), findsOneWidget);
      await tester.tap(find.byTooltip('Cancel request'));
      await tester.pumpAndSettle();
      expect(session.signaling.ends, 1);
      expect(find.text('Done'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'button and keyboard Send keep focus without pending status text',
    (tester) async {
      final session = _Session(ConsultationType.chat);
      addTearDown(session.close);
      final delivery = Completer<MessageDelivery>();
      session.signaling.sendCompletion = delivery;
      addTearDown(() {
        if (!delivery.isCompleted) {
          delivery.complete(MessageDelivery.unconfirmed);
        }
      });
      await session.controller.start();
      session.signaling.push(SignalType.answered, {'call_id': 'chat-session'});
      await _pumpSession(tester, session);
      final field = find.byType(TextField);
      await tester.showKeyboard(field);
      await tester.enterText(field, 'First message');
      await tester.pump();
      await tester.tap(find.byTooltip('Send message'));
      await tester.pump();
      expect(
        session.controller.state.messages.single.delivery,
        MessageDelivery.sending,
      );
      expect(find.text('First message'), findsOneWidget);
      expect(find.text('Sending…'), findsNothing);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      delivery.complete(MessageDelivery.unconfirmed);
      await tester.pump();
      expect(
        session.controller.state.messages.single.delivery,
        MessageDelivery.unconfirmed,
      );
      expect(find.text('Delivery unconfirmed'), findsNothing);
      expect(find.byTooltip('Sent'), findsNothing);
      await tester.enterText(field, 'Second message');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      expect(session.signaling.sent.map((message) => message.content), [
        'First message',
        'Second message',
      ]);
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.tap(find.text('Chat duration'));
      await tester.pump();
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isFalse);
      expect(tester.testTextInput.isVisible, isFalse);
      session.controller.end();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}

Future<void> _pumpSession(WidgetTester tester, _Session session) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    BlocProvider.value(
      value: session.controller,
      child: MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFE86416)),
        ),
        home: RepaintBoundary(
          key: const ValueKey('session-preview'),
          child: ConsultationScreen(directory: session.directory),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
}

class _Session {
  _Session(ConsultationType type) {
    controller = ConsultationCubit(
      type: type,
      expert: const PujaExpert(id: 'expert-1', name: 'Aarav Sharma'),
      signaling: signaling,
      audio: audio,
      readAccessToken: () async => 'test-token',
    );
  }

  final signaling = _Signaling();
  final audio = _Audio();
  late final ConsultationCubit controller;
  final _http = HttpService(
    storage: LocalStorage(),
    client: MockClient(
      (_) async => throw StateError('Unexpected HTTP request'),
    ),
  );
  late final directory = ExpertDirectory(_http, const ConsultationConfig());

  Future<void> close() async {
    await controller.close();
    _http.dispose();
  }
}

class _Signaling implements ConsultationSignaling {
  final _events = StreamController<ConsultationSignal>.broadcast(sync: true);
  final sent = <ConsultationMessage>[];
  int ends = 0;
  Completer<MessageDelivery>? sendCompletion;
  @override
  bool get isConnected => true;
  @override
  Stream<ConsultationSignal> get events => _events.stream;
  void push(SignalType type, [Map<String, dynamic> data = const {}]) =>
      _events.add(ConsultationSignal(type, data));
  @override
  Future<bool> connect() async => true;
  @override
  void start(ConsultationType type, {required num? rate}) {}
  @override
  Future<MessageDelivery> send({
    required String sessionId,
    required ConsultationMessage message,
    required String accessToken,
  }) async {
    sent.add(message);
    if (sendCompletion != null) return await sendCompletion!.future;
    return MessageDelivery.confirmed;
  }

  @override
  void typing(String sessionId, {required bool isTyping}) {}
  @override
  void end(String? sessionId) => ends++;
  @override
  Future<void> close() => _events.close();
}

class _Audio implements VoiceAudio {
  bool muted = false;
  bool speaker = false;
  bool closed = false;
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> join(
    VoiceCredentials credentials, {
    required void Function(bool present) onExpertPresence,
    required void Function() onConnectionFailed,
  }) async => onExpertPresence(true);
  @override
  Future<void> setMuted(bool value) async => muted = value;
  @override
  Future<void> setSpeaker(bool value) async => speaker = value;
  @override
  Future<void> close() async => closed = true;
}
