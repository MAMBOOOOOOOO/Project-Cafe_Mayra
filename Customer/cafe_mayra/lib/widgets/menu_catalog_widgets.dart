import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../screens/auth_screen.dart';
import '../screens/checkout_sheet.dart';
import '../screens/payment_success_page.dart';
import '../state/cart_controller.dart';
import '../theme/customer_theme.dart';

/// Widget harga bersama untuk Desktop & Mobile agar harga promo dan harga
/// coret selalu identik di seluruh tampilan katalog.
class MenuPromoPriceBadge extends StatelessWidget {
  const MenuPromoPriceBadge({
    super.key,
    required this.menu,
    required this.available,
  });

  final MenuItemModel menu;
  final bool available;

  @override
  Widget build(BuildContext context) {
    final pricing = menu.displayCardPricing;
    return Wrap(
      spacing: 6,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: !available
                ? const Color(0xFFE6DFD7)
                : pricing.hasDiscount
                    ? CustomerColors.danger.withValues(alpha: 0.1)
                    : CustomerColors.activePill,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (pricing.hasDiscount) ...[
                Icon(
                  Icons.local_offer_rounded,
                  size: 12,
                  color: available
                      ? CustomerColors.danger
                      : const Color(0xFF63574E),
                ),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  CurrencyFormatter.formatIdr(pricing.effectivePrice),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: !available
                        ? const Color(0xFF5D5148)
                        : pricing.hasDiscount
                            ? CustomerColors.danger
                            : const Color(0xFF9E5826),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (pricing.hasDiscount)
          Text(
            CurrencyFormatter.formatIdr(pricing.originalPrice),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: CustomerColors.mutedText,
              decoration: TextDecoration.lineThrough,
              decorationColor: CustomerColors.mutedText,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
      ],
    );
  }
}

/// Kartu menu bergaya vertikal untuk rak Beranda dan grid katalog Menu.
/// Dilengkapi efek hover halus, deskripsi opsional, dan harga promo bersama.
class MenuShowcaseTile extends StatefulWidget {
  const MenuShowcaseTile({
    super.key,
    required this.menu,
    required this.settings,
    this.width = 148,
    this.unavailableLabel,
    this.showDescription = false,
    this.onTap,
  });

  final MenuItemModel menu;
  final CafeSettings settings;
  final double? width;
  final String? unavailableLabel;
  final bool showDescription;
  final VoidCallback? onTap;

  @override
  State<MenuShowcaseTile> createState() => _MenuShowcaseTileState();
}

class _MenuShowcaseTileState extends State<MenuShowcaseTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final menu = widget.menu;
    final settings = widget.settings;
    final blockedLabel =
        widget.unavailableLabel ?? (!menu.isAvailable ? 'Habis' : null);
    final available = blockedLabel == null || blockedLabel.trim().isEmpty;
    final tagLabel = !available
        ? blockedLabel
        : menu.hasAnyDiscount
            ? 'Promo ${menu.effectiveDiscountBadgeLabel}'
            : menu.labelVisual;
    final tagColor = !available
        ? CustomerColors.danger
        : menu.hasAnyDiscount
            ? CustomerColors.sage
            : CustomerColors.caramel;

    final resolvedImage = settings.resolveMediaImageUrl(menu.gambarUrl);
    final fallbackIcon = settings.iconForMenu(menu);
    final fallbackColor = settings.colorForMenu(menu);
    final elevated = _hovered && available && widget.onTap != null;
    final hasDescription =
        widget.showDescription && menu.deskripsi.trim().isNotEmpty;

    final card = MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, elevated ? -2.0 : 0.0, 0),
        decoration: BoxDecoration(
          color: available ? CustomerColors.surface : const Color(0xFFF1ECE6),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: !available
                ? const Color(0xFFE0D7CE)
                : (elevated
                    ? CustomerColors.caramel.withValues(alpha: 0.55)
                    : CustomerColors.border),
            width: elevated ? 1.25 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: CustomerColors.espresso.withValues(
                alpha: elevated ? 0.08 : 0.025,
              ),
              blurRadius: elevated ? 14 : 4,
              offset: Offset(0, elevated ? 6 : 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            hoverColor: CustomerColors.activePill.withValues(alpha: 0.25),
            splashColor: CustomerColors.activePill.withValues(alpha: 0.6),
            child: Padding(
              padding: const EdgeInsets.all(9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: Container(
                          height: 112,
                          width: double.infinity,
                          color: available
                              ? CustomerColors.softLatte
                              : const Color(0xFFE3DDD5),
                          child: resolvedImage.isNotEmpty
                              ? CafeImageView(
                                  source: resolvedImage,
                                  fit: BoxFit.cover,
                                  cacheWidth: 320,
                                  grayscale: !available,
                                  fallback: Icon(
                                    fallbackIcon,
                                    color: available
                                        ? fallbackColor
                                        : const Color(0xFF8C8075),
                                    size: 38,
                                  ),
                                )
                              : Icon(
                                  fallbackIcon,
                                  color: available
                                      ? fallbackColor
                                      : const Color(0xFF8C8075),
                                  size: 38,
                                ),
                        ),
                      ),
                      if (tagLabel.isNotEmpty)
                        Positioned(
                          left: 6,
                          right: 6,
                          bottom: 6,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: tagColor,
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Text(
                                tagLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    menu.nama,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      height: 1.22,
                      color: available
                          ? CustomerColors.espresso
                          : const Color(0xFF63574E),
                    ),
                  ),
                  if (hasDescription) ...[
                    const SizedBox(height: 3),
                    Text(
                      menu.deskripsi.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.3,
                        color: available
                            ? CustomerColors.mutedText
                            : const Color(0xFF8A7E74),
                      ),
                    ),
                  ],
                  const Spacer(),
                  MenuPromoPriceBadge(
                    menu: menu,
                    available: available,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.width != null) {
      return SizedBox(width: widget.width, child: card);
    }
    return card;
  }
}

