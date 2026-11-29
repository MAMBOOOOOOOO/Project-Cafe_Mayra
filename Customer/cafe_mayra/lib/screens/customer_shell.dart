import 'dart:async';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../state/cart_controller.dart';
import '../theme/customer_theme.dart';
import 'menu_tab.dart';
import 'orders_tab.dart';
import 'profile_tab.dart';

class CustomerShell extends StatefulWidget {
  const CustomerShell({
    super.key,
    required this.user,
    required this.authService,
  });

  final AppUser user;
  final AuthService authService;

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  int _tabIndex = 0;
  final _cart = CartController();
  final _menuRepo = MenuRepository();
  final _promoRepo = PromoRepository();
  final _orderRepo = OrderRepository();
  final _settingsRepo = SettingsRepository();
  final List<StreamSubscription<dynamic>> _subs = [];

  CafeSettings _settings = const CafeSettings();
  List<MenuItemModel> _menus = const [];
  bool _menusLoading = true;
  List<PromoModel> _activePromos = const [];
  List<OrderModel> _orders = const [];
  bool _ordersLoading = true;
  int _activeOrderCount = 0;

  @override
  void initState() {
    super.initState();
    _subs.add(
      _settingsRepo.watchSettings().listen((s) {
        if (mounted) setState(() => _settings = s);
      }),
    );
    _subs.add(
      _menuRepo.watchMenus().listen((list) {
        if (!mounted) return;
        setState(() {
          _menus = list;
          _menusLoading = false;
        });
      }),
    );
    _subs.add(
      _promoRepo.watchActivePromos().listen((list) {
        if (mounted) setState(() => _activePromos = list);
      }),
    );
    _subs.add(
      _orderRepo.watchCustomerOrders(widget.user.uid).listen((orders) {
        if (!mounted) return;
        final active = orders
            .where((o) =>
                o.statusBayar != PaymentStatus.voided &&
                o.statusPesanan != OrderStatus.selesai)
            .length;
        setState(() {
          _orders = orders;
          _ordersLoading = false;
          _activeOrderCount = active;
        });
      }),
    );
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _cart.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      MenuTab(
        user: widget.user,
        cart: _cart,
        menus: _menus,
        isLoading: _menusLoading,
        orderRepo: _orderRepo,
        promos: _activePromos,
        settings: _settings,
        onOrderPlaced: () => setState(() => _tabIndex = 1),
      ),
      OrdersTab(
        orders: _orders,
        settings: _settings,
        isLoading: _ordersLoading,
      ),
      ProfileTab(
        user: widget.user,
        settings: _settings,
        authService: widget.authService,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= 720;
        final extendedRail = constraints.maxWidth >= 1100;
        if (useRail) {
          return Scaffold(
            body: SafeArea(
              child: Row(
                children: [
                  NavigationRail(
                    selectedIndex: _tabIndex,
                    extended: extendedRail,
                    backgroundColor: CustomerColors.surface,
                    indicatorColor: CustomerColors.softLatte,
                    onDestinationSelected: (idx) =>
                        setState(() => _tabIndex = idx),
                    leading: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: CircleAvatar(
                        backgroundColor: CustomerColors.espresso,
                        child: Icon(
                          Icons.local_cafe,
                          color: Colors.white,
                          size: extendedRail ? 20 : 18,
                        ),
                      ),
                    ),
                    destinations: [
                      const NavigationRailDestination(
                        icon: Icon(Icons.restaurant_menu_outlined),
                        selectedIcon: Icon(Icons.restaurant_menu_rounded),
                        label: Text('Menu'),
                      ),
                      NavigationRailDestination(
                        icon: Badge(
                          isLabelVisible: _activeOrderCount > 0,
                          label: Text('$_activeOrderCount'),
                          child: const Icon(Icons.receipt_long_outlined),
                        ),
                        selectedIcon: Badge(
                          isLabelVisible: _activeOrderCount > 0,
                          label: Text('$_activeOrderCount'),
                          child: const Icon(Icons.receipt_long_rounded),
                        ),
                        label: const Text('Pesanan'),
                      ),
                      const NavigationRailDestination(
                        icon: Icon(Icons.person_outline_rounded),
                        selectedIcon: Icon(Icons.person_rounded),
                        label: Text('Profil'),
                      ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: pages[_tabIndex]),
                ],
              ),
            ),
          );
        }

        return Scaffold(
          body: SafeArea(child: pages[_tabIndex]),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tabIndex,
            backgroundColor: CustomerColors.surface,
            indicatorColor: CustomerColors.softLatte,
            onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.restaurant_menu_outlined),
                selectedIcon: Icon(Icons.restaurant_menu_rounded),
                label: 'Menu',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: _activeOrderCount > 0,
                  label: Text('$_activeOrderCount'),
                  child: const Icon(Icons.receipt_long_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: _activeOrderCount > 0,
                  label: Text('$_activeOrderCount'),
                  child: const Icon(Icons.receipt_long_rounded),
                ),
                label: 'Pesanan',
              ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Profil',
              ),
            ],
          ),
        );
      },
    );
  }
}
