import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app_colors.dart';
import '../../../constants.dart';
import '../../../services/url_launcher_service.dart';
import '../../../utils/formatters.dart';
import '../../../widgets/app_appbar.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/app_heading.dart';
import '../../../widgets/app_key_value.dart';
import '../../../widgets/app_rating.dart';
import '../../../widgets/app_snackbar.dart';
import '../../../widgets/app_text_field.dart';
import '../../../widgets/status_pill.dart';
import '../data/shop_repository.dart';
import 'shop_cart_action.dart';
import 'shop_order_item_card.dart';
import 'shop_product_screen.dart';
import 'shop_widgets.dart';

class ShopOrderDetailsScreen extends StatefulWidget {
  const ShopOrderDetailsScreen({
    super.key,
    required this.recordId,
    required this.productId,
  });

  final String recordId;
  final String productId;

  @override
  State<ShopOrderDetailsScreen> createState() => _ShopOrderDetailsScreenState();
}

class _ShopOrderDetailsScreenState extends State<ShopOrderDetailsScreen> {
  late final _repository = context.read<ShopRepository>();
  late Future<ShopOrderDetails> _details = _fetch();
  bool _submitting = false;
  int? _submittedRating;

  Future<ShopOrderDetails> _fetch() =>
      _repository.orderDetails(widget.recordId, widget.productId);

  Future<void> _reload() async {
    final request = _fetch();
    setState(() {
      _details = request;
    });
    try {
      await request;
    } catch (_) {
      // ShopLoad displays the failure and a retry.
    }
  }

