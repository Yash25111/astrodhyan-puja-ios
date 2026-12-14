import 'package:flutter/material.dart';

import '../../../constants.dart';
import '../../../widgets/app_card.dart';
import '../../shop/data/shop_catalog.dart';
import '../../shop/presentation/shop_product_screen.dart';
import '../../shop/presentation/shop_widgets.dart';

class ProductMessageContent extends StatelessWidget {
  const ProductMessageContent({
    super.key,
    required this.product,
    required this.hasStockQuantity,
    required this.foregroundColor,
  });

  final ShopProduct product;
  final bool hasStockQuantity;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    // Chat step 3: Use the shop's image and price widgets. Both taps open the
    // existing product details screen with the ID supplied in the message.
    void openProduct() => Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ShopProductScreen(productId: product.id),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            'Product recommendation',
            style: TextStyle(color: foregroundColor, fontSize: 12),
          ),
        ),
        AppCard(
          padding: EdgeInsets.zero,
          border: shopCardBorder,
          child: InkWell(
            onTap: openProduct,
            borderRadius: BorderRadius.circular(AppConstants.cardRadius),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(AppConstants.cardRadius),
                  ),
                  child: SizedBox(
                    height: 120,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ShopImage(product.image, fit: BoxFit.contain),
                        if (hasStockQuantity &&
                            ShopStockLabel.isVisible(product.stock))
                          ShopImageStockBadge(stock: product.stock),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Text(
                        product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      ShopPrice(
                        price: product.price,
                        listPrice: product.listPrice,
                        showDiscount: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: openProduct,
            style: TextButton.styleFrom(foregroundColor: foregroundColor),
            label: const Text('View Product'),
            icon: const Icon(Icons.chevron_right, size: 18),
            iconAlignment: IconAlignment.end,
          ),
        ),
      ],
    );
  }
}
