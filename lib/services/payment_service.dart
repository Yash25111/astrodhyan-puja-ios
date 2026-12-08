export 'payment_models.dart';

import 'payment_gateway.dart';
import 'payment_models.dart';

enum PaymentPurpose {
  pujaBooking('Pooja Booking Payment'),
  shopOrder('Astrodhyaan shop order'),
  walletRecharge('Astrodhyaan wallet recharge');

  const PaymentPurpose(this.description);

  final String description;
}

class PaymentService {
  static const _liveKey = 'rzp_live_RyzmO6CkhGXqPa';
  static const _walletKey = String.fromEnvironment(
    'PUJA_EXPERT_RAZORPAY_KEY',
    defaultValue: _liveKey,
  );

  PaymentService({PaymentGateway? gateway})
    : _gateway = gateway ?? createPaymentGateway();

  final PaymentGateway _gateway;
  bool _processing = false;

  Future<PaymentResult> startCheckout({
    required PaymentPurpose purpose,
    required String orderId,
    required num amountInRupees,
    required String contact,
    String orderKey = '',
  }) async {
    if (_processing) {
      throw const PaymentException('A payment is already in progress.');
    }
    final serverKey = orderKey.trim();
    final fallbackKey = purpose == PaymentPurpose.walletRecharge
        ? _walletKey
        : _liveKey;
    final key = serverKey.isEmpty ? fallbackKey.trim() : serverKey;
    if (key.isEmpty) {
      throw const PaymentException('Payment key is missing.');
    }

    final id = orderId.trim();
    if (id.isEmpty) {
      throw const PaymentException('Payment order ID is missing.');
    }
    final amount = amountInRupees * 100;
    if (!amount.isFinite || amount.round() <= 0) {
      throw const PaymentException('Payment amount must be greater than zero.');
    }

    final phone = contact.trim();
    _processing = true;
    try {
      final result = await _gateway.open({
        'key': key,
        'amount': amount.round(),
        'currency': 'INR',
        'name': 'Astrodhyaan',
        'description': purpose.description,
        'order_id': id,
        if (phone.isNotEmpty) 'prefill': {'contact': phone},
        'theme': {'color': '#E86416'},
      });
      if (result.paymentId.isEmpty ||
          (result.orderId.isNotEmpty && result.orderId != id)) {
        throw const PaymentException(
          'Payment confirmation could not be matched. Check your payment status before trying again.',
        );
      }
      return result;
    } finally {
      _processing = false;
    }
  }

  void dispose() {
    _gateway.dispose();
  }
}
