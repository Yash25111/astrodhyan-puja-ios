import 'package:flutter/material.dart';

import '../../../constants.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/status_pill.dart';
import '../data/shop_orders.dart';
import 'shop_widgets.dart';

class ShopOrderItemCard extends StatelessWidget {
  const ShopOrderItemCard({
    super.key,
    required this.product,
    this.status = '',
    this.subtitle = '',
    this.onPressed,
  });

  final ShopOrderItem product;
  final String status;
  final String subtitle;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => AppCard(
    border: shopCardBorder,
    padding: EdgeInsets.zero,
    child: InkWell(
      borderRadius: BorderRadius.circular(AppConstants.cardRadius),
      onTap: onPressed,
      child: Padding(
        padding: shopPadding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox.square(
              dimension: AppConstants.iconLarge * 2,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppConstants.borderRadius),
                child: ShopImage(product.image),
              ),
            ),
            const SizedBox(width: AppConstants.gapMedium),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppConstants.gapSmall,
                children: [
                  Text(
                    product.name.isEmpty ? 'Shop order' : product.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (product.total != null || product.unitPrice != null)
                    ShopPrice(price: product.total ?? product.unitPrice),
                  if (subtitle.isNotEmpty) Text(subtitle),
                  if (status.isNotEmpty)
                    StatusPill(status: shopLabel(status), showIcon: false),
                ],
              ),
            ),
            if (onPressed != null) const Icon(Icons.chevron_right),
          ],
        ),
      ),
    ),
  );
}
