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
import 'package:puja_experts/features/expert_consultation/presentation/expert_profile_screen.dart';
import 'package:puja_experts/features/expert_consultation/presentation/expert_recharge_screen.dart';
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
      await tester.tap(find.text('Puja Experts'));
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
    'search filters loaded expert names and clears without a request',
    (tester) async {
      // Step 1: Open the directory with two experts and count directory loads.
      final service = HttpService(
        storage: LocalStorage(),
        client: MockClient((_) async => throw StateError('Unexpected request')),
      );
      addTearDown(service.dispose);
      final directory = _TestDirectory(service, [
        Completer<List<PujaExpert>>()..complete(const [
          PujaExpert(id: 'first', name: 'Anita Sharma'),
          PujaExpert(id: 'sharma', name: 'Amit Verma'),
        ]),
        Completer<List<PujaExpert>>()..complete(const [
          PujaExpert(id: 'updated', name: 'Priya Sharma'),
          PujaExpert(id: 'sharma', name: 'Amit Verma'),
        ]),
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
      await tester.tap(find.text('Puja Experts'));
      await tester.pumpAndSettle();
      expect(find.text('Anita Sharma'), findsOneWidget);
      expect(find.text('Amit Verma'), findsOneWidget);

      // Step 2: A partial name matches regardless of case or padding spaces.
      final searchField = find.byType(TextField);
      await tester.enterText(searchField, '  SHAR  ');
      await tester.pumpAndSettle();
      expect(find.text('Anita Sharma'), findsOneWidget);
      expect(find.text('Amit Verma'), findsNothing);
      expect(directory.requests, 1);

      // Step 3: An unmatched query shows a message in the scrollable list.
      await tester.enterText(searchField, 'priya');
      await tester.pumpAndSettle();
      expect(find.text('No experts match your search.'), findsOneWidget);

      // Step 4: Pull to refresh while searching and keep filtering the new list.
      await tester.drag(find.byType(ListView), const Offset(0, 350));
      await tester.pumpAndSettle();
      expect(directory.requests, 2);
      expect(find.text('Priya Sharma'), findsOneWidget);
      expect(find.text('Anita Sharma'), findsNothing);
      expect(find.text('Amit Verma'), findsNothing);

      // Step 5: The clear button restores all results without another load.
      await tester.tap(find.byIcon(Icons.clear));
      await tester.pumpAndSettle();
      expect(find.text('Priya Sharma'), findsOneWidget);
      expect(find.text('Amit Verma'), findsOneWidget);
      expect(find.text('No experts match your search.'), findsNothing);
      expect(directory.requests, 2);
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
      Completer<http.Response>? profileRefresh;
      final service = HttpService(
        storage: storage,
        client: MockClient((request) async {
          final path = request.url.path;
          paths.add(path);
          if (path == '/api/user/transactions/walletHistory') {
            return _walletResponse(100);
          }
          if (path == '/api/user/experts/expert-1' && profileRefresh != null) {
            return profileRefresh.future;
          }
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

      await tester.tap(find.text('Puja Experts'));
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
      connection.applyExpertStatus({
        'expert_id': 'expert-1',
        'status': 'online',
      });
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
      expect(find.text('Rate your expert'), findsNothing);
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
            .widget<ListTile>(find.widgetWithText(ListTile, 'Guest Devotee'))
            .selected,
        isTrue,
      );
      await tester.tap(find.text('Start call'));
      await tester.pumpAndSettle();
      expect(find.byType(ConsultationScreen), findsOneWidget);
      expect(find.text('Voice call'), findsNothing);

      // The socket still has both channels online from before the call.
      profileRefresh = Completer<http.Response>();
      await tester.tap(find.text('Done'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Expert profile'), findsOneWidget);
      expect(find.text('Chat Online'), findsNothing);
      expect(find.text('Call Online'), findsNothing);

      profileRefresh.complete(_profileResponse(online: false));
      await tester.pumpAndSettle();
      expect(find.text('Chat Offline'), findsOneWidget);
      expect(find.text('Call Offline'), findsOneWidget);
      for (final label in ['Chat · Offline', 'Call · Offline']) {
        final button = find.ancestor(
          of: find.text(label),
          matching: find.bySubtype<FilledButton>(),
        );
        expect(tester.widget<FilledButton>(button).onPressed, isNull);
      }

      connection.applyExpertStatus({'expert_id': 'expert-1', 'status': 'free'});
      await tester.pump();
      expect(find.text('Chat · Offline'), findsOneWidget);
      expect(find.text('Call · Offline'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'checks each consultation rate and routes Recharge to Add money',
    (tester) async {
      num balance = 74.99;
      var walletRequests = 0;
      await _openProfile(
        tester,
        MockClient((request) async {
          return switch (request.url.path) {
            '/api/user/experts/expert-1' => _profileResponse(),
            '/api/user/transactions/walletHistory' => () {
              walletRequests++;
              return _walletResponse(balance);
            }(),
            '/api/user/recharge_offers' => _json({'data': []}),
            _ => throw StateError('Unexpected request: ${request.url}'),
          };
        }),
      );

      await tester.tap(find.text('Chat · ₹15/min'));
      await tester.pumpAndSettle();
      expect(find.text('Insufficient balance'), findsOneWidget);
      expect(find.textContaining('₹75 for 5 minutes of chat'), findsOneWidget);
      expect(find.textContaining('₹74.99'), findsOneWidget);
      expect(find.byType(ConsultationDetailsScreen), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Expert profile'), findsOneWidget);

      balance = 75;
      await tester.tap(find.text('Call · ₹20/min'));
      await tester.pumpAndSettle();
      expect(find.text('Insufficient balance'), findsOneWidget);
      expect(
        find.textContaining('₹100 for 5 minutes of calling'),
        findsOneWidget,
      );
      await tester.tap(find.text('Recharge'));
      await tester.pumpAndSettle();
      expect(find.byType(ExpertRechargeScreen), findsOneWidget);
      expect(find.text('Add money'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ConsultationDetailsScreen), findsNothing);
      await tester.tap(find.text('Chat · ₹15/min'));
      await tester.pumpAndSettle();
      expect(walletRequests, 3);
      expect(find.byType(ConsultationDetailsScreen), findsOneWidget);
      expect(find.text('Insufficient balance'), findsNothing);
    },
  );

  testWidgets('rechecks the wallet before connecting a paid session', (
    tester,
  ) async {
    var balance = 75;
    await _openProfile(
      tester,
      MockClient(
        (request) async => switch (request.url.path) {
          '/api/user/experts/expert-1' => _profileResponse(),
          '/api/user/transactions/walletHistory' => _walletResponse(balance),
          _ => throw StateError('Unexpected request: ${request.url}'),
        },
      ),
    );
    await tester.tap(find.text('Chat · ₹15/min'));
    await tester.pumpAndSettle();
    await _fillDetails(tester);

    balance = 74;
    await tester.tap(find.text('Start chat'));
    await tester.pumpAndSettle();
    expect(find.text('Insufficient balance'), findsOneWidget);
    expect(find.byType(ConsultationScreen), findsNothing);
  });

  testWidgets(
    'wallet errors block paid sessions and explicit free calls can open',
    (tester) async {
      var walletRequests = 0;
      await _openProfile(
        tester,
        MockClient((request) async {
          if (request.url.path == '/api/user/experts/expert-1') {
            return _profileResponse(voiceRate: 0);
          }
          expect(request.url.path, '/api/user/transactions/walletHistory');
          walletRequests++;
          return _json({'message': 'Unavailable'}, status: 503);
        }),
      );

      await tester.tap(find.text('Chat · ₹15/min'));
      await tester.pumpAndSettle();
      expect(
        find.text('Could not check your wallet balance. Please try again.'),
        findsOneWidget,
      );
      expect(find.byType(ConsultationDetailsScreen), findsNothing);
      expect(find.text('Insufficient balance'), findsNothing);

      await tester.tap(find.text('Free Call'));
      await tester.pumpAndSettle();
      expect(walletRequests, 1);
      expect(find.byType(ConsultationDetailsScreen), findsOneWidget);
    },
  );
}

Future<void> _openProfile(WidgetTester tester, MockClient client) async {
  SharedPreferences.setMockInitialValues({
    LocalStorage.userId: 'user-1',
    LocalStorage.accessToken: 'test-token',
    LocalStorage.name: 'Devotee',
  });
  final storage = LocalStorage();
  final service = HttpService(storage: storage, client: client);
  final socket = ConsultationSocket(url: '');
  addTearDown(service.dispose);
  addTearDown(socket.close);
  await tester.pumpWidget(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<LocalStorage>.value(value: storage),
        RepositoryProvider<ConsultationSocket>.value(value: socket),
      ],
      child: MaterialApp(
        home: ExpertProfileScreen(
          summary: const PujaExpert(id: 'expert-1', name: 'First Expert'),
          directory: ExpertDirectory(service, const ConsultationConfig()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

http.Response _profileResponse({int voiceRate = 20, bool online = true}) =>
    _json({
      'data': {
        'expert': {
          '_id': 'expert-1',
          'name': 'First Expert',
          'is_chat_online': online ? 'on' : 'off',
          'is_voice_online': online ? 'on' : 'off',
          'per_min_chat': 15,
          'per_min_voice_call': voiceRate,
        },
      },
    });

http.Response _walletResponse(num balance) => _json({
  'data': {'currentBalance': balance, 'walletHistory': []},
});

http.Response _json(Map<String, dynamic> body, {int status = 200}) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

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
