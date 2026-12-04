import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app_colors.dart';
import '../../../constants.dart';
import '../../../services/time_format_service.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_heading.dart';
import '../../../widgets/app_key_value.dart';
import '../../../widgets/app_text_field.dart';
import '../data/shop_repository.dart';
import 'shop_widgets.dart';

class ShopDeliveryEstimate extends StatefulWidget {
  const ShopDeliveryEstimate({super.key});

  @override
  State<ShopDeliveryEstimate> createState() => _ShopDeliveryEstimateState();
}

class _ShopDeliveryEstimateState extends State<ShopDeliveryEstimate>
    with AutomaticKeepAliveClientMixin<ShopDeliveryEstimate> {
  @override
  bool get wantKeepAlive => true;

  final _pincode = TextEditingController();
  String? _error;
  ShopDelivery? _estimate;
  bool _loading = false;

  @override
  void dispose() {
    _pincode.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    if (_loading) return;
    final pincode = _pincode.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(pincode)) {
      setState(() => _error = 'Enter a valid 6-digit PIN code.');
      return;
    }
    final repository = context.read<ShopRepository>();
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
      _estimate = null;
    });
    try {
      final estimate = await repository.delivery(pincode);
      if (mounted) setState(() => _estimate = estimate);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return AppCard(
      border: shopCardBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppConstants.gapMedium,
        children: [
          const AppHeading(
            text: 'Get estimated delivery date',
            fontSize: AppConstants.title,
          ),
          const Text(
            'Prepaid orders are delivered on priority.',
            style: TextStyle(color: AppColors.subheading),
          ),
          AppTextField(
            controller: _pincode,
            labelText: 'Delivery PIN code',
            keyboardType: TextInputType.number,
            enabled: !_loading,
            errorText: _error,
            onChanged: (_) => setState(() {
              _error = null;
              _estimate = null;
            }),
          ),
          AppButton(
            text: 'Check delivery',
            onPressed: _check,
            loading: _loading,
          ),
          if (_estimate case final estimate?)
            ShopDeliveryDetails(estimate, pincode: _pincode.text.trim()),
        ],
      ),
    );
  }
}

class ShopDeliveryDetails extends StatelessWidget {
  const ShopDeliveryDetails(this.estimate, {super.key, required this.pincode});

  final ShopDelivery estimate;
  final String pincode;

  @override
  Widget build(BuildContext context) {
    if (!estimate.serviceable) {
      return Text(
        'Delivery is unavailable for PIN code $pincode.',
        style: const TextStyle(color: AppColors.error),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppConstants.gapSmall,
      children: [
        if (estimate.date.isNotEmpty)
          AppKeyValue(
            label: 'Delivery by',
            value: TimeFormatService.formatDate(estimate.date),
          ),
        if (estimate.days.isNotEmpty)
          AppKeyValue(
            label: 'Estimated delivery',
            value: '${estimate.days} ${estimate.days == '1' ? 'day' : 'days'}',
          ),
        if (estimate.charge case final charge?)
          AppKeyValue(
            label: 'Delivery charge',
            value: charge == 0 ? 'Free delivery' : shopMoney(charge),
            valueColor: charge == 0 ? AppColors.success : null,
          ),
        if (estimate.date.isEmpty &&
            estimate.days.isEmpty &&
            estimate.charge == null)
          const Text(
            'Delivery available',
            style: TextStyle(color: AppColors.success),
          ),
      ],
    );
  }
}
