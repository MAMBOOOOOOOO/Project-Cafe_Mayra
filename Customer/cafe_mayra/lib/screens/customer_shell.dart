import 'dart:async';
import 'dart:math' as math;
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../state/cart_controller.dart';
import '../theme/customer_theme.dart';
import '../widgets/branch_picker_bar.dart';
import '../widgets/desktop_customer_chrome.dart';
import '../widgets/lazy_tab_gate.dart';
import '../widgets/menu_catalog_widgets.dart';
import 'auth_screen.dart';
import 'home_tab.dart';
import 'menu_tab.dart';
import 'orders_tab.dart';
import 'payment_success_page.dart';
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
  final GlobalKey<ScaffoldState> _desktopScaffoldKey =
      GlobalKey<ScaffoldState>();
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
  bool _ordersStreamInitialized = false;
  final Map<String, PaymentStatus> _knownPaymentStatusByKey = {};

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
    _ordersStreamInitialized = false;
    _knownPaymentStatusByKey.clear();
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
      OrderModel? newlyPaidOrder;
      for (final o in orders) {
        final key = o.orderId.trim().isNotEmpty
            ? o.orderId.trim()
            : o.orderNumber.trim();
        if (key.isEmpty) continue;
        final prev = _knownPaymentStatusByKey[key];
        if (_ordersStreamInitialized &&
            prev == PaymentStatus.belumBayar &&
            o.statusBayar == PaymentStatus.lunas &&
            !PaymentSuccessPage.wasOrderShown(o)) {
          newlyPaidOrder ??= o;
        }
        _knownPaymentStatusByKey[key] = o.statusBayar;
      }
      _ordersStreamInitialized = true;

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
      if (newlyPaidOrder != null) {
        final paidOrder = newlyPaidOrder;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          PaymentSuccessPage.show(
            context,
            order: paidOrder,
            settings: _settings,
            onViewOrders: _openOrdersScreen,
          );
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
    _selectTab(2);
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

  Widget _buildActiveTab(
    List<OrderModel> orders, {
    bool hideMobileTopChrome = false,
    bool hideFloatingCart = false,
  }) {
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
          hideMobileTopChrome: hideMobileTopChrome,
          hideFloatingCart: hideFloatingCart,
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
        final tab = widget.user == null
            ? _buildGuestHistoryView()
            : AnimatedBuilder(
                animation: Listenable.merge([
                  _ordersNotifier,
                  _ordersLoadingNotifier,
                ]),
                builder: (_, _) => OrdersTab(
                  orders: _ordersNotifier.value,
                  settings: _settings,
                  isLoading: _ordersLoadingNotifier.value,
                ),
              );
        if (_loadedTabs.contains(2)) return tab;
        return LazyTabGate(
          label: 'Riwayat',
          builder: (_) {
            _loadedTabs.add(2);
            return tab;
          },
        );
      case 3:
        final tab = ProfileTab(
          user: widget.user,
          settings: _settings,
          authService: widget.authService,
          activeOrderCount: _activeOrderCount,
          totalOrderCount: orders.length,
          onOpenOrders: _openOrdersScreen,
          onOpenLogin: _openLoginScreen,
        );
        if (_loadedTabs.contains(3)) return tab;
        return LazyTabGate(
          label: 'Profil',
          builder: (_) {
            _loadedTabs.add(3);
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
          hideMobileTopChrome: hideMobileTopChrome,
          hideFloatingCart: hideFloatingCart,
        );
    }
  }

  void _openDesktopCheckout(
    CafeBranch activeBranch,
    List<MenuItemModel> branchMenus,
    List<InventoryItem> branchInventory,
  ) {
    openCustomerCheckoutFlow(
      context: context,
      user: widget.user,
      authService: widget.authService,
      cart: _cart,
      orderRepo: _orderRepo,
      settings: _settings,
      catalog: branchMenus,
      inventory: branchInventory,
      selectedBranchId: activeBranch.branchId,
      onOrderPlaced: _openOrdersScreen,
    );
  }

  Future<void> _openDesktopBranchPicker() {
    return showBranchPickerSheet(
      context: context,
      settings: _settings,
      selectedBranchId: _selectedBranchId,
      onSelectBranch: _handleSelectBranch,
      primaryActionLabel: _tabIndex == 1 ? 'Selesai' : 'Lihat Semua Menu',
      onPrimaryAction: _tabIndex == 1 ? null : () => _selectTab(1),
    );
  }

  Widget _buildGuestHistoryView() {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 44),
          children: [
            const Text(
              'Riwayat Pesanan',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: CustomerColors.espresso,
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: const BoxDecoration(
                            color: CustomerColors.softLatte,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.history_rounded,
                            size: 24,
                            color: CustomerColors.espresso,
                          ),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Riwayat Pesanan Belum Tersedia',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: CustomerColors.espresso,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Masuk untuk memantau status pesanan real-time dan melihat riwayat struk digital.',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: CustomerColors.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _openLoginScreen,
                      icon: const Icon(Icons.login_rounded),
                      label: const Text('Masuk / Daftar Akun'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final orders = _ordersNotifier.value;
    final activeBranch = resolveActiveCafeBranch(_settings, _selectedBranchId);
    final branchInventory = _inventory
        .where(
          (item) => item.belongsToBranch(
            activeBranch.branchId,
            defaultBranchId: _settings.primaryBranchId,
          ),
        )
        .toList();
    final branchMenus = _menus
        .where((m) => m.isAvailableInBranch(activeBranch.branchId))
        .toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 960;
        final isTabletRail =
            constraints.maxWidth >= 720 && constraints.maxWidth < 960;

        if (isDesktop) {
          final desktopPage = ColoredBox(
            color: CustomerColors.cream,
            child: _buildActiveTab(
              orders,
              hideMobileTopChrome: true,
              hideFloatingCart: true,
            ),
          );

          return Scaffold(
            key: _desktopScaffoldKey,
            backgroundColor: CustomerColors.cream,
            endDrawer: Drawer(
              width: 380,
              backgroundColor: CustomerColors.surface,
              child: SafeArea(
                child: DesktopCartSidebar(
                  cart: _cart,
                  branch: activeBranch,
                  settings: _settings,
                  menus: branchMenus,
                  inventory: branchInventory,
                  user: widget.user,
                  width: 380,
                  onCloseDrawer: () =>
                      _desktopScaffoldKey.currentState?.closeEndDrawer(),
                  onCheckout: () {
                    _desktopScaffoldKey.currentState?.closeEndDrawer();
                    _openDesktopCheckout(
                      activeBranch,
                      branchMenus,
                      branchInventory,
                    );
                  },
                ),
              ),
            ),
            body: SafeArea(
              child: Column(
                children: [
                  CustomerDesktopTopBar(
                    selectedIndex: _tabIndex,
                    branch: activeBranch,
                    settings: _settings,
                    user: widget.user,
                    cart: _cart,
                    activeOrderCount: _activeOrderCount,
                    showCartDrawerButton: true,
                    onSelectTab: _selectTab,
                    onTapBranch: _openDesktopBranchPicker,
                    onTapLogin: _openLoginScreen,
                    onTapCartButton: () =>
                        _desktopScaffoldKey.currentState?.openEndDrawer(),
                  ),
                  Expanded(child: desktopPage),
                ],
              ),
            ),
          );
        }

        final themedPage = ColoredBox(
          color: CustomerColors.cream,
          child: _buildActiveTab(orders),
        );
        if (isTabletRail) {
          return Scaffold(
            body: SafeArea(
              child: Row(
                children: [
                  NavigationRail(
                    selectedIndex: _tabIndex,
                    extended: false,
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
                    leading: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: CafeMayraLogo.customer(size: 36),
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
                          child: const Icon(Icons.history_rounded),
                        ),
                        selectedIcon: Badge(
                          isLabelVisible: _activeOrderCount > 0,
                          label: Text('$_activeOrderCount'),
                          child: const Icon(Icons.history_rounded),
                        ),
                        label: const Text('Riwayat'),
                      ),
                      const NavigationRailDestination(
                        icon: Icon(Icons.person_outline_rounded),
                        selectedIcon: Icon(Icons.person_rounded),
                        label: Text('Profil'),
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
          bottomNavigationBar: _RaisedCircleBottomNavBar(
            selectedIndex: _tabIndex,
            activeOrderCount: _activeOrderCount,
            onDestinationSelected: _selectTab,
          ),
        );
      },
    );
  }
}

class _RaisedNavItem {
  const _RaisedNavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.badgeCount = 0,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final int badgeCount;
}

/// Custom bottom navigation bar featuring a concentric raised circular dome &
/// circle indicator with vertical down-and-up transitions per tab.
class _RaisedCircleBottomNavBar extends StatefulWidget {
  const _RaisedCircleBottomNavBar({
    required this.selectedIndex,
    required this.activeOrderCount,
    required this.onDestinationSelected,
  });

  final int selectedIndex;
  final int activeOrderCount;
  final ValueChanged<int> onDestinationSelected;

  static const double _barHeight = 64.0;
  static const double _bumpHeight = 14.0;
  static const double _domeRadius = 28.0;
  static const double _circleSize = 46.0;
  static const double _activeCenterY = 29.0; // 14 + (28 - 13) == concentric with dome
  static const double _inactiveCenterY = 34.0;

  @override
  State<_RaisedCircleBottomNavBar> createState() =>
      _RaisedCircleBottomNavBarState();
}

class _RaisedCircleBottomNavBarState extends State<_RaisedCircleBottomNavBar>
    with TickerProviderStateMixin {
  static const int _tabCount = 4;
  late final List<AnimationController> _controllers;
  late final List<Animation<double>> _animations;

  @override
  void initState() {
    super.initState();
    _controllers = List<AnimationController>.generate(
      _tabCount,
      (i) => AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 240),
        reverseDuration: const Duration(milliseconds: 190),
        value: i == widget.selectedIndex ? 1.0 : 0.0,
      ),
    );
    _animations = _controllers
        .map(
          (c) => CurvedAnimation(
            parent: c,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          ),
        )
        .toList();
  }

  @override
  void didUpdateWidget(covariant _RaisedCircleBottomNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      for (int i = 0; i < _tabCount; i++) {
        if (i == widget.selectedIndex) {
          _controllers[i].forward();
        } else {
          _controllers[i].reverse();
        }
      }
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = <_RaisedNavItem>[
      const _RaisedNavItem(
        label: 'Beranda',
        icon: Icons.home_outlined,
        selectedIcon: Icons.home_rounded,
      ),
      const _RaisedNavItem(
        label: 'Menu',
        icon: Icons.restaurant_menu_outlined,
        selectedIcon: Icons.restaurant_menu_rounded,
      ),
      _RaisedNavItem(
        label: 'Riwayat',
        icon: Icons.history_rounded,
        selectedIcon: Icons.history_rounded,
        badgeCount: widget.activeOrderCount,
      ),
      const _RaisedNavItem(
        label: 'Profil',
        icon: Icons.person_outline_rounded,
        selectedIcon: Icons.person_rounded,
      ),
    ];

    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return AnimatedBuilder(
      animation: Listenable.merge(_controllers),
      builder: (context, _) {
        final bumpValues = [
          for (final a in _animations) a.value.clamp(0.0, 1.0),
        ];
        return SizedBox(
          height: _RaisedCircleBottomNavBar._barHeight + bottomInset,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Positioned -bumpHeight above the 64px bar so the dome protrudes
              // seamlessly over the content with zero empty color gap above the bar.
              Positioned(
                left: 0,
                right: 0,
                top: -_RaisedCircleBottomNavBar._bumpHeight,
                bottom: 0,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _BottomBarDomePainter(
                          bumpValues: bumpValues,
                          bumpHeight: _RaisedCircleBottomNavBar._bumpHeight,
                          domeRadius: _RaisedCircleBottomNavBar._domeRadius,
                          backgroundColor: CustomerColors.surface,
                          borderColor: CustomerColors.border,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      bottom: bottomInset,
                      child: Row(
                        children: [
                          for (int i = 0; i < items.length; i++)
                            Expanded(
                              child: _RaisedCircleNavTab(
                                item: items[i],
                                selected: i == widget.selectedIndex,
                                progress: bumpValues[i],
                                circleSize:
                                    _RaisedCircleBottomNavBar._circleSize,
                                activeCenterY:
                                    _RaisedCircleBottomNavBar._activeCenterY,
                                inactiveCenterY:
                                    _RaisedCircleBottomNavBar._inactiveCenterY,
                                onTap: () => widget.onDestinationSelected(i),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RaisedCircleNavTab extends StatelessWidget {
  const _RaisedCircleNavTab({
    required this.item,
    required this.selected,
    required this.progress,
    required this.circleSize,
    required this.activeCenterY,
    required this.inactiveCenterY,
    required this.onTap,
  });

  final _RaisedNavItem item;
  final bool selected;
  final double progress;
  final double circleSize;
  final double activeCenterY;
  final double inactiveCenterY;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final iconColor = Color.lerp(
      CustomerColors.mutedText,
      CustomerColors.caramel,
      progress,
    )!;
    final iconWidget = Icon(
      selected ? item.selectedIcon : item.icon,
      size: 23 + (1.5 * progress),
      color: iconColor,
    );
    final badgedIcon = item.badgeCount > 0
        ? Badge(
            isLabelVisible: true,
            offset: const Offset(5, -5),
            padding: const EdgeInsets.symmetric(horizontal: 5),
            label: Text(
              '${item.badgeCount}',
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: iconWidget,
          )
        : iconWidget;

    final centerY =
        inactiveCenterY + (activeCenterY - inactiveCenterY) * progress;
    final circleTop = centerY - (circleSize / 2);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: circleTop,
            left: 0,
            right: 0,
            child: Center(
              child: Transform.scale(
                scale: 0.84 + (0.16 * progress),
                child: Container(
                  width: circleSize,
                  height: circleSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: CustomerColors.activePill
                        .withValues(alpha: progress.clamp(0.0, 1.0)),
                  ),
                  child: Center(child: badgedIcon),
                ),
              ),
            ),
          ),
          Positioned(
            left: 2,
            right: 2,
            bottom: 7,
            child: Text(
              item.label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: iconColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomBarDomePainter extends CustomPainter {
  const _BottomBarDomePainter({
    required this.bumpValues,
    required this.bumpHeight,
    required this.domeRadius,
    required this.backgroundColor,
    required this.borderColor,
  });

  final List<double> bumpValues;
  final double bumpHeight;
  final double domeRadius;
  final Color backgroundColor;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final itemCount = bumpValues.length;
    if (size.isEmpty || itemCount <= 0) return;

    final tabWidth = size.width / itemCount;
    final baseY = bumpHeight;
    final maxPeakRise = math.max(1.0, bumpHeight - 1.0);

    final topPath = Path()..moveTo(0, baseY);

    for (int i = 0; i < itemCount; i++) {
      final t = bumpValues[i].clamp(0.0, 1.0);
      if (t <= 0.005) continue;

      final currentBump = maxPeakRise * t;
      final centerX = (i + 0.5) * tabWidth;
      final circleCenterY = baseY + (domeRadius - currentBump);
      final dy = circleCenterY - baseY;
      final halfSpan =
          math.sqrt(math.max(0.0, domeRadius * domeRadius - dy * dy));
      final sinVal = (dy / domeRadius).clamp(-1.0, 1.0);
      final startAngle = math.pi + math.asin(sinVal);
      final sweepAngle = math.pi - 2 * math.asin(sinVal);

      final leftJoinX = (centerX - halfSpan).clamp(0.0, size.width);
      topPath
        ..lineTo(leftJoinX, baseY)
        ..arcTo(
          Rect.fromCircle(
            center: Offset(centerX, circleCenterY),
            radius: domeRadius,
          ),
          startAngle,
          sweepAngle,
          false,
        );
    }

    topPath.lineTo(size.width, baseY);

    final fillPath = Path.from(topPath)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..color = backgroundColor
        ..style = PaintingStyle.fill,
    );

    canvas.drawPath(
      topPath,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(covariant _BottomBarDomePainter oldDelegate) {
    if (oldDelegate.bumpValues.length != bumpValues.length) return true;
    for (int i = 0; i < bumpValues.length; i++) {
      if (oldDelegate.bumpValues[i] != bumpValues[i]) return true;
    }
    return oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.borderColor != borderColor;
  }
}