/// Membuka halaman full-screen di mobile atau dialog terpusat di Desktop
/// untuk kustomisasi varian, gula, es, add-on, dan catatan item.
Future<void> showCustomizeMenuSheet({
  required BuildContext context,
  required MenuItemModel menu,
  required CafeSettings settings,
  required CartController cart,
  List<InventoryItem> inventory = const [],
  ServiceType? serviceType,
  bool isOrderable = true,
  int? maxServings,
}) async {
  final isDesktopDialog = MediaQuery.sizeOf(context).width >= 960;

  void handleAdd(OrderItem orderItem) {
    cart.addItem(orderItem);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${orderItem.namaMenu} ditambahkan ke keranjang'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  if (isDesktopDialog) {
    final screenH = MediaQuery.sizeOf(context).height;
    await showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: CustomerColors.surface,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: CustomerColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 660,
            maxHeight: (screenH * 0.88).clamp(480.0, 820.0),
          ),
          child: _CustomizeItemSheet(
            menu: menu,
            settings: settings,
            inventory: inventory,
            serviceType: serviceType ?? cart.serviceType,
            useDrinkOptions: settings.menuUsesDrinkOptions(menu),
            isOrderable: isOrderable,
            maxServings: maxServings,
            isDialog: true,
            onAdd: handleAdd,
          ),
        ),
      ),
    );
    return;
  }

  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => _CustomizeItemSheet(
        menu: menu,
        settings: settings,
        inventory: inventory,
        serviceType: serviceType ?? cart.serviceType,
        useDrinkOptions: settings.menuUsesDrinkOptions(menu),
        isOrderable: isOrderable,
        maxServings: maxServings,
        onAdd: handleAdd,
      ),
    ),
  );
}

/// Floating pill bar di bagian bawah layar saat keranjang berisi item.
class FloatingCartBar extends StatelessWidget {
  const FloatingCartBar({
    super.key,
    required this.cart,
    required this.onCheckout,
  });

  final CartController cart;
  final VoidCallback onCheckout;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: cart,
      builder: (context, _) {
        if (cart.isEmpty) return const SizedBox.shrink();
        return Positioned(
          left: 16,
          right: 16,
          bottom: 12,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Material(
                elevation: 6,
                borderRadius: BorderRadius.circular(18),
                color: CustomerColors.espresso,
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: onCheckout,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: CustomerColors.caramel,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${cart.totalCount} item',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            CurrencyFormatter.formatIdr(cart.subtotal),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const Text(
                          'Checkout',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Membuka checkout; bila pengunjung belum login, arahkan ke halaman masuk/daftar
/// atau mode tamu terlebih dahulu tanpa mengosongkan keranjang.
Future<void> openCustomerCheckoutFlow({
  required BuildContext context,
  required AppUser? user,
  required AuthService? authService,
  required CartController cart,
  required OrderRepository orderRepo,
  required CafeSettings settings,
  required List<MenuItemModel> catalog,
  List<InventoryItem> inventory = const [],
  String? selectedBranchId,
  required VoidCallback onOrderPlaced,
}) async {
  final activeBranch = settings.resolveBranchById(selectedBranchId);
  if (!activeBranch.isOpen) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Cabang ${activeBranch.nama} sedang tutup saat ini. Pilih cabang lain yang buka.',
        ),
      ),
    );
    return;
  }
  final isDesktopDialog = MediaQuery.sizeOf(context).width >= 960;
  AppUser? activeUser = user;
  if (activeUser == null) {
    final service = authService;
    if (service == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan masuk akun terlebih dahulu untuk checkout.'),
        ),
      );
      return;
    }

    Widget buildLoginPrompt(BuildContext ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Masuk untuk Melanjutkan Checkout',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: CustomerColors.espresso,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Pesanan di keranjang Anda tetap tersimpan. Silakan masuk atau daftar akun pelanggan terlebih dahulu untuk mengirim pesanan ke Barista.',
                style: TextStyle(
                  fontSize: 13,
                  color: CustomerColors.mutedText,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.login_rounded),
                label: const Text('Masuk atau Daftar Akun'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Nanti Saja'),
              ),
            ],
          ),
        );

    final shouldProceed = isDesktopDialog
        ? await showDialog<bool>(
            context: context,
            builder: (ctx) => Dialog(
              backgroundColor: CustomerColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: CustomerColors.border),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: buildLoginPrompt(ctx),
              ),
            ),
          )
        : await showModalBottomSheet<bool>(
            context: context,
            backgroundColor: CustomerColors.surface,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            builder: buildLoginPrompt,
          );
    if (shouldProceed != true || !context.mounted) return;

    activeUser = await Navigator.of(context).push<AppUser?>(
      MaterialPageRoute(
        builder: (_) => CustomerAuthScreen(
          authService: service,
          popOnSuccess: true,
        ),
      ),
    );
    if (activeUser == null || !context.mounted) return;
  }

  final checkoutSheet = CheckoutSheet(
    user: activeUser,
    cart: cart,
    orderRepo: orderRepo,
    settings: settings,
    menuCatalog: catalog,
    inventory: inventory,
    selectedBranchId: activeBranch.branchId,
  );
  final createdOrder = isDesktopDialog
      ? await showDialog<OrderModel?>(
          context: context,
          builder: (_) => Dialog(
            backgroundColor: CustomerColors.cream,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 24,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: CustomerColors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 560,
                maxHeight:
                    (MediaQuery.sizeOf(context).height * 0.88).clamp(480.0, 820.0),
              ),
              child: checkoutSheet,
            ),
          ),
        )
      : await showModalBottomSheet<OrderModel?>(
          context: context,
          isScrollControlled: true,
          backgroundColor: CustomerColors.cream,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          builder: (_) => checkoutSheet,
        );
  if (createdOrder != null && context.mounted) {
    if (createdOrder.statusBayar == PaymentStatus.lunas) {
      await PaymentSuccessPage.show(
        context,
        order: createdOrder,
        settings: settings,
        onViewOrders: onOrderPlaced,
      );
    } else {
      onOrderPlaced();
    }
  }
}

