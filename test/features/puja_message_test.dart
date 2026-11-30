import 'dart:convert';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:puja_experts/core/network/http_service.dart';
import 'package:puja_experts/core/storage/local_storage.dart';
import 'package:puja_experts/data/repositories/puja_repository.dart';
import 'package:puja_experts/presentation/bloc/puja/puja_bloc.dart';
import 'package:puja_experts/presentation/screens/puja/puja_detail_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puja_experts/app_colors.dart';
import 'package:puja_experts/features/expert_consultation/data/puja_message_parser.dart';
import 'package:puja_experts/features/expert_consultation/domain/consultation.dart';
import 'package:puja_experts/features/expert_consultation/presentation/consultation_message_bubble.dart';
import 'package:puja_experts/presentation/router/app_router.dart';
import 'package:puja_experts/presentation/screens/puja/widgets/puja_list_card.dart';

void main() {
  const prefix = PujaMessageParser.prefix;
  const pujaId = '6889edc19253f27d0a7a3b7e';
  const slug = 'rudrabhishek-puja';
  const payload =
      '${prefix}type:puja/name:Rudra Abhishek,price:1499,actualPrice:1199,id:$pujaId,slug:$slug,image:https://example.com/puja.jpg,location:Varanasi,isPopular:true';

  test(
    'reference protocol preserves commas in names and colons in image URLs',
    () {
      final puja = PujaMessageParser.tryParse(
        prefix +
            r'#$%#$@##' +
            'type:puja/name:Rudra Abhishek, Special,price:₹1,499,actualPrice:₹1,199.50,id:puja-1,image:https://example.com:8443/public/puja.jpg?time=09:30,location:Shri Temple, Varanasi,date:2026-12-01,rating:4.8,isPopular:true',
      )!;
      expect(puja.id, 'puja-1');
      expect(puja.title, 'Rudra Abhishek, Special');
      expect(puja.displayedPrice, 1499);
      expect(puja.actualPrice, 1199.5);
      expect(
        puja.pujaImage,
        'https://example.com:8443/public/puja.jpg?time=09:30',
      );
      expect(puja.location, 'Shri Temple, Varanasi');
      expect(puja.pujaDate, '2026-12-01');
      expect(puja.rating, 4.8);
      expect(puja.isPopular, isTrue);
    },
  );

  test(
    'a slug following the ID is parsed separately from the detail identifier',
    () {
      final puja = PujaMessageParser.tryParse(
        '${prefix}type:puja/name:Rudrabhishek Puja,price:1499,actualPrice:1199,id:$pujaId,slug:$slug',
      )!;
      expect(puja.id, pujaId);
      expect(puja.slug, slug);
    },
  );

  test('additional server fields cannot be appended to a Puja ID', () {
    final puja = PujaMessageParser.tryParse(
      '${prefix}type:puja/name:Rudrabhishek Puja,price:1499,id:$pujaId,recommendationId:rec-1,slug:$slug',
    )!;
    expect(puja.id, pujaId);
    expect(puja.slug, slug);
  });

  test(
    'optional recommendation fields use catalog defaults and free prices remain valid',
    () {
      final puja = PujaMessageParser.tryParse(
        '${prefix}type:puja/name:Daily Puja,price:0,id:puja-free',
      )!;
      expect(puja.actualPrice, 0);
      expect(puja.pujaImage, isEmpty);
      expect(puja.isPopular, isFalse);
    },
  );

  test(
    'ordinary text and incomplete or invalid payloads do not become tappable Puja cards',
    () {
      for (final text in [
        'Plain message',
        'A message mentioning $payload',
        prefix,
        '${prefix}type:puja/name:Missing ID,price:100',
        '${prefix}type:puja/name:Bad ID,price:100,id:bad id',
        '${prefix}type:puja/name:Bad ID,price:100,id:puja-1?slug=wrong',
        '${prefix}type:puja/name:Bad price,price:NaN,id:p1',
        '${prefix}type:puja/name:Bad price,price:-1,id:p1',
        '${prefix}type:puja/name:Bad price,price:100,actualPrice:invalid,id:p1',
      ]) {
        expect(PujaMessageParser.tryParse(text), isNull, reason: text);
      }
    },
  );

  for (final isMine in [false, true]) {
    testWidgets(
      '${isMine ? 'outgoing' : 'incoming'} Puja bubbles reuse the catalog card and open its ID',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 568));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await _cachePujaImage(tester);
        RouteSettings? opened;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(
                seedColor: AppColors.primary,
              ).copyWith(primary: AppColors.primary, onPrimary: Colors.white),
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(1.2)),
              child: child!,
            ),
            onGenerateRoute: (settings) {
              opened = settings;
              return MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Puja details')),
              );
            },
            home: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  ConsultationMessageBubble(
                    message: ConsultationMessage(
                      id: 'm1',
                      content: payload,
                      isMine: isMine,
                      sentAt: DateTime(2026, 11, 23, 10),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(PujaListCard), findsOneWidget);
        expect(find.text('Rudra Abhishek'), findsOneWidget);
        expect(find.text('₹1199'), findsOneWidget);
        expect(find.text('Varanasi'), findsOneWidget);
        expect(find.text('Popular'), findsOneWidget);
        expect(find.text(payload), findsNothing);
        await tester.ensureVisible(find.text('View Puja'));
        await tester.tap(find.text('View Puja'));
        await tester.pumpAndSettle();
        expect(opened?.name, AppRouter.detail);
        expect(opened?.arguments, pujaId);
        expect(find.text('Puja details'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'tapping a recommendation loads the actual Puja details page with a clean API path',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await _cachePujaImage(tester);
      final requests = <Uri>[];
      final service = HttpService(
        storage: LocalStorage(),
        client: MockClient((request) async {
          requests.add(request.url);
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'puja': {
                  '_id': pujaId,
                  'slug': slug,
                  'title': 'Rudra Abhishek',
                  'pujaImage': 'https://example.com/puja.jpg',
                  'displayedPrice': 1499,
                  'actualPrice': 1199,
                  'location': 'Varanasi',
                  'pujaDate': '2026-12-01',
                },
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      final bloc = PujaBloc(PujaRepository(http: service));
      addTearDown(service.dispose);
      addTearDown(bloc.close);
      await tester.pumpWidget(
        BlocProvider.value(
          value: bloc,
          child: MaterialApp(
            onGenerateRoute: AppRouter.onGenerateRoute,
            home: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: const [
                  ConsultationMessageBubble(
                    message: ConsultationMessage(
                      id: 'm1',
                      content: payload,
                      isMine: false,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rudra Abhishek'));
      await tester.pumpAndSettle();
      expect(find.byType(PujaDetailScreen), findsOneWidget);
      expect(requests.single.path, '/api/user/puja/$pujaId');
      expect(requests.single.queryParameters, {'lang': 'en'});
      expect(bloc.state.detail?.puja.id, pujaId);
      expect(find.text('Book This Puja'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('an incomplete Puja message shows a readable fallback', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ConsultationMessageBubble(
            message: ConsultationMessage(
              id: 'm1',
              content: prefix,
              isMine: false,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Puja information unavailable'), findsOneWidget);
    expect(find.text(prefix), findsNothing);
    expect(find.byType(PujaListCard), findsNothing);
  });
}

// Keep image loading deterministic without native cache-directory plugins or
// HTTP requests. The catalog card receives a cached image for the fixture URL.
Future<void> _cachePujaImage(WidgetTester tester) async {
  final image = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(AppColors.cream, ui.BlendMode.src);
    final picture = recorder.endRecording();
    final image = await picture.toImage(1, 1);
    picture.dispose();
    return image;
  });
  imageCache.putIfAbsent(
    const CachedNetworkImageProvider('https://example.com/puja.jpg'),
    () => OneFrameImageStreamCompleter(Future.value(ImageInfo(image: image!))),
  );
  addTearDown(() {
    imageCache.clear();
    imageCache.clearLiveImages();
  });
}
