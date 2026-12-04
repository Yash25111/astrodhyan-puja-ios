import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';

import '../../../app_colors.dart';
import '../../../constants.dart';
import '../../../widgets/app_appbar.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_heading.dart';
import '../../../widgets/app_key_value.dart';
import '../../../widgets/app_rating.dart';
import '../../../widgets/app_snackbar.dart';
import '../../../widgets/app_text_button.dart';
import '../data/shop_repository.dart';
import 'shop_cart_screen.dart';
import 'shop_checkout_screen.dart';
import 'shop_delivery_widgets.dart';
import 'shop_widgets.dart';

class ShopProductScreen extends StatefulWidget {
  const ShopProductScreen({super.key, required this.productId});

  final String productId;

  @override
  State<ShopProductScreen> createState() => _ShopProductScreenState();
}

class _ShopProductScreenState extends State<ShopProductScreen> {
  late final _repository = context.read<ShopRepository>();
  late Future<ShopProductDetails> _details = _repository.product(
    widget.productId,
  );
  int _activeImage = 0;
  bool _adding = false;
  bool _added = false;

  Future<void> _add(ShopProduct product) async {
    if (_adding) return;
    setState(() {
      _adding = true;
      _added = false;
    });
    try {
      await _repository.add(product, 1);
      if (mounted) setState(() => _added = true);
    } catch (error) {
      if (mounted) AppSnackBar.error(context, error.toString());
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _buy(ShopProduct product) async {
    final paid = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ShopCheckoutScreen(product: product)),
    );
    if (mounted && paid == true) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppAppBar(
      titleText: 'Product details',
      actions: [
        IconButton(
          tooltip: 'View cart',
          onPressed: _adding
              ? null
              : () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => const ShopCartScreen()),
                ),
          icon: const Icon(Icons.shopping_bag_outlined),
        ),
      ],
    ),
    body: ShopLoad(
      future: _details,
      onRetry: () => setState(() {
        _activeImage = 0;
        _details = _repository.product(widget.productId);
      }),
      builder: (details) {
        final product = details.product;
        return Column(
          children: [
            Expanded(
              child: ListView(
                padding: shopPadding,
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          AppConstants.cardRadius,
                        ),
                        child: AspectRatio(
                          aspectRatio: 1.25,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (product.images.length <= 1)
                                ShopImage(product.image, fit: BoxFit.contain)
                              else
                                PageView.builder(
                                  itemCount: product.images.length,
                                  onPageChanged: (index) =>
                                      setState(() => _activeImage = index),
                                  itemBuilder: (context, index) => ShopImage(
                                    product.images[index],
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              if (ShopStockLabel.isVisible(product.stock))
                                ShopImageStockBadge(stock: product.stock),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (product.images.length > 1) ...[
                    const SizedBox(height: AppConstants.gap),
                    Center(
                      child: Text(
                        '${_activeImage + 1} / ${product.images.length}',
                      ),
                    ),
                  ],
                  const SizedBox(height: AppConstants.gapLarge),
                  Text(
                    product.name,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: AppConstants.gap),
                  ShopPrice(
                    price: product.price,
                    listPrice: product.listPrice,
                    showDiscount: true,
                  ),
                  if (product.rating case final rating? when rating > 0) ...[
                    const SizedBox(height: AppConstants.gap),
                    Wrap(
                      spacing: AppConstants.gap,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          rating.toStringAsFixed(1),
                          style: const TextStyle(
                            color: AppColors.primaryDark,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        AppRating(
                          rating: rating.toDouble(),
                          starSize: AppConstants.iconSmall,
                        ),
                      ],
                    ),
                  ],
                  if (!product.available && product.stock > 0) ...[
                    const SizedBox(height: AppConstants.gap),
                    const Text(
                      'This item is unavailable',
                      style: TextStyle(color: AppColors.error),
                    ),
                  ],
                  const SizedBox(height: AppConstants.gapLarge),
                  const ShopDeliveryEstimate(),
                  if (details.specifications.isNotEmpty)
                    _section('Product Details', [
                      for (final detail in details.specifications)
                        AppKeyValue(label: detail.key, value: detail.value),
                    ]),
                  if (details.description.isNotEmpty)
                    _section('Description', [
                      _ProductDescription(details.description),
                    ]),
                  if (details.features.isNotEmpty)
                    _section('Features & Benefits', [
                      HtmlWidget(details.features),
                    ]),
                  _section('Ratings & Reviews', [
                    if (details.reviews.isEmpty)
                      const Text(
                        'No reviews yet',
                        style: TextStyle(color: AppColors.subheading),
                      ),
                    for (final review in details.reviews)
                      AppCard(
                        border: shopCardBorder,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: AppConstants.gapSmall,
                          children: [
                            Wrap(
                              spacing: AppConstants.gap,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  review.author.isEmpty
                                      ? 'Anonymous'
                                      : review.author,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (review.rating case final rating?)
                                  Text(
                                    '★ ${rating.toStringAsFixed(1)}',
                                    style: const TextStyle(
                                      color: AppColors.primaryDark,
                                    ),
                                  ),
                                if (review.verified)
                                  const Text(
                                    'Verified purchase',
                                    style: TextStyle(color: AppColors.success),
                                  ),
                              ],
                            ),
                            if (review.text.isNotEmpty) Text(review.text),
                          ],
                        ),
                      ),
                  ]),
                ],
              ),
            ),
            if (product.available)
              ShopFooter(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppConstants.gap,
                  children: [
                    if (_added)
                      Semantics(
                        liveRegion: true,
                        child: const Text(
                          'Added to your cart',
                          style: TextStyle(color: AppColors.success),
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _adding ? null : () => _add(product),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(
                                0,
                                AppConstants.buttonHeight,
                              ),
                            ),
                            child: Text(_adding ? 'Adding…' : 'Add to cart'),
                          ),
                        ),
                        const SizedBox(width: AppConstants.gapMedium),
                        Expanded(
                          child: AppButton(
                            text: 'Buy now',
                            onPressed: _adding ? null : () => _buy(product),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    ),
  );

  Widget _section(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(top: AppConstants.gapXLarge),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppConstants.gap,
      children: [
        AppHeading(text: title, fontSize: AppConstants.title),
        ...children,
      ],
    ),
  );
}

class _ProductDescription extends StatefulWidget {
  const _ProductDescription(this.text);

  final String text;

  @override
  State<_ProductDescription> createState() => _ProductDescriptionState();
}

class _ProductDescriptionState extends State<_ProductDescription> {
  static const _collapsedLines = 4;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final span = TextSpan(
        text: widget.text,
        style: DefaultTextStyle.of(context).style,
      );
      final painter = TextPainter(
        text: span,
        maxLines: _collapsedLines,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: constraints.maxWidth);
      final hasMore = painter.didExceedMaxLines;
      painter.dispose();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.text,
            maxLines: _expanded ? null : _collapsedLines,
            overflow: _expanded ? null : TextOverflow.ellipsis,
          ),
          if (hasMore)
            AppTextButton(
              text: _expanded ? 'Show less' : 'Read more',
              onPressed: () => setState(() => _expanded = !_expanded),
            ),
        ],
      );
    },
  );
}