class _CustomizeItemSheet extends StatefulWidget {
  const _CustomizeItemSheet({
    required this.menu,
    required this.settings,
    this.inventory = const [],
    this.serviceType,
    required this.useDrinkOptions,
    this.isOrderable = true,
    this.maxServings,
    this.isDialog = false,
    required this.onAdd,
  });

  final MenuItemModel menu;
  final CafeSettings settings;
  final List<InventoryItem> inventory;
  final ServiceType? serviceType;
  final bool useDrinkOptions;
  final bool isOrderable;
  final int? maxServings;
  final bool isDialog;
  final ValueChanged<OrderItem> onAdd;

  @override
  State<_CustomizeItemSheet> createState() => _CustomizeItemSheetState();
}

class _CustomizeItemSheetState extends State<_CustomizeItemSheet> {
  int _qty = 1;
  late String _cupSize;
  final Map<String, Set<String>> _selectedGroupOptions = {};
  final Set<String> _selectedAddonNames = {};
  final _noteCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final variants =
        widget.menu.effectiveVariants(isDrink: widget.useDrinkOptions);
    final invById = InventoryItem.buildLookupMap(widget.inventory);
    final orderableVariant = variants.cast<MenuVariantOption?>().firstWhere(
          (v) => v!.isAvailableWithInventory(
            widget.inventory,
            inventoryById: invById,
            serviceType: widget.serviceType,
            baseResep: widget.menu.resep,
          ),
          orElse: () => variants.isNotEmpty ? variants.first : null,
        );
    _cupSize = orderableVariant?.nama ?? '';

