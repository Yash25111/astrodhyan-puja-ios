import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:puja_experts/core/network/http_service.dart';
import 'package:puja_experts/core/storage/local_storage.dart';
import 'package:puja_experts/features/expert_consultation/application/consultation_cubit.dart';
import 'package:puja_experts/features/expert_consultation/data/consultation_signaling.dart';
import 'package:puja_experts/features/expert_consultation/data/expert_account_repository.dart';
import 'package:puja_experts/features/expert_consultation/data/expert_directory.dart';
import 'package:puja_experts/features/expert_consultation/data/voice_audio.dart';
import 'package:puja_experts/features/expert_consultation/domain/consultation.dart';
import 'package:puja_experts/features/expert_consultation/presentation/consultation_screen.dart';
import 'package:puja_experts/features/expert_consultation/presentation/expert_rating_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    'Done offers a review after accepted chat and preserves the draft on retry',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        LocalStorage.accessToken: 'test-token',
      });
      final requests = <http.Request>[];
      final session = _Session(
        ConsultationType.chat,
        client: MockClient((request) async {
          requests.add(request);
          return requests.length == 1
              ? http.Response('{"message":"Unavailable"}', 503)
              : http.Response('{"success":true}', 201);
        }),
      );
      addTearDown(session.close);
      await session.controller.start();
      await _openReviewFlow(tester, session);
      session.signaling.push(SignalType.answered, {'call_id': 'chat-session'});
      session.signaling.push(SignalType.ended, {'call_id': 'chat-session'});
      await tester.pumpAndSettle();
      expect(find.byType(ExpertRatingDialog), findsNothing);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(ConsultationScreen), findsNothing);
      expect(find.text('Expert profile'), findsOneWidget);
      expect(find.text('Rate your expert'), findsOneWidget);
      expect(find.text('Aarav Sharma'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Submit'))
            .onPressed,
        isNull,
      );

      await tester.tap(find.byIcon(Icons.star_border).at(3));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Helpful guidance.');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();
      expect(
        find.text('Could not submit your review. Please try again.'),
        findsOneWidget,
      );
      expect(find.text('Good'), findsOneWidget);
      expect(find.text('Helpful guidance.'), findsOneWidget);

      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();
      expect(find.byType(ExpertRatingDialog), findsNothing);
      expect(find.text('Expert profile'), findsOneWidget);
      expect(requests, hasLength(2));
      final request = requests.last;
      expect(request.method, 'POST');
      expect(request.url.path, '/api/user/experts/addRatingAndReview');
      expect(request.headers['authorization'], 'Bearer test-token');
      expect(jsonDecode(request.body), {
        'astrologer_id': 'expert-1',
        'rating': 4,
        'review': 'Helpful guidance.',
      });
    },
  );

  testWidgets(
    'an accepted call can be rated even when it ends while joining audio',
    (tester) async {
      final session = _Session(ConsultationType.voice);
      addTearDown(session.close);
      await session.controller.start();
      await _openReviewFlow(tester, session);
      session.signaling.push(SignalType.answered, {
        'call_id': 'voice-session',
        'agora_app_id': 'app',
        'agora_channel': 'room',
      });
      session.signaling.push(SignalType.ended, {'call_id': 'voice-session'});
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Rate your expert'), findsOneWidget);

      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(find.byType(ExpertRatingDialog), findsNothing);
      expect(find.text('Expert profile'), findsOneWidget);
    },
  );

  for (final type in ConsultationType.values) {
    testWidgets(
      'Done skips rating when the ${type.name} request was never accepted',
      (tester) async {
        final session = _Session(type);
        addTearDown(session.close);
        await session.controller.start();
        await _openReviewFlow(tester, session);
        session.signaling.push(SignalType.initiated, {
          'call_id': 'request-only',
        });
        session.signaling.push(SignalType.ended, {'call_id': 'request-only'});
        await tester.pumpAndSettle();
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(find.byType(ExpertRatingDialog), findsNothing);
        expect(find.text('Expert profile'), findsOneWidget);
      },
    );
  }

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
        'timestamp': '2026-11-23T10:30:00-06:00',
      });
      await _pumpSession(tester, session);
      expect(find.text('01:15:00'), findsOneWidget);
      expect(find.text('10:30 AM'), findsOneWidget);
      expect(find.byIcon(Icons.done_all), findsNothing);
      const audioUrl = 'https://example.com/live-note.m4a';
      session.signaling.push(SignalType.message, {
        'call_id': 'chat-session',
        'sender': 'expert',
        'message': audioUrl,
        'type': 'audio',
      });
      await tester.pumpAndSettle();
      expect(find.byTooltip('Play audio message'), findsOneWidget);
      expect(find.text(audioUrl), findsNothing);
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

  testWidgets('picks a chat photo and sends the uploaded URL as an image', (
    tester,
  ) async {
    final session = _Session(ConsultationType.chat);
    addTearDown(session.close);
    final directory = _ChatPhotoDirectory(session.directory.http);
    const picker = MethodChannel('plugins.flutter.io/image_picker');
    final messenger = tester.binding.defaultBinaryMessenger;
    final pickedSources = <int>[];
    messenger.setMockMethodCallHandler(picker, (call) async {
      expect(call.method, 'pickImage');
      final source = (call.arguments as Map)['source'] as int;
      pickedSources.add(source);
      return source == ImageSource.gallery.index ? '/tmp/chat-photo.jpg' : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(picker, null));

    await session.controller.start();
    session.signaling.push(SignalType.answered, {'call_id': 'chat-session'});
    await _pumpSession(tester, session, directory: directory);
    final attach = find.byTooltip('Attach photo');

    await tester.tap(attach);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('Camera'));
    await tester.pumpAndSettle();
    expect(pickedSources, [ImageSource.camera.index]);
    expect(session.signaling.sent, isEmpty);

    await tester.tap(attach);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('Photo library'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(pickedSources, [
      ImageSource.camera.index,
      ImageSource.gallery.index,
    ]);
    expect(directory.pickedImage, (
      path: '/tmp/chat-photo.jpg',
      name: 'chat-photo.jpg',
    ));
    expect(session.signaling.sent, isEmpty);

    const url = 'https://example.com/chat-photo.jpg';
    directory.upload.complete(url);
    await tester.pumpAndSettle();
    expect(session.signaling.sent.single.content, url);
    expect(session.signaling.sent.single.isImage, isTrue);
    session.controller.end();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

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
      expect(find.byIcon(Icons.done_all), findsNothing);
      session.signaling.push(SignalType.message, {
        'call_id': 'chat-session',
        'sender': 'user',
        'message': 'Second message',
        'client_message_id': session.signaling.sent.last.id,
      });
      await tester.pump();
      expect(
        find.descendant(
          of: find.byTooltip('Sent'),
          matching: find.byIcon(Icons.done_all),
        ),
        findsOneWidget,
      );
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

Future<void> _pumpSession(
  WidgetTester tester,
  _Session session, {
  ExpertDirectory? directory,
}) async {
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
          child: ConsultationScreen(directory: directory ?? session.directory),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _openReviewFlow(WidgetTester tester, _Session session) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Expert profile')),
          body: TextButton(
            onPressed: () async {
              final shouldRate = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => BlocProvider.value(
                    value: session.controller,
                    child: ConsultationScreen(directory: session.directory),
                  ),
                ),
              );
              if (shouldRate == true && context.mounted) {
                await ExpertRatingDialog.show(
                  context,
                  expert: session.controller.expert,
                  repository: ExpertAccountRepository(
                    session.directory.http,
                    session.directory.config,
                  ),
                );
              }
            },
            child: const Text('Open consultation'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open consultation'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  expect(session.controller.state.phase, ConsultationPhase.waiting);
}

class _Session {
  _Session(ConsultationType type, {http.Client? client})
    : _http = HttpService(
        storage: LocalStorage(),
        client:
            client ??
            MockClient(
              (_) async => throw StateError('Unexpected HTTP request'),
            ),
      ) {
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
  final HttpService _http;
  late final directory = ExpertDirectory(_http, const ConsultationConfig());

  Future<void> close() async {
    await controller.close();
    _http.dispose();
  }
}

class _ChatPhotoDirectory extends ExpertDirectory {
  _ChatPhotoDirectory(HttpService http)
    : super(http, const ConsultationConfig());

  final upload = Completer<String>();
  ({String path, String name})? pickedImage;

  @override
  Future<String> uploadImage({required String path, required String name}) {
    pickedImage = (path: path, name: name);
    return upload.future;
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
