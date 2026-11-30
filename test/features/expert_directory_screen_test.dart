import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puja_experts/services/location_search_service.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:puja_experts/core/network/http_service.dart';
import 'package:puja_experts/core/network/api_endpoints.dart';
import 'package:puja_experts/core/storage/local_storage.dart';
import 'package:puja_experts/features/expert_consultation/data/consultation_signaling.dart';
import 'package:puja_experts/features/expert_consultation/data/expert_directory.dart';
import 'package:puja_experts/features/expert_consultation/domain/consultation.dart';
import 'package:puja_experts/features/expert_consultation/expert_consultation.dart';
import 'package:puja_experts/features/expert_consultation/presentation/consultation_details_screen.dart';
import 'package:puja_experts/features/expert_consultation/presentation/consultation_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    final previous = LocationSearchService.defaultService;
    final service = LocationSearchService(
      client: MockClient(
        (_) async => http.Response(
          '[{"display_name":"Delhi, India","lat":"28.6139","lon":"77.209"}]',
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
    );
    LocationSearchService.defaultService = service;
    addTearDown(() {
      LocationSearchService.defaultService = previous;
      service.dispose();
    });
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets(
    'refresh keeps the list visible and a failed refresh can be retried',
    (tester) async {
      final service = HttpService(
        storage: LocalStorage(),
        client: MockClient((_) async => throw StateError('Unexpected request')),
      );
      addTearDown(service.dispose);
      final refresh = Completer<List<PujaExpert>>();
      final directory = _TestDirectory(service, [
        Completer<List<PujaExpert>>()
          ..complete([const PujaExpert(id: 'first', name: 'First Expert')]),
        refresh,
        Completer<List<PujaExpert>>()
          ..complete([const PujaExpert(id: 'next', name: 'Updated Expert')]),
      ]);

      final socket = ConsultationSocket(url: '');
      addTearDown(socket.close);
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<ExpertDirectory>.value(value: directory),
            RepositoryProvider<ConsultationSocket>.value(value: socket),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ExpertConsultationEntry()),
          ),
        ),
      );
      await tester.tap(find.text('Professional Puja Experts'));
      await tester.pumpAndSettle();
      expect(find.text('First Expert'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, 350));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(directory.requests, 2);
      expect(find.text('First Expert'), findsOneWidget);

      refresh.completeError(StateError('Refresh failed'));
      await tester.pumpAndSettle();
      expect(find.text('Could not load Puja Experts.'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(directory.requests, 3);
      expect(find.text('Updated Expert'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
  testWidgets(
    'both expert actions require submitted details before opening a session',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        LocalStorage.userId: 'user-1',
        LocalStorage.accessToken: 'test-token',
        LocalStorage.name: 'Devotee',
      });
      final storage = LocalStorage();
      final paths = <String>[];
      final service = HttpService(
        storage: storage,
        client: MockClient((request) async {
          final path = request.url.path;
          paths.add(path);
          return http.Response(
            jsonEncode({
              'data': path == Uri.parse(ApiEndpoints.expertDirectoryUrl).path
                  ? [
                      {'_id': 'expert-1', 'name': 'First Expert'},
                    ]
                  : {
                      'expert': {
                        '_id': 'expert-1',
                        'name': 'First Expert',
                        'about': 'Puja preparation and guidance.',
                        'is_chat_online': 'on',
                        'is_voice_online': 'on',
                        'per_min_chat': 15,
                        'per_min_voice_call': 20,
                      },
                    },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      // The route opens normally while this socket stays disconnected.
      final connection = ConsultationSocket(url: '')..setUser('user-1');
      addTearDown(service.dispose);
      addTearDown(connection.close);
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<LocalStorage>.value(value: storage),
            RepositoryProvider<ConsultationSocket>.value(value: connection),
            RepositoryProvider<ExpertDirectory>.value(
              value: ExpertDirectory(service, const ConsultationConfig()),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ExpertConsultationEntry()),
          ),
        ),
      );

      await tester.tap(find.text('Professional Puja Experts'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('First Expert'));
      await tester.pumpAndSettle();
      expect(paths.where((path) => path.contains('/experts/')), [
        '/api/user/experts/',
        '/api/user/experts/expert-1',
      ]);
      expect(find.text('Expert profile'), findsOneWidget);
      expect(find.text('Puja preparation and guidance.'), findsOneWidget);
      connection.applyExpertStatus({
        'astrologer_id': 'expert-1',
        'status': 'busy',
        'call_type': 'voice',
      });
      await tester.pump();
      expect(find.text('Chat · Busy'), findsOneWidget);
      expect(find.text('Call · Busy'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find
                  .ancestor(
                    of: find.text('Chat · Busy'),
                    matching: find.byWidgetPredicate(
                      (widget) => widget is FilledButton,
                    ),
                  )
                  .first,
            )
            .onPressed,
        isNull,
      );
      connection.applyExpertStatus({
        'expert_id': 'expert-1',
        'status': 'offline',
      });
      await tester.pump();
      expect(find.text('Chat · Offline'), findsOneWidget);
      expect(find.text('Call · Offline'), findsOneWidget);
      connection.applyExpertStatus({'expert_id': 'expert-1', 'status': 'free'});
      await tester.pump();
      await tester.tap(find.text('Chat · ₹15/min'));
      await tester.pumpAndSettle();
      expect(find.byType(ConsultationDetailsScreen), findsOneWidget);
      expect(find.byType(ConsultationScreen), findsNothing);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        'Devotee',
      );
      await tester.tap(find.byTooltip('Back').last);
      await tester.pumpAndSettle();
      expect(find.byType(ConsultationScreen), findsNothing);
      await tester.tap(find.text('Chat · ₹15/min'));
      await tester.pumpAndSettle();
      await _fillDetails(tester);
      connection.applyExpertStatus({'expert_id': 'expert-1', 'status': 'busy'});
      await tester.tap(find.text('Start chat'));
      await tester.pumpAndSettle();
      expect(find.byType(ConsultationScreen), findsNothing);
      expect(find.text('First Expert is now busy.'), findsOneWidget);
      connection.applyExpertStatus({'expert_id': 'expert-1', 'status': 'free'});
      await tester.pump();
      await tester.tap(find.text('Chat · ₹15/min'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start chat'));
      await tester.pumpAndSettle();
      expect(find.byType(ConsultationScreen), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Expert profile'), findsOneWidget);

      const permissions = MethodChannel(
        'flutter.baseflow.com/permissions/methods',
      );
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(permissions, (request) async {
        expect(request.method, 'requestPermissions');
        return {Permission.microphone.value: PermissionStatus.granted.index};
      });
      addTearDown(() => messenger.setMockMethodCallHandler(permissions, null));
      await tester.tap(find.text('Call · ₹20/min'));
      await tester.pumpAndSettle();
      expect(find.byType(ConsultationDetailsScreen), findsOneWidget);
      expect(find.byType(ConsultationScreen), findsNothing);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        'Guest Devotee',
      );
      await tester.tap(find.text('Start call'));
      await tester.pumpAndSettle();
      expect(find.byType(ConsultationScreen), findsOneWidget);
      expect(find.text('Voice call'), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}

Future<void> _fillDetails(WidgetTester tester) async {
  await tester.enterText(find.byType(TextFormField).first, 'Guest Devotee');
  await tester.tap(find.widgetWithText(TextFormField, 'Date of birth'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(TextFormField, 'Time of birth'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
  final location = find.widgetWithText(TextFormField, 'Birth location');
  await tester.ensureVisible(location);
  await tester.tap(location);
  await tester.pumpAndSettle();
  await tester.enterText(
    find.widgetWithText(TextFormField, 'City, town or village in India'),
    'Delhi',
  );
  await tester.tap(find.text('Search'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Delhi, India'));
  await tester.pumpAndSettle();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

class _TestDirectory extends ExpertDirectory {
  _TestDirectory(HttpService http, this.responses)
    : super(http, const ConsultationConfig());

  final List<Completer<List<PujaExpert>>> responses;
  int requests = 0;

  @override
  Future<List<PujaExpert>> load() => responses[requests++].future;
}
