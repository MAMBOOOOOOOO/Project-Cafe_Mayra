import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../state/cart_controller.dart';
import '../theme/customer_theme.dart';
import 'branch_picker_bar.dart';

/// Top navigation bar khusus tampilan Desktop & Tablet lebar aplikasi Customer.
class CustomerDesktopTopBar extends StatelessWidget {
  const CustomerDesktopTopBar({
    super.key,
    required this.selectedIndex,
    required this.branch,
    required this.settings,
    required this.user,
    required this.cart,
    required this.activeOrderCount,
    required this.showCartDrawerButton,
    required this.onSelectTab,
    required this.onTapBranch,
    required this.onTapLogin,
    this.onTapCartButton,
  });

  final int selectedIndex;
  final CafeBranch branch;
  final CafeSettings settings;
  final AppUser? user;
  final CartController cart;
  final int activeOrderCount;
  final bool showCartDrawerButton;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onTapBranch;
  final VoidCallback onTapLogin;
  final VoidCallback? onTapCartButton;

  @override
  Widget build(BuildContext context) {
    final isOpen = branch.isOpen;
    final branchLabel = displayBranchDropdownLabel(branch, settings);
    final currentUser = user;
    final displayName =
        currentUser != null && currentUser.nama.trim().isNotEmpty
            ? currentUser.nama.trim()
            : 'Akun';

    return Container(
      key: const ValueKey('customer_desktop_topbar'),
      height: 68,
      decoration: const BoxDecoration(
        color: CustomerColors.surface,
        border: Border(
          bottom: BorderSide(color: CustomerColors.border),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1360),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                // Brand Lockup
                InkWell(
                  onTap: () => onSelectTab(0),
                  borderRadius: BorderRadius.circular(10),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CafeMayraLogo.customer(size: 32),
                        SizedBox(width: 8),
                        Text(
                          'Cafe Mayra',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: CustomerColors.espresso,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 1,
                  height: 24,
                  color: CustomerColors.border,
                ),
                const SizedBox(width: 12),

                // Inline Active Branch Selector
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: Material(
                    color: CustomerColors.cream,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: const BorderSide(color: CustomerColors.border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: const ValueKey('desktop_branch_selector'),
                      onTap: onTapBranch,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isOpen
                                    ? CustomerColors.sage
                                    : CustomerColors.danger,
                              ),
                            ),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Text(
                                branchLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: CustomerColors.espresso,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isOpen ? '• Buka' : '• Tutup',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isOpen
                                    ? CustomerColors.sage
                                    : CustomerColors.danger,
                              ),
                            ),
                            const SizedBox(width: 3),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 16,
                              color: CustomerColors.mutedText,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 12),

                // Primary Horizontal Navigation
                Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _DesktopNavTab(
                            label: 'Beranda',
                            icon: Icons.home_outlined,
                            selectedIcon: Icons.home_rounded,
                            selected: selectedIndex == 0,
                            onTap: () => onSelectTab(0),
                          ),
                          const SizedBox(width: 4),
                          _DesktopNavTab(
                            label: 'Menu',
                            icon: Icons.restaurant_menu_outlined,
                            selectedIcon: Icons.restaurant_menu_rounded,
                            selected: selectedIndex == 1,
                            onTap: () => onSelectTab(1),
                          ),
                          const SizedBox(width: 4),
                          _DesktopNavTab(
                            label: 'Riwayat',
                            icon: Icons.history_rounded,
                            selectedIcon: Icons.history_rounded,
                            selected: selectedIndex == 2,
                            badgeCount: activeOrderCount,
                            onTap: () => onSelectTab(2),
                          ),
                          const SizedBox(width: 4),
                          _DesktopNavTab(
                            label: 'Profil',
                            icon: Icons.person_outline_rounded,
                            selectedIcon: Icons.person_rounded,
                            selected: selectedIndex == 3,
                            onTap: () => onSelectTab(3),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 12),

                // Cart Slide-Over Drawer Button
                if (showCartDrawerButton && onTapCartButton != null) ...[
                  ListenableBuilder(
                    listenable: cart,
                    builder: (_, _) {
                      final hasItems = !cart.isEmpty;
                      if (hasItems) {
                        return FilledButton.icon(
                          key: const ValueKey('desktop_cart_toggle_btn'),
                          onPressed: onTapCartButton,
                          style: FilledButton.styleFrom(
                            backgroundColor: CustomerColors.caramel,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 38),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(
                            Icons.shopping_bag_rounded,
                            size: 16,
                          ),
                          label: Text(
                            '${cart.totalCount} • ${CurrencyFormatter.formatIdr(cart.subtotal)}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        );
                      }
                      return OutlinedButton.icon(
                        key: const ValueKey('desktop_cart_toggle_btn'),
                        onPressed: onTapCartButton,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 38),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(
                          Icons.shopping_bag_outlined,
                          size: 17,
                        ),
                        label: const Text(
                          'Keranjang',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 8),
                ],

                // Account / Login Action
                if (currentUser == null)
                  FilledButton.icon(
                    key: const ValueKey('desktop_login_btn'),
                    onPressed: onTapLogin,
                    style: FilledButton.styleFrom(
                      backgroundColor: CustomerColors.espresso,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.login_rounded, size: 16),
                    label: const Text(
                      'Masuk',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                else
                  Material(
                    color: selectedIndex == 3
                        ? CustomerColors.activePill
                        : CustomerColors.cream,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                        color: selectedIndex == 3
                            ? CustomerColors.caramel
                            : CustomerColors.border,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onSelectTab(3),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(7, 5, 10, 5),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            UserProfileAvatar(
                              name: displayName,
                              photoUrl: currentUser.effectivePhotoUrl,
                              radius: 13,
                              backgroundColor: CustomerColors.espresso,
                              foregroundColor: Colors.white,
                            ),
                            const SizedBox(width: 7),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 110),
                              child: Text(
                                displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: CustomerColors.espresso,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DesktopNavTab extends StatelessWidget {
  const _DesktopNavTab({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final iconColor =
        selected ? CustomerColors.caramel : CustomerColors.mutedText;
    final textColor =
        selected ? CustomerColors.espresso : CustomerColors.mutedText;

    final iconWidget = Icon(
      selected ? selectedIcon : icon,
      size: 18,
      color: iconColor,
    );

    return Material(
      color: selected ? CustomerColors.activePill : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        hoverColor: CustomerColors.softLatte.withValues(alpha: 0.75),
        splashColor: CustomerColors.activePill,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (badgeCount > 0)
                Badge(
                  isLabelVisible: true,
                  label: Text('$badgeCount'),
                  child: iconWidget,
                )
              else
                iconWidget,
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Panel Keranjang Pesanan Live di sisi kanan layar Desktop (>= 1160px)
/// atau sebagai EndDrawer pada layar desktop menengah (960-1159px).
class DesktopCartSidebar extends StatelessWidget {
  const DesktopCartSidebar({
    super.key,
    required this.cart,
    required this.branch,
    required this.settings,
    required this.menus,
    required this.inventory,
    required this.user,
    required this.onCheckout,
    this.onCloseDrawer,
    this.width = 344,
  });

  final CartController cart;
  final CafeBranch branch;
  final CafeSettings settings;
  final List<MenuItemModel> menus;
  final List<InventoryItem> inventory;
  final AppUser? user;
  final VoidCallback onCheckout;
  final VoidCallback? onCloseDrawer;
  final double width;

  @override
  Widget build(BuildContext context) {
    final menuById = {for (final m in menus) m.menuId: m};
    final invById = InventoryItem.buildLookupMap(inventory);

    return Container(
      key: const ValueKey('desktop_cart_sidebar'),
      width: width,
      decoration: const BoxDecoration(
        color: CustomerColors.surface,
        border: Border(
          left: BorderSide(color: CustomerColors.border),
        ),
      ),
      child: ListenableBuilder(
        listenable: cart,
        builder: (context, _) {
          final totals = OrderCalculator.calculateTotals(
            items: cart.items,
            settings: settings,
          );
          final isOpen = branch.isOpen;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header + Service Toggle
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Keranjang Pesanan',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: CustomerColors.espresso,
                            ),
                          ),
                        ),
                        if (!cart.isEmpty)
                          TextButton(
                            onPressed: cart.clear,
                            style: TextButton.styleFrom(
                              foregroundColor: CustomerColors.danger,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              minimumSize: const Size(0, 32),
                            ),
                            child: const Text(
                              'Kosongkan',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        if (onCloseDrawer != null)
                          IconButton(
                            onPressed: onCloseDrawer,
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.close_rounded, size: 20),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: CustomerColors.cream,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: CustomerColors.border),
                      ),
                      child: Row(
                        children: [
                          for (final mode in const [
                            ServiceType.dineIn,
                            ServiceType.takeaway,
                          ])
                            Expanded(
                              child: GestureDetector(
                                onTap: () => cart.setServiceType(mode),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 160),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: cart.serviceType == mode
                                        ? CustomerColors.surface
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                    border: cart.serviceType == mode
                                        ? Border.all(
                                            color: CustomerColors.border,
                                          )
                                        : null,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        mode == ServiceType.dineIn
                                            ? Icons.restaurant_outlined
                                            : Icons.takeout_dining_outlined,
                                        size: 15,
                                        color: cart.serviceType == mode
                                            ? CustomerColors.caramel
                                            : CustomerColors.mutedText,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        mode.label,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: cart.serviceType == mode
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: cart.serviceType == mode
                                              ? CustomerColors.espresso
                                              : CustomerColors.mutedText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              // Cart Item List or Empty State
              Expanded(
                child: cart.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const CafeMayraFoxMascot(size: 62),
                            const SizedBox(height: 14),
                            const Text(
                              'Keranjang masih kosong',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: CustomerColors.espresso,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Klik menu kopi atau minuman di sebelah kiri untuk meracik pesananmu.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.45,
                                color: CustomerColors.mutedText,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: CustomerColors.cream,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: CustomerColors.border,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.storefront_outlined,
                                    size: 15,
                                    color: isOpen
                                        ? CustomerColors.sage
                                        : CustomerColors.danger,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      '${branch.nama} • ${isOpen ? 'Buka' : 'Tutup'}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: CustomerColors.espresso,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                        itemCount: cart.items.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 20),
                        itemBuilder: (context, index) {
                          final item = cart.items[index];
                          final menu = menuById[item.menuId];
                          final maxQty = (menu != null && inventory.isNotEmpty)
                              ? menu.maxServingsForSelection(
                                  inventory: inventory,
                                  inventoryById: invById,
                                  serviceType: cart.serviceType,
                                  variantName: item.cupSize,
                                  selectedAddons: item.selectedAddons,
                                  addonGroups: settings.addonGroups,
                                )
                              : null;
                          final atCap = maxQty != null && item.qty >= maxQty;

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.namaMenu,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: CustomerColors.espresso,
                                          ),
                                        ),
                                        if (item.customizationSummary
                                            .trim()
                                            .isNotEmpty) ...[
                                          const SizedBox(height: 3),
                                          Text(
                                            item.customizationSummary,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              height: 1.35,
                                              color: CustomerColors.mutedText,
                                            ),
                                          ),
                                        ],
                                        if (item.catatan.trim().isNotEmpty) ...[
                                          const SizedBox(height: 3),
                                          Text(
                                            'Catatan: ${item.catatan.trim()}',
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: CustomerColors.caramel,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  InkWell(
                                    onTap: () => cart.removeAt(index),
                                    borderRadius: BorderRadius.circular(6),
                                    child: const Padding(
                                      padding: EdgeInsets.all(4),
                                      child: Icon(
                                        Icons.delete_outline_rounded,
                                        size: 17,
                                        color: CustomerColors.mutedText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Container(
                                    decoration: BoxDecoration(
                                      color: CustomerColors.cream,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: CustomerColors.border,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        InkWell(
                                          onTap: () => cart.decrementAt(index),
                                          borderRadius:
                                              const BorderRadius.horizontal(
                                            left: Radius.circular(7),
                                          ),
                                          child: const Padding(
                                            padding: EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 5,
                                            ),
                                            child: Icon(
                                              Icons.remove_rounded,
                                              size: 15,
                                              color: CustomerColors.espresso,
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: 26,
                                          child: Text(
                                            '${item.qty}',
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: CustomerColors.espresso,
                                              fontFeatures: [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                        InkWell(
                                          onTap: atCap
                                              ? null
                                              : () => cart.incrementAt(index),
                                          borderRadius:
                                              const BorderRadius.horizontal(
                                            right: Radius.circular(7),
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 5,
                                            ),
                                            child: Icon(
                                              Icons.add_rounded,
                                              size: 15,
                                              color: atCap
                                                  ? CustomerColors.mutedText
                                                  : CustomerColors.caramel,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    CurrencyFormatter.formatIdr(item.subtotal),
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: CustomerColors.espresso,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          );
                        },
                      ),
              ),

              // Summary & Checkout Footer
              if (!cart.isEmpty)
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                  decoration: const BoxDecoration(
                    color: CustomerColors.cream,
                    border: Border(
                      top: BorderSide(color: CustomerColors.border),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _summaryLine(
                        'Subtotal (${cart.totalCount} item)',
                        CurrencyFormatter.formatIdr(totals.subtotal),
                      ),
                      if (totals.pajak > 0) ...[
                        const SizedBox(height: 4),
                        _summaryLine(
                          'Pajak',
                          CurrencyFormatter.formatIdr(totals.pajak),
                        ),
                      ],
                      if (totals.biayaLayanan > 0) ...[
                        const SizedBox(height: 4),
                        _summaryLine(
                          'Biaya Layanan',
                          CurrencyFormatter.formatIdr(totals.biayaLayanan),
                        ),
                      ],
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Divider(height: 1),
                      ),
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Total',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: CustomerColors.espresso,
                              ),
                            ),
                          ),
                          Text(
                            CurrencyFormatter.formatIdr(totals.totalHarga),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: CustomerColors.caramel,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        key: const ValueKey('desktop_checkout_btn'),
                        onPressed: isOpen ? onCheckout : null,
                        style: FilledButton.styleFrom(
                          backgroundColor: CustomerColors.espresso,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(
                          Icons.shopping_bag_outlined,
                          size: 18,
                        ),
                        label: Text(
                          !isOpen
                              ? 'Cabang Sedang Tutup'
                              : (user == null
                                  ? 'Masuk & Checkout'
                                  : 'Checkout Sekarang'),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _summaryLine(String label, String value) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              color: CustomerColors.mutedText,
            ),
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: CustomerColors.espresso,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
