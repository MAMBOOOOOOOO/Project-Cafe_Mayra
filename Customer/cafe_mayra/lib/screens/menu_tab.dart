import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../state/cart_controller.dart';
import '../theme/customer_theme.dart';
import '../widgets/promo_carousel.dart';
import 'checkout_sheet.dart';

class MenuTab extends StatefulWidget {
  const MenuTab({
    super.key,
    required this.user,
    required this.cart,
    required this.menus,
    this.isLoading = false,
    required this.orderRepo,
    required this.promos,
    required this.settings,
    required this.onOrderPlaced,
  });

  final AppUser user;
  final CartController cart;
  final List<MenuItemModel> menus;
  final bool isLoading;
  final OrderRepository orderRepo;
  final List<PromoModel> promos;
  final CafeSettings settings;
  final VoidCallback onOrderPlaced;

  @override
  State<MenuTab> createState() => _MenuTabState();
}

class _MenuTabState extends State<MenuTab> {
  String _search = '';
  String _selectedCategory = 'Semua';
  final ScrollController _menuScrollCtrl = SmoothScrollController();

  @override
  void dispose() {
    _menuScrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final allMenus = widget.menus;
    final customCategories = widget.settings.resolveCatalogCategories(
      allMenus.map((m) => m.kategori),
    );
    final discountCount = allMenus.where((m) => m.hasDiscount).length;
    final categories = <String>[
      'Semua',
      if (discountCount > 0) 'Diskon',
      ...customCategories,
    ];
    final activeCategory = categories.contains(_selectedCategory)
        ? _selectedCategory
        : 'Semua';

    final filtered = allMenus.where((m) {
      final matchCat = switch (activeCategory) {
        'Semua' => true,
        'Diskon' => m.hasDiscount,
        _ => m.kategori == activeCategory,
      };
      final q = _search.trim().toLowerCase();
      final matchSearch = q.isEmpty ||
          m.nama.toLowerCase().contains(q) ||
          m.deskripsi.toLowerCase().contains(q);
      return matchCat && matchSearch;
    }).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1200),
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        backgroundColor: CustomerColors.espresso,
                        child: Icon(Icons.local_cafe, color: Colors.white),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.settings.namaKafe,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: CustomerColors.espresso,
                              ),
                            ),
                            Text(
                              'Halo, ${widget.user.nama}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: CustomerColors.mutedText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: LayoutBuilder(
                    builder: (context, c) => PromoCarousel(
                      promos: widget.promos,
                      settings: widget.settings,
                      height: c.maxWidth >= 720 ? 190 : 158,
                      onTapPromo: (promo) {
                        if (widget.cart.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Promo ${promo.kode}: ${promo.benefitSummary}. Tambahkan menu lalu pilih di Checkout!',
                              ),
                            ),
                          );
                        } else {
                          _openCheckoutSheet(allMenus);
                        }
                      },
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    onChanged: (v) => setState(() => _search = v),
                    decoration: const InputDecoration(
                      hintText: 'Cari menu kopi, matcha, pastry...',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    scrollDirection: Axis.horizontal,
                    itemCount: categories.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, idx) {
                      final cat = categories[idx];
                      final selected = cat == activeCategory;
                      if (cat == 'Diskon') {
                        return CatalogCategoryChip(
                          label: 'Diskon',
                          icon: Icons.local_offer_rounded,
                          accentColor: CustomerColors.danger,
                          badgeCount: discountCount,
                          selected: selected,
                          onTap: () => setState(() => _selectedCategory = cat),
                        );
                      }
                      if (cat == 'Semua') {
                        return CatalogCategoryChip(
                          label: 'Semua',
                          accentColor: CustomerColors.caramel,
                          selected: selected,
                          onTap: () => setState(() => _selectedCategory = cat),
                        );
                      }
                      return CatalogCategoryChip(
                        label: cat,
                        icon: widget.settings.iconForCategory(cat),
                        accentColor: widget.settings.colorForCategory(cat),
                        selected: selected,
                        onTap: () => setState(() => _selectedCategory = cat),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: widget.isLoading && allMenus.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : filtered.isEmpty
                          ? const Center(
                              child: Text(
                                'Belum ada menu tersedia saat ini.',
                                style:
                                    TextStyle(color: CustomerColors.mutedText),
                              ),
                            )
                          : LayoutBuilder(
                              builder: (context, menuC) {
                                final w = menuC.maxWidth;
                                if (w >= 640) {
                                  final cols = w >= 1024 ? 3 : 2;
                                  return GridView.builder(
                                    controller: _menuScrollCtrl,
                                    padding: const EdgeInsets.fromLTRB(
                                        16, 4, 16, 96),
                                    gridDelegate:
                                        SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: cols,
                                      mainAxisSpacing: 10,
                                      crossAxisSpacing: 12,
                                      mainAxisExtent: 148,
                                    ),
                                    itemCount: filtered.length,
                                    itemBuilder: (context, idx) {
                                      final menu = filtered[idx];
                                      return _MenuCard(
                                        menu: menu,
                                        settings: widget.settings,
                                        onTap: menu.isAvailable
                                            ? () => _openCustomizeSheet(menu)
                                            : null,
                                      );
                                    },
                                  );
                                }
                                return ListView.separated(
                                  controller: _menuScrollCtrl,
                                  padding: const EdgeInsets.fromLTRB(
                                      16, 4, 16, 96),
                                  itemCount: filtered.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (context, idx) {
                                    final menu = filtered[idx];
                                    return _MenuCard(
                                      menu: menu,
                                      settings: widget.settings,
                                      onTap: menu.isAvailable
                                          ? () => _openCustomizeSheet(menu)
                                          : null,
                                    );
                                  },
                                );
                              },
                            ),
                ),
              ],
            ),
            ListenableBuilder(
              listenable: widget.cart,
              builder: (context, _) {
                if (widget.cart.isEmpty) return const SizedBox.shrink();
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
                          onTap: () => _openCheckoutSheet(allMenus),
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
                                    '${widget.cart.totalCount} item',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    CurrencyFormatter.formatIdr(
                                        widget.cart.subtotal),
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
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCustomizeSheet(MenuItemModel menu) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: CustomerColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _CustomizeItemSheet(
        menu: menu,
        useDrinkOptions:
            widget.settings.categoryUsesDrinkOptions(menu.kategori),
        onAdd: (orderItem) {
          widget.cart.addItem(orderItem);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${orderItem.namaMenu} ditambahkan ke keranjang'),
              duration: const Duration(seconds: 1),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openCheckoutSheet(List<MenuItemModel> catalog) async {
    final placed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: CustomerColors.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => CheckoutSheet(
        user: widget.user,
        cart: widget.cart,
        orderRepo: widget.orderRepo,
        promos: widget.promos,
        settings: widget.settings,
        menuCatalog: catalog,
      ),
    );
    if (placed == true) {
      widget.onOrderPlaced();
    }
  }
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({
    required this.menu,
    required this.settings,
    this.onTap,
  });

  final MenuItemModel menu;
  final CafeSettings settings;
  final VoidCallback? onTap;

  Color _labelColor(String label) {
    final lower = label.toLowerCase();
    if (lower.contains('baru')) return CustomerColors.sage;
    if (lower.contains('best')) return const Color(0xFFC87D20);
    if (lower.contains('barista')) return CustomerColors.espresso;
    return CustomerColors.caramel;
  }

  @override
  Widget build(BuildContext context) {
    final available = menu.isAvailable;
    return Card(
      color: available ? null : CustomerColors.softLatte,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 76,
                  height: 76,
                  color: available
                      ? CustomerColors.softLatte
                      : Colors.grey.shade200,
                  child: menu.gambarUrl.isNotEmpty
                      ? Image.network(
                          menu.gambarUrl,
                          fit: BoxFit.cover,
                          cacheWidth: 200,
                          filterQuality: FilterQuality.low,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => Icon(
                            settings.iconForCategory(menu.kategori),
                            color: available
                                ? settings.colorForCategory(menu.kategori)
                                : CustomerColors.mutedText,
                            size: 32,
                          ),
                        )
                      : Icon(
                          settings.iconForCategory(menu.kategori),
                          color: available
                              ? settings.colorForCategory(menu.kategori)
                              : CustomerColors.mutedText,
                          size: 32,
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (menu.labelVisual.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: _labelColor(menu.labelVisual)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          menu.labelVisual,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: _labelColor(menu.labelVisual),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            menu.nama,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: available
                                  ? CustomerColors.espresso
                                  : CustomerColors.mutedText,
                            ),
                          ),
                        ),
                        if (!available)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  CustomerColors.danger.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'Habis',
                              style: TextStyle(
                                color: CustomerColors.danger,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          )
                        else if (menu.hasDiscount)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  CustomerColors.danger.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              menu.discountBadgeLabel,
                              style: const TextStyle(
                                color: CustomerColors.danger,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (menu.deskripsi.isNotEmpty)
                      Text(
                        menu.deskripsi,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: CustomerColors.mutedText,
                        ),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (menu.hasDiscount)
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  CurrencyFormatter.formatIdr(
                                      menu.hargaSetelahDiskon),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: CustomerColors.danger,
                                  ),
                                ),
                                Text(
                                  CurrencyFormatter.formatIdr(menu.harga),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    decoration: TextDecoration.lineThrough,
                                    color: CustomerColors.mutedText,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          Expanded(
                            child: Text(
                              CurrencyFormatter.formatIdr(menu.harga),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: available
                                    ? CustomerColors.caramel
                                    : CustomerColors.mutedText,
                              ),
                            ),
                          ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: available
                                ? CustomerColors.espresso
                                : Colors.grey.shade400,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            available ? '+ Tambah' : 'Habis',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomizeItemSheet extends StatefulWidget {
  const _CustomizeItemSheet({
    required this.menu,
    required this.useDrinkOptions,
    required this.onAdd,
  });

  final MenuItemModel menu;
  final bool useDrinkOptions;
  final ValueChanged<OrderItem> onAdd;

  @override
  State<_CustomizeItemSheet> createState() => _CustomizeItemSheetState();
}

class _CustomizeItemSheetState extends State<_CustomizeItemSheet> {
  int _qty = 1;
  late String _cupSize;
  String _sugar = 'Normal';
  String _ice = 'Normal';
  final Set<String> _selectedAddonNames = {};
  final _noteCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final variants =
        widget.menu.effectiveVariants(isDrink: widget.useDrinkOptions);
    _cupSize = variants.isNotEmpty ? variants.first.nama : '';
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final availableVariants =
        widget.menu.effectiveVariants(isDrink: widget.useDrinkOptions);
    final availableAddons =
        widget.menu.effectiveAddons(isDrink: widget.useDrinkOptions);
    MenuVariantOption? selectedVariant;
    for (final v in availableVariants) {
      if (v.nama == _cupSize) {
        selectedVariant = v;
        break;
      }
    }
    final basePrice = selectedVariant != null
        ? widget.menu.discountedPriceFor(selectedVariant.harga)
        : widget.menu.hargaSetelahDiskon;
    final addonsExtra = availableAddons
        .where((a) => _selectedAddonNames.contains(a.nama))
        .fold<double>(0, (sum, a) => sum + a.harga);
    final unitPrice = basePrice + addonsExtra;
    final total = unitPrice * _qty;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.menu.labelVisual.isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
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
                              fontWeight: FontWeight.w800,
                              color: CustomerColors.caramel,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                      ],
                      Text(
                        widget.menu.nama,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: CustomerColors.espresso,
                        ),
                      ),
                      const SizedBox(height: 2),
                      if (widget.menu.hasDiscount)
                        Wrap(
                          spacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              CurrencyFormatter.formatIdr(widget.menu.harga),
                              style: const TextStyle(
                                fontSize: 13,
                                decoration: TextDecoration.lineThrough,
                                color: CustomerColors.mutedText,
                              ),
                            ),
                            Text(
                              CurrencyFormatter.formatIdr(
                                  widget.menu.hargaSetelahDiskon),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: CustomerColors.danger,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: CustomerColors.danger
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                widget.menu.discountBadgeLabel,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: CustomerColors.danger,
                                ),
                              ),
                            ),
                          ],
                        )
                      else
                        Text(
                          CurrencyFormatter.formatIdr(widget.menu.harga),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: CustomerColors.caramel,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            if (availableVariants.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text(
                'Ukuran / Varian',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: availableVariants.map((variant) {
                  final discountedVariantPrice =
                      widget.menu.discountedPriceFor(variant.harga);
                  return ChoiceChip(
                    label: Text(
                      '${variant.nama} (${CurrencyFormatter.formatIdr(discountedVariantPrice)})',
                    ),
                    selected: _cupSize == variant.nama,
                    onSelected: (_) => setState(() => _cupSize = variant.nama),
                  );
                }).toList(),
              ),
            ],
            if (widget.useDrinkOptions) ...[
              const SizedBox(height: 14),
              const Text(
                'Level Gula',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: ['Normal', 'Less Sugar', 'No Sugar'].map((opt) {
                  return ChoiceChip(
                    label: Text(opt),
                    selected: _sugar == opt,
                    onSelected: (_) => setState(() => _sugar = opt),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              const Text(
                'Level Es / Suhu',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: ['Normal', 'Less Ice', 'No Ice', 'Hot'].map((opt) {
                  return ChoiceChip(
                    label: Text(opt),
                    selected: _ice == opt,
                    onSelected: (_) => setState(() => _ice = opt),
                  );
                }).toList(),
              ),
            ],
            if (availableAddons.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text(
                'Add-On / Topping Berbayar',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: availableAddons.map((addon) {
                  final selected = _selectedAddonNames.contains(addon.nama);
                  return FilterChip(
                    label: Text(
                      '${addon.nama} (+${CurrencyFormatter.formatIdr(addon.harga)})',
                    ),
                    selected: selected,
                    onSelected: (sel) {
                      setState(() {
                        if (sel) {
                          _selectedAddonNames.add(addon.nama);
                        } else {
                          _selectedAddonNames.remove(addon.nama);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Catatan Tambahan (opsional)',
                hintText: 'Contoh: Tanpa sedotan, pisah es',
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: CustomerColors.border),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed:
                            _qty > 1 ? () => setState(() => _qty--) : null,
                        icon: const Icon(Icons.remove),
                      ),
                      Text(
                        '$_qty',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      IconButton(
                        onPressed: () => setState(() => _qty++),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      final selectedList = availableAddons
                          .where((a) => _selectedAddonNames.contains(a.nama))
                          .map((a) => a.nama)
                          .toList();
                      widget.onAdd(
                        OrderItem(
                          menuId: widget.menu.menuId,
                          namaMenu: widget.menu.nama,
                          hargaSatuan: unitPrice,
                          qty: _qty,
                          cupSize: availableVariants.isNotEmpty ? _cupSize : '',
                          sugarLevel: widget.useDrinkOptions ? _sugar : '-',
                          iceLevel: widget.useDrinkOptions ? _ice : '-',
                          selectedAddons: selectedList,
                          catatan: _noteCtrl.text.trim(),
                        ),
                      );
                      Navigator.pop(context);
                    },
                    child: Text(
                      'Tambah • ${CurrencyFormatter.formatIdr(total)}',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
