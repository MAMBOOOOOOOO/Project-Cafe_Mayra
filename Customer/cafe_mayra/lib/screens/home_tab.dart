import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../state/cart_controller.dart';
import '../theme/customer_theme.dart';
import '../widgets/branch_picker_bar.dart';
import '../widgets/menu_catalog_widgets.dart';
import '../widgets/promo_carousel.dart';

class HomeTab extends StatefulWidget {
  const HomeTab({
    super.key,
    required this.user,
    required this.cart,
    required this.menus,
    this.inventory = const [],
    this.isLoading = false,
    required this.orderRepo,
    required this.settings,
    this.orders = const [],
    this.activeOrderCount = 0,
    this.authService,
    this.selectedBranchId,
    this.onSelectBranch,
    required this.onSelectCategory,
    required this.onOpenMenuTab,
    required this.onOpenOrders,
    required this.onOpenLogin,
    required this.onOrderPlaced,
  });

  final AppUser? user;
  final CartController cart;
  final List<MenuItemModel> menus;
  final List<InventoryItem> inventory;
  final bool isLoading;
  final OrderRepository orderRepo;
  final CafeSettings settings;
  final List<OrderModel> orders;
  final int activeOrderCount;
  final AuthService? authService;
  final String? selectedBranchId;
  final ValueChanged<String>? onSelectBranch;
  final ValueChanged<String> onSelectCategory;
  final VoidCallback onOpenMenuTab;
  final VoidCallback onOpenOrders;
  final VoidCallback onOpenLogin;
  final VoidCallback onOrderPlaced;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  final ScrollController _scrollCtrl = SmoothScrollController();
  String? _localBranchId;

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  OrderModel? get _latestActiveOrder {
    for (final order in widget.orders) {
      if (order.statusBayar != PaymentStatus.voided &&
          order.statusPesanan != OrderStatus.selesai) {
        return order;
      }
    }
    return null;
  }

  void _selectBranch(String branchId) {
    setState(() => _localBranchId = branchId);
    widget.onSelectBranch?.call(branchId);
  }

  Future<void> _showOutletSheet() {
    return showBranchPickerSheet(
      context: context,
      settings: widget.settings,
      selectedBranchId: widget.selectedBranchId ?? _localBranchId,
      onSelectBranch: _selectBranch,
      onPrimaryAction: widget.onOpenMenuTab,
    );
  }

