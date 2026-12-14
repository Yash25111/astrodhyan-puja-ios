import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puja_experts/core/network/http_service.dart';
import 'package:puja_experts/core/storage/local_storage.dart';
import 'package:puja_experts/features/expert_consultation/data/product_message_parser.dart';
import 'package:puja_experts/features/expert_consultation/domain/consultation.dart';
import 'package:puja_experts/features/expert_consultation/presentation/consultation_message_bubble.dart';
import 'package:puja_experts/features/shop/data/shop_repository.dart';
import 'package:puja_experts/features/shop/presentation/shop_product_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _prefix = ProductMessageParser.prefix;
const _payload =
    '${_prefix}type:product/name:Rudraksha Bracelet,price:759,actualPrice:999,quantity:2,id:bracelet-1';

void main() {
  test(
    'parses the reference product format and its original and payable prices',
    () {
      final parsed = ProductMessageParser.tryParse(
        '  $_prefix'
        r'#$%#$@##'
        'type:product/name:Bracelet, Small,price:₹759.50,actualPrice:₹1,299,quantity:2,id:bracelet-1,recommendationId:rec-1,image:https://example.com:8443/bracelet.jpg',
      )!;
      expect(parsed.product.id, 'bracelet-1');
      expect(parsed.product.name, 'Bracelet, Small');
      expect(parsed.product.price, 759.50);
      expect(parsed.product.listPrice, 1299);
      expect(parsed.product.image, 'https://example.com:8443/bracelet.jpg');
      expect(parsed.product.stock, 2);
      expect(parsed.hasStockQuantity, isTrue);

      final minimal = ProductMessageParser.tryParse(
        '${_prefix}type:product/name:Free sample,price:0,id:sample-1',
      )!;
      expect(minimal.product.price, 0);
      expect(minimal.product.listPrice, 0);
      expect(minimal.hasStockQuantity, isFalse);

      for (final invalid in [
        'See $_payload',
        _prefix,
        '${_prefix}type:product/name:Missing ID,price:50',
        '${_prefix}type:product/name:Invalid ID,price:50,id:item?x=1',
        '${_prefix}type:product/name:Invalid price,price:NaN,id:item',
      ]) {
        expect(ProductMessageParser.tryParse(invalid), isNull, reason: invalid);
      }
    },
  );

  testWidgets('shows a product card and opens the real shop route by ID', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final paths = <String>[];
    final service = HttpService(
      storage: LocalStorage(),
      client: MockClient((request) async {
        final path = request.url.path;
        paths.add(path);
        final response = switch (path) {
          '/api/user/cart/count' => {'totalItems': 0},
          '/api/user/product/bracelet-1' => {
            'data': {
              'product': {
                '_id': 'bracelet-1',
                'name': 'Rudraksha Bracelet',
                'actualPrice': 759,
                'displayedPrice': 999,
                'quantity': 2,
              },
            },
          },
          _ => throw StateError('Unexpected request: $path'),
        };
        return http.Response(jsonEncode(response), 200);
      }),
    );
    addTearDown(service.dispose);

    await tester.pumpWidget(
      RepositoryProvider.value(
        value: ShopRepository(service),
        child: _chat([_bubble(_payload), _bubble(_prefix)]),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Product recommendation'), findsOneWidget);
    expect(find.text('Rudraksha Bracelet'), findsOneWidget);
    expect(find.text('₹759'), findsOneWidget);
    expect(find.text('₹999'), findsOneWidget);
    expect(find.text('Only 2 left'), findsOneWidget);
    expect(find.text('Product information unavailable'), findsOneWidget);
    expect(find.text(_payload), findsNothing);
    expect(paths, isEmpty);

    await tester.tap(find.text('View Product'));
    await tester.pumpAndSettle();
    expect(find.byType(ShopProductScreen), findsOneWidget);
    expect(paths, contains('/api/user/product/bracelet-1'));
    expect(find.text('Rudraksha Bracelet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('launches leading HTTP and HTTPS links externally when tapped', (
    tester,
  ) async {
    const httpUrl = 'http://example.com/';
    const httpsUrl = 'https://example.com/guide?tab=1#help';
    const withNote = '$httpsUrl Read this guide';
    const plainText = 'Read this guide: $httpsUrl';
    const invalidUrl = 'https:///missing-host';
    final calls = <MethodCall>[];
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return (call.arguments as Map)['url'] != httpUrl;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(
      _chat([
        _bubble('  $withNote'),
        _bubble(httpUrl),
        _bubble(plainText),
        _bubble(invalidUrl),
      ]),
    );
    expect(find.widgetWithText(SelectableText, plainText), findsOneWidget);
    expect(find.widgetWithText(SelectableText, invalidUrl), findsOneWidget);
    expect(calls, isEmpty);

    await tester.tap(find.text(withNote));
    await tester.pumpAndSettle();
    expect(calls.single.method, 'launch');
    expect(calls.single.arguments, containsPair('url', httpsUrl));
    expect(calls.single.arguments, containsPair('useWebView', false));

    await tester.tap(find.text(httpUrl));
    await tester.pumpAndSettle();
    expect(calls.last.arguments, containsPair('url', httpUrl));
    expect(find.text('Could not open the link.'), findsOneWidget);
  });
}

Widget _chat(List<Widget> bubbles) => MaterialApp(
  home: Scaffold(body: ListView(children: bubbles)),
);

Widget _bubble(String content) => ConsultationMessageBubble(
  message: ConsultationMessage(id: content, content: content, isMine: false),
);
