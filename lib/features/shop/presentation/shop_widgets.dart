import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app_colors.dart';
import '../../../constants.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../utils/formatters.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_rupee_amount.dart';
import '../../../widgets/app_snackbar.dart';
import '../../../widgets/app_strike_text.dart';
import '../data/shop_repository.dart';

const shopPadding = EdgeInsets.all(AppConstants.paddingMedium);
const shopCardBorder = Border.fromBorderSide(
  BorderSide(color: AppColors.border),
);

String shopMoney(num amount) => '₹${Formatters.amount(amount)}';

String shopLabel(String status) {
  return status
      .split(RegExp(r'[_ -]+'))
      .where((word) => word.isNotEmpty)
      .map(
        (word) => '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}',
      )
      .join(' ');
}

String shopAssetUrl(String path) => path.isEmpty
    ? ''
    : ApiEndpoints.expertImage(
        path,
        endpoint: Uri.parse(ApiEndpoints.appOrigin),
        publicAssets: true,
      );

class ShopImage extends StatelessWidget {
  const ShopImage(this.path, {super.key, this.fit = BoxFit.cover});

  final String path;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final url = path.isEmpty ? '' : shopAssetUrl(path);
    const placeholder = ColoredBox(
      color: AppColors.cream,
      child: Center(
        child: Icon(Icons.inventory_2_outlined, color: AppColors.primaryDark),
      ),
    );
    return SizedBox.expand(
      child: url.isEmpty
          ? placeholder
          : CachedNetworkImage(
              imageUrl: url,
              fit: fit,
              placeholder: (_, _) => placeholder,
              errorWidget: (_, _, _) => placeholder,
            ),
    );
  }
}

class ShopPrice extends StatelessWidget {
  const ShopPrice({
    super.key,
    required this.price,
    this.listPrice,
    this.showDiscount = false,
  });

  final num? price;
  final num? listPrice;
  final bool showDiscount;

  @override
  Widget build(BuildContext context) {
    final amount = price;
    if (amount == null) return const Text('Price unavailable');
    final mrp = listPrice;
    final discounted = mrp != null && mrp > amount && amount >= 0;
    return Wrap(
      spacing: AppConstants.gap,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        AppRupeeAmount(
          amount: Formatters.amount(amount),
          color: AppColors.primaryDark,
        ),
        if (discounted)
          AppStrikeText(text: shopMoney(mrp), fontSize: AppConstants.textSmall),
        if (showDiscount && discounted)
          Text(
            '${((mrp - amount) / mrp * 100).round()}% off',
            style: const TextStyle(
              color: AppColors.success,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    );
  }
}

class ShopStockLabel extends StatelessWidget {
  const ShopStockLabel({super.key, required this.stock});

  final int stock;

  static bool isVisible(int stock) => stock < 5;

  @override
  Widget build(BuildContext context) => Text(
    stock <= 0 ? 'Out of stock' : 'Only $stock left',
    style: TextStyle(
      color: stock <= 0 ? AppColors.error : AppColors.primaryDark,
      fontSize: AppConstants.textSmall,
      fontWeight: FontWeight.w700,
    ),
  );
}

class ShopImageStockBadge extends StatelessWidget {
  const ShopImageStockBadge({super.key, required this.stock});

  final int stock;

  @override
  Widget build(BuildContext context) => PositionedDirectional(
    top: AppConstants.paddingSmall,
    start: AppConstants.gapXLarge,
    end: AppConstants.paddingSmall,
    child: IgnorePointer(
      child: Align(
        alignment: AlignmentDirectional.topEnd,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(AppConstants.borderRadius),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.paddingSmall,
              vertical: AppConstants.gapSmall,
            ),
            child: ShopStockLabel(stock: stock),
          ),
        ),
      ),
    ),
  );
}

class ShopProductCard extends StatefulWidget {
  const ShopProductCard({
    super.key,
    required this.product,
    required this.onPressed,
    this.onAddedToCart,
  });

  final ShopProduct product;
  final VoidCallback onPressed;
  final VoidCallback? onAddedToCart;

