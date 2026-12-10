import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app_colors.dart';
import '../../../constants.dart';
import '../../../services/payment_service.dart';
import '../../../utils/formatters.dart';
import '../../../widgets/app_appbar.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_heading.dart';
import '../../../widgets/app_key_value.dart';
import '../../../widgets/app_snackbar.dart';
import '../../../widgets/app_text_button.dart';
import '../../../widgets/app_text_field.dart';
import '../data/shop_repository.dart';
import 'shop_address_screen.dart';
import 'shop_cart_action.dart';
import 'shop_delivery_widgets.dart';
import 'shop_widgets.dart';

class ShopCheckoutScreen extends StatefulWidget {
  const ShopCheckoutScreen({
    super.key,
    this.cart,
    this.product,
    this.quantity = 1,
  }) : assert((cart != null) != (product != null));

  final ShopCart? cart;
  final ShopProduct? product;
  final int quantity;

  @override
  State<ShopCheckoutScreen> createState() => _ShopCheckoutScreenState();
}

class _ShopCheckoutScreenState extends State<ShopCheckoutScreen> {
  late final _repository = context.read<ShopRepository>();
  final _couponInput = TextEditingController();
  ShopAddress? _address;
  ShopDelivery? _delivery;
  ShopCoupon? _coupon;
  ShopPaymentOrder? _order;
  PaymentResult? _paymentResult;
  String? _addressError;
  String? _deliveryError;
  String? _couponError;
  bool _loadingAddress = true;
  bool _loadingDelivery = false;
  bool _applyingCoupon = false;
  bool _processing = false;
  late int _quantity = widget.quantity;

  num get _subtotal =>
      widget.cart?.subtotal ?? (widget.product?.price ?? 0) * _quantity;
  num? get _shipping =>
      _order?.shipping ?? widget.cart?.shipping ?? _delivery?.charge;
  num? get _gst => _order?.gst ?? widget.cart?.gst;
  num? get _amountToFreeShipping =>
      widget.cart?.amountToFreeShipping ?? _delivery?.amountToFreeShipping;

  num? get _amountDue {
    if (_order case final order?) return order.total;
    final shipping = _shipping;
    final beforeCoupon =
        widget.cart?.total ??
        (shipping == null ? null : _subtotal + shipping + (_gst ?? 0));
    return beforeCoupon == null
        ? null
        : math.max(0, beforeCoupon - (_coupon?.discount ?? 0));
  }

  bool get _busy => _processing || _applyingCoupon;
  bool get _canPay =>
      !_busy &&
      _paymentResult == null &&
      _address != null &&
      !_loadingAddress &&
      _addressError == null &&
      !_loadingDelivery &&
      _delivery?.serviceable == true;

  @override
  void initState() {
    super.initState();
    _loadAddress();
  }

  @override
  void dispose() {
    _couponInput.dispose();
    super.dispose();
  }

  Future<void> _loadAddress() async {
    final previous = _address;
    setState(() {
      _loadingAddress = true;
      _addressError = null;
    });
    try {
      final addresses = await _repository.addresses();
      if (!mounted) return;
      final address =
          addresses.where((entry) => entry.id == previous?.id).firstOrNull ??
          addresses.where((entry) => entry.isDefault).firstOrNull ??
          addresses.firstOrNull;
      _setAddress(address);
    } catch (error) {
      if (!mounted) return;
      setState(() => _addressError = error.toString());
    } finally {
      if (mounted) setState(() => _loadingAddress = false);
    }
  }

  Future<void> _addAddress() async {
    final saved = await ShopAddressScreen.openAddressForm(context);
    if (mounted && saved == true) await _loadAddress();
  }

  Future<void> _chooseAddress() async {
    final selected = await Navigator.of(context).push<ShopAddress>(
      MaterialPageRoute(builder: (_) => const ShopAddressScreen()),
    );
    if (!mounted) return;
    if (selected != null) {
      _setAddress(selected);
    } else {
      await _loadAddress();
    }
  }

  void _setAddress(ShopAddress? address) {
    setState(() {
      _address = address;
      _addressError = null;
      _order = null;
      _delivery = null;
      _loadingDelivery = false;
      _deliveryError = null;
    });
    if (address != null) _estimateDelivery(address);
  }

