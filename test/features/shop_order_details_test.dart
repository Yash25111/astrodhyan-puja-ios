import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puja_experts/core/network/http_service.dart';
import 'package:puja_experts/core/storage/local_storage.dart';
import 'package:puja_experts/features/shop/data/shop_repository.dart';
import 'package:puja_experts/features/shop/presentation/shop_orders_screen.dart';
import 'package:puja_experts/features/shop/presentation/shop_product_screen.dart';
import 'package:puja_experts/widgets/app_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _detailRoute =
    '/api/user/payment/getProductDetailsFromOrder/record-1/bracelet-1';
const _reportUrl = 'https://example.com/shop/lab-report.pdf';

void main() {
  testWidgets(
    'opens the order record and shows delivery, lab, price and address details',
    (tester) async {
      final urls = <String>[];
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path != '/api/user/cart/count') urls.add(path);
        final response = switch (path) {
          '/api/user/cart/count' => {'totalItems': 1},
          '/api/user/payment/product_transactions' => _orders(
            'OUT_FOR_DELIVERY',
          ),
          _detailRoute => _details('OUT_FOR_DELIVERY'),
          _ => throw StateError('Unexpected order request: ${request.url}'),
        };
        return http.Response(jsonEncode(response), 200);
      });

      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      final messenger = tester.binding.defaultBinaryMessenger;
      final launches = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        launches.add(call);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      await _openOrder(tester, client);
      expect(urls, ['/api/user/payment/product_transactions', _detailRoute]);
      expect(find.text('Delivery status'), findsOneWidget);
      expect(find.text('Order placed'), findsOneWidget);
      expect(find.text('Shipped'), findsOneWidget);
      expect(find.text('Delivered'), findsOneWidget);
      expect(find.text('Out For Delivery'), findsOneWidget);
      expect(find.text('Expected by'), findsOneWidget);
      expect(find.text('07 Dec 2026'), findsOneWidget);
      expect(find.text('Review this product'), findsNothing);

      await _reveal(tester, find.text('Open lab report'));
      expect(find.text('Refractive index'), findsOneWidget);
      expect(find.text('1.54'), findsOneWidget);
      expect(find.text('Hardness'), findsOneWidget);
      expect(find.text('Sample tested'), findsOneWidget);
      await tester.tap(find.text('Open lab report'));
      await tester.pumpAndSettle();
      expect(launches.single.method, 'launch');
      expect(launches.single.arguments, containsPair('url', _reportUrl));
      expect(launches.single.arguments, containsPair('useWebView', false));

      await _reveal(tester, find.text('Price details'));
      expect(find.text('List price'), findsOneWidget);
      expect(find.text('₹1,500.5'), findsOneWidget);
      expect(find.text('−₹300'), findsOneWidget);
      expect(find.text('Coupon discount'), findsOneWidget);
      expect(find.text('−₹100'), findsOneWidget);
      expect(find.text('GST'), findsOneWidget);
      expect(find.text('₹25.25'), findsOneWidget);
      expect(find.text('Shipping charges'), findsOneWidget);
      expect(find.text('Free'), findsOneWidget);
      expect(find.text('Total amount'), findsOneWidget);
      expect(find.text('₹1,125.75'), findsWidgets);
      expect(find.text('You saved ₹400 on this item.'), findsOneWidget);

      await _reveal(tester, find.text('Delivery address'));
      expect(find.text('ORDER-101'), findsOneWidget);
      expect(find.text('Paid'), findsOneWidget);
      expect(find.text('Test Customer'), findsOneWidget);
      expect(find.text('Near the temple'), findsOneWidget);
      expect(find.text('Delhi, Delhi, 110001'), findsOneWidget);
      await _reveal(tester, find.text('Delivery updates'));
      expect(find.text('Your parcel left the local hub'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reviews delivered products using the detail transaction id and opens product pages',
    (tester) async {
      Map<String, dynamic>? postedReview;
      var detailRequests = 0;
      final client = MockClient((request) async {
        final response = switch (request.url.path) {
          '/api/user/cart/count' => {'totalItems': 1},
          '/api/user/payment/product_transactions' => _orders('DELIVERED'),
          _detailRoute => () {
            detailRequests++;
            return _details('DELIVERED');
          }(),
          '/api/user/productReview/submit' => () {
            postedReview = jsonDecode(request.body) as Map<String, dynamic>;
            return {'success': true};
          }(),
          '/api/user/product/bracelet-1' => _product(
            'bracelet-1',
            'Tiger Eye Bracelet',
          ),
          '/api/user/product/bell-2' => _product('bell-2', 'Puja Bell'),
          _ => throw StateError('Unexpected order request: ${request.url}'),
        };
        return http.Response(jsonEncode(response), 200);
      });

      await _openOrder(tester, client);
      expect(find.text('Delivered on'), findsOneWidget);
      expect(find.text('06 Dec 2026'), findsOneWidget);

      await _reveal(tester, find.text('Tiger Eye Bracelet'));
      await tester.tap(find.text('Tiger Eye Bracelet'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ShopProductScreen>(find.byType(ShopProductScreen))
            .productId,
        'bracelet-1',
      );
      await tester.pageBack();
      await tester.pumpAndSettle();

      await _reveal(tester, find.text('Review this product'));
      await tester.tap(find.text('Review this product'));
      await tester.pumpAndSettle();
      final dialog = find.byType(AppDialog);
      final stars = find.descendant(
        of: dialog,
        matching: find.byIcon(Icons.star_border),
      );
      await tester.tap(stars.at(3));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Submit review'),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.byType(TextFormField),
        'Well made and arrived safely.',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit review'));
      await tester.pumpAndSettle();

      expect(postedReview, {
        'transactionId': 'review-transaction-1',
        'productId': 'bracelet-1',
        'rating': 4,
        'review': 'Well made and arrived safely.',
      });
      expect(detailRequests, 2);
      await _reveal(tester, find.text('4 / 5'));
      expect(find.text('Review this product'), findsNothing);

      await tester.pump(const Duration(seconds: 4));
      await _reveal(tester, find.text('Puja Bell'));
      expect(find.text('More items in this order (1)'), findsOneWidget);
      await tester.tap(find.text('Puja Bell'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ShopProductScreen>(find.byType(ShopProductScreen))
            .productId,
        'bell-2',
      );
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _openOrder(WidgetTester tester, MockClient client) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({
    LocalStorage.accessToken: 'test-token',
  });
  final service = HttpService(storage: LocalStorage(), client: client);
  addTearDown(service.dispose);
  await tester.pumpWidget(
    RepositoryProvider(
      create: (_) => ShopRepository(service),
      child: const MaterialApp(home: ShopOrdersScreen()),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.byTooltip('Cart'), findsOneWidget);
  await tester.tap(find.text('Tiger Eye Bracelet'));
  await tester.pumpAndSettle();
  expect(find.text('Order details'), findsOneWidget);
  expect(find.byTooltip('Cart'), findsOneWidget);
}

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 180);
  await tester.pumpAndSettle();
}

Map<String, dynamic> _orders(String status) => {
  'transactions': [
    {
      '_id': 'record-1',
      'transactionId': 'payment-transaction-1',
      'orderId': 'ORDER-101',
      'created_at': '2026-12-01',
      'product': {
        'productId': 'bracelet-1',
        'name': 'Tiger Eye Bracelet',
        'totalPrice': 1125.75,
        'deliveryStatus': status,
      },
    },
  ],
};

Map<String, dynamic> _details(String status) => {
  'mainProduct': {
    'productId': 'bracelet-1',
    'name': 'Tiger Eye Bracelet',
    'quantity': 1,
    'deliveryStatus': status,
    'rating': 0,
    'estimatedDelivery': '2026-12-07',
    if (status == 'DELIVERED') 'deliveryDate': '2026-12-06',
    'displayedPrice': '1500.50',
    'actualPrice': 1200.5,
    'discountAmount': 300,
    'CouponDiscountAmount': 100,
    'gstAmount': 25.25,
    'shippingCharge': 0,
    'finalPrice': '1125.75',
    'labReport': true,
    'labReportData': {
      'title': 'Sample Lab',
      'reportNumber': 'REPORT-01',
      'specificGravity': '2.64',
      'refractiveIndex': '1.54',
      'hardness': '7',
      'magnification': '10×',
      'comments': 'Sample tested',
      'reportUrl': _reportUrl,
    },
    'deliveryHistory': [
      {
        'status': 'SHIPPED',
        'message': 'Your parcel left the local hub',
        'changedAt': '2026-12-04',
      },
    ],
  },
  'orderInfo': {
    'transactionId': 'review-transaction-1',
    'orderId': 'ORDER-101',
    'status': 'PAID',
    'orderDate': '2026-12-01',
    'shippingDetails': {
      'name': 'Test Customer',
      'mobileNumber': '9999999999',
      'address': {
        'address': '2 Sample Road',
        'landmark': 'Near the temple',
        'city': 'Delhi',
        'state': 'Delhi',
        'pincode': '110001',
      },
    },
  },
  'otherItemsInOrder': [
    {
      'productId': 'bell-2',
      'name': 'Puja Bell',
      'deliveryStatus': status,
      'finalPrice': 250,
    },
  ],
};

Map<String, dynamic> _product(String id, String name) => {
  'data': {
    'product': {'_id': id, 'name': name, 'quantity': 5, 'actualPrice': 250},
  },
};
