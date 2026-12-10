import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app_colors.dart';
import '../../../constants.dart';
import '../../../widgets/app_appbar.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_key_value.dart';
import '../../../widgets/app_snackbar.dart';
import '../data/shop_repository.dart';
import 'shop_checkout_screen.dart';
import 'shop_widgets.dart';

class ShopCartScreen extends StatefulWidget {
  const ShopCartScreen({super.key});

  static Future<void> open(BuildContext context) async {
    if (ModalRoute.of(context)?.isCurrent == false) return;
    FocusScope.of(context).unfocus();
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const ShopCartScreen()));
  }

  @override
  State<ShopCartScreen> createState() => _ShopCartScreenState();
}

class _ShopCartScreenState extends State<ShopCartScreen> {
  late final _repository = context.read<ShopRepository>();
  late Future<ShopCart> _cart = _repository.cartAfterUpdates();
  bool _busy = false;
  ({String productId, int stock})? _stockLimit;

  Future<void> _reload() async {
    final future = _repository.cartAfterUpdates();
    setState(() {
      _cart = future;
      _stockLimit = null;
    });
    try {
      await future;
    } catch (_) {
      // ShopLoad presents the failed request and a retry.
    }
  }

  int? _availableStock(ShopCartItem item) {
    final limit = _stockLimit;
    return item.stock ??
        (limit?.productId == item.productId ? limit?.stock : null);
  }

  Future<void> _change(ShopCartItem item, int requestedQuantity) async {
    if (_busy) return;
    var stock = _availableStock(item);
    setState(() {
      _busy = true;
      _stockLimit = null;
    });
    try {
      var quantity = requestedQuantity;
      if (stock == null && quantity > item.quantity) {
        stock = (await _repository.product(item.productId)).product.stock;
        if (!mounted) return;
      }
      if (stock != null && quantity > 0 && quantity > stock) {
        if (quantity > item.quantity || stock <= 0) {
          setState(
            () => _stockLimit = (productId: item.productId, stock: stock!),
          );
          return;
        }
        // An older cart may already exceed today's stock. Reduce it to the limit.
        quantity = stock;
      }
      if (quantity <= 0) {
        await _repository.remove(item.productId);
      } else {
        await _repository.updateQuantity(item.productId, quantity);
      }
      if (mounted) await _reload();
    } catch (error) {
      if (mounted) AppSnackBar.error(context, error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkout(ShopCart cart) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ShopCheckoutScreen(cart: cart)),
    );
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const AppAppBar(titleText: 'Your cart'),
    body: ShopLoad(
      future: _cart,
      onRetry: _reload,
      builder: (cart) {
        if (cart.items.isEmpty) {
          return ShopNotice(
            message: 'Your cart is empty.',
            icon: Icons.shopping_bag_outlined,
            actionLabel: 'Continue shopping',
            onAction: () => Navigator.of(context).pop(),
          );
        }
        final canCheckout =
            cart.subtotal != null &&
            cart.items.every((item) {
              final stock = _availableStock(item);
              return item.quantity > 0 &&
                  item.productId.isNotEmpty &&
                  (stock == null || item.quantity <= stock);
            });
        return Column(
          children: [
            if (_busy) const LinearProgressIndicator(),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _busy ? () async {} : _reload,
                child: ListView.separated(
                  padding: shopPadding,
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: cart.items.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppConstants.gapMedium),
                  itemBuilder: (context, index) => _item(cart.items[index]),
                ),
              ),
            ),
            ShopFooter(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppConstants.gap,
                children: [
                  if (cart.subtotal case final subtotal?)
                    AppKeyValue(
                      label: 'Items subtotal',
                      value: shopMoney(subtotal),
                    ),
                  if (cart.saved case final saved? when saved > 0)
                    AppKeyValue(
                      label: 'Savings',
                      value: shopMoney(saved),
                      valueColor: AppColors.success,
                    ),
                  AppButton(
                    text: 'Continue to checkout',
                    onPressed: _busy || !canCheckout
                        ? null
                        : () => _checkout(cart),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _item(ShopCartItem item) {
    final editable = !_busy && item.productId.isNotEmpty;
    final stock = _availableStock(item);
    final hitLimit = _stockLimit?.productId == item.productId;
    final stockMessage = switch (stock) {
      final available? when available <= 0 =>
        'Out of stock. Remove this item to continue.',
      final available? when hitLimit =>
        'Out of stock. Only $available available.',
      final available? when item.quantity > available =>
        'Only $available available. Reduce the quantity to continue.',
      _ => null,
    };
    return AppCard(
      border: shopCardBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppConstants.gap,
        children: [
          Row(
            children: [
              SizedBox.square(
                dimension: 64,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(
                    AppConstants.borderRadius,
                  ),
                  child: ShopImage(item.image),
                ),
              ),
              const SizedBox(width: AppConstants.gapMedium),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppConstants.gapSmall,
                  children: [
                    Text(
                      item.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    ShopPrice(price: item.subtotal),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Remove ${item.name}',
                onPressed: editable ? () => _change(item, 0) : null,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          if (stockMessage != null)
            Semantics(
              liveRegion: true,
              child: Text(
                stockMessage,
                style: const TextStyle(color: AppColors.error),
              ),
            )
          else if (stock != null && ShopStockLabel.isVisible(stock))
            ShopStockLabel(stock: stock),
          Align(
            alignment: Alignment.centerRight,
            child: ShopQuantity(
              value: item.quantity,
              onDecrease:
                  editable && item.quantity > 1 && (stock == null || stock > 0)
                  ? () => _change(item, item.quantity - 1)
                  : null,
              onIncrease: editable
                  ? () => _change(item, item.quantity + 1)
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}
