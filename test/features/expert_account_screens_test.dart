import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puja_experts/core/network/http_service.dart';
import 'package:puja_experts/core/network/api_endpoints.dart';
import 'package:puja_experts/core/storage/local_storage.dart';
import 'package:puja_experts/features/expert_consultation/data/consultation_signaling.dart';
import 'package:puja_experts/features/expert_consultation/data/expert_account_repository.dart';
import 'package:puja_experts/features/expert_consultation/data/expert_directory.dart';
import 'package:puja_experts/features/expert_consultation/expert_consultation.dart';
import 'package:puja_experts/features/expert_consultation/presentation/expert_wallet_screen.dart';
import 'package:puja_experts/services/payment_gateway.dart';
import 'package:puja_experts/services/payment_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(
    () => SharedPreferences.setMockInitialValues({
      LocalStorage.accessToken: 'test-token',
    }),
  );

  testWidgets(
    'experts app bar opens wallet and saved conversations with older messages',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var balance = 250;
      final messagePages = <String>[];
      final service = _service((request) async {
        final path = request.url.path;
        if (path == Uri.parse(ApiEndpoints.expertDirectoryUrl).path) {
          return _response({
            'data': [
              {'_id': 'expert-1', 'name': 'Expert One'},
            ],
          });
        }
        if (path.endsWith('walletHistory')) return _wallet(balance);
        if (path.endsWith('getUserChats')) {
          return _response({
            'data': {
              'chatList': [
                {
                  'astrologer_id': 'expert-1',
                  'name': 'Expert One',
                  'lastMessage': {'message': 'Saved answer'},
                },
              ],
              'pagination': {'currentPage': 1, 'totalPages': 1},
            },
          });
        }
        final page = request.url.queryParameters['page']!;
        messagePages.add(page);
        expect(request.url.queryParameters['astrologer_id'], 'expert-1');
        return _response({
          'data': page == '1'
              ? [
                  {
                    '_id': 'latest',
                    'message': 'Saved answer',
                    'sender': 'expert',
                    'timestamp': '2026-11-23T10:00:00Z',
                  },
                ]
              : page == '2'
              ? [
                  {
                    '_id': 'latest',
                    'message': 'Saved answer',
                    'sender': 'expert',
                    'timestamp': '2026-11-23T10:00:00Z',
                  },
                  {
                    '_id': 'older',
                    'message': 'Earlier question',
                    'sender': 'user',
                    'timestamp': '2026-11-22T10:00:00Z',
                  },
                ]
              : [],
        });
      });
      final socket = ConsultationSocket(url: '');
      addTearDown(socket.close);
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<ExpertDirectory>.value(
              value: ExpertDirectory(service, const ConsultationConfig()),
            ),
            RepositoryProvider<ConsultationSocket>.value(value: socket),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ExpertConsultationEntry()),
          ),
        ),
      );
      await tester.tap(find.text('Puja Experts'));
      await tester.pumpAndSettle();

      // Check that the title, balance, and account actions are in the app bar.
      final appBar = find.byType(AppBar);
      final walletAction = find.descendant(
        of: appBar,
        matching: find.byTooltip('User wallet'),
      );
      final chatHistoryAction = find.descendant(
        of: appBar,
        matching: find.byTooltip('Chat history'),
      );
      expect(
        find.descendant(of: appBar, matching: find.text('Puja Experts')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: walletAction, matching: find.text('₹250')),
        findsOneWidget,
      );
      expect(chatHistoryAction, findsOneWidget);
      await tester.tap(walletAction);
      await tester.pumpAndSettle();
      expect(find.text('Wallet activity'), findsOneWidget);
      expect(find.text('Add money'), findsOneWidget);
      balance = 275;
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: walletAction, matching: find.text('₹275')),
        findsOneWidget,
      );
      await tester.tap(chatHistoryAction);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Expert One').last);
      await tester.pumpAndSettle();
      expect(find.text('Saved answer'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('Load older messages'));
      await tester.pumpAndSettle();
      expect(find.text('Earlier question'), findsOneWidget);
      expect(find.text('Saved answer'), findsOneWidget);
      await tester.tap(find.text('Load older messages'));
      await tester.pumpAndSettle();
      expect(find.text('Load older messages'), findsNothing);
      expect(messagePages, ['1', '2', '3']);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'failed wallet shows unavailable and retry recovers without a false zero',
    (tester) async {
      var fail = true;
      final service = _service(
        (_) async => fail
            ? http.Response('{"message":"Unavailable"}', 503)
            : _wallet(42),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ExpertWalletScreen(
            repository: ExpertAccountRepository(
              service,
              const ConsultationConfig(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Balance unavailable'), findsOneWidget);
      expect(find.text('₹0'), findsNothing);
      fail = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('₹42'), findsOneWidget);
      expect(find.text('No wallet transactions yet.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'recharge reviews server fees and checkout never invents a wallet credit',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var orderCount = 0;
      var walletReads = 0;
      final gateway = _Gateway();
      final service = _service((request) async {
        if (request.url.path.endsWith('walletHistory')) {
          walletReads++;
          return _wallet(100);
        }
        if (request.method == 'POST') {
          orderCount++;
          expect(jsonDecode(request.body), {
            'amount': '100',
            'offerId': 'offer-1',
          });
          return _response({
            'data': {
              'razorpayOrder': 'order-1',
              'gst': 18,
              'bonus': 10,
              'key': 'rzp_test_wallet',
            },
          });
        }
        return _response({
          'gstPercent': 18,
          'minRechargeAmount': 25,
          'data': [
            {
              '_id': 'offer-1',
              'amount': 100,
              'bonusType': 'flat',
              'bonusValue': 10,
            },
          ],
        });
      });
      await tester.pumpWidget(
        RepositoryProvider<PaymentService>(
          create: (_) => PaymentService(gateway: gateway),
          dispose: (payment) => payment.dispose(),
          child: MaterialApp(
            home: ExpertWalletScreen(
              repository: ExpertAccountRepository(
                service,
                const ConsultationConfig(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add money'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review recharge'));
      await tester.pumpAndSettle();
      expect(find.text('Enter at least ₹25.'), findsOneWidget);
      expect(orderCount, 0);
      await tester.tap(find.text('₹100').last);
      await tester.tap(find.text('Review recharge'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('You pay: ₹118'), findsOneWidget);
      expect(find.text('Wallet credit: ₹110'), findsOneWidget);
      expect(gateway.checkout, isNull);
      await tester.tap(find.text('Pay now'));
      await tester.pumpAndSettle();
      expect(gateway.checkout?['amount'], 11800);
      expect(gateway.checkout?['order_id'], 'order-1');
      expect(gateway.checkout?['key'], 'rzp_test_wallet');
      expect(find.text('₹100'), findsOneWidget);
      expect(walletReads, 2);
      expect(find.text('₹210'), findsNothing);
      expect(gateway.disposed, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(gateway.disposed, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}

HttpService _service(Future<http.Response> Function(http.Request) handler) {
  final service = HttpService(
    storage: LocalStorage(),
    client: MockClient(handler),
  );
  addTearDown(service.dispose);
  return service;
}

http.Response _response(Object value) => http.Response(
  jsonEncode(value),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
http.Response _wallet(num balance) => _response({
  'data': {'currentBalance': balance, 'walletHistory': []},
  'pagination': {'currentPage': 1, 'totalPages': 1},
});

class _Gateway extends PaymentGateway {
  Map<String, dynamic>? checkout;
  bool disposed = false;

  @override
  Future<PaymentResult> open(Map<String, dynamic> options) async {
    checkout = options;
    return PaymentResult(
      paymentId: 'payment-1',
      orderId: '${options['order_id']}',
      signature: 'test-signature',
    );
  }

  @override
  void dispose() {
    disposed = true;
  }
}
