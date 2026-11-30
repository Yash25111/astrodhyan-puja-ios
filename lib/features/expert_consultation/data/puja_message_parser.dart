import '../../../data/models/puja.dart';

/// Adapts the reference app's Puja message protocol to the existing catalog
/// model, so chat can reuse the app's Puja card and detail navigation.
class PujaMessageParser {
  PujaMessageParser._();

  static const prefix = 'astrodhyaanpuja******#####@@@@%%%%';

  static bool isPujaMessage(String text) => text.trimLeft().startsWith(prefix);

  static Puja? tryParse(String text) {
    if (!isPujaMessage(text)) return null;
    var payload = text.trimLeft().substring(prefix.length).trim();
    payload = payload.replaceFirst(r'#$%#$@##', '').trim();
    if (!payload.startsWith('type:puja/')) return null;
    payload = payload.substring('type:puja/'.length).trim();

    // Recognize every named field, including slug and newer server metadata.
    // Otherwise a trailing field becomes part of the preceding Puja ID.
    // Commas in names/locations and colons in image URLs remain intact.
    final boundaries = RegExp(
      r'(?:^|,)\s*([A-Za-z_][A-Za-z0-9_]*)\s*:',
    ).allMatches(payload).toList();
    if (boundaries.isEmpty || boundaries.first.start != 0) return null;
    final fields = <String, String>{};
    for (var index = 0; index < boundaries.length; index++) {
      final field = boundaries[index];
      final end = index + 1 < boundaries.length
          ? boundaries[index + 1].start
          : payload.length;
      fields[field.group(1)!.toLowerCase()] = payload
          .substring(field.end, end)
          .trim();
    }

    final id = fields['id'] ?? '';
    final name = fields['name'] ?? '';
    final price = _amount(fields['price']);
    final actualPrice = fields['actualprice']?.isNotEmpty == true
        ? _amount(fields['actualprice'])
        : price;
    // Route identifiers cannot contain field delimiters or URL query syntax.
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id) ||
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
      'rating': (_amount(fields['rating']) ?? 0).clamp(0, 5),
      'isPopular': fields['ispopular']?.toLowerCase() == 'true',
    });
  }

  static num? _amount(String? value) {
    final parsed = num.tryParse(
      (value ?? '').replaceAll(RegExp(r'[₹,\s]'), ''),
    );
    return parsed != null && parsed.isFinite && parsed >= 0 ? parsed : null;
  }
}
