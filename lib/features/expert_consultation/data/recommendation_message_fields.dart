// Chat step 2: Split both recommendation formats at field names. A comma
// inside a product name or formatted price stays part of the same value.
final _fieldBoundary = RegExp(r'(?:^|,)\s*([A-Za-z_][A-Za-z0-9_]*)\s*:');
final _catalogId = RegExp(r'^[A-Za-z0-9_-]+$');
final _priceFormatting = RegExp(r'[₹,\s]');

Map<String, String> recommendationFields(
  String text, {
  required String prefix,
  required String type,
}) {
  final message = text.trimLeft();
  if (!message.startsWith(prefix)) return const {};
  final payload = message
      .substring(prefix.length)
      .replaceFirst(r'#$%#$@##', '')
      .trim();
  final typeMarker = 'type:$type/';
  if (!payload.startsWith(typeMarker)) return const {};
  final data = payload.substring(typeMarker.length).trim();

  final boundaries = _fieldBoundary.allMatches(data).toList();
  if (boundaries.isEmpty || boundaries.first.start != 0) return const {};
  final fields = <String, String>{};
  for (var index = 0; index < boundaries.length; index++) {
    final field = boundaries[index];
    final end = index + 1 < boundaries.length
        ? boundaries[index + 1].start
        : data.length;
    fields[field.group(1)!.toLowerCase()] = data
        .substring(field.end, end)
        .trim();
  }
  return fields;
}

bool isRecommendationId(String id) => _catalogId.hasMatch(id);

num? recommendationAmount(String? value) {
  final parsed = num.tryParse((value ?? '').replaceAll(_priceFormatting, ''));
  return parsed != null && parsed.isFinite && parsed >= 0 ? parsed : null;
}
