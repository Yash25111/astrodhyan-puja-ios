import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../constants.dart';
import '../../../utils/formatters.dart';
import '../../../widgets/app_appbar.dart';
import '../../../widgets/app_button.dart';
import '../data/shop_repository.dart';
import 'shop_cart_action.dart';
import 'shop_order_details_screen.dart';
import 'shop_order_item_card.dart';
import 'shop_widgets.dart';

class ShopOrdersScreen extends StatefulWidget {
  const ShopOrdersScreen({super.key});

  @override
  State<ShopOrdersScreen> createState() => _ShopOrdersScreenState();
}

class _ShopOrdersScreenState extends State<ShopOrdersScreen> {
  late final _repository = context.read<ShopRepository>();
  final _orders = <ShopOrder>[];
  bool _loading = true;
  bool _hasMore = false;
  int _page = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool refresh = false}) async {
    final page = refresh ? 1 : _page + 1;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _repository.orders(page);
      if (!mounted) return;
      setState(() {
        if (refresh) _orders.clear();
        _orders.addAll(result.items);
        _page = page;
        _hasMore = result.hasMore;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const AppAppBar(
      titleText: 'Shop orders',
      actions: [ShopCartAction()],
    ),
    body: RefreshIndicator(
      onRefresh: () async {
        if (!_loading) await _load(refresh: true);
      },
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: shopPadding,
        itemCount: _orders.length + 1,
        itemBuilder: (context, index) {
          if (index == _orders.length) {
            return switch ((_loading, _error, _hasMore, _orders.isEmpty)) {
              (true, _, _, _) => const Center(
                child: CircularProgressIndicator(),
              ),
              (_, final error?, _, _) => ShopNotice(
                message: error,
                actionLabel: 'Try again',
                onAction: () => _load(refresh: !_hasMore),
              ),
              (_, _, true, _) => Center(
                child: AppButton(text: 'Load more', onPressed: _load),
              ),
              (_, _, _, true) => const ShopNotice(
                message: 'You have no shop orders yet.',
              ),
              _ => const SizedBox.shrink(),
            };
          }
          final order = _orders[index];
          final item = order.product;
          return Padding(
            padding: const EdgeInsets.only(bottom: AppConstants.gapMedium),
            child: ShopOrderItemCard(
              product: item,
              subtitle: order.date.isEmpty ? '' : Formatters.date(order.date),
              status: item.status.isEmpty ? order.status : item.status,
              onPressed: order.detailId.isEmpty || item.productId.isEmpty
                  ? null
                  : () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => ShopOrderDetailsScreen(
                          recordId: order.detailId,
                          productId: item.productId,
                        ),
                      ),
                    ),
            ),
          );
        },
      ),
    ),
  );
}
