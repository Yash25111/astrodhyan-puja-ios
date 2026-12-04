typedef ShopJson = Map<String, dynamic>;

ShopJson shopObject(Object? value) => value is ShopJson ? value : const {};

Iterable<ShopJson> shopRows(Object? value) =>
    value is List ? value.whereType<ShopJson>() : const [];

String shopText(Object? value) => value?.toString().trim() ?? '';

num? shopNumber(Object? value) {
  final number = value is num ? value : num.tryParse(shopText(value));
  return number != null && number.isFinite ? number : null;
}

String shopImage(Object? value) => value is List
    ? value.map(shopText).firstWhere((url) => url.isNotEmpty, orElse: () => '')
    : shopText(value);

class ShopCategory {
  ShopCategory.fromJson(ShopJson json)
    : id = shopText(json['_id']),
      name = shopText(json['name']),
      image = shopImage(json['image']);

  final String id;
  final String name;
  final String image;
}

class ShopProduct {
  ShopProduct.fromJson(ShopJson json)
    : id = shopText(json['_id']),
      name = shopText(json['name']),
      price =
          shopNumber(json['actualPrice']) ?? shopNumber(json['displayedPrice']),
      listPrice = shopNumber(json['displayedPrice']),
      stock = shopNumber(json['quantity'])?.toInt() ?? 0,
      rating = shopNumber(json['rating']),
      images = switch (json['img']) {
        final List images =>
          images.map(shopText).where((url) => url.isNotEmpty).toList(),
        final String url when url.trim().isNotEmpty => [url.trim()],
        _ => const [],
      };

  final String id;
  final String name;
  final num? price;
  final num? listPrice;
  final int stock;
  final num? rating;
  final List<String> images;

  bool get available => stock > 0 && price != null && price! >= 0;
  String get image => images.isEmpty ? '' : images.first;

  static List<ShopProduct> fromRows(Object? value) => shopRows(value)
      .map(ShopProduct.fromJson)
      .where((product) => product.id.isNotEmpty && product.name.isNotEmpty)
      .toList();
}

class ShopCollection {
  const ShopCollection(this.title, this.products, {this.category});

  final String title;
  final List<ShopProduct> products;
  final ShopCategory? category;

  static ShopCollection fromGroups(String title, Object? value) {
    final rows = shopRows(value).toList();
    final category = rows.length == 1
        ? _category(rows.single['category'])
        : null;
    final products = <String, ShopProduct>{};
    for (final row in rows) {
      for (final product in ShopProduct.fromRows(row['products'] ?? [row])) {
        products[product.id] = product;
      }
    }
    return ShopCollection(title, products.values.toList(), category: category);
  }

  static ShopCategory? _category(Object? value) {
    final category = ShopCategory.fromJson(shopObject(value));
    return category.id.isEmpty || category.name.isEmpty ? null : category;
  }
}

class ShopCatalog {
  ShopCatalog.fromJson(ShopJson json)
    : purposes = _categories(json['shop_by_purpose']),
      categories = _categories(json['shop_by_category']),
      collections = [
        ShopCollection.fromGroups('New arrivals', json['newArrivals']),
        ShopCollection.fromGroups('Combos', json['comboProducts']),
        ShopCollection.fromGroups(
          'Recommended by astrologers',
          json['recommendedByAstrologer'],
        ),
        for (final group in shopRows(json['data']))
          if (ShopCollection._category(group['category']) case final category?)
            ShopCollection(
              category.name,
              ShopProduct.fromRows(group['products']),
              category: category,
            ),
      ].where((section) => section.products.isNotEmpty).toList();

  final List<ShopCategory> purposes;
  final List<ShopCategory> categories;
  final List<ShopCollection> collections;

  List<ShopProduct> matchingProducts(String query) {
    final normalized = query.trim().toLowerCase();
    final products = <String, ShopProduct>{};
    for (final section in collections) {
      for (final product in section.products) {
        if (product.name.toLowerCase().contains(normalized)) {
          products[product.id] = product;
        }
      }
    }
    return products.values.toList();
  }

  static List<ShopCategory> _categories(Object? value) => shopRows(value)
      .map(ShopCategory.fromJson)
      .where((category) => category.id.isNotEmpty && category.name.isNotEmpty)
      .toList();
}

class ShopProductDetails {
  ShopProductDetails.fromJson(ShopJson json)
    : product = ShopProduct.fromJson(shopObject(json['product'])),
      description = shopText(shopObject(json['product'])['description']),
      features = shopText(shopObject(json['product'])['features']),
      specifications = [
        for (final detail in shopRows(shopObject(json['product'])['details']))
          if (shopText(detail['key']).isNotEmpty)
            MapEntry(shopText(detail['key']), shopText(detail['value'])),
      ],
      reviews = shopRows(
        json['latestReviews'],
      ).map(ShopReview.fromJson).toList();

  final ShopProduct product;
  final String description;
  final String features;
  final List<MapEntry<String, String>> specifications;
  final List<ShopReview> reviews;
}

class ShopReview {
  ShopReview.fromJson(ShopJson json)
    : author = shopText(shopObject(json['userId'])['name']),
      text = shopText(json['review']),
      rating = shopNumber(json['rating']),
      verified = json['verifiedPurchase'] == true;

  final String author;
  final String text;
  final num? rating;
  final bool verified;
}

class ShopPage<T> {
  ShopPage(
    this.items, {
    required ShopJson pagination,
    required int requestedPage,
  }) : hasMore =
           (shopNumber(pagination['totalPages']) ?? requestedPage) >
           requestedPage;

  final List<T> items;
  final bool hasMore;
}
