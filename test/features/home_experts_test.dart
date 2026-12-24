import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puja_experts/core/network/api_endpoints.dart';
import 'package:puja_experts/core/network/http_service.dart';
import 'package:puja_experts/core/storage/local_storage.dart';
import 'package:puja_experts/data/models/puja.dart';
import 'package:puja_experts/data/repositories/puja_repository.dart';
import 'package:puja_experts/features/expert_consultation/data/consultation_signaling.dart';
import 'package:puja_experts/features/expert_consultation/data/expert_directory.dart';
import 'package:puja_experts/features/expert_consultation/presentation/home_expert_section.dart';
import 'package:puja_experts/presentation/bloc/puja/puja_bloc.dart';
import 'package:puja_experts/presentation/router/app_router.dart';
import 'package:puja_experts/presentation/screens/puja/home_puja_screen.dart';
import 'package:puja_experts/widgets/home_section_header.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('dashboard parses expert thumbnails, rates and availability', () {
    // Match getPujaHomePageData, where the lists are siblings under data.
    final home = PujaHomeData.fromJson({
      'data': {
        'specialPujas': [
          {'_id': 'special'},
        ],
        'pujas': [
          {'_id': 'regular'},
        ],
        'experts': [
          {
            '_id': 'first',
            'name': 'Nidhi Gupta',
            'profile_img': '/astro_profile_images_thumb/photo.jpg',
            'is_chat': 'on',
            'is_chat_online': 'on',
            'per_min_chat': 10,
            'busy': false,
          },
          null,
          {'name': 'Missing ID'},
          {
            '_id': 'second',
            'name': 'Bharat',
            'is_chat': 'off',
            'is_chat_online': 'on',
          },
          {
            '_id': 'third',
            'name': 'Deepanshi',
            'is_chat_online': 'on',
            'busy': true,
          },
        ],
      },
    });
    expect(home.specialPuja?.id, 'special');
    expect(home.pujas.single.id, 'regular');
    expect(home.experts.map((e) => e.id), ['first', 'second', 'third']);
    expect(
      home.experts.first.imageUrl,
      ApiEndpoints.image('/astro_profile_images_thumb/photo.jpg'),
    );
    expect(home.experts.first.chatRate, 10);
    expect(home.experts.first.canChat, isTrue);
    expect(home.experts.first.canCall, isFalse);
    expect(home.experts[1].canChat, isFalse);
    expect(home.experts.last.isBusy, isTrue);
    expect(PujaHomeData.fromJson({'experts': null}).experts, isEmpty);
  });

  testWidgets(
    'iOS Home hides status badges and links to the profile and directory',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final socket = ConsultationSocket(url: '');
      addTearDown(socket.close);
      final paths = <String>[];
      final homePath = Uri.parse(
        '${ApiEndpoints.baseUrl}${ApiEndpoints.pujaHome}',
      ).path;
      final directoryPath = Uri.parse(ApiEndpoints.expertDirectoryUrl).path;
      var includeExperts = true;
      final service = HttpService(
        storage: LocalStorage(),
        client: MockClient((request) async {
          final path = request.url.path;
          paths.add(path);
          final data = switch (path) {
            _ when path == homePath => {
              if (includeExperts)
                'experts': [
                  {'_id': 'one', 'name': 'Nidhi', 'is_chat_online': 'on'},
                  {'_id': 'two', 'name': 'Bharat', 'busy': true},
                  {'_id': 'three', 'name': 'Deepanshi'},
                  {'_id': 'four', 'name': 'Long expert name for a small card'},
                ],
            },
            _ when path == '${directoryPath}one' => {
              'expert': {
                '_id': 'one',
                'name': 'Nidhi',
                'about': 'Selected profile',
              },
            },
            '/api/user/puja/' => {'pujas': []},
            _ when path == directoryPath => [
              {'_id': 'another', 'name': 'Directory expert'},
            ],
            '/api/user/transactions/walletHistory' => {
              'currentBalance': 0,
              'walletHistory': [],
            },
            _ => throw StateError('Unexpected request: $path'),
          };
          return http.Response(jsonEncode({'data': data}), 200);
        }),
      );
      addTearDown(service.dispose);
      final bloc = PujaBloc(PujaRepository(http: service));
      addTearDown(bloc.close);
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider.value(value: socket),
            RepositoryProvider.value(
              value: ExpertDirectory(service, const ConsultationConfig()),
            ),
          ],
          child: BlocProvider.value(
            value: bloc,
            child: const MaterialApp(
              home: Scaffold(body: HomePujaScreen()),
              onGenerateRoute: AppRouter.onGenerateRoute,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The dashboard supplies the cards. Availability stays on the profile.
      expect(paths, [homePath]);
      expect(find.text('Talk with Experts'), findsOneWidget);
      expect(find.text('Connect'), findsNWidgets(4));
      expect(find.text('Online'), findsNothing);
      expect(find.text('Busy'), findsNothing);
      expect(find.text('Offline'), findsNothing);
      final name = tester.widget<Text>(find.text('Nidhi'));
      expect(name.style?.fontSize, 13);
      expect(name.style?.fontWeight, FontWeight.normal);
      for (final title in ['Talk with Experts', 'Puja List']) {
        expect(tester.widget<Text>(find.text(title)).style?.fontSize, 18);
      }
      expect(
        tester.getTopLeft(find.text('Nidhi')).dy,
        lessThan(tester.getTopLeft(find.text('Puja List')).dy),
      );

      // Connect loads just the selected profile. View All loads the directory.
      await tester.tap(find.text('Connect').first);
      await tester.pumpAndSettle();
      expect(paths, [homePath, '${directoryPath}one']);
      expect(find.text('Selected profile'), findsOneWidget);
      socket.applyExpertStatus({'expert_id': 'one', 'status': 'busy'});
      await tester.pump();
      expect(find.text('Chat Busy'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Busy'), findsNothing);
      await tester.tap(
        find.descendant(
          of: find.byType(HomeExpertSection),
          matching: find.text('View All'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Directory expert'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // The two matching View All buttons must still open different lists.
      expect(find.byType(HomeSectionHeader), findsNWidgets(2));
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(HomeSectionHeader, 'Puja List'),
          matching: find.text('View All'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('All Pujas'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Swipe to reveal the last expert on a narrow screen.
      final lastName = find.text('Long expert name for a small card');
      expect(lastName.hitTestable(), findsNothing);
      await tester.drag(find.text('Bharat'), const Offset(-260, 0));
      await tester.pumpAndSettle();
      expect(lastName.hitTestable(), findsOneWidget);

      // An older dashboard without experts still leaves the directory accessible.
      includeExperts = false;
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 350));
      await tester.pumpAndSettle();
      expect(paths.where((path) => path == homePath), hasLength(2));
      expect(find.text('Connect'), findsNothing);
      expect(find.text('Puja Experts'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
