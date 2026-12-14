import '../../shop/data/shop_catalog.dart';
import 'recommendation_message_fields.dart';

class ProductMessageParser {
  ProductMessageParser._();

  static const prefix = 'astrodhyaanproduct******#####@@@@%%%%';

  static bool isProductMessage(String text) =>
      text.trimLeft().startsWith(prefix);

  static ({ShopProduct product, bool hasStockQuantity})? tryParse(String text) {
    final fields = recommendationFields(text, prefix: prefix, type: 'product');
    final id = fields['id'] ?? '';
    final name = fields['name'] ?? '';
    final price = recommendationAmount(fields['price']);
    if (!isRecommendationId(id) || name.isEmpty || price == null) return null;

    final quantity = int.tryParse(fields['quantity'] ?? '');
    final hasStockQuantity = quantity != null && quantity >= 0;
    return (
      // Map the message's payable price to ShopProduct's actualPrice field
      // and the original price to displayedPrice.
      product: ShopProduct.fromJson({
        '_id': id,
        'name': name,
        'actualPrice': price,
        'displayedPrice': recommendationAmount(fields['actualprice']) ?? price,
        'quantity': hasStockQuantity ? quantity : null,
        'img': fields['image'] ?? fields['url'] ?? '',
      }),
      hasStockQuantity: hasStockQuantity,
    );
  }
}