  @override
  Widget build(BuildContext context) {
    final defaultBranch = resolveActiveCafeBranch(widget.settings, null);
    final activeBranch = resolveActiveCafeBranch(
      widget.settings,
      widget.selectedBranchId ?? _localBranchId,
    );
    final branchInventory = widget.inventory
        .where(
          (item) => item.belongsToBranch(
            activeBranch.branchId,
            defaultBranchId: defaultBranch.branchId,
          ),
        )
        .toList();
    final invById = {for (final i in branchInventory) i.itemId: i};
    final allMenus = widget.menus
        .where((m) => m.isAvailableInBranch(activeBranch.branchId))
        .toList();
    final shelves = widget.settings.resolveCustomerHomeShelves();
    final renderedShelves =
        <({CustomerHomeShelf shelf, List<MenuItemModel> items})>[];
    final priorItems = <MenuItemModel>[];
    for (final shelf in shelves) {
      if (!shelf.isActive) continue;
      final items = widget.settings.resolveItemsForShelf(
        shelf,
        allMenus,
        priorItems: priorItems,
      );
      if (items.isNotEmpty) {
        renderedShelves.add((shelf: shelf, items: items));
        priorItems.addAll(items);
      }
    }
    final hasDiscount = allMenus.any((m) => m.hasDiscount);
    final latestOrder = _latestActiveOrder;

    return LayoutBuilder(
      builder: (context, constraints) {
        final contentWidth = constraints.maxWidth > 1200
            ? 1200.0
            : constraints.maxWidth;
        final wide = constraints.maxWidth >= 720;
        final cols = contentWidth >= 1024
            ? 4
            : contentWidth >= 640
                ? 3
                : 2;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Stack(
              children: [
                CustomScrollView(
                  controller: _scrollCtrl,
                  slivers: [
                    SliverToBoxAdapter(child: _buildGreetingBar()),
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: PinnedBranchHeaderDelegate(
                        height: 58,
                        child: PinnedBranchSelectorBar(
                          branch: activeBranch,
                          user: widget.user,
                          activeOrderCount: widget.activeOrderCount,
                          onTapBranch: _showOutletSheet,
                          onTapOrders: widget.onOpenOrders,
                        ),
                      ),
                    ),
                    if (widget.settings.customerShowBanner)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            wide ? 16 : 0,
                            6,
                            wide ? 16 : 0,
                            0,
                          ),
                          child: PromoCarousel(
                            settings: widget.settings,
                            height: wide ? 210 : 176,
                            borderRadius: wide ? 16 : 0,
                            onTapSlide: () {
                              widget.onSelectCategory(
                                hasDiscount ? 'Diskon' : 'Semua',
                              );
                            },
                          ),
                        ),
                      ),
                    if (latestOrder != null)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                          child: _ActiveOrderBanner(
                            order: latestOrder,
                            activeCount: widget.activeOrderCount,
                            onTap: widget.onOpenOrders,
                          ),
                        ),
                      ),
                    if (widget.isLoading && allMenus.isEmpty)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 46),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                      )
                    else if (allMenus.isEmpty)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(16, 18, 16, 0),
                          child: Card(
                            child: Padding(
                              padding: EdgeInsets.all(20),
                              child: Center(
                                child: Text(
                                  'Belum ada menu tersedia saat ini.',
                                  style: TextStyle(
                                    color: CustomerColors.mutedText,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      for (var i = 0; i < renderedShelves.length; i++) ...[
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              0,
                              i == 0 ? 18 : 22,
                              0,
                              10,
                            ),
                            child: _SectionHeader(
                              title: renderedShelves[i].shelf.title,
                              onTapMore: renderedShelves[i].shelf.autoRule ==
                                      CustomerHomeShelf.ruleSpecial
                                  ? () => widget.onSelectCategory(
                                        hasDiscount ? 'Diskon' : 'Semua',
                                      )
                                  : widget.onOpenMenuTab,
                            ),
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          sliver: SliverGrid(
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: cols,
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 12,
                              mainAxisExtent: 220,
                            ),
                            delegate: SliverChildBuilderDelegate(
                              (context, idx) {
                                final menu = renderedShelves[i].items[idx];
                                return ListenableBuilder(
                                  listenable: widget.cart,
                                  builder: (context, _) {
                                    final serviceType = widget.cart.serviceType;
                                    final canOrder =
                                        menu.isOrderableWithInventory(
                                      branchInventory,
                                      inventoryById: invById,
                                      serviceType: serviceType,
                                    );
                                    final servings =
                                        menu.maxServingsFromInventory(
                                      branchInventory,
                                      inventoryById: invById,
                                      serviceType: serviceType,
                                    );
                                    return MenuShowcaseTile(
                                      menu: menu,
                                      settings: widget.settings,
                                      width: null,
                                      unavailableLabel:
                                          canOrder ? null : 'Habis',
                                      onTap: () => showCustomizeMenuSheet(
                                        context: context,
                                        menu: menu,
                                        settings: widget.settings,
                                        cart: widget.cart,
                                        inventory: branchInventory,
                                        serviceType: serviceType,
                                        isOrderable: canOrder,
                                        maxServings: canOrder ? servings : 0,
                                      ),
                                    );
                                  },
                                );
                              },
                              childCount: renderedShelves[i].items.length,
                              addAutomaticKeepAlives: false,
                            ),
                          ),
                        ),
                      ],
                    SliverToBoxAdapter(
                      child: ListenableBuilder(
                        listenable: widget.cart,
                        builder: (_, _) => SizedBox(
                          height: (widget.user == null || !widget.cart.isEmpty)
                              ? 104.0
                              : 28.0,
                        ),
                      ),
                    ),
                  ],
                ),
                ListenableBuilder(
                  listenable: widget.cart,
                  builder: (context, _) {
                    if (!widget.cart.isEmpty) {
                      return FloatingCartBar(
                        cart: widget.cart,
                        onCheckout: () => _openCheckout(allMenus),
                      );
                    }
                    if (widget.user == null) {
                      return Positioned(
                        left: 14,
                        right: 14,
                        bottom: 10,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 460),
                            child: _Raised3dAuthBar(
                              onPressed: widget.onOpenLogin,
                            ),
                          ),
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildGreetingBar() {
    final currentUser = widget.user;
    final greetingName =
        currentUser != null && currentUser.nama.trim().isNotEmpty
            ? currentUser.nama.trim()
            : 'Pengunjung';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                text: 'Hai, ',
                style: const TextStyle(
                  fontSize: 16,
                  color: CustomerColors.mutedText,
                  fontWeight: FontWeight.w500,
                ),
                children: [
                  TextSpan(
                    text: greetingName,
                    style: const TextStyle(
                      color: CustomerColors.espresso,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: CustomerColors.activePill,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: CustomerColors.border),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.local_cafe_rounded,
                  size: 14,
                  color: CustomerColors.caramel,
                ),
                SizedBox(width: 5),
                Text(
                  'Cafe Mayra',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: CustomerColors.espresso,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openCheckout(List<MenuItemModel> catalog) {
    final defaultBranch = resolveActiveCafeBranch(widget.settings, null);
    final activeBranch = resolveActiveCafeBranch(
      widget.settings,
      widget.selectedBranchId ?? _localBranchId,
    );
    final branchInventory = widget.inventory
        .where(
          (item) => item.belongsToBranch(
            activeBranch.branchId,
            defaultBranchId: defaultBranch.branchId,
          ),
        )
        .toList();
    openCustomerCheckoutFlow(
      context: context,
      user: widget.user,
      authService: widget.authService,
      cart: widget.cart,
      orderRepo: widget.orderRepo,
      settings: widget.settings,
      catalog: catalog,
      inventory: branchInventory,
      selectedBranchId: activeBranch.branchId,
      onOrderPlaced: widget.onOrderPlaced,
    );
  }
}

class _Raised3dAuthBar extends StatefulWidget {
  const _Raised3dAuthBar({required this.onPressed});

  final VoidCallback onPressed;

  @override
  State<_Raised3dAuthBar> createState() => _Raised3dAuthBarState();
}

class _Raised3dAuthBarState extends State<_Raised3dAuthBar> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: CustomerColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CustomerColors.border),
        boxShadow: [
          BoxShadow(
            color: CustomerColors.espresso.withValues(alpha: 0.12),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onPressed,
        child: Container(
          height: 50,
          decoration: BoxDecoration(
            color: const Color(0xFF8A4A1F),
            borderRadius: BorderRadius.circular(13),
            boxShadow: _pressed
                ? null
                : [
                    BoxShadow(
                      color: CustomerColors.espresso.withValues(alpha: 0.24),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: AnimatedPadding(
            duration: const Duration(milliseconds: 90),
            curve: Curves.easeOut,
            padding: EdgeInsets.only(
              top: _pressed ? 4 : 0,
              bottom: _pressed ? 1 : 5,
            ),
            child: Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFCF7E44),
                    CustomerColors.caramel,
                  ],
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.26),
                  width: 0.8,
                ),
              ),
              child: const Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.login_rounded,
                      color: Colors.white,
                      size: 19,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Daftar atau Masuk',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.onTapMore,
  });

  final String title;
  final VoidCallback onTapMore;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTapMore,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: CustomerColors.espresso,
                  ),
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: CustomerColors.espresso,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActiveOrderBanner extends StatelessWidget {
  const _ActiveOrderBanner({
    required this.order,
    required this.activeCount,
    required this.onTap,
  });

  final OrderModel order;
  final int activeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pct = order.completionPercentage;
    return Card(
      color: CustomerColors.espresso,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: CustomerColors.caramel,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.local_cafe_rounded,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      activeCount > 1
                          ? '$activeCount Pesanan Aktif • ${order.orderNumber}'
                          : 'Pesanan Aktif • ${order.orderNumber}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${order.statusPesanan.label} • Progres $pct%',
                      style: const TextStyle(
                        color: Color(0xFFE5D4C8),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: Colors.white,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
