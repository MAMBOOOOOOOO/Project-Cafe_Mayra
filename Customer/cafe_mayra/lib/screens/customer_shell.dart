import 'dart:async';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../state/cart_controller.dart';
import '../theme/customer_theme.dart';
import '../widgets/lazy_tab_gate.dart';
import 'auth_screen.dart';
import 'home_tab.dart';
import 'menu_tab.dart';
import 'orders_tab.dart';
import 'profile_tab.dart';

class CustomerShell extends StatefulWidget {
  const CustomerShell({
    super.key,
    required this.user,
    required this.authService,
    this.cart,
    this.menuRepo,
    this.inventoryRepo,
    this.orderRepo,
    this.settingsRepo,
  });

  final AppUser? user;
  final AuthService authService;
  final CartController? cart;
  final MenuRepository? menuRepo;
  final InventoryRepository? inventoryRepo;
  final OrderRepository? orderRepo;
  final SettingsRepository? settingsRepo;

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  int _tabIndex = 0;
  String _selectedMenuCategory = 'Semua';
  String? _selectedBranchId;
  final Set<int> _loadedTabs = <int>{0};
  late final CartController _cart;
  late final bool _ownsCart;
  late final MenuRepository _menuRepo;
  late final OrderRepository _orderRepo;
  late final SettingsRepository _settingsRepo;
  final List<StreamSubscription<dynamic>> _publicSubs = [];
  StreamSubscription<List<OrderModel>>? _ordersSub;

  CafeSettings _settings = const CafeSettings();
  List<MenuItemModel> _menus = const [];
  List<InventoryItem> _inventory = const [];
  bool _menusLoading = true;
  final ValueNotifier<List<OrderModel>> _ordersNotifier =
      ValueNotifier<List<OrderModel>>(const []);
  final ValueNotifier<bool> _ordersLoadingNotifier = ValueNotifier<bool>(false);
  int _activeOrderCount = 0;

  @override
  void initState() {
    super.initState();
    _ownsCart = widget.cart == null;
    _cart = widget.cart ?? CartController();
    _menuRepo = widget.menuRepo ?? MenuRepository();
    _orderRepo = widget.orderRepo ?? OrderRepository();
    _settingsRepo = widget.settingsRepo ?? SettingsRepository();

    _publicSubs.add(
      _settingsRepo.watchSettings().listen((s) {
        if (mounted) setState(() => _settings = s);
      }),
    );
    _publicSubs.add(
      _menuRepo.watchMenus().listen((list) {
        if (!mounted) return;
        setState(() {
          _menus = list;
          _menusLoading = false;
        });
      }),
    );
    try {
      final invRepo = widget.inventoryRepo ??
          (widget.menuRepo == null ? InventoryRepository() : null);
      if (invRepo != null) {
        _publicSubs.add(
          invRepo.watchInventory().listen(
            (items) {
              if (mounted) setState(() => _inventory = items);
            },
            onError: (_) {},
          ),
        );
      }
    } catch (_) {}
    _syncOrdersSubscription();
  }

