import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/shop_repository.dart';
import 'shop_cart_screen.dart';

class ShopCartAction extends StatefulWidget {
  const ShopCartAction({super.key, this.enabled = true});

  final bool enabled;

  @override
  State<ShopCartAction> createState() => _ShopCartActionState();
}

class _ShopCartActionState extends State<ShopCartAction> {
  Future<int>? _count;
  bool _wasCurrent = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isCurrent = ModalRoute.isCurrentOf(context) ?? true;
    if (isCurrent && !_wasCurrent) {
      _count = context.read<ShopRepository>().cartCount();
    }
    _wasCurrent = isCurrent;
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Cart',
    onPressed: widget.enabled ? () => ShopCartScreen.open(context) : null,
    icon: FutureBuilder<int>(
      future: _count,
      builder: (context, snapshot) {
        final count = snapshot.data ?? 0;
        return Badge.count(
          count: count,
          isLabelVisible: count > 0,
          child: const Icon(Icons.shopping_bag_outlined),
        );
      },
    ),
  );
}