    final groups = widget.settings.resolveAddonGroupsForMenu(widget.menu);
    for (final group in groups) {
      final selectedSet = <String>{};
      if (!group.allowMultiple && group.isRequired && group.options.isNotEmpty) {
        final firstAvail = group.options.cast<MenuAddonOption?>().firstWhere(
              (o) => o!.isAvailableWithInventory(
                widget.inventory,
                inventoryById: invById,
                serviceType: widget.serviceType,
              ),
              orElse: () => null,
            );
        if (firstAvail != null) {
          selectedSet.add(firstAvail.nama);
        }
      }
      _selectedGroupOptions[group.groupId] = selectedSet;
    }
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Widget _buildHeroImage(double heroHeight, double topPadding) {
    final menu = widget.menu;
    final categoryColor = widget.settings.colorForMenu(menu);
    final categoryIcon = widget.settings.iconForMenu(menu);
    final resolvedUrl = widget.settings.resolveMediaImageUrl(menu.gambarUrl);
    final hasImage = resolvedUrl.isNotEmpty;

    Widget buildFallback() {
      return Container(
        width: double.infinity,
        height: heroHeight,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: widget.isOrderable
                ? [
                    categoryColor.withValues(alpha: 0.14),
                    CustomerColors.softLatte,
                  ]
                : [
                    Colors.grey.shade300,
                    Colors.grey.shade200,
                  ],
          ),
        ),
        child: Center(
          child: Icon(
            categoryIcon,
            size: 62,
            color: widget.isOrderable
                ? categoryColor.withValues(alpha: 0.8)
                : Colors.grey.shade500,
          ),
        ),
      );
    }

    return SizedBox(
      key: const ValueKey('customize_hero_image'),
      width: double.infinity,
      height: heroHeight,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasImage)
            CafeImageView(
              source: resolvedUrl,
              width: double.infinity,
              height: heroHeight,
              fit: BoxFit.cover,
              cacheWidth: 960,
              filterQuality: FilterQuality.medium,
              grayscale: !widget.isOrderable,
              fallback: buildFallback(),
            )
          else
            buildFallback(),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: topPadding + 68,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: hasImage ? 0.34 : 0.08),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: topPadding + 10,
            left: widget.isDialog ? null : 14,
            right: widget.isDialog ? 14 : null,
            child: Material(
              color: Colors.white.withValues(alpha: 0.94),
              shape: const CircleBorder(),
              elevation: 2,
              child: IconButton(
                tooltip: widget.isDialog ? 'Tutup' : 'Kembali',
                onPressed: () => Navigator.pop(context),
                icon: Icon(
                  widget.isDialog
                      ? Icons.close_rounded
                      : Icons.arrow_back_rounded,
                  size: 22,
                  color: CustomerColors.espresso,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, String subtitle) {
    return Wrap(
      spacing: 8,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: CustomerColors.espresso,
          ),
        ),
        Text(
          subtitle,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: CustomerColors.mutedText,
          ),
        ),
      ],
    );
  }

  Widget _buildOptionGrid({
    required int itemCount,
    required Widget Function(int index) itemBuilder,
    int columns = 3,
  }) {
    final rowCount = (itemCount / columns).ceil();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var r = 0; r < rowCount; r++) ...[
          if (r > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var c = 0; c < columns; c++) ...[
                  if (c > 0) const SizedBox(width: 10),
                  if (r * columns + c < itemCount)
                    Expanded(child: itemBuilder(r * columns + c))
                  else
                    const Expanded(child: SizedBox.shrink()),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final availableVariants =
        widget.menu.effectiveVariants(isDrink: widget.useDrinkOptions);
    final availableAddonGroups =
        widget.settings.resolveAddonGroupsForMenu(widget.menu);
    final topAddonGroups =
        availableAddonGroups.where((g) => g.isTopGroup).toList();
    final otherAddonGroups =
        availableAddonGroups.where((g) => !g.isTopGroup).toList();
    final availableAddons = widget.settings.resolveAddonsForMenu(widget.menu);
    final invById = InventoryItem.buildLookupMap(widget.inventory);
    final currentSelectedLabels = <String>[
      for (final g in availableAddonGroups)
        for (final opt in g.options)
          if ((_selectedGroupOptions[g.groupId] ?? const <String>{})
              .contains(opt.nama))
            g.selectionLabelFor(opt),
      ...availableAddons
          .where((a) => _selectedAddonNames.contains(a.nama))
          .map((a) => a.nama),
    ];
    final computedMax = widget.isOrderable
        ? (widget.inventory.isNotEmpty
            ? (widget.menu.maxServingsForSelection(
                  inventory: widget.inventory,
                  inventoryById: invById,
                  serviceType: widget.serviceType,
                  variantName: _cupSize,
                  selectedAddons: currentSelectedLabels,
                  addonGroups: widget.settings.addonGroups,
                ) ??
                widget.maxServings)
            : widget.maxServings)
        : 0;
    final effectiveMaxServings = computedMax;
    MenuVariantOption? selectedVariant;
    for (final v in availableVariants) {
      if (v.nama == _cupSize) {
        selectedVariant = v;
        break;
      }
    }
    final selectedReqOpts = <MenuAddonOption>[];
    for (final group in widget.menu.requiredGroups ?? const <AddonGroupTemplate>[]) {
      final chosen = _selectedGroupOptions[group.groupId] ?? const <String>{};
      for (final opt in group.options) {
        if (chosen.contains(opt.nama)) {
          selectedReqOpts.add(opt);
        }
      }
    }
    final basePricing = widget.menu.computeSelectionBasePricing(
      selectedVariant: selectedVariant,
      selectedRequiredOptions: selectedReqOpts,
    );
    final basePrice = basePricing.discountedBase;
    final discountedReqOption = selectedVariant == null
        ? selectedReqOpts.where((o) => o.hasOptionDiscount).firstOrNull
        : null;
    MenuAddonOption? selectedSizeOpt;
    for (final group
        in widget.menu.requiredGroups ?? const <AddonGroupTemplate>[]) {
      final isSize = group.groupId.trim().toLowerCase() == 'req_ukuran' ||
          group.judul.trim().toLowerCase().contains('ukuran') ||
          group.judul.trim().toLowerCase().contains('size');
      if (!isSize) continue;
      final chosen = _selectedGroupOptions[group.groupId] ?? const <String>{};
      for (final opt in group.options) {
        if (chosen.contains(opt.nama)) {
          selectedSizeOpt = opt;
          break;
        }
      }
      if (selectedSizeOpt != null) break;
    }
    final headerSizeExtra = (selectedVariant == null &&
            discountedReqOption == null &&
            selectedSizeOpt != null)
        ? selectedSizeOpt.harga
        : 0.0;
    final headerOriginalPrice = basePricing.originalBase + headerSizeExtra;
    final headerDiscountedPrice = basePricing.discountedBase + headerSizeExtra;
    double groupAddonsExtra = 0;
    for (final group in availableAddonGroups) {
      final chosen = _selectedGroupOptions[group.groupId] ?? const <String>{};
      for (final opt in group.options) {
        if (chosen.contains(opt.nama)) {
          if (discountedReqOption != null &&
              identical(opt, discountedReqOption)) {
            continue;
          }
          groupAddonsExtra += opt.harga;
        }
      }
    }
    final addonsExtra = groupAddonsExtra +
        availableAddons
            .where((a) => _selectedAddonNames.contains(a.nama))
            .fold<double>(0, (sum, a) => sum + a.harga);
    final unitPrice = basePrice + addonsExtra;
    final total = unitPrice * _qty;
    final media = MediaQuery.of(context);
    final heroHeight =
        media.padding.top + (media.size.height * 0.28).clamp(180.0, 260.0);

    Widget buildCheckboxRow({
      required String label,
      required String priceLabel,
      required bool selected,
      required bool available,
      required VoidCallback onTap,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: !available
              ? Colors.grey.shade200
              : (selected ? Colors.white : CustomerColors.surface),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: available ? onTap : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: !available
                      ? Colors.grey.shade300
                      : (selected
                          ? CustomerColors.caramel
                          : CustomerColors.border),
                  width: selected ? 1.6 : 1,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w600,
                        color: !available
                            ? Colors.grey.shade500
                            : CustomerColors.espresso,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    available ? priceLabel : 'Habis',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight:
                          selected || !available ? FontWeight.w700 : FontWeight.w600,
                      color: !available
                          ? CustomerColors.danger
                          : (selected
                              ? CustomerColors.caramel
                              : CustomerColors.mutedText),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Icon(
                    selected
                        ? Icons.check_box_rounded
                        : Icons.check_box_outline_blank_rounded,
                    size: 22,
                    color: !available
                        ? Colors.grey.shade400
                        : (selected
                            ? CustomerColors.caramel
                            : CustomerColors.mutedText),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    List<Widget> buildAddonGroupSection(AddonGroupTemplate group) {
      void toggleGroupOption(MenuAddonOption opt, bool isSelected) {
        setState(() {
          final set = _selectedGroupOptions.putIfAbsent(
            group.groupId,
            () => <String>{},
          );
          if (!group.allowMultiple) {
            if (isSelected && !group.isRequired) {
              set.remove(opt.nama);
            } else {
              set
                ..clear()
                ..add(opt.nama);
            }
          } else {
            if (isSelected) {
              set.remove(opt.nama);
            } else {
              set.add(opt.nama);
            }
          }
          if (opt.hasInventoryLink && widget.inventory.isNotEmpty) {
            final inv = InventoryItem.findMatch(
              widget.inventory,
              opt.inventoryItemId,
              lookupMap: invById,
              namaBahan: opt.namaBahan,
            );
            final cap = inv == null || opt.jumlahPakai <= 0
                ? 0
                : (inv.stokSaatIni / opt.jumlahPakai).floor();
            if (cap > 0 && _qty > cap) {
              _qty = cap;
            }
          }
        });
      }

      if (group.allowMultiple) {
        return [
          const SizedBox(height: 20),
          _buildSectionHeader(
            group.judul,
            'Opsional · Bisa pilih banyak',
          ),
          const SizedBox(height: 10),
          ...group.options.map((opt) {
            final optAvailable = opt.isAvailableWithInventory(
              widget.inventory,
              inventoryById: invById,
              serviceType: widget.serviceType,
            );
            final chosen =
                _selectedGroupOptions[group.groupId] ?? const <String>{};
            final isSelected = optAvailable && chosen.contains(opt.nama);
            return buildCheckboxRow(
              label: opt.nama,
              priceLabel: opt.formattedPriceLabel,
              selected: isSelected,
              available: widget.isOrderable && optAvailable,
              onTap: () => toggleGroupOption(opt, isSelected),
            );
          }),
        ];
      }

      final currentReqSelections = <String, String>{
        for (final rg in widget.menu.requiredGroups ?? const <AddonGroupTemplate>[])
          if ((_selectedGroupOptions[rg.groupId] ?? const <String>{}).isNotEmpty)
            rg.groupId: _selectedGroupOptions[rg.groupId]!.first,
      };
      final isRequiredGroup = (widget.menu.requiredGroups ?? const [])
          .any((rg) => rg.groupId == group.groupId);
      final isSizeGroup = isRequiredGroup &&
          (group.groupId.trim().toLowerCase() == 'req_ukuran' ||
              group.judul.trim().toLowerCase().contains('ukuran') ||
              group.judul.trim().toLowerCase().contains('size'));

      return [
        const SizedBox(height: 20),
        _buildSectionHeader(group.judul, group.ruleBadgeLabel),
        const SizedBox(height: 10),
        _buildOptionGrid(
          itemCount: group.options.length,
          itemBuilder: (idx) {
            final opt = group.options[idx];
            final check = isRequiredGroup
                ? widget.menu.checkRequiredOptionAvailability(
                    group: group,
                    option: opt,
                    currentSelectionsByGroupId: currentReqSelections,
                    inventory: widget.inventory,
                    inventoryById: invById,
                    serviceType: widget.serviceType,
                  )
                : (
                    available: opt.isAvailableWithInventory(
                      widget.inventory,
                      inventoryById: invById,
                      serviceType: widget.serviceType,
                    ),
                    unavailableLabel: 'Habis',
                  );
            final optAvailable = check.available;
            final chosen =
                _selectedGroupOptions[group.groupId] ?? const <String>{};
            final isSelected = optAvailable && chosen.contains(opt.nama);
            return _OptionSelectCard(
              selected: isSelected,
              disabled: !widget.isOrderable || !optAvailable,
              onTap: () => toggleGroupOption(opt, isSelected),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    opt.nama,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w600,
                      color: !optAvailable
                          ? Colors.grey.shade500
                          : (isSelected
                              ? CustomerColors.espresso
                              : CustomerColors.mutedText),
                    ),
                  ),
                  const SizedBox(height: 2),
                  if (!optAvailable)
                    Text(
                      check.unavailableLabel ?? 'Habis',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: CustomerColors.danger,
                      ),
                    )
                  else if (isRequiredGroup &&
                      (opt.hasOptionDiscount ||
                          (isSizeGroup && widget.menu.hasDiscount))) ...[
                    () {
                      final originalTotal = widget.menu.harga + opt.harga;
                      final finalTotal = opt.hasOptionDiscount
                          ? opt.discountedPriceFor(originalTotal)
                          : widget.menu.hargaSetelahDiskon + opt.harga;
                      final badgeLabel = opt.hasOptionDiscount
                          ? opt.discountBadgeLabelFor(originalTotal)
                          : widget.menu.discountBadgeLabel;
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 4,
                            runSpacing: 2,
                            children: [
                              Text(
                                CurrencyFormatter.formatIdr(finalTotal),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: CustomerColors.danger,
                                ),
                              ),
                              if (badgeLabel.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: CustomerColors.danger
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    badgeLabel,
                                    style: const TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: CustomerColors.danger,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          Text(
                            CurrencyFormatter.formatIdr(originalTotal),
                            style: const TextStyle(
                              fontSize: 10,
                              decoration: TextDecoration.lineThrough,
                              color: CustomerColors.mutedText,
                            ),
                          ),
                        ],
                      );
                    }(),
                  ] else
                    Text(
                      isSizeGroup
                          ? CurrencyFormatter.formatIdr(
                              widget.menu.harga + opt.harga,
                            )
                          : opt.formattedPriceLabel,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected
                            ? CustomerColors.caramel
                            : CustomerColors.mutedText,
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ];
    }

    return Scaffold(
      backgroundColor: CustomerColors.surface,
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeroImage(
                    widget.isDialog ? 200.0 : heroHeight,
                    widget.isDialog ? 0.0 : media.padding.top,
                  ),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (!widget.isOrderable ||
                                widget.menu.labelVisual.isNotEmpty) ...[
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  if (!widget.isOrderable)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: CustomerColors.danger,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Text(
                                        'Habis',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  if (widget.menu.labelVisual.isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: CustomerColors.caramel
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        widget.menu.labelVisual,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: CustomerColors.caramel,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                            ],
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        widget.menu.nama,
                                        style: const TextStyle(
                                          fontSize: 21,
                                          fontWeight: FontWeight.w700,
                                          color: CustomerColors.espresso,
                                        ),
                                      ),
                                      if (widget.menu.deskripsi
                                          .trim()
                                          .isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          widget.menu.deskripsi.trim(),
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            height: 1.4,
                                            color: CustomerColors.mutedText,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 14),
                                if (headerDiscountedPrice < headerOriginalPrice)
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        CurrencyFormatter.formatIdr(
                                          headerDiscountedPrice,
                                        ),
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w700,
                                          color: CustomerColors.danger,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            CurrencyFormatter.formatIdr(
                                              headerOriginalPrice,
                                            ),
                                            style: const TextStyle(
                                              fontSize: 12,
                                              decoration:
                                                  TextDecoration.lineThrough,
                                              color: CustomerColors.mutedText,
                                            ),
                                          ),
                                          if (basePricing
                                              .discountBadge.isNotEmpty) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: CustomerColors.danger
                                                    .withValues(alpha: 0.12),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                basePricing.discountBadge,
                                                style: const TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: CustomerColors.danger,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  )
                                else
                                  Text(
                                    CurrencyFormatter.formatIdr(
                                      headerOriginalPrice,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: CustomerColors.espresso,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            const Divider(
                              height: 1,
                              color: CustomerColors.border,
                            ),
                            for (final group in topAddonGroups)
                              ...buildAddonGroupSection(group),
                            if (availableVariants.length > 1) ...[
                              const SizedBox(height: 20),
                              _buildSectionHeader('Ukuran', 'Pilih 1'),
                              const SizedBox(height: 10),
                              _buildOptionGrid(
                                itemCount: availableVariants.length,
                                itemBuilder: (idx) {
                                  final variant = availableVariants[idx];
                                  final discountedVariantPrice = widget.menu
                                      .discountedPriceForVariant(variant);
                                  final variantHasDiscount =
                                      discountedVariantPrice < variant.harga;
                                  final variantBadge = widget.menu
                                      .discountBadgeForVariant(variant);
                                  final variantAvailable =
                                      variant.isAvailableWithInventory(
                                    widget.inventory,
                                    inventoryById: invById,
                                    serviceType: widget.serviceType,
                                    baseResep: widget.menu.resep,
                                  );
                                  final isSelected =
                                      variantAvailable && _cupSize == variant.nama;
                                  return _OptionSelectCard(
                                    selected: isSelected,
                                    disabled:
                                        !widget.isOrderable || !variantAvailable,
                                    onTap: () => setState(() {
                                      _cupSize = variant.nama;
                                      final nextMax = widget.inventory.isNotEmpty
                                          ? widget.menu.maxServingsFromInventory(
                                              widget.inventory,
                                              inventoryById: invById,
                                              serviceType: widget.serviceType,
                                              variantName: variant.nama,
                                            )
                                          : widget.maxServings;
                                      if (nextMax != null &&
                                          nextMax > 0 &&
                                          _qty > nextMax) {
                                        _qty = nextMax;
                                      }
                                    }),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Flexible(
                                              child: Text(
                                                variant.nama,
                                                textAlign: TextAlign.center,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: isSelected
                                                      ? FontWeight.w700
                                                      : FontWeight.w600,
                                                  color: !variantAvailable
                                                      ? Colors.grey.shade500
                                                      : (isSelected
                                                          ? CustomerColors
                                                              .espresso
                                                          : CustomerColors
                                                              .mutedText),
                                                ),
                                              ),
                                            ),
                                            if (variantAvailable &&
                                                variantHasDiscount &&
                                                variantBadge.isNotEmpty) ...[
                                              const SizedBox(width: 4),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 4,
                                                  vertical: 1,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: CustomerColors.danger
                                                      .withValues(alpha: 0.12),
                                                  borderRadius:
                                                      BorderRadius.circular(5),
                                                ),
                                                child: Text(
                                                  variantBadge,
                                                  style: const TextStyle(
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w700,
                                                    color:
                                                        CustomerColors.danger,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        if (!variantAvailable)
                                          const Text(
                                            'Habis',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: CustomerColors.danger,
                                            ),
                                          )
                                        else if (variantHasDiscount)
                                          Wrap(
                                            alignment: WrapAlignment.center,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            spacing: 4,
                                            children: [
                                              Text(
                                                CurrencyFormatter.formatIdr(
                                                  variant.harga,
                                                ),
                                                style: const TextStyle(
                                                  fontSize: 10,
                                                  decoration: TextDecoration
                                                      .lineThrough,
                                                  color:
                                                      CustomerColors.mutedText,
                                                ),
                                              ),
                                              Text(
                                                CurrencyFormatter.formatIdr(
                                                  discountedVariantPrice,
                                                ),
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: CustomerColors.danger,
                                                ),
                                              ),
                                            ],
                                          )
                                        else
                                          Text(
                                            CurrencyFormatter.formatIdr(
                                              discountedVariantPrice,
                                            ),
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: isSelected
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color: isSelected
                                                  ? CustomerColors.caramel
                                                  : CustomerColors.mutedText,
                                            ),
                                          ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ],
                            for (final group in otherAddonGroups)
                              ...buildAddonGroupSection(group),
                            if (availableAddons.isNotEmpty) ...[
                              const SizedBox(height: 20),
                              _buildSectionHeader(
                                'Add-On / Topping',
                                'Opsional · Bisa pilih banyak',
                              ),
                              const SizedBox(height: 10),
                              ...availableAddons.map((addon) {
                                final addonAvailable =
                                    addon.isAvailableWithInventory(
                                  widget.inventory,
                                  inventoryById: invById,
                                );
                                final selected = addonAvailable &&
                                    _selectedAddonNames.contains(addon.nama);
                                return buildCheckboxRow(
                                  label: addon.nama,
                                  priceLabel: addon.formattedPriceLabel,
                                  selected: selected,
                                  available: widget.isOrderable && addonAvailable,
                                  onTap: () {
                                    setState(() {
                                      if (selected) {
                                        _selectedAddonNames.remove(addon.nama);
                                      } else {
                                        _selectedAddonNames.add(addon.nama);
                                        if (addon.hasInventoryLink &&
                                            widget.inventory.isNotEmpty) {
                                          final inv =
                                              invById[addon.inventoryItemId];
                                          final cap = inv == null ||
                                                  addon.jumlahPakai <= 0
                                              ? 0
                                              : (inv.stokSaatIni /
                                                      addon.jumlahPakai)
                                                  .floor();
                                          if (cap > 0 && _qty > cap) {
                                            _qty = cap;
                                          }
                                        }
                                      }
                                    });
                                  },
                                );
                              }),
                            ],
                            const SizedBox(height: 20),
                            TextField(
                              controller: _noteCtrl,
                              inputFormatters: InputValidators.maxLength(160),
                              decoration: const InputDecoration(
                                labelText: 'Catatan Tambahan (opsional)',
                                hintText: 'Contoh: Tanpa sedotan, pisah es',
                              ),
                            ),
                            if (widget.settings.quickNotePresets.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: widget.settings.quickNotePresets
                                    .map((preset) {
                                  return ActionChip(
                                    label: Text(
                                      preset,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    onPressed: () {
                                      final current = _noteCtrl.text.trim();
                                      if (current
                                          .toLowerCase()
                                          .contains(preset.toLowerCase())) {
                                        return;
                                      }
                                      setState(() {
                                        _noteCtrl.text = current.isEmpty
                                            ? preset
                                            : '$current, $preset';
                                      });
                                    },
                                  );
                                }).toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: Row(
                    children: [
                      Container(
                        height: 48,
                        decoration: BoxDecoration(
                          color: CustomerColors.surface,
                          border: Border.all(color: CustomerColors.border),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            InkWell(
                              borderRadius: const BorderRadius.horizontal(
                                left: Radius.circular(9),
                              ),
                              onTap: widget.isOrderable && _qty > 1
                                  ? () => setState(() => _qty--)
                                  : null,
                              child: SizedBox(
                                width: 40,
                                height: 46,
                                child: Icon(
                                  Icons.remove_rounded,
                                  size: 20,
                                  color: widget.isOrderable && _qty > 1
                                      ? CustomerColors.caramel
                                      : CustomerColors.mutedText
                                          .withValues(alpha: 0.45),
                                ),
                              ),
                            ),
                            Container(
                              width: 1,
                              color: CustomerColors.border,
                            ),
                            SizedBox(
                              width: 40,
                              child: Center(
                                child: Text(
                                  '$_qty',
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    color: CustomerColors.espresso,
                                  ),
                                ),
                              ),
                            ),
                            Container(
                              width: 1,
                              color: CustomerColors.border,
                            ),
                            InkWell(
                              borderRadius: const BorderRadius.horizontal(
                                right: Radius.circular(9),
                              ),
                              onTap: !widget.isOrderable ||
                                      (effectiveMaxServings != null &&
                                          _qty >= effectiveMaxServings)
                                  ? null
                                  : () => setState(() => _qty++),
                              child: SizedBox(
                                width: 40,
                                height: 46,
                                child: Icon(
                                  Icons.add_rounded,
                                  size: 20,
                                  color: !widget.isOrderable ||
                                          (effectiveMaxServings != null &&
                                              _qty >= effectiveMaxServings)
                                      ? CustomerColors.mutedText
                                      : CustomerColors.caramel,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            disabledBackgroundColor: CustomerColors.danger,
                            disabledForegroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: !widget.isOrderable
                              ? null
                              : () {
                                  final selectedList = <String>[
                                    for (final g in availableAddonGroups)
                                      for (final opt in g.options)
                                        if ((_selectedGroupOptions[g.groupId] ??
                                                const <String>{})
                                            .contains(opt.nama))
                                          g.selectionLabelFor(opt),
                                    ...availableAddons
                                        .where(
                                          (a) => _selectedAddonNames
                                              .contains(a.nama),
                                        )
                                        .map((a) => a.nama),
                                  ];
                                  widget.onAdd(
                                    OrderItem(
                                      menuId: widget.menu.menuId,
                                      namaMenu: widget.menu.nama,
                                      hargaSatuan: unitPrice,
                                      qty: _qty,
                                      cupSize: availableVariants.isNotEmpty
                                          ? _cupSize
                                          : '',
                                      sugarLevel: '-',
                                      iceLevel: '-',
                                      selectedAddons: selectedList,
                                      catatan: _noteCtrl.text.trim(),
                                    ),
                                  );
                                  Navigator.pop(context);
                                },
                          child: Text(
                            widget.isOrderable
                                ? 'Tambah • ${CurrencyFormatter.formatIdr(total)}'
                                : 'Habis',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionSelectCard extends StatelessWidget {
  const _OptionSelectCard({
    required this.selected,
    required this.onTap,
    required this.child,
    this.disabled = false,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: disabled
          ? const Color(0xFFEEEEEE)
          : (selected ? CustomerColors.surface : const Color(0xFFF6F4F1)),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: disabled ? null : onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 54),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: disabled
                  ? Colors.grey.shade300
                  : (selected ? CustomerColors.caramel : Colors.transparent),
              width: 1.6,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