  Future<void> _estimateDelivery(ShopAddress address) async {
    setState(() {
      _loadingDelivery = true;
      _delivery = null;
      _deliveryError = null;
    });
    try {
      final delivery = await _repository.delivery(address.pincode);
      if (mounted && identical(_address, address)) {
        setState(() => _delivery = delivery);
      }
    } catch (error) {
      if (mounted && identical(_address, address)) {
        setState(() => _deliveryError = error.toString());
      }
    } finally {
      if (mounted && identical(_address, address)) {
        setState(() => _loadingDelivery = false);
      }
    }
  }

  Future<void> _applyCoupon() async {
    if (_busy) return;
    final code = _couponInput.text.trim();
    if (code.isEmpty) {
      setState(() => _couponError = 'Enter a coupon code.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _applyingCoupon = true;
      _couponError = null;
    });
    try {
      final coupon = await _repository.coupon(code, _subtotal);
      if (mounted) {
        setState(() {
          _coupon = coupon;
          _order = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _couponError = error.toString());
    } finally {
      if (mounted) setState(() => _applyingCoupon = false);
    }
  }

  Future<void> _pay() async {
    final address = _address;
    if (address == null || !_canPay) return;
    FocusScope.of(context).unfocus();
    setState(() => _processing = true);
    try {
      final order =
          _order ??
          await _repository.createOrder(
            addressId: address.id,
            productId: widget.product?.id,
            quantity: _quantity,
            coupon: _coupon?.code,
          );
      if (!mounted) return;
      if (_order == null) setState(() => _order = order);

      final result = await context.read<PaymentService>().startCheckout(
        purpose: PaymentPurpose.shopOrder,
        orderId: order.id,
        amountInRupees: order.total,
        contact: address.phone,
        orderKey: order.key,
      );
      if (mounted) setState(() => _paymentResult = result);
    } catch (error) {
      if (mounted) AppSnackBar.error(context, error.toString());
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  void _changeQuantity(int quantity) {
    if (_busy || quantity < 1 || quantity > (widget.product?.stock ?? 0)) {
      return;
    }
    setState(() {
      _quantity = quantity;
      _order = null;
      _couponError = _coupon == null
          ? null
          : 'Apply your coupon again for the new quantity.';
      _coupon = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = _paymentResult;
    if (result != null) return _receipt(result);
    final order = _order;
    final amountDue = _amountDue;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppAppBar(
          titleText: 'Order Summary',
          actions: [ShopCartAction(enabled: !_busy)],
        ),
        body: ListView(
          padding: shopPadding,
          children: [
            _CheckoutProgress(
              step: order != null
                  ? 2
                  : _address == null
                  ? 0
                  : 1,
            ),
            const SizedBox(height: AppConstants.gapLarge),
            _addressCard(),
            const SizedBox(height: AppConstants.gapLarge),
            _itemsCard(),
            if (_address case final address?) ...[
              const SizedBox(height: AppConstants.gapLarge),
              _deliveryCard(address),
            ],
            const SizedBox(height: AppConstants.gapLarge),
            _couponCard(),
            const SizedBox(height: AppConstants.gapLarge),
            _priceCard(order, amountDue),
          ],
        ),
        bottomNavigationBar: ShopFooter(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppConstants.gap,
            children: [
              if (amountDue != null)
                AppKeyValue(
                  label: order == null ? 'Estimated total' : 'To pay',
                  value: shopMoney(amountDue),
                  valueColor: AppColors.primaryDark,
                ),
              if (_address == null)
                AppButton(
                  text: 'Add address',
                  onPressed: _loadingAddress || _busy ? null : _addAddress,
                )
              else
                AppButton(
                  text: order == null
                      ? 'Create Order & Pay'
                      : 'Pay ${shopMoney(order.total)}',
                  loading: _processing,
                  onPressed: _canPay ? _pay : null,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _addressCard() {
    final address = _address;
    return AppCard(
      border: shopCardBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppConstants.gap,
        children: [
          Row(
            children: [
              const Expanded(
                child: AppHeading(
                  text: 'Delivery address',
                  fontSize: AppConstants.title,
                ),
              ),
              if (address != null)
                AppTextButton(
                  text: 'Change',
                  onPressed: _busy || _loadingAddress ? null : _chooseAddress,
                ),
            ],
          ),
          if (_loadingAddress) const LinearProgressIndicator(),
          if (_addressError case final error?)
            Text(error, style: const TextStyle(color: AppColors.error)),
          if (address != null) ...[
            Text(
              address.name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              address.formatted,
              style: const TextStyle(color: AppColors.subheading),
            ),
            if (address.phone.isNotEmpty) Text(address.phone),
          ] else
            AppTextButton(
              text: 'Choose or add an address',
              onPressed: _busy || _loadingAddress ? null : _chooseAddress,
            ),
        ],
      ),
    );
  }

  Widget _deliveryCard(ShopAddress address) => AppCard(
    border: shopCardBorder,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppConstants.gap,
      children: [
        const AppHeading(
          text: 'Delivery estimate',
          fontSize: AppConstants.title,
        ),
        if (_loadingDelivery) ...[
          const LinearProgressIndicator(),
          Text('Checking delivery for PIN code ${address.pincode}…'),
        ] else if (_deliveryError case final error?) ...[
          Text(error, style: const TextStyle(color: AppColors.error)),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppTextButton(
              onPressed: _busy ? null : () => _estimateDelivery(address),
              text: 'Retry delivery estimate',
            ),
          ),
        ] else if (_delivery case final delivery?)
          ShopDeliveryDetails(delivery, pincode: address.pincode),
      ],
    ),
  );

  Widget _itemsCard() {
    final product = widget.product;
    return AppCard(
      border: shopCardBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppConstants.gapMedium,
        children: [
          const AppHeading(text: 'Order Items', fontSize: AppConstants.title),
          if (product != null)
            _CheckoutItem(
              name: product.name,
              image: product.image,
              price: product.price,
              listPrice: product.listPrice,
              quantity: _quantity,
              quantityControl: ShopQuantity(
                value: _quantity,
                onDecrease: _busy || _quantity <= 1
                    ? null
                    : () => _changeQuantity(_quantity - 1),
                onIncrease: _busy || _quantity >= product.stock
                    ? null
                    : () => _changeQuantity(_quantity + 1),
              ),
            ),
          for (final item in widget.cart?.items ?? const <ShopCartItem>[])
            _CheckoutItem(
              name: item.name,
              image: item.image,
              price: item.unitPrice,
              listPrice: item.listPrice,
              quantity: item.quantity,
            ),
        ],
      ),
    );
  }

  Widget _priceCard(ShopPaymentOrder? order, num? amountDue) {
    final cart = widget.cart;
    final listPrice = widget.product?.listPrice ?? widget.product?.price;
    final itemCount = cart?.itemCount ?? _quantity;
    final mrp =
        cart?.mrpTotal ?? (listPrice == null ? null : listPrice * itemCount);
    final savings =
        cart?.saved ?? (mrp == null ? null : math.max(0, mrp - _subtotal));
    final shipping = _shipping;
    final extraForFreeDelivery = _amountToFreeShipping;
    return AppCard(
      border: shopCardBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppConstants.gap,
        children: [
          const AppHeading(text: 'Price Details', fontSize: AppConstants.title),
          if (mrp != null)
            AppKeyValue(
              label:
                  'MRP Total ($itemCount ${itemCount == 1 ? 'item' : 'items'})',
              value: shopMoney(mrp),
            ),
          if (savings != null && savings > 0)
            AppKeyValue(
              label: 'Discount',
              value: '−${shopMoney(savings)}',
              valueColor: AppColors.success,
            ),
          AppKeyValue(
            label: 'Subtotal',
            value: shopMoney(order?.itemsAmount ?? _subtotal),
          ),
          if (_gst case final gst? when gst > 0)
            AppKeyValue(label: 'GST', value: shopMoney(gst)),
          AppKeyValue(
            label: 'Shipping',
            value: shipping == null
                ? 'Pending'
                : shipping == 0
                ? 'Free delivery'
                : shopMoney(shipping),
            valueColor: shipping == 0 ? AppColors.success : null,
          ),
          if (order == null &&
              _delivery?.serviceable == true &&
              shipping != 0 &&
              extraForFreeDelivery != null &&
              extraForFreeDelivery > 0)
            Text(
              'Add ${shopMoney(extraForFreeDelivery)} more for free delivery',
              style: const TextStyle(color: AppColors.primaryDark),
            ),
          if (_coupon case final coupon? when coupon.discount > 0)
            AppKeyValue(
              label: coupon.percentage == null
                  ? 'Coupon discount (${coupon.code})'
                  : 'Coupon discount (${Formatters.amount(coupon.percentage!)}% off)',
              value: '−${shopMoney(coupon.discount)}',
              valueColor: AppColors.success,
            ),
          const Divider(),
          AppKeyValue(
            label: 'To Pay',
            value: amountDue == null ? 'Pending' : shopMoney(amountDue),
            valueColor: AppColors.primaryDark,
          ),
        ],
      ),
    );
  }

  Widget _couponCard() => AppCard(
    border: shopCardBorder,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppConstants.gap,
      children: [
        const AppHeading(text: 'Coupon', fontSize: AppConstants.title),
        if (_coupon case final coupon?)
          Row(
            children: [
              Expanded(child: Text('${coupon.code} applied')),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _coupon = null;
                        _couponInput.clear();
                        _order = null;
                      }),
                child: const Text('Remove'),
              ),
            ],
          )
        else ...[
          AppTextField(
            controller: _couponInput,
            hintText: 'Coupon code',
            errorText: _couponError,
            enabled: !_busy,
            onChanged: (_) {
              if (_couponError != null) setState(() => _couponError = null);
            },
          ),
          TextButton(
            onPressed: _busy ? null : _applyCoupon,
            child: Text(_applyingCoupon ? 'Applying…' : 'Apply coupon'),
          ),
        ],
      ],
    ),
  );

  Widget _receipt(PaymentResult result) => Scaffold(
    appBar: const AppAppBar(
      titleText: 'Payment submitted',
      automaticallyImplyLeading: false,
      actions: [ShopCartAction()],
    ),
    body: Center(
      child: SingleChildScrollView(
        padding: shopPadding,
        child: AppCard(
          border: shopCardBorder,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: AppConstants.gapMedium,
            children: [
              const Icon(
                Icons.check_circle_outline,
                size: 48,
                color: AppColors.success,
              ),
              const Text(
                'Check Shop orders for confirmation and shipping updates.',
                textAlign: TextAlign.center,
              ),
              AppKeyValue(label: 'Payment ID', value: result.paymentId),
              if (_order case final order? when order.transactionId.isNotEmpty)
                AppKeyValue(label: 'Transaction', value: order.transactionId),
              AppButton(
                text: 'Done',
                onPressed: () => Navigator.of(context).pop(true),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _CheckoutProgress extends StatelessWidget {
  const _CheckoutProgress({required this.step});

  final int step;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (index, label, icon) in const [
        (0, 'Address', Icons.location_on_outlined),
        (1, 'Order Summary', Icons.receipt_long_outlined),
        (2, 'Payment', Icons.payment_outlined),
      ])
        Expanded(
          child: Semantics(
            selected: index == step,
            child: Column(
              spacing: AppConstants.gapSmall,
              children: [
                CircleAvatar(
                  radius: AppConstants.gapLarge,
                  backgroundColor: index <= step
                      ? AppColors.cream
                      : AppColors.lightGrey,
                  foregroundColor: index <= step
                      ? AppColors.primaryDark
                      : AppColors.subheading,
                  child: Icon(
                    index < step ? Icons.check : icon,
                    size: AppConstants.iconSmall,
                  ),
                ),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: AppConstants.textSmall),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

class _CheckoutItem extends StatelessWidget {
  const _CheckoutItem({
    required this.name,
    required this.image,
    required this.price,
    required this.listPrice,
    required this.quantity,
    this.quantityControl,
  });

  final String name;
  final String image;
  final num? price;
  final num? listPrice;
  final int quantity;
  final Widget? quantityControl;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppConstants.gapMedium,
        children: [
          SizedBox.square(
            dimension: AppConstants.iconLarge * 2,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppConstants.borderRadius),
              child: ShopImage(image),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppConstants.gapSmall,
              children: [
                Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                ShopPrice(price: price, listPrice: listPrice),
                if (quantityControl == null)
                  Text(
                    'Qty $quantity',
                    style: const TextStyle(color: AppColors.subheading),
                  ),
              ],
            ),
          ),
        ],
      ),
      if (quantityControl case final control?)
        Row(
          children: [
            const Expanded(child: Text('Quantity')),
            control,
          ],
        ),
    ],
  );
}
