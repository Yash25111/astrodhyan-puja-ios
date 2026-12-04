import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../constants.dart';
import '../../../widgets/app_appbar.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_search_field.dart';
import '../data/shop_repository.dart';
import 'shop_cart_screen.dart';
import 'shop_orders_screen.dart';
import 'shop_product_screen.dart';
import 'shop_widgets.dart';

class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key});

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  final _search = TextEditingController();
  late final _repository = context.read<ShopRepository>();
  late Future<ShopCatalog> _catalog;
  int? _cartCount;
  int _countRequest = 0;
  Timer? _debounce;
  String _query = '';
  List<ShopCategory> _matchingCategories = const [];
  String? _searchError;
  int _searchRequest = 0;
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    _catalog = _repository.catalog();
    _refreshCartCount();
  }

  @override
  void dispose() {
    _search.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _refreshCartCount() async {
    if (!mounted) return;
    final request = ++_countRequest;
    try {
      final count = await _repository.cartCount();
      if (mounted && request == _countRequest) {
        setState(() => _cartCount = count);
      }
    } catch (_) {
      if (mounted && request == _countRequest) {
        setState(() => _cartCount = null);
      }
    }
  }

  void _searchChanged(String value) {
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      _runSearch(value);
      return;
    }
    _debounce = Timer(
      const Duration(milliseconds: 300),
      () => _runSearch(value),
    );
  }

  Future<void> _runSearch(String value) async {
    _debounce?.cancel();
    final query = value.trim();
    final request = ++_searchRequest;
    setState(() {
      _query = query;
      _searchError = null;
      _matchingCategories = const [];
      _searching = query.isNotEmpty;
    });
    if (query.isEmpty) return;
    try {
      final categories = await _repository.categories(search: query);
      if (!mounted || request != _searchRequest) return;
      setState(() {
        _matchingCategories = categories;
        _searching = false;
      });
    } catch (error) {
      if (!mounted || request != _searchRequest) return;
      setState(() {
        _searchError = error.toString();
        _searching = false;
      });
    }
  }

  Future<void> _open(Widget screen) async {
    FocusScope.of(context).unfocus();
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => screen));
    if (mounted) await _refreshCartCount();
  }

  void _openProduct(ShopProduct product) =>
      _open(ShopProductScreen(productId: product.id));

  void _openCategory(ShopCategory category) => _open(
    ShopCategoryScreen(category: category, onAddedToCart: _refreshCartCount),
  );

  Future<void> _refresh() async {
    final request = _repository.catalog();
    setState(() {
      _catalog = request;
    });
    try {
      await request;
    } catch (_) {
      // ShopLoad renders the retry state for this request.
    }
    await _refreshCartCount();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppAppBar(
      titleText: 'Shop',
      automaticallyImplyLeading: false,
      actions: [
        IconButton(
          tooltip: 'Shop orders',
          onPressed: () => _open(const ShopOrdersScreen()),
          icon: const Icon(Icons.receipt_long_outlined),
        ),
        IconButton(
          tooltip: 'Cart',
          onPressed: () => _open(const ShopCartScreen()),
          icon: Badge.count(
            count: _cartCount ?? 0,
            isLabelVisible: (_cartCount ?? 0) > 0,
            child: const Icon(Icons.shopping_bag_outlined),
          ),
        ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: shopPadding,
          child: AppSearchField(
            controller: _search,
            hintText: 'Search products or categories',
            onChanged: _searchChanged,
            onSubmitted: _runSearch,
          ),
        ),
        Expanded(
          child: ShopLoad(
            future: _catalog,
            onRetry: _refresh,
            builder: (catalog) => RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                key: PageStorageKey(
                  _query.isEmpty ? 'shop-catalog' : 'shop-search',
                ),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  AppConstants.paddingMedium,
                  0,
                  AppConstants.paddingMedium,
                  AppConstants.paddingLarge,
                ),
                children: _query.isEmpty
                    ? _catalogSections(catalog)
                    : _searchSections(catalog),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  List<Widget> _catalogSections(ShopCatalog catalog) => [
    if (catalog.categories.isNotEmpty)
      _CategoryStrip(
        title: 'Shop by category',
        categories: catalog.categories,
        onSelected: _openCategory,
      ),
    if (catalog.purposes.isNotEmpty)
      _CategoryStrip(
        title: 'Shop by purpose',
        categories: catalog.purposes,
        onSelected: _openCategory,
      ),
    for (final collection in catalog.collections)
      _ProductStrip(
        title: collection.title,
        products: collection.products,
        onSelected: _openProduct,
        onAddedToCart: _refreshCartCount,
        onSeeAll: collection.category == null
            ? null
            : () => _openCategory(collection.category!),
      ),
    if (catalog.categories.isEmpty &&
        catalog.purposes.isEmpty &&
        catalog.collections.isEmpty)
      const ShopNotice(message: 'There are no products to show right now.'),
  ];

  List<Widget> _searchSections(ShopCatalog catalog) {
    final products = catalog.matchingProducts(_query);
    return [
      if (products.isNotEmpty)
        _ProductStrip(
          title: 'Matching products',
          products: products,
          onSelected: _openProduct,
          onAddedToCart: _refreshCartCount,
        ),
      if (_searching)
        const Center(child: CircularProgressIndicator())
      else if (_searchError case final error?)
        ShopNotice(
          message: error,
          actionLabel: 'Retry category search',
          onAction: () => _runSearch(_query),
        )
      else if (_matchingCategories.isNotEmpty)
        _CategoryStrip(
          title: 'Matching categories',
          categories: _matchingCategories,
          onSelected: _openCategory,
        )
      else if (products.isEmpty)
        const ShopNotice(
          message: 'No products or categories match your search.',
        ),
    ];
  }
}

class _CategoryStrip extends StatelessWidget {
  const _CategoryStrip({
    required this.title,
    required this.categories,
    required this.onSelected,
  });

  final String title;
  final List<ShopCategory> categories;
  final ValueChanged<ShopCategory> onSelected;

  static const _tileWidth = 94.0;
  static const _minTileHeight = 122.0;
  static const _imageSize = 56.0;
  static const _padding = EdgeInsets.all(AppConstants.paddingSmall);
  static const _labelLines = 2;
  static const _textHeightBehavior = TextHeightBehavior();

  double _tileHeight(BuildContext context, TextStyle labelStyle) {
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: _labelLines,
      ellipsis: '…',
      textHeightBehavior: _textHeightBehavior,
    );
    var labelHeight = 0.0;
    for (final category in categories) {
      painter.text = TextSpan(text: category.name, style: labelStyle);
      painter.layout(maxWidth: _tileWidth - _padding.horizontal);
      labelHeight = math.max(labelHeight, painter.height);
    }
    painter.dispose();
    return math.max(
      _minTileHeight,
      _padding.vertical +
          AppConstants.paddingSmall +
          _imageSize +
          AppConstants.gap +
          labelHeight.ceilToDouble(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final labelStyle =
        (textTheme.bodyMedium ?? const TextStyle(fontSize: AppConstants.text))
            .copyWith(
              inherit: false,
              fontWeight: MediaQuery.boldTextOf(context)
                  ? FontWeight.bold
                  : null,
            );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: AppConstants.gapMedium),
        SizedBox(
          height: _tileHeight(context, labelStyle),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: categories.length,
            separatorBuilder: (_, _) =>
                const SizedBox(width: AppConstants.gapMedium),
            itemBuilder: (context, index) {
              final category = categories[index];
              return SizedBox(
                width: _tileWidth,
                child: AppCard(
                  border: shopCardBorder,
                  padding: _padding,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(
                      AppConstants.cardRadius,
                    ),
                    onTap: () => onSelected(category),
                    child: Column(
                      children: [
                        const SizedBox(height: AppConstants.gapSmall),
                        SizedBox.square(
                          dimension: _imageSize,
                          child: ClipOval(child: ShopImage(category.image)),
                        ),
                        const SizedBox(height: AppConstants.gap),
                        Text(
                          category.name,
                          style: labelStyle,
                          maxLines: _labelLines,
                          textHeightBehavior: _textHeightBehavior,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: AppConstants.gapXLarge),
      ],
    );
  }
}

class _ProductStrip extends StatelessWidget {
  const _ProductStrip({
    required this.title,
    required this.products,
    required this.onSelected,
    required this.onAddedToCart,
    this.onSeeAll,
  });

  final String title;
  final List<ShopProduct> products;
  final ValueChanged<ShopProduct> onSelected;
  final VoidCallback onAddedToCart;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          if (onSeeAll != null)
            TextButton(onPressed: onSeeAll, child: const Text('See all')),
        ],
      ),
      const SizedBox(height: AppConstants.gapMedium),
      SizedBox(
        height:
            164 +
            MediaQuery.textScalerOf(context).scale(90) +
            ShopProductCard.cartActionExtent(context),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: products.length,
          separatorBuilder: (_, _) =>
              const SizedBox(width: AppConstants.gapMedium),
          itemBuilder: (context, index) => SizedBox(
            width:
                158 +
                (MediaQuery.textScalerOf(context).scale(28) - 28)
                    .clamp(0, 64)
                    .toDouble(),
            child: ShopProductCard(
              key: ValueKey(products[index].id),
              product: products[index],
              onAddedToCart: onAddedToCart,
              onPressed: () => onSelected(products[index]),
            ),
          ),
        ),
      ),
      const SizedBox(height: AppConstants.gapXLarge),
    ],
  );
}

class ShopCategoryScreen extends StatefulWidget {
  const ShopCategoryScreen({
    super.key,
    required this.category,
    this.onAddedToCart,
  });

  final ShopCategory category;
  final VoidCallback? onAddedToCart;

  @override
  State<ShopCategoryScreen> createState() => _ShopCategoryScreenState();
}

class _ShopCategoryScreenState extends State<ShopCategoryScreen> {
  final _search = TextEditingController();
  late final _repository = context.read<ShopRepository>();
  final _products = <String, ShopProduct>{};
  String _query = '';
  String? _error;
  int _page = 0;
  int _request = 0;
  bool _loading = true;
  bool _hasMore = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void dispose() {
    _search.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _searchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _submit(value));
  }

  void _submit(String value) {
    _debounce?.cancel();
    final query = value.trim();
    if (query == _query) return;
    _query = query;
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    final request = ++_request;
    final page = reset ? 1 : _page + 1;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _products.clear();
        _page = 0;
        _hasMore = false;
      }
    });
    try {
      final result = await _repository.products(
        widget.category.id,
        page: page,
        search: _query,
      );
      if (!mounted || request != _request) return;
      setState(() {
        for (final product in result.items) {
          _products[product.id] = product;
        }
        _page = page;
        _hasMore = result.hasMore;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = _products.values.toList();
    return Scaffold(
      appBar: AppAppBar(titleText: widget.category.name),
      body: Column(
        children: [
          Padding(
            padding: shopPadding,
            child: AppSearchField(
              controller: _search,
              hintText: 'Search this category',
              onChanged: _searchChanged,
              onSubmitted: _submit,
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _load(reset: true),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppConstants.paddingMedium,
                    ),
                    sliver: SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 225,
                        mainAxisExtent:
                            158 +
                            MediaQuery.textScalerOf(context).scale(104) +
                            ShopProductCard.cartActionExtent(context),
                        crossAxisSpacing: AppConstants.gapMedium,
                        mainAxisSpacing: AppConstants.gapMedium,
                      ),
                      itemCount: products.length,
                      itemBuilder: (context, index) {
                        final product = products[index];
                        return ShopProductCard(
                          key: ValueKey(product.id),
                          product: product,
                          onAddedToCart: widget.onAddedToCart,
                          onPressed: () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) =>
                                  ShopProductScreen(productId: product.id),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: shopPadding,
                      child: switch ((
                        _loading,
                        _error,
                        _hasMore,
                        products.isEmpty,
                      )) {
                        (true, _, _, _) => const Center(
                          child: CircularProgressIndicator(),
                        ),
                        (_, final error?, _, _) => ShopNotice(
                          message: error,
                          actionLabel: 'Try again',
                          onAction: () => _load(),
                        ),
                        (_, _, true, _) => Center(
                          child: AppButton(
                            text: 'Load more',
                            onPressed: () => _load(),
                          ),
                        ),
                        (_, _, _, true) => const ShopNotice(
                          message: 'No products found in this category.',
                        ),
                        _ => const SizedBox.shrink(),
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