  @override
  void didUpdateWidget(covariant CustomerShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user?.uid != widget.user?.uid) {
      _syncOrdersSubscription();
    }
  }

  void _syncOrdersSubscription() {
    _ordersSub?.cancel();
    _ordersSub = null;
    final currentUser = widget.user;
    if (currentUser == null) {
      _ordersNotifier.value = const [];
      _ordersLoadingNotifier.value = false;
      if (mounted && _activeOrderCount != 0) {
        setState(() => _activeOrderCount = 0);
      } else {
        _activeOrderCount = 0;
      }
      return;
    }

    _ordersLoadingNotifier.value = true;
    _ordersSub = _orderRepo
        .watchCustomerOrders(currentUser.uid, limit: 40)
        .listen((orders) {
      if (!mounted) return;
      final active = orders
          .where((o) =>
              o.statusBayar != PaymentStatus.voided &&
              o.statusPesanan != OrderStatus.selesai)
          .length;
      _ordersNotifier.value = orders;
      _ordersLoadingNotifier.value = false;
      if (_activeOrderCount != active) {
        setState(() {
          _activeOrderCount = active;
        });
      }
    });
  }

  @override
  void dispose() {
    for (final s in _publicSubs) {
      s.cancel();
    }
    _ordersSub?.cancel();
    _ordersNotifier.dispose();
    _ordersLoadingNotifier.dispose();
    if (_ownsCart) {
      _cart.dispose();
    }
    super.dispose();
  }

  void _openLoginScreen() {
    Navigator.of(context).push<AppUser?>(
      MaterialPageRoute(
        builder: (_) => CustomerAuthScreen(
          authService: widget.authService,
          popOnSuccess: true,
        ),
      ),
    );
  }

  void _openOrdersScreen() {
    if (widget.user == null) {
      _openLoginScreen();
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Pesanan Saya')),
          body: LazyTabGate(
            label: 'Pesanan',
            builder: (_) => AnimatedBuilder(
              animation: Listenable.merge([
                _ordersNotifier,
                _ordersLoadingNotifier,
              ]),
              builder: (_, _) => OrdersTab(
                orders: _ordersNotifier.value,
                settings: _settings,
                isLoading: _ordersLoadingNotifier.value,
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _selectCategoryFromHome(String category) {
    setState(() {
      _selectedMenuCategory = category;
      _tabIndex = 1;
    });
  }

  void _selectTab(int idx) {
    if (_tabIndex == idx) return;
    setState(() => _tabIndex = idx);
  }

  void _handleSelectBranch(String id) {
    final prevId = _selectedBranchId ?? _settings.primaryBranchId;
    if (prevId == id) return;
    final hadCartItems = !_cart.isEmpty;
    if (hadCartItems) {
      _cart.clear();
    }
    setState(() => _selectedBranchId = id);
    if (hadCartItems && mounted) {
      final branch = _settings.resolveBranchById(id);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Keranjang dikosongkan karena beralih ke ${branch.nama}.',
          ),
        ),
      );
    }
  }

  Widget _buildActiveTab(List<OrderModel> orders) {
    switch (_tabIndex) {
      case 1:
        final tab = MenuTab(
          user: widget.user,
          cart: _cart,
          menus: _menus,
          inventory: _inventory,
          isLoading: _menusLoading,
          orderRepo: _orderRepo,
          settings: _settings,
          authService: widget.authService,
          selectedCategory: _selectedMenuCategory,
          onCategoryChanged: (cat) => _selectedMenuCategory = cat,
          selectedBranchId: _selectedBranchId,
          onSelectBranch: _handleSelectBranch,
          activeOrderCount: _activeOrderCount,
          onOpenOrders: _openOrdersScreen,
          onOrderPlaced: _openOrdersScreen,
        );
        if (_loadedTabs.contains(1)) return tab;
        return LazyTabGate(
          label: 'Menu',
          builder: (_) {
            _loadedTabs.add(1);
            return tab;
          },
        );
      case 2:
        final tab = ProfileTab(
          user: widget.user,
          settings: _settings,
          authService: widget.authService,
          activeOrderCount: _activeOrderCount,
          totalOrderCount: orders.length,
          onOpenOrders: _openOrdersScreen,
          onOpenLogin: _openLoginScreen,
        );
        if (_loadedTabs.contains(2)) return tab;
        return LazyTabGate(
          label: 'Profil',
          builder: (_) {
            _loadedTabs.add(2);
            return tab;
          },
        );
      case 0:
      default:
        return HomeTab(
          user: widget.user,
          cart: _cart,
          menus: _menus,
          inventory: _inventory,
          isLoading: _menusLoading,
          orderRepo: _orderRepo,
          settings: _settings,
          orders: orders,
          activeOrderCount: _activeOrderCount,
          authService: widget.authService,
          selectedBranchId: _selectedBranchId,
          onSelectBranch: _handleSelectBranch,
          onSelectCategory: _selectCategoryFromHome,
          onOpenMenuTab: () => _selectTab(1),
          onOpenOrders: _openOrdersScreen,
          onOpenLogin: _openLoginScreen,
          onOrderPlaced: _openOrdersScreen,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final orders = _ordersNotifier.value;

    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= 720;
        final extendedRail = constraints.maxWidth >= 1100;
        final themedPage = ColoredBox(
          color: CustomerColors.cream,
          child: _buildActiveTab(orders),
        );
        if (useRail) {
          return Scaffold(
            body: SafeArea(
              child: Row(
                children: [
                  NavigationRail(
                    selectedIndex: _tabIndex,
                    extended: extendedRail,
                    backgroundColor: CustomerColors.surface,
                    indicatorColor: CustomerColors.activePill,
                    selectedIconTheme: const IconThemeData(
                      color: CustomerColors.caramel,
                    ),
                    selectedLabelTextStyle: const TextStyle(
                      color: CustomerColors.espresso,
                      fontWeight: FontWeight.w700,
                    ),
                    unselectedIconTheme: const IconThemeData(
                      color: CustomerColors.mutedText,
                    ),
                    unselectedLabelTextStyle: const TextStyle(
                      color: CustomerColors.mutedText,
                      fontWeight: FontWeight.w600,
                    ),
                    onDestinationSelected: _selectTab,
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
                        icon: Icon(Icons.home_outlined),
                        selectedIcon: Icon(Icons.home_rounded),
                        label: Text('Beranda'),
                      ),
                      const NavigationRailDestination(
                        icon: Icon(Icons.restaurant_menu_outlined),
                        selectedIcon: Icon(Icons.restaurant_menu_rounded),
                        label: Text('Menu'),
                      ),
                      NavigationRailDestination(
                        icon: Badge(
                          isLabelVisible: _activeOrderCount > 0,
                          label: Text('$_activeOrderCount'),
                          child: const Icon(Icons.person_outline_rounded),
                        ),
                        selectedIcon: Badge(
                          isLabelVisible: _activeOrderCount > 0,
                          label: Text('$_activeOrderCount'),
                          child: const Icon(Icons.person_rounded),
                        ),
                        label: const Text('Profil'),
                      ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: themedPage),
                ],
              ),
            ),
          );
        }

        return Scaffold(
          body: SafeArea(child: themedPage),
          bottomNavigationBar: Container(
            decoration: const BoxDecoration(
              color: CustomerColors.surface,
              border: Border(top: BorderSide(color: CustomerColors.border)),
            ),
            child: NavigationBar(
              selectedIndex: _tabIndex,
              backgroundColor: CustomerColors.surface,
              indicatorColor: CustomerColors.activePill,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              onDestinationSelected: _selectTab,
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.home_outlined, color: CustomerColors.mutedText),
                  selectedIcon:
                      Icon(Icons.home_rounded, color: CustomerColors.caramel),
                  label: 'Beranda',
                ),
                const NavigationDestination(
                  icon: Icon(
                    Icons.restaurant_menu_outlined,
                    color: CustomerColors.mutedText,
                  ),
                  selectedIcon: Icon(
                    Icons.restaurant_menu_rounded,
                    color: CustomerColors.caramel,
                  ),
                  label: 'Menu',
                ),
                NavigationDestination(
                  icon: Badge(
                    isLabelVisible: _activeOrderCount > 0,
                    label: Text('$_activeOrderCount'),
                    child: const Icon(
                      Icons.person_outline_rounded,
                      color: CustomerColors.mutedText,
                    ),
                  ),
                  selectedIcon: Badge(
                    isLabelVisible: _activeOrderCount > 0,
                    label: Text('$_activeOrderCount'),
                    child: const Icon(
                      Icons.person_rounded,
                      color: CustomerColors.caramel,
                    ),
                  ),
                  label: 'Profil',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