  void _openProduct(String productId) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ShopProductScreen(productId: productId),
      ),
    );
  }

  Future<void> _review(ShopOrderDetails details) async {
    if (_submitting || _submittedRating != null) return;
    final item = details.product;
    final review = await AppDialog.show<({int rating, String text})>(
      context: context,
      builder: (_) => _ShopReviewDialog(productName: item.name),
    );
    if (review == null || !mounted) return;

    setState(() => _submitting = true);
    try {
      await _repository.submitReview(
        transactionId: details.transactionId.isEmpty
            ? widget.recordId
            : details.transactionId,
        productId: item.productId,
        rating: review.rating,
        review: review.text,
      );
      if (!mounted) return;
      setState(() => _submittedRating = review.rating);
      AppSnackBar.success(context, 'Review submitted');
      await _reload();
    } catch (error) {
      if (mounted) AppSnackBar.error(context, error.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const AppAppBar(
      titleText: 'Order details',
      actions: [ShopCartAction()],
    ),
    body: ShopLoad(
      future: _details,
      onRetry: _reload,
      builder: (details) {
        final item = details.product;
        final address = details.address;
        final recordedRating = item.rating;
        final rating = recordedRating != null && recordedRating > 0
            ? recordedRating
            : _submittedRating;
        return RefreshIndicator(
          onRefresh: _reload,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: shopPadding,
            children: [
              if (item.status.isNotEmpty ||
                  item.estimatedDelivery.isNotEmpty ||
                  item.deliveredAt.isNotEmpty)
                _DeliveryProgress(item: item),
              Padding(
                padding: const EdgeInsets.only(bottom: AppConstants.gapMedium),
                child: ShopOrderItemCard(
                  product: item,
                  subtitle: item.quantity == null ? '' : 'Qty ${item.quantity}',
                  onPressed: () => _openProduct(item.productId),
                ),
              ),
              if (item.canReview || (rating ?? 0) > 0)
                _OrderSection(
                  title: 'Your review',
                  children: [
                    if (rating != null && rating > 0)
                      Wrap(
                        spacing: AppConstants.gap,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          AppRating(
                            rating: rating.toDouble(),
                            starSize: AppConstants.iconSmall,
                          ),
                          Text('${Formatters.amount(rating)} / 5'),
                        ],
                      )
                    else
                      AppButton(
                        text: 'Review this product',
                        onPressed: () => _review(details),
                        loading: _submitting,
                      ),
                  ],
                ),
              if (item.report.isNotEmpty) _LabReport(report: item.report),
              _PriceDetails(item: item),
              if (details.orderId.isNotEmpty ||
                  details.date.isNotEmpty ||
                  details.status.isNotEmpty)
                _OrderSection(
                  title: 'Order information',
                  children: [
                    if (details.orderId.isNotEmpty)
                      AppKeyValue(label: 'Order ID', value: details.orderId),
                    if (details.date.isNotEmpty)
                      AppKeyValue(
                        label: 'Order date',
                        value: Formatters.date(details.date),
                      ),
                    if (details.status.isNotEmpty)
                      AppKeyValue(
                        label: 'Payment status',
                        value: shopLabel(details.status),
                      ),
                  ],
                ),
              if (address.formatted.isNotEmpty ||
                  address.name.isNotEmpty ||
                  address.phone.isNotEmpty ||
                  address.alternatePhone.isNotEmpty)
                _DeliveryAddress(address: address),
              if (item.tracking.isNotEmpty)
                _OrderSection(
                  title: 'Delivery updates',
                  children: [
                    for (final event in item.tracking)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: AppConstants.gapMedium,
                        children: [
                          const Icon(
                            Icons.local_shipping_outlined,
                            size: AppConstants.iconSmall,
                            color: AppColors.primaryDark,
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: AppConstants.gapSmall,
                              children: [
                                Text(
                                  event.message.isNotEmpty
                                      ? event.message
                                      : event.status.isNotEmpty
                                      ? shopLabel(event.status)
                                      : 'Update',
                                ),
                                if (event.date.isNotEmpty)
                                  Text(
                                    Formatters.dateTime(event.date),
                                    style: const TextStyle(
                                      color: AppColors.subheading,
                                      fontSize: AppConstants.textSmall,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              if (details.otherItems.isNotEmpty)
                _OrderSection(
                  title:
                      'More items in this order (${details.otherItems.length})',
                  children: [
                    for (final other in details.otherItems)
                      ShopOrderItemCard(
                        product: other,
                        status: other.status,
                        onPressed: other.productId.isEmpty
                            ? null
                            : () => _openProduct(other.productId),
                      ),
                  ],
                ),
            ],
          ),
        );
      },
    ),
  );
}

class _DeliveryProgress extends StatelessWidget {
  const _DeliveryProgress({required this.item});

  final ShopOrderItem item;

  @override
  Widget build(BuildContext context) {
    final status = item.status.toUpperCase().replaceAll(RegExp(r'[\s-]+'), '_');
    final stage = switch (status) {
      'ORDER_PLACED' ||
      'PLACED' ||
      'CONFIRMED' ||
      'PACKED' ||
      'PROCESSING' => 0,
      'SHIPPED' || 'IN_TRANSIT' || 'OUT_FOR_DELIVERY' => 1,
      'DELIVERED' => 2,
      _ => null,
    };
    const milestones = [
      (label: 'Order placed', icon: Icons.receipt_long_outlined),
      (label: 'Shipped', icon: Icons.local_shipping_outlined),
      (label: 'Delivered', icon: Icons.home_outlined),
    ];
    final label = status.replaceAll('_', ' ').toLowerCase();
    final showEstimate =
        item.estimatedDelivery.isNotEmpty &&
        !const {
          'DELIVERED',
          'CANCELLED',
          'CANCELED',
          'RETURNED',
        }.contains(status);
    return _OrderSection(
      title: 'Delivery status',
      children: [
        if (stage != null)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (index, step) in milestones.indexed) ...[
                if (index > 0)
                  SizedBox(
                    width: AppConstants.gapLarge,
                    child: Padding(
                      padding: const EdgeInsets.only(
                        top: AppConstants.gapLarge,
                      ),
                      child: Divider(
                        height: AppConstants.dividerHeight,
                        color: index <= stage
                            ? AppColors.success
                            : AppColors.border,
                      ),
                    ),
                  ),
                Expanded(
                  child: Semantics(
                    selected: stage == index,
                    child: Column(
                      spacing: AppConstants.gapSmall,
                      children: [
                        CircleAvatar(
                          radius: AppConstants.gapLarge,
                          backgroundColor: index <= stage
                              ? AppColors.cream
                              : AppColors.lightGrey,
                          foregroundColor: index <= stage
                              ? AppColors.primaryDark
                              : AppColors.subheading,
                          child: Icon(
                            index < stage ? Icons.check : step.icon,
                            size: AppConstants.iconSmall,
                          ),
                        ),
                        Text(
                          step.label,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: AppConstants.textSmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        if (item.status.isNotEmpty &&
            (stage == null || label != milestones[stage].label.toLowerCase()))
          StatusPill(status: shopLabel(item.status)),
        if (item.deliveredAt.isNotEmpty)
          AppKeyValue(
            label: 'Delivered on',
            value: Formatters.date(item.deliveredAt),
          )
        else if (showEstimate)
          AppKeyValue(
            label: 'Expected by',
            value: Formatters.date(item.estimatedDelivery),
          ),
      ],
    );
  }
}

class _PriceDetails extends StatelessWidget {
  const _PriceDetails({required this.item});

  final ShopOrderItem item;

  @override
  Widget build(BuildContext context) {
    final savings = (item.discount ?? 0) + (item.couponDiscount ?? 0);
    final rows = <Widget>[
      if (item.listPrice case final price?)
        AppKeyValue(label: 'List price', value: shopMoney(price)),
      if (item.discount case final discount? when discount > 0)
        AppKeyValue(
          label: 'Discount',
          value: '−${shopMoney(discount)}',
          valueColor: AppColors.success,
        ),
      if (item.couponDiscount case final discount? when discount > 0)
        AppKeyValue(
          label: 'Coupon discount',
          value: '−${shopMoney(discount)}',
          valueColor: AppColors.success,
        ),
      if (item.gst case final gst? when gst > 0)
        AppKeyValue(label: 'GST', value: shopMoney(gst)),
      if (item.shipping case final charge?)
        AppKeyValue(
          label: 'Shipping charges',
          value: charge == 0 ? 'Free' : shopMoney(charge),
          valueColor: charge == 0 ? AppColors.success : null,
        ),
      if (item.total case final total?) ...[
        const Divider(),
        AppKeyValue(
          label: 'Total amount',
          value: shopMoney(total),
          valueColor: AppColors.primaryDark,
        ),
      ] else if (item.unitPrice case final unitPrice?)
        AppKeyValue(label: 'Unit price', value: shopMoney(unitPrice)),
      if (savings > 0)
        Text(
          'You saved ${shopMoney(savings)} on this item.',
          style: const TextStyle(color: AppColors.success),
        ),
    ];
    return rows.isEmpty
        ? const SizedBox.shrink()
        : _OrderSection(title: 'Price details', children: rows);
  }
}

class _DeliveryAddress extends StatelessWidget {
  const _DeliveryAddress({required this.address});

  final ShopAddress address;

  @override
  Widget build(BuildContext context) {
    final locality = [
      address.city,
      address.state,
      address.pincode,
    ].where((part) => part.isNotEmpty).join(', ');
    return _OrderSection(
      title: 'Delivery address',
      children: [
        if (address.name.isNotEmpty)
          Text(
            address.name,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        if (address.line.isNotEmpty) Text(address.line),
        if (address.landmark.isNotEmpty)
          AppKeyValue(label: 'Landmark', value: address.landmark),
        if (locality.isNotEmpty) Text(locality),
        if (address.phone.isNotEmpty)
          AppKeyValue(label: 'Phone', value: address.phone),
        if (address.alternatePhone.isNotEmpty)
          AppKeyValue(label: 'Alternate phone', value: address.alternatePhone),
      ],
    );
  }
}

class _LabReport extends StatelessWidget {
  const _LabReport({required this.report});

  final ShopJson report;

  @override
  Widget build(BuildContext context) {
    final url = shopAssetUrl(shopText(report['reportUrl']));
    final rows = <Widget>[
      for (final (key, label) in const [
        ('title', 'Lab name'),
        ('reportType', 'Report type'),
        ('reportNumber', 'Report number'),
        ('weight', 'Weight'),
        ('shapeCut', 'Shape and cut'),
        ('colour', 'Colour'),
        ('specificGravity', 'Specific gravity'),
        ('refractiveIndex', 'Refractive index'),
        ('hardness', 'Hardness'),
        ('magnification', 'Magnification'),
        ('comments', 'Comments'),
      ])
        if (shopText(report[key]).isNotEmpty)
          AppKeyValue(label: label, value: shopText(report[key])),
      if (url.isNotEmpty)
        AppButton(
          text: 'Open lab report',
          onPressed: () async {
            final opened = await UrlLauncherService.openUrl(url);
            if (context.mounted && !opened) {
              AppSnackBar.error(context, 'Unable to open the lab report.');
            }
          },
        ),
    ];
    return rows.isEmpty
        ? const SizedBox.shrink()
        : _OrderSection(title: 'Lab report', children: rows);
  }
}

class _OrderSection extends StatelessWidget {
  const _OrderSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AppCard(
    margin: const EdgeInsets.only(bottom: AppConstants.gapMedium),
    border: shopCardBorder,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppConstants.gapMedium,
      children: [
        AppHeading(text: title, fontSize: AppConstants.title),
        ...children,
      ],
    ),
  );
}

class _ShopReviewDialog extends StatefulWidget {
  const _ShopReviewDialog({required this.productName});

  final String productName;

  @override
  State<_ShopReviewDialog> createState() => _ShopReviewDialogState();
}

class _ShopReviewDialogState extends State<_ShopReviewDialog> {
  final _review = TextEditingController();
  double _rating = 0;
  bool _hasReview = false;

  @override
  void dispose() {
    _review.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: 'Review this product',
    icon: Icons.star_outline,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppConstants.gapMedium,
      children: [
        if (widget.productName.isNotEmpty) Text(widget.productName),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: AppRating(
            rating: _rating,
            allowInteraction: true,
            onRatingChanged: (rating) => setState(() => _rating = rating),
          ),
        ),
        AppTextField(
          controller: _review,
          labelText: 'Write your review',
          maxLines: 3,
          onChanged: (text) =>
              setState(() => _hasReview = text.trim().isNotEmpty),
        ),
      ],
    ),
    actions: [
      AppDialogAction(label: 'Cancel', onPressed: () => Navigator.pop(context)),
      AppDialogAction.primary(
        label: 'Submit review',
        onPressed: _rating == 0 || !_hasReview
            ? null
            : () => Navigator.pop(context, (
                rating: _rating.toInt(),
                text: _review.text.trim(),
              )),
      ),
    ],
  );
}
