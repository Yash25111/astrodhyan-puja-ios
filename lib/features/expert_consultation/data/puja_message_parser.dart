import '../../../data/models/puja.dart';
import 'recommendation_message_fields.dart';

/// Adapts the reference app's Puja message protocol to the existing catalog
/// model, so chat can reuse the app's Puja card and detail navigation.
class PujaMessageParser {
  PujaMessageParser._();

  static const prefix = 'astrodhyaanpuja******#####@@@@%%%%';

  static bool isPujaMessage(String text) => text.trimLeft().startsWith(prefix);

  static Puja? tryParse(String text) {
    final fields = recommendationFields(text, prefix: prefix, type: 'puja');
    final id = fields['id'] ?? '';
    final name = fields['name'] ?? '';
    final price = recommendationAmount(fields['price']);
    final actualPrice = fields['actualprice']?.isNotEmpty == true
        ? recommendationAmount(fields['actualprice'])
        : price;
    // Route identifiers cannot contain field delimiters or URL query syntax.
    if (!isRecommendationId(id) ||
        name.isEmpty ||
        price == null ||
        actualPrice == null) {
      return null;
    }
    return Puja.fromJson({
      '_id': id,
      'slug': fields['slug'] ?? '',
      'title': name,
      // The reference card shows price as the list amount and actualPrice as
      // the payable amount, matching the catalog's existing model.
      'displayedPrice': price,
      'actualPrice': actualPrice,
      'pujaImage': fields['image'] ?? '',
      'pujaDate': fields['date'] ?? '',
      'location': fields['location'] ?? '',
      'rating': (recommendationAmount(fields['rating']) ?? 0).clamp(0, 5),
      'isPopular': fields['ispopular']?.toLowerCase() == 'true',
    });
  }
}
