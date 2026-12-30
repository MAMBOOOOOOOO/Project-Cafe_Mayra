import 'dart:math' as math;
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
    this.hideMobileTopChrome = false,
    this.hideFloatingCart = false,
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
  final bool hideMobileTopChrome;
  final bool hideFloatingCart;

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
    final activeBranch = resolveActiveCafeBranch(
      widget.settings,
      widget.selectedBranchId ?? _localBranchId,
    );
    final branchInventory = widget.inventory
        .where(
          (item) => item.belongsToBranch(
            activeBranch.branchId,
            defaultBranchId: widget.settings.primaryBranchId,
          ),
        )
        .toList();
    final invById = InventoryItem.buildLookupMap(branchInventory);
    final allMenus = widget.menus
        .where((m) => m.isAvailableInBranch(activeBranch.branchId))
        .toList();
    final shelves = widget.settings.resolveCustomerHomeShelves();
    final renderedShelves =
        <({CustomerHomeShelf shelf, List<MenuItemModel> items})>[];
    final priorItems = <MenuItemModel>[];
    for (final shelf in shelves) {
      if (!shelf.isActive) continue;
      final rawItems = widget.settings.resolveItemsForShelf(
        shelf,
        allMenus,
        priorItems: priorItems,
      );
      if (rawItems.isEmpty) continue;

      final availableItems = <MenuItemModel>[];
      final unavailableItems = <MenuItemModel>[];
      for (final m in rawItems) {
        final canOrder = m.isOrderableWithInventory(
          branchInventory,
          inventoryById: invById,
          serviceType: widget.cart.serviceType,
        );
        if (canOrder) {
          availableItems.add(m);
        } else {
          unavailableItems.add(m);
        }
      }
      final isSpecialShelf =
          shelf.autoRule == CustomerHomeShelf.ruleSpecial ||
              shelf.title.toLowerCase().contains('spesial');
      // Hide Habis items from "Spesial Hari Ini" when orderable items exist;
      // otherwise always sort Habis items to the end of every shelf.
      final orderedItems = (isSpecialShelf && availableItems.isNotEmpty)
          ? availableItems
          : <MenuItemModel>[...availableItems, ...unavailableItems];

      if (orderedItems.isNotEmpty) {
        renderedShelves.add((shelf: shelf, items: orderedItems));
        priorItems.addAll(orderedItems);
      }
    }
    final hasDiscount = allMenus.any(
      (m) =>
          m.hasAnyDiscount &&
          m.isOrderableWithInventory(
            branchInventory,
            inventoryById: invById,
            serviceType: widget.cart.serviceType,
          ),
    );
    final latestOrder = _latestActiveOrder;

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = constraints.maxWidth;
        final contentWidth = viewportWidth > 1360 ? 1360.0 : viewportWidth;
        final wide = viewportWidth >= 720;
        final desktopHero = widget.hideMobileTopChrome && viewportWidth >= 760;
        final basePad = desktopHero ? 24.0 : 16.0;
        final hPad = math.max(
          basePad,
          (viewportWidth - 1360.0) / 2 + basePad,
        );
        final cols = contentWidth >= 1024
            ? 4
            : contentWidth >= 640
                ? 3
                : 2;
        return Stack(
          children: [
            CustomScrollView(
              controller: _scrollCtrl,
              slivers: [
                if (desktopHero)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(hPad, 22, hPad, 4),
                      child: _buildDesktopHeroSection(
                        activeBranch: activeBranch,
                        allMenusCount: allMenus.length,
                        hasDiscount: hasDiscount,
                        latestOrder: latestOrder,
                      ),
                    ),
                  )
                else ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: math.max(0.0, (viewportWidth - 1360.0) / 2),
                      ),
                      child: _buildGreetingBar(),
                    ),
                  ),
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: PinnedBranchHeaderDelegate(
                      height: 58,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1360),
                          child: ListenableBuilder(
                            listenable: widget.cart,
                            builder: (_, _) => PinnedBranchSelectorBar(
                              branch: activeBranch,
                              user: widget.user,
                              activeOrderCount: widget.activeOrderCount,
                              cartCount: widget.cart.totalCount,
                              onTapBranch: _showOutletSheet,
                              onTapOrders: widget.onOpenOrders,
                              onTapCart: () => _handleMobileCartTap(allMenus),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (widget.settings.customerShowBanner)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 0),
                        child: PromoCarousel(
                          settings: widget.settings,
                          height: wide ? 210 : 176,
                          borderRadius: 16,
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
                        padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 0),
                        child: _ActiveOrderBanner(
                          order: latestOrder,
                          activeCount: widget.activeOrderCount,
                          onTap: widget.onOpenOrders,
                        ),
                      ),
                    ),
                ],
                if (widget.isLoading && allMenus.isEmpty)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 46),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  )
                else if (allMenus.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(hPad, 18, hPad, 0),
                      child: const Card(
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
                          i == 0 ? 22 : 26,
                          0,
                          12,
                        ),
                        child: _SectionHeader(
                          title: renderedShelves[i].shelf.title,
                          horizontalPadding: hPad,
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
                      padding: EdgeInsets.symmetric(horizontal: hPad),
                      sliver: SliverGrid(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          mainAxisSpacing: desktopHero ? 16 : 12,
                          crossAxisSpacing: desktopHero ? 16 : 12,
                          mainAxisExtent: desktopHero ? 268 : 234,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (context, idx) {
                            final menu = renderedShelves[i].items[idx];
                            return ListenableBuilder(
                              listenable: widget.cart,
                              builder: (context, _) {
                                final serviceType = widget.cart.serviceType;
                                final canOrder = menu.isOrderableWithInventory(
                                  branchInventory,
                                  inventoryById: invById,
                                  serviceType: serviceType,
                                );
                                final servings = menu.maxServingsFromInventory(
                                  branchInventory,
                                  inventoryById: invById,
                                  serviceType: serviceType,
                                );
                                return MenuShowcaseTile(
                                  menu: menu,
                                  settings: widget.settings,
                                  width: null,
                                  showDescription: desktopHero,
                                  unavailableLabel: canOrder ? null : 'Habis',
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
                    builder: (_, _) {
                      final needsBottomBarSpace =
                          (!widget.hideFloatingCart && !widget.cart.isEmpty) ||
                              (!widget.hideMobileTopChrome &&
                                  widget.user == null);
                      return SizedBox(
                        height: needsBottomBarSpace
                            ? 104.0
                            : (desktopHero ? 36.0 : 48.0),
                      );
                    },
                  ),
                ),
              ],
            ),
            if (!widget.hideFloatingCart || !widget.hideMobileTopChrome)
              ListenableBuilder(
                listenable: widget.cart,
                builder: (context, _) {
                  if (!widget.cart.isEmpty && !widget.hideFloatingCart) {
                    return FloatingCartBar(
                      cart: widget.cart,
                      onCheckout: () => _openCheckout(allMenus),
                    );
                  }
                  if (widget.cart.isEmpty &&
                      widget.user == null &&
                      !widget.hideMobileTopChrome) {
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
        );
      },
    );
  }

  Widget _buildDesktopHeroSection({
    required CafeBranch activeBranch,
    required int allMenusCount,
    required bool hasDiscount,
    required OrderModel? latestOrder,
  }) {
    final currentUser = widget.user;
    final greetingName =
        currentUser != null && currentUser.nama.trim().isNotEmpty
            ? currentUser.nama.trim()
            : 'Pengunjung';
    final addressText = activeBranch.alamat.trim().isNotEmpty
        ? activeBranch.alamat.trim()
        : 'Pesan cepat tanpa antre, ambil langsung di counter.';
    final showBanner = widget.settings.customerShowBanner;

    final welcomeCard = Container(
      key: const ValueKey('home_desktop_welcome_card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CustomerColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CustomerColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const CafeMayraFoxMascot(size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hai, $greetingName',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        color: CustomerColors.espresso,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '$allMenusCount menu siap diracik hari ini',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: CustomerColors.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (latestOrder != null)
            _ActiveOrderBanner(
              order: latestOrder,
              activeCount: widget.activeOrderCount,
              onTap: widget.onOpenOrders,
              compact: true,
            )
          else
            InkWell(
              onTap: _showOutletSheet,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: CustomerColors.cream,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: CustomerColors.border),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.storefront_outlined,
                      size: 18,
                      color: activeBranch.isOpen
                          ? CustomerColors.sage
                          : CustomerColors.danger,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${activeBranch.nama} • ${activeBranch.isOpen ? 'Buka' : 'Tutup'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: CustomerColors.espresso,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            addressText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: CustomerColors.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: CustomerColors.mutedText,
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: widget.onOpenMenuTab,
                  style: FilledButton.styleFrom(
                    backgroundColor: CustomerColors.espresso,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 42),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.restaurant_menu_rounded, size: 17),
                  label: const Text(
                    'Jelajahi Menu',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              if (hasDiscount) ...[
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () => widget.onSelectCategory('Diskon'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 42),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Promo',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );

    if (!showBanner) {
      return welcomeCard;
    }

    return SizedBox(
      height: 224,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 7,
            child: PromoCarousel(
              settings: widget.settings,
              height: 224,
              borderRadius: 18,
              onTapSlide: () {
                widget.onSelectCategory(hasDiscount ? 'Diskon' : 'Semua');
              },
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: 5,
            child: welcomeCard,
          ),
        ],
      ),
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
          const CafeMayraFoxMascot(size: 32),
          const SizedBox(width: 10),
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
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  void _handleMobileCartTap(List<MenuItemModel> catalog) {
    if (widget.cart.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Keranjang masih kosong. Pilih menu favoritmu terlebih dahulu.',
            ),
            duration: Duration(seconds: 2),
          ),
        );
      return;
    }
    _openCheckout(catalog);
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
                        fontWeight: FontWeight.w700,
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
    this.horizontalPadding = 16,
  });

  final String title;
  final VoidCallback onTapMore;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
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
                    fontWeight: FontWeight.w700,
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
    this.compact = false,
  });

  final OrderModel order;
  final int activeCount;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final pct = order.completionPercentage;
    return Card(
      margin: compact ? EdgeInsets.zero : null,
      color: CustomerColors.espresso,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 14,
            vertical: compact ? 10 : 14,
          ),
          child: Row(
            children: [
              Container(
                padding: EdgeInsets.all(compact ? 8 : 10),
                decoration: BoxDecoration(
                  color: CustomerColors.caramel,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.local_cafe_rounded,
                  size: compact ? 18 : 22,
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
                          ? '$activeCount Pesanan Aktif'
                          : 'Pesanan Aktif',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFE5C4A8),
                        fontWeight: FontWeight.w600,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      order.orderNumber,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${order.statusPesanan.label} • Progres $pct%',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFE5D4C8),
                        fontSize: 12,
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
