import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puja_experts/core/network/http_service.dart';
import 'package:puja_experts/core/storage/local_storage.dart';
import 'package:puja_experts/data/repositories/booking_repository.dart';
import 'package:puja_experts/presentation/bloc/booking/booking_bloc.dart';
import 'package:puja_experts/presentation/router/app_router.dart';
import 'package:puja_experts/presentation/screens/puja/puja_booking_screen.dart';
import 'package:puja_experts/services/payment_gateway.dart';
import 'package:puja_experts/services/payment_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('rejects overlapping checkouts and can retry after a failure', () async {
    final gateway = _Gateway();
    final service = PaymentService(gateway: gateway);
    addTearDown(service.dispose);

    final first = service.startCheckout(
      purpose: PaymentPurpose.shopOrder,
      orderId: 'order_shop',
      amountInRupees: 524.99,
      contact: '',
      orderKey: 'rzp_test_shop',
    );
    await expectLater(
      service.startCheckout(
        purpose: PaymentPurpose.walletRecharge,
        orderId: 'order_wallet',
        amountInRupees: 118,
        contact: '',
        orderKey: 'rzp_test_wallet',
      ),
      throwsA(isA<PaymentException>()),
    );
    expect(gateway.orders, hasLength(1));
    final failure = expectLater(first, throwsA(isA<PaymentException>()));
    gateway.pending.completeError(
      const PaymentException('Checkout cancelled.'),
    );
    await failure;

    final retry = service.startCheckout(
      purpose: PaymentPurpose.walletRecharge,
      orderId: 'order_wallet',
      amountInRupees: 118,
      contact: '',
      orderKey: 'rzp_test_wallet',
    );
    expect(gateway.orders.last['amount'], 11800);
    expect(gateway.orders.last['key'], 'rzp_test_wallet');
    gateway.completePayment('order_wallet');
    expect((await retry).orderId, 'order_wallet');
  });

  testWidgets('puja booking pays the server order with the provided service', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({LocalStorage.phone: '9999999999'});
    final gateway = _Gateway();
    final service = HttpService(
      storage: LocalStorage(),
      client: MockClient((request) async {
        expect(request.url.path, '/api/user/payment/create_puja_order');
        return http.Response(
          jsonEncode({
            'order': 'order_puja',
            'transactionId': 'transaction-1',
            'key': 'rzp_test_puja',
            'orderSummary': {'totalAmount': 123.45, 'orderAmount': 100},
          }),
          200,
        );
      }),
    );
    addTearDown(service.dispose);
    SuccessData? receipt;
    await tester.pumpWidget(
      RepositoryProvider<PaymentService>(
        create: (_) => PaymentService(gateway: gateway),
        dispose: (payment) => payment.dispose(),
        child: BlocProvider(
          create: (_) => BookingBloc(BookingRepository(http: service)),
          child: MaterialApp(
            onGenerateRoute: (settings) => MaterialPageRoute<void>(
              settings: settings,
              builder: (_) {
                receipt = settings.arguments as SuccessData;
                return const Scaffold(body: Text('Payment receipt'));
              },
            ),
            home: const PujaBookingScreen(
              data: BookingData(
                pujaId: 'puja-1',
                title: 'Morning Puja',
                date: '',
                location: '',
                packageId: 'package-1',
                packageType: '',
                packagePrice: 100,
                members: 1,
                offerings: [],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField).first, 'Aarav Sharma');
    await tester.enterText(find.byType(TextFormField).last, 'Kashyap');
    final pay = find.text('Create Order & Pay');
    await tester.scrollUntilVisible(
      pay,
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(pay);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(gateway.orders.single['order_id'], 'order_puja');
    expect(gateway.orders.single['amount'], 12345);
    expect(gateway.orders.single['key'], 'rzp_test_puja');
    expect(receipt, isNull);

    gateway.completePayment('order_puja');
    await tester.pumpAndSettle();
    expect(find.text('Payment receipt'), findsOneWidget);
    expect(receipt?.transactionId, 'transaction-1');
    expect(receipt?.paymentId, 'payment-1');
  });
}

class _Gateway extends PaymentGateway {
  final orders = <Map<String, dynamic>>[];
  late Completer<PaymentResult> pending;

  @override
  Future<PaymentResult> open(Map<String, dynamic> options) {
    orders.add(options);
    pending = Completer<PaymentResult>();
    return pending.future;
  }

  void completePayment(String orderId) => pending.complete(
    PaymentResult(
      paymentId: 'payment-1',
      orderId: orderId,
      signature: 'test-signature',
    ),
  );
}
