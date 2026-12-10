import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puja_experts/core/network/api_exception.dart';
import 'package:puja_experts/core/network/http_service.dart';
import 'package:puja_experts/core/storage/local_storage.dart';
import 'package:puja_experts/features/shop/data/shop_repository.dart';
import 'package:puja_experts/features/shop/presentation/shop_cart_screen.dart';
import 'package:puja_experts/features/shop/presentation/shop_checkout_screen.dart';
import 'package:puja_experts/features/shop/presentation/shop_screen.dart';
import 'package:puja_experts/features/shop/presentation/shop_widgets.dart';
import 'package:puja_experts/services/payment_gateway.dart';
import 'package:puja_experts/services/payment_service.dart';
import 'package:puja_experts/widgets/app_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final verticalScroll = find.byWidgetPredicate(
    (widget) =>
        widget is Scrollable && widget.axisDirection == AxisDirection.down,
  );
  final listing = {
    '_id': 'product-1',
    'name': 'Brass Diya',
    'actualPrice': 249.5,
    'displayedPrice': 299,
    'quantity': 4,
    'rating': 4.6,
  };
  const addressResponse = {
    'addresses': [
      {
        '_id': 'address-1',
        'name': 'Test Customer',
        'mobileNumber': '9999999999',
        'pincode': '110001',
        'city': 'New Delhi',
        'state': 'Delhi',
        'address': 'Test address',
        'landmark': 'Test landmark',
        'isDefault': true,
      },
    ],
  };
  const deliveryResponse = {
    'serviceable': true,
    'estimatedDays': 3,
    'estimatedDate': '2026-12-07',
    'customerCharges': {'shipping': 40, 'amountOfFreeShipping': 50},
  };

  for (final scale in [1.0, 2.0]) {
    testWidgets('two-line shop category labels fit at text scale $scale', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final client = MockClient((request) async {
        final data = switch (request.url.path) {
          '/api/user/category/home_categories_products' => {
            'shop_by_category': [
              {'_id': 'decor', 'name': 'Home Decor'},
              {'_id': 'pendant', 'name': 'Pendant and Mala'},
            ],
            'shop_by_purpose': [
              {'_id': 'career', 'name': 'Career Growth'},
            ],
          },
          '/api/user/cart/count' => {'totalItems': 0},
          _ => throw StateError('Unexpected request: ${request.url.path}'),
        };
        return http.Response(jsonEncode(data), 200);
      });
      final httpService = HttpService(storage: LocalStorage(), client: client);
      addTearDown(httpService.dispose);
      await tester.pumpWidget(
        RepositoryProvider(
          create: (_) => ShopRepository(httpService),
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const ShopScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      for (final name in ['Home Decor', 'Pendant and Mala', 'Career Growth']) {
        final label = find.text(name);
        final card = find.ancestor(of: label, matching: find.byType(Card));
        expect(
          tester.getRect(card).bottom,
          greaterThan(tester.getRect(label).bottom),
        );
      }
    });
  }

  for (final scale in [1.0, 2.0]) {
    testWidgets('product cards add directly to cart at text scale $scale', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final soldOut = {
        ...listing,
        '_id': 'product-2',
        'name': 'Brass Bell',
        'quantity': 0,
      };
      final products = [listing, soldOut];
      var quantity = 0;
      final addedQuantities = <int>[];
      final client = MockClient((request) async {
        final data = switch (request.url.path) {
          '/api/user/category/home_categories_products' => {
            'shop_by_category': [
              {'_id': 'supplies', 'name': 'Puja supplies'},
            ],
            'newArrivals': products,
          },
          '/api/user/product/byCategory/supplies' => {'productData': products},
          '/api/user/cart/count' => {'totalItems': quantity},
          '/api/user/cart' => {
            'cart': {
              'items': [
                if (quantity > 0)
                  {
                    'productId': 'product-1',
                    'quantity': quantity,
                    'availableQuantity': 4,
                  },
              ],
            },
          },
          '/api/user/cart/add' => _cartMutation(request, (count) {
            addedQuantities.add(count);
            quantity += count;
          }),
          _ => throw StateError(
            'Unexpected shop request: ${request.method} ${request.url.path}',
          ),
        };
        return http.Response(jsonEncode(data), 200);
      });
      final httpService = HttpService(storage: LocalStorage(), client: client);
      addTearDown(httpService.dispose);
      await tester.pumpWidget(
        RepositoryProvider(
          create: (_) => ShopRepository(httpService),
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const ShopScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Finder buttonFor(String name) => find.descendant(
        of: find.ancestor(
          of: find.text(name),
          matching: find.byType(ShopProductCard),
        ),
        matching: find.byType(ElevatedButton),
      );
      final addButton = buttonFor('Brass Diya');
      expect(
        tester.widget<ElevatedButton>(buttonFor('Brass Bell')).onPressed,
        isNull,
      );
      await tester.ensureVisible(addButton);
      await tester.pumpAndSettle();
      await tester.tap(addButton);
      await tester.pumpAndSettle();
      expect(addedQuantities, [1]);
      expect(find.byType(ShopCartScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      final badge = find.descendant(
        of: find.byTooltip('Cart'),
        matching: find.byType(Badge),
      );
      expect(
        tester.widget<Badge>(badge).label,
        isA<Text>().having((label) => label.data, 'count', '1'),
      );

      await tester.ensureVisible(find.text('Puja supplies'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Puja supplies'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Cart'), findsOneWidget);
      await tester.ensureVisible(addButton);
      await tester.pumpAndSettle();
      await tester.tap(addButton);
      await tester.pumpAndSettle();
      expect(addedQuantities, [1, 1]);
      expect(find.byType(ShopCartScreen), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        tester.widget<Badge>(badge).label,
        isA<Text>().having((label) => label.data, 'count', '2'),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'cart checkout creates an order and pays the server total in one tap',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({
        LocalStorage.accessToken: 'test-token',
      });
      final requests = <String>[];
      var cartQuantity = 0;
      final client = MockClient((request) async {
        final route = request.url.path;
        requests.add('${request.method} $route');
        if (!route.contains('/delivery/')) {
          expect(request.headers['authorization'], 'Bearer test-token');
        }
        final response = switch (route) {
          '/api/user/category/home_categories_products' => {
            'newArrivals': [
              listing,
              {
                ...listing,
                '_id': 'product-2',
                'name': 'Brass Bell',
                'quantity': 5,
              },
            ],
          },
          '/api/user/product/product-1' => {
            'data': {
              'product': {
                ...listing,
                'description': 'A brass oil lamp',
                'details': [
                  {'key': 'Material', 'value': 'Brass'},
                ],
                'features':
                    '<p><strong>Key details</strong></p>'
                    '<ul><li>Solid brass &amp; cotton wick</li><li>Reusable</li></ul>',
              },
              'latestReviews': [
                {
                  'userId': {'name': 'Test reviewer'},
                  'rating': 5,
                  'review': 'Well made',
                },
              ],
            },
          },
          '/api/user/cart/count' => {'totalItems': cartQuantity},
          '/api/user/cart/add' => _cartMutation(
            request,
            (quantity) => cartQuantity += quantity,
          ),
          '/api/user/cart/update/' => _cartMutation(
            request,
            (quantity) => cartQuantity = quantity,
          ),
          '/api/user/cart' => {
            'cart': {
              'items': [
                {
                  'productId': 'product-1',
                  'name': 'Brass Diya',
                  'quantity': cartQuantity,
                  'availableQuantity': 2,
                  'actualPrice': 249.5,
                  'displayedPrice': 299,
                },
              ],
              'summary': {
                'subtotal': 249.5 * cartQuantity,
                'mrpTotal': 299 * cartQuantity,
                'savedAmount': 49.5 * cartQuantity,
                'totalAmount': 249.5 * cartQuantity + 37,
                'gst': {'amount': 2},
                'delivery': {'charge': 35, 'amountToFreeShipping': 75},
              },
            },
          },
          '/api/user/address/' => addressResponse,
          '/api/user/delivery/estimateCharges' => _quote(
            request,
            deliveryResponse,
          ),
          '/api/user/product/validateCoupon' => _coupon(request),
          '/api/user/payment/create_product_order' => _order(request, {
            'addressId': 'address-1',
            'fromCart': true,
            'couponCode': 'SAVE20',
          }),
          _ => throw StateError('Unexpected request: ${request.method} $route'),
        };
        return http.Response(
          jsonEncode(response),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final httpService = HttpService(storage: LocalStorage(), client: client);
      addTearDown(httpService.dispose);
      final gateway = _ShopGateway();
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider(create: (_) => ShopRepository(httpService)),
            RepositoryProvider<PaymentService>(
              create: (_) => PaymentService(gateway: gateway),
              dispose: (payment) => payment.dispose(),
            ),
          ],
          child: const MaterialApp(home: ShopScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final productCard = find.ancestor(
        of: find.text('Brass Diya'),
        matching: find.byType(ShopProductCard),
      );
      _expectBadgeAtTopRight(
        tester,
        find.descendant(of: productCard, matching: find.byType(ShopImage)),
      );
      expect(find.text('Brass Bell'), findsOneWidget);
      expect(find.text('Only 5 left'), findsNothing);

      await tester.tap(find.text('Brass Diya'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Increase quantity'), findsNothing);
      _expectBadgeAtTopRight(tester, find.byType(ShopImage));
      expect(find.text('17% off'), findsOneWidget);
      expect(find.text('4.6'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Check delivery'),
        150,
        scrollable: verticalScroll,
      );
      await tester.enterText(find.byType(TextFormField), '110001');
      await tester.tap(find.text('Check delivery'));
      await tester.pumpAndSettle();
      expect(find.text('07 Dec 2026'), findsOneWidget);
      expect(find.text('3 days'), findsOneWidget);
      expect(find.text('₹40'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Features & Benefits'),
        150,
        scrollable: verticalScroll,
      );
      expect(find.text('A brass oil lamp'), findsOneWidget);
      expect(find.text('Material'), findsOneWidget);
      expect(find.text('Brass'), findsOneWidget);
      expect(find.text('Key details', findRichText: true), findsOneWidget);
      expect(
        find.textContaining('Solid brass & cotton wick', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('Reusable', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('<strong>'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Test reviewer'),
        150,
        scrollable: verticalScroll,
      );
      expect(find.text('★ 5.0'), findsOneWidget);
      expect(find.text('Well made'), findsOneWidget);

      await tester.tap(find.text('Add to cart'));
      await tester.pumpAndSettle();
      expect(cartQuantity, 1);
      expect(find.byType(ShopCartScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Cart'));
      await tester.pumpAndSettle();
      expect(find.text('Only 2 left'), findsOneWidget);
      await tester.tap(find.byTooltip('Increase quantity'));
      await tester.pumpAndSettle();
      expect(cartQuantity, 2);
      await tester.tap(find.byTooltip('Increase quantity'));
      await tester.pumpAndSettle();
      expect(find.text('Out of stock. Only 2 available.'), findsOneWidget);
      expect(cartQuantity, 2);
      expect(
        requests.where((route) => route == 'PUT /api/user/cart/update/'),
        hasLength(1),
      );

      await tester.tap(find.text('Continue to checkout'));
      await tester.pumpAndSettle();
      expect(find.text('Test Customer'), findsOneWidget);
      expect(find.text('9999999999'), findsOneWidget);
      expect(find.text('Order Items'), findsOneWidget);
      expect(find.text('Qty 2'), findsOneWidget);
      expect(find.text('₹299'), findsOneWidget);
      expect(find.text('₹536'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byType(TextFormField),
        150,
        scrollable: verticalScroll,
      );
      await tester.enterText(find.byType(TextFormField), 'SAVE20');
      await tester.ensureVisible(find.text('Apply coupon'));
      await tester.tap(find.text('Apply coupon'));
      await tester.pumpAndSettle();
      expect(find.text('SAVE20 applied'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('To Pay'),
        150,
        scrollable: verticalScroll,
      );
      expect(find.text('MRP Total (2 items)'), findsOneWidget);
      expect(find.text('₹598'), findsOneWidget);
      expect(find.text('−₹99'), findsOneWidget);
      expect(find.text('Subtotal'), findsOneWidget);
      expect(find.text('₹499'), findsOneWidget);
      expect(find.text('₹35'), findsOneWidget);
      expect(find.text('Add ₹75 more for free delivery'), findsOneWidget);
      expect(find.text('Coupon discount (4% off)'), findsOneWidget);
      expect(find.text('₹516'), findsNWidgets(2));
      expect(gateway.options, isNull);
      final pay = find.text('Create Order & Pay');
      await tester.tap(pay);
      await tester.tap(pay);
      await tester.pumpAndSettle();
      expect(
        requests.where(
          (route) => route == 'POST /api/user/payment/create_product_order',
        ),
        hasLength(1),
      );
      expect(gateway.opens, 1);
      expect(gateway.options?['order_id'], 'order-1');
      expect(gateway.options?['amount'], 52499);
      expect(gateway.options?['key'], 'rzp_test_shop');
      expect(find.text('Payment submitted'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'decreasing a saved quantity above stock returns it to the available limit',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      var cartQuantity = 6;
      final updates = <int>[];
      final client = MockClient((request) async {
        final data = switch (request.url.path) {
          '/api/user/cart' => {
            'cart': {
              'items': [
                {
                  'productId': 'product-1',
                  'name': 'Brass Diya',
                  'quantity': cartQuantity,
                  'availableQuantity': 3,
                  'actualPrice': 249.5,
                },
              ],
              'summary': {'subtotal': 249.5 * cartQuantity},
            },
          },
          '/api/user/cart/update/' => _cartMutation(request, (quantity) {
            updates.add(quantity);
            cartQuantity = quantity;
          }),
          _ => throw StateError(
            'Unexpected request: ${request.method} ${request.url.path}',
          ),
        };
        return http.Response(jsonEncode(data), 200);
      });
      final httpService = HttpService(storage: LocalStorage(), client: client);
      addTearDown(httpService.dispose);
      await tester.pumpWidget(
        RepositoryProvider(
          create: (_) => ShopRepository(httpService),
          child: const MaterialApp(home: ShopCartScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Only 3 available. Reduce the quantity to continue.'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Decrease quantity'));
      await tester.pumpAndSettle();
      expect(updates, [3]);
      expect(find.text('Only 3 left'), findsOneWidget);
    },
  );

  testWidgets(
    'cart checks the product stock when the saved item has no stock field',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final requests = <String>[];
      final client = MockClient((request) async {
        requests.add('${request.method} ${request.url.path}');
        final data = switch (request.url.path) {
          '/api/user/cart' => {
            'cart': {
              'items': [
                {
                  'productId': 'product-1',
                  'name': 'Brass Diya',
                  'quantity': 4,
                  'actualPrice': 249.5,
                },
              ],
              'summary': {'subtotal': 998},
            },
          },
          '/api/user/product/product-1' => {
            'data': {'product': listing},
          },
          _ => throw StateError(
            'Unexpected request: ${request.method} ${request.url.path}',
          ),
        };
        return http.Response(jsonEncode(data), 200);
      });
      final httpService = HttpService(storage: LocalStorage(), client: client);
      addTearDown(httpService.dispose);
      await tester.pumpWidget(
        RepositoryProvider(
          create: (_) => ShopRepository(httpService),
          child: const MaterialApp(home: ShopCartScreen()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Increase quantity'));
      await tester.pumpAndSettle();

      expect(find.text('Out of stock. Only 4 available.'), findsOneWidget);
      expect(requests, [
        'GET /api/user/cart',
        'GET /api/user/product/product-1',
      ]);
    },
  );

  test(
    'simultaneous adds for the same product share the stock limit',
    () async {
      SharedPreferences.setMockInitialValues({});
      final product = ShopProduct.fromJson({...listing, 'quantity': 1});
      final firstWriteStarted = Completer<void>();
      final releaseFirstWrite = Completer<void>();
      var quantity = 0;
      final requests = <String>[];
      final client = MockClient((request) async {
        requests.add(request.method);
        if (request.method == 'POST') {
          firstWriteStarted.complete();
          await releaseFirstWrite.future;
          quantity++;
          return http.Response('{"success":true}', 200);
        }
        return http.Response(
          jsonEncode({
            'cart': {
              'items': [
                if (quantity > 0)
                  {
                    'productId': product.id,
                    'quantity': quantity,
                    'availableQuantity': 1,
                  },
              ],
            },
          }),
          200,
        );
      });
      final httpService = HttpService(storage: LocalStorage(), client: client);
      addTearDown(httpService.dispose);
      final repository = ShopRepository(httpService);
      final first = repository.add(product, 1);
      await firstWriteStarted.future;
      final second = expectLater(
        repository.add(product, 1),
        throwsA(isA<ApiException>()),
      );
      try {
        await Future<void>.delayed(Duration.zero);
        expect(requests, ['GET', 'POST']);
      } finally {
        releaseFirstWrite.complete();
      }
      await first;
      await second;
      expect(requests, ['GET', 'POST', 'GET']);
      expect(quantity, 1);
    },
  );

  test('adding from product details respects the current cart stock', () async {
    SharedPreferences.setMockInitialValues({});
    final requests = <String>[];
    final client = MockClient((request) async {
      requests.add('${request.method} ${request.url.path}');
      return http.Response(
        jsonEncode({
          'cart': {
            'items': [
              {'productId': 'product-1', 'quantity': 2, 'availableQuantity': 2},
            ],
          },
        }),
        200,
      );
    });
    final httpService = HttpService(storage: LocalStorage(), client: client);
    addTearDown(httpService.dispose);

    await expectLater(
      ShopRepository(httpService).add(ShopProduct.fromJson(listing), 1),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          'Out of stock. Only 2 available.',
        ),
      ),
    );
    expect(requests, ['GET /api/user/cart']);
  });

  testWidgets(
    'Buy Now pays the selected quantity and reuses the order after cancellation',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      var ordersCreated = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/api/user/payment/create_product_order') {
          ordersCreated++;
        }
        final payload = switch (request.url.path) {
          '/api/user/cart/count' => {'totalItems': 0},
          '/api/user/address/' => addressResponse,
          '/api/user/delivery/estimateCharges' => _quote(
            request,
            deliveryResponse,
          ),
          '/api/user/payment/create_product_order' => _order(request, {
            'addressId': 'address-1',
            'fromCart': false,
            'products': [
              {'productId': 'product-1', 'quantity': 3},
            ],
          }),
          _ => throw StateError('Unexpected request: ${request.url.path}'),
        };
        return http.Response(jsonEncode(payload), 200);
      });
      final httpService = HttpService(storage: LocalStorage(), client: client);
      addTearDown(httpService.dispose);
      final gateway = _ShopGateway(cancelFirstAttempt: true);
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider(create: (_) => ShopRepository(httpService)),
            RepositoryProvider<PaymentService>(
              create: (_) => PaymentService(gateway: gateway),
              dispose: (payment) => payment.dispose(),
            ),
          ],
          child: MaterialApp(
            home: ShopCheckoutScreen(
              product: ShopProduct.fromJson(listing),
              quantity: 2,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Increase quantity'));
      await tester.pumpAndSettle();
      expect(find.text('₹788.5'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('MRP Total (3 items)'),
        170,
        scrollable: verticalScroll,
      );
      expect(find.text('₹897'), findsOneWidget);
      expect(find.text('Add ₹50 more for free delivery'), findsOneWidget);

      await tester.tap(find.text('Create Order & Pay'));
      await tester.pumpAndSettle();
      expect(ordersCreated, 1);
      expect(gateway.opens, 1);
      expect(gateway.options?['amount'], 52499);
      expect(find.text('Payment was cancelled.'), findsOneWidget);

      await tester.tap(find.text('Pay ₹524.99'));
      await tester.pumpAndSettle();
      expect(ordersCreated, 1);
      expect(gateway.opens, 2);
      expect(gateway.options?['order_id'], 'order-1');
      expect(find.text('Payment submitted'), findsOneWidget);
    },
  );

  testWidgets(
    'checkout adds and selects a validated address when none is saved',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({
        LocalStorage.accessToken: 'test-token',
      });

      Map<String, dynamic>? savedAddress;
      final client = MockClient((request) async {
        if (!request.url.path.contains('/delivery/')) {
          expect(request.headers['authorization'], 'Bearer test-token');
        }
        final response = switch ((request.method, request.url.path)) {
          ('GET', '/api/user/cart/count') => {'totalItems': 0},
          ('GET', '/api/user/delivery/estimateCharges') => deliveryResponse,
          ('GET', '/api/user/address/') => {
            'addresses': [
              if (savedAddress != null) {'_id': 'address-2', ...savedAddress!},
            ],
          },
          ('GET', '/api/user/address/states') => {
            'data': [
              {'name': 'Delhi', 'isoCode': 'DL'},
              {'name': 'Maharashtra', 'isoCode': 'MH'},
            ],
          },
          ('GET', '/api/user/address/cities') => _cities(request),
          ('POST', '/api/user/address/') => () {
            savedAddress = jsonDecode(request.body) as Map<String, dynamic>;
            return {'success': true};
          }(),
          _ => throw StateError(
            'Unexpected address request: ${request.method} ${request.url}',
          ),
        };
        return http.Response(jsonEncode(response), 200);
      });
      final postalRequests = <http.Request>[];
      final postalClient = MockClient((request) async {
        postalRequests.add(request);
        if (request.url.path == '/pincode/400001') {
          return http.Response('', 503);
        }
        return http.Response(
          jsonEncode([
            {
              'Status': 'Success',
              'PostOffice': [
                {'State': 'Delhi', 'District': 'New Delhi'},
              ],
            },
          ]),
          200,
        );
      });
      final httpService = HttpService(storage: LocalStorage(), client: client);
      addTearDown(httpService.dispose);
      addTearDown(postalClient.close);
      await tester.pumpWidget(
        RepositoryProvider(
          create: (_) =>
              ShopRepository(httpService, postalClient: postalClient),
          child: MaterialApp(
            home: ShopCheckoutScreen(product: ShopProduct.fromJson(listing)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Create Order & Pay'), findsNothing);
      await tester.tap(find.text('Add address'));
      await tester.pumpAndSettle();
      expect(find.text('Save address'), findsOneWidget);

      Finder field(String label) => find.widgetWithText(TextFormField, label);
      Future<void> fill(String label, String value) async {
        await tester.scrollUntilVisible(
          field(label),
          130,
          scrollable: verticalScroll,
        );
        await tester.enterText(field(label), value);
        await tester.pumpAndSettle();
      }

      await fill('Full name', 'Test Customer');
      await fill('Mobile number', 'abc 9999-9');
      expect(
        tester.widget<TextFormField>(field('Mobile number')).controller!.text,
        '99999',
      );
      expect(find.text('Enter a valid 10-digit phone number'), findsOneWidget);
      await fill('Mobile number', '999999999901');
      expect(
        tester.widget<TextFormField>(field('Mobile number')).controller!.text,
        '9999999999',
      );

      const alternate = 'Alternate mobile number (optional)';
      await fill(alternate, '98765-432101');
      expect(
        tester.widget<TextFormField>(field(alternate)).controller!.text,
        '9876543210',
      );
      expect(find.text('Enter a valid 10-digit phone number'), findsNothing);
      await fill(alternate, '');
      expect(find.text('Enter a valid 10-digit phone number'), findsNothing);
      await fill('House number and street', '1 Test Street');
      await fill('PIN code', '110001');
      expect(
        postalRequests.single.url,
        Uri.parse('https://api.postalpincode.in/pincode/110001'),
      );
      expect(postalRequests.single.headers['authorization'], isNull);
      expect(
        tester.widget<TextFormField>(field('State')).controller!.text,
        'Delhi',
      );
      expect(
        tester.widget<TextFormField>(field('City')).controller!.text,
        'New Delhi',
      );

      await fill('PIN code', '400001');
      expect(postalRequests.last.url.path, '/pincode/400001');
      expect(
        tester.widget<TextFormField>(field('State')).controller!.text,
        isEmpty,
      );
      expect(
        tester.widget<TextFormField>(field('City')).controller!.text,
        isEmpty,
      );
      await tester.ensureVisible(field('State'));
      await tester.tap(field('State'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Maharashtra'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(field('City'));
      await tester.tap(field('City'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mumbai'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Save address'),
        130,
        scrollable: verticalScroll,
      );
      await tester.tap(find.text('Save address'));
      await tester.pumpAndSettle();

      expect(savedAddress, containsPair('state', 'Maharashtra'));
      expect(savedAddress, containsPair('city', 'Mumbai'));
      expect(savedAddress, containsPair('pincode', '400001'));
      expect(
        find.text('1 Test Street, Mumbai, Maharashtra, 400001'),
        findsOneWidget,
      );
      expect(find.text('Create Order & Pay'), findsOneWidget);
      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();
      final deliverHere = find.widgetWithText(AppButton, 'Deliver here');
      expect(deliverHere, findsOneWidget);
      await tester.tap(deliverHere);
      await tester.pumpAndSettle();
      expect(find.byType(ShopCheckoutScreen), findsOneWidget);
      expect(find.text('Create Order & Pay'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'direct purchase sends product quantities and the coupon without touching cart',
    () async {
      SharedPreferences.setMockInitialValues({});
      final client = MockClient((request) async {
        expect(request.url.path, '/api/user/payment/create_product_order');
        final response = _order(request, {
          'addressId': 'address-1',
          'fromCart': false,
          'products': [
            {'productId': 'product-1', 'quantity': 2},
          ],
          'couponCode': 'SAVE20',
        });
        return http.Response(jsonEncode(response), 200);
      });
      final httpService = HttpService(storage: LocalStorage(), client: client);
      addTearDown(httpService.dispose);
      final order = await ShopRepository(httpService).createOrder(
        addressId: 'address-1',
        productId: 'product-1',
        quantity: 2,
        coupon: 'SAVE20',
      );
      expect(order.total, 524.99);
      expect(order.id, 'order-1');
    },
  );
}

Map<String, dynamic> _cartMutation(
  http.Request request,
  void Function(int) update,
) {
  final body = jsonDecode(request.body) as Map<String, dynamic>;
  expect(body['productId'], 'product-1');
  update(body['quantity'] as int);
  return {'success': true};
}

Map<String, dynamic> _order(
  http.Request request,
  Map<String, dynamic> expected,
) {
  expect(request.method, 'POST');
  expect(jsonDecode(request.body), expected);
  return {
    'order': {'id': 'order-1', 'amount': 52499, 'currency': 'INR'},
    'transactionId': 'transaction-1',
    'key': 'rzp_test_shop',
  };
}

Map<String, dynamic> _coupon(http.Request request) {
  expect(request.method, 'POST');
  expect(jsonDecode(request.body), {'code': 'SAVE20', 'subtotal': 499});
  return {
    'success': true,
    'coupon': {
      'code': 'SAVE20',
      'discountType': 'PERCENTAGE',
      'discountValue': 4,
    },
    'discount': 20,
  };
}

Map<String, dynamic> _quote(
  http.Request request,
  Map<String, dynamic> response,
) {
  expect(request.url.queryParameters, {'pincode': '110001'});
  return response;
}

Map<String, dynamic> _cities(http.Request request) {
  expect(request.url.queryParameters, {'stateCode': 'MH'});
  return {
    'data': [
      {'name': 'Mumbai'},
      {'name': 'Pune'},
    ],
  };
}

void _expectBadgeAtTopRight(WidgetTester tester, Finder image) {
  final photo = tester.getRect(image);
  final badge = tester.getRect(find.text('Only 4 left'));
  expect(photo.contains(badge.topLeft), isTrue);
  expect(photo.contains(badge.bottomRight), isTrue);
  expect(badge.center.dx, greaterThan(photo.center.dx));
  expect(badge.center.dy, lessThan(photo.center.dy));
}

class _ShopGateway extends PaymentGateway {
  _ShopGateway({this.cancelFirstAttempt = false});

  final bool cancelFirstAttempt;
  Map<String, dynamic>? options;
  int opens = 0;

  @override
  Future<PaymentResult> open(Map<String, dynamic> options) async {
    this.options = options;
    opens++;
    if (cancelFirstAttempt && opens == 1) {
      throw const PaymentException('Payment was cancelled.');
    }
    return PaymentResult(
      paymentId: 'payment-1',
      orderId: options['order_id'] as String,
      signature: 'test-signature',
    );
  }
}