  static double cartActionExtent(BuildContext context) {
    final labelStyle = Theme.of(context).textTheme.labelLarge;
    final fontSize = labelStyle?.fontSize ?? AppConstants.text;
    final scaledSize = MediaQuery.textScalerOf(context).scale(fontSize);
    final lineHeight = scaledSize * (labelStyle?.height ?? 1.4);
    final lines = scaledSize > AppConstants.textLarge ? 3 : 2;
    return math.max(
          AppConstants.buttonHeight,
          (lineHeight * lines).ceilToDouble(),
        ) +
        AppConstants.padding;
  }

  @override
  State<ShopProductCard> createState() => _ShopProductCardState();
}

class _ShopProductCardState extends State<ShopProductCard> {
  Timer? _confirmation;
  bool _adding = false;
  bool _added = false;

  @override
  void dispose() {
    _confirmation?.cancel();
    super.dispose();
  }

  Future<void> _addToCart() async {
    if (_adding || !widget.product.available) return;
    final repository = context.read<ShopRepository>();
    final onAddedToCart = widget.onAddedToCart;
    _confirmation?.cancel();
    setState(() {
      _adding = true;
      _added = false;
    });
    try {
      await repository.add(widget.product, 1);
      onAddedToCart?.call();
      if (!mounted) return;
      setState(() => _added = true);
      _confirmation = Timer(
        const Duration(seconds: 2),
        () => setState(() => _added = false),
      );
    } catch (error) {
      if (mounted) AppSnackBar.error(context, error.toString());
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppCard(
    padding: EdgeInsets.zero,
    border: shopCardBorder,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(AppConstants.cardRadius),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ShopImage(widget.product.image),
                Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: widget.onPressed,
                    excludeFromSemantics: true,
                  ),
                ),
                if (ShopStockLabel.isVisible(widget.product.stock))
                  ShopImageStockBadge(stock: widget.product.stock),
              ],
            ),
          ),
          InkWell(
            onTap: widget.onPressed,
            child: Padding(
              padding: const EdgeInsets.all(AppConstants.padding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppConstants.gapSmall),
                  ShopPrice(
                    price: widget.product.price,
                    listPrice: widget.product.listPrice,
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: ShopProductCard.cartActionExtent(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppConstants.padding,
                0,
                AppConstants.padding,
                AppConstants.padding,
              ),
              child: Semantics(
                liveRegion: _added,
                child: AppButton(
                  text: _added ? 'Added to cart' : 'Add to cart',
                  loading: _adding,
                  onPressed: widget.product.available ? _addToCart : null,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppConstants.paddingSmall,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class ShopNotice extends StatelessWidget {
  const ShopNotice({
    super.key,
    required this.message,
    this.icon = Icons.inventory_2_outlined,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: shopPadding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: AppConstants.iconLarge,
            color: AppColors.primaryDark,
          ),
          const SizedBox(height: AppConstants.gapMedium),
          Text(message, textAlign: TextAlign.center),
          if (actionLabel != null) ...[
            const SizedBox(height: AppConstants.gapMedium),
            AppButton(text: actionLabel!, onPressed: onAction),
          ],
        ],
      ),
    ),
  );
}

class ShopLoad<T> extends StatelessWidget {
  const ShopLoad({
    super.key,
    required this.future,
    required this.builder,
    required this.onRetry,
  });

  final Future<T> future;
  final Widget Function(T) builder;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return ShopNotice(
          icon: Icons.cloud_off_outlined,
          message: snapshot.error.toString(),
          actionLabel: 'Try again',
          onAction: onRetry,
        );
      }
      return builder(snapshot.requireData);
    },
  );
}

class ShopQuantity extends StatelessWidget {
  const ShopQuantity({
    super.key,
    required this.value,
    this.onDecrease,
    this.onIncrease,
  });

  final int value;
  final VoidCallback? onDecrease;
  final VoidCallback? onIncrease;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        tooltip: 'Decrease quantity',
        onPressed: onDecrease,
        icon: const Icon(Icons.remove),
      ),
      Text('$value', style: Theme.of(context).textTheme.titleSmall),
      IconButton(
        tooltip: 'Increase quantity',
        onPressed: onIncrease,
        icon: const Icon(Icons.add),
      ),
    ],
  );
}

class ShopFooter extends StatelessWidget {
  const ShopFooter({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: AppColors.surface,
      border: Border(top: BorderSide(color: AppColors.border)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(padding: shopPadding, child: child),
    ),
  );
}
