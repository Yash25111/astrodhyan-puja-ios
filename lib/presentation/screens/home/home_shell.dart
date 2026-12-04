import 'package:flutter/material.dart';
import '../../../app_colors.dart';
import '../../../features/shop/presentation/shop_screen.dart';
import '../../../widgets/app_appbar.dart';
import '../history/history_screen.dart';
import '../profile/profile_screen.dart';
import '../puja/home_puja_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int i = 0;
  bool _shopOpened = false;
  static const titles = ['Home', 'Shop', 'My Bookings', 'Profile'];
  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: i == 0 || i == 1
        ? null
        : AppAppBar(titleText: titles[i], automaticallyImplyLeading: false),
    body: IndexedStack(
      index: i,
      children: [
        const HomePujaScreen(),
        if (_shopOpened) const ShopScreen() else const SizedBox.shrink(),
        const HistoryScreen(),
        const ProfileScreen(),
      ],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: i,
      onDestinationSelected: (index) {
        FocusManager.instance.primaryFocus?.unfocus();
        setState(() {
          i = index;
          if (index == 1) _shopOpened = true;
        });
      },
      indicatorColor: AppColors.paleOrange,
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home),
          label: 'Home',
        ),
        NavigationDestination(
          icon: Icon(Icons.storefront_outlined),
          selectedIcon: Icon(Icons.storefront),
          label: 'Shop',
        ),
        NavigationDestination(
          icon: Icon(Icons.history_outlined),
          selectedIcon: Icon(Icons.history),
          label: 'History',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person),
          label: 'Profile',
        ),
      ],
    ),
  );
}
