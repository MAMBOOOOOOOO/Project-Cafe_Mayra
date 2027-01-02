import 'dart:math' as math;
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../state/cart_controller.dart';
import '../theme/customer_theme.dart';
import '../widgets/branch_picker_bar.dart';
import '../widgets/menu_catalog_widgets.dart';

class _MenuSectionData {
  const _MenuSectionData({
    required this.id,
    required this.title,
    required this.icon,
    required this.color,
    required this.items,
  });

  final String id;
  final String title;
  final IconData icon;
  final Color color;
  final List<MenuItemModel> items;
}

class MenuTab extends StatefulWidget {
  const MenuTab({
    super.key,
    required this.user,
    required this.cart,
    required this.menus,
    this.inventory = const [],
    this.isLoading = false,
    required this.orderRepo,
    required this.settings,
    required this.onOrderPlaced,
    this.authService,
    this.selectedCategory,
    this.onCategoryChanged,
    this.selectedBranchId,
    this.onSelectBranch,
    this.activeOrderCount = 0,
    this.onOpenOrders,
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
  final VoidCallback onOrderPlaced;
  final AuthService? authService;
  final String? selectedCategory;
  final ValueChanged<String>? onCategoryChanged;
  final String? selectedBranchId;
  final ValueChanged<String>? onSelectBranch;
  final int activeOrderCount;
  final VoidCallback? onOpenOrders;
  final bool hideMobileTopChrome;
  final bool hideFloatingCart;

  @override
  State<MenuTab> createState() => _MenuTabState();
}

class _MenuTabState extends State<MenuTab> {
  static const int _batchSize = 12;
  static const double _sectionHeaderHeight = 48;
  static const double _gridSpacing = 12;

  double get _pinnedHeaderHeight => widget.hideMobileTopChrome ? 46 : 103;

  final TextEditingController _desktopSearchCtrl = TextEditingController();
  String _searchQuery = '';
  late String _selectedCategory;
  late final ValueNotifier<String> _activeCategoryNotifier;
  String? _localBranchId;
  int _visibleCount = _batchSize;
  int _totalSectionSlots = 0;
  bool _isProgrammaticScroll = false;
  int _scrollAnimToken = 0;
  List<String> _sectionOrder = const [];
  final Map<String, int> _sectionStartSlot = {};
  final Map<String, int> _sectionItemCount = {};
  final Map<String, double> _sectionAnchorOffset = {};
  final List<({String id, double start, double end})> _sectionRanges = [];
  final GlobalKey _titleKey = GlobalKey();
  final GlobalKey _scrollViewKey = GlobalKey();
  final GlobalKey _chipRowKey = GlobalKey();
  final Map<String, GlobalKey> _sectionKeys = {};
  final Map<String, GlobalKey> _chipKeys = {};
  final ScrollController _menuScrollCtrl = SmoothScrollController();
  final ScrollController _chipScrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    final initial = widget.selectedCategory ?? '';
    _selectedCategory = (initial == 'Semua') ? '' : initial;
    _activeCategoryNotifier = ValueNotifier<String>(_selectedCategory);
    _menuScrollCtrl.addListener(_onScroll);
    if (_selectedCategory.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToCategory(_selectedCategory);
      });
    }
  }

  @override
  void didUpdateWidget(covariant MenuTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedCategory != null &&
        widget.selectedCategory != oldWidget.selectedCategory) {
      final requested = widget.selectedCategory!;
      final nextCat = (requested == 'Semua' && _sectionOrder.isNotEmpty)
          ? _sectionOrder.first
          : requested;
      if (nextCat != _selectedCategory && nextCat.isNotEmpty) {
        _selectedCategory = nextCat;
        _activeCategoryNotifier.value = nextCat;
        _ensureCategoryLoaded(nextCat);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _scrollToCategory(nextCat);
        });
      }
    } else if (oldWidget.menus.isEmpty &&
        widget.menus.isNotEmpty &&
        _selectedCategory.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToCategory(_selectedCategory);
      });
    }
  }

  @override
  void dispose() {
    _menuScrollCtrl.removeListener(_onScroll);
    _menuScrollCtrl.dispose();
    _chipScrollCtrl.dispose();
    _desktopSearchCtrl.dispose();
    _activeCategoryNotifier.dispose();
    super.dispose();
  }

  GlobalKey _sectionKeyFor(String id) =>
      _sectionKeys.putIfAbsent(id, GlobalKey.new);

  GlobalKey _chipKeyFor(String id) =>
      _chipKeys.putIfAbsent(id, GlobalKey.new);

  void _ensureCategoryLoaded(String category) {
    if (category == 'Semua') return;
    final start = _sectionStartSlot[category];
    final count = _sectionItemCount[category];
    if (start == null || count == null) return;
    final int minNeeded = start + math.min<int>(count, _batchSize);
    if (_visibleCount < minNeeded) {
      _visibleCount = minNeeded;
    }
  }

  void _ensureChipVisible(String category) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_chipScrollCtrl.hasClients) return;
      final chipBox =
          _chipKeys[category]?.currentContext?.findRenderObject() as RenderBox?;
      final rowBox =
          _chipRowKey.currentContext?.findRenderObject() as RenderBox?;
      if (chipBox == null ||
          !chipBox.attached ||
          !chipBox.hasSize ||
          rowBox == null ||
          !rowBox.attached ||
          !rowBox.hasSize) {
        return;
      }
      final dx = chipBox.localToGlobal(Offset.zero, ancestor: rowBox).dx;
      final viewportW = _chipScrollCtrl.position.viewportDimension;
      final target = (dx + chipBox.size.width / 2 - viewportW / 2).clamp(
        _chipScrollCtrl.position.minScrollExtent,
        _chipScrollCtrl.position.maxScrollExtent,
      );
      if ((target - _chipScrollCtrl.offset).abs() < 2) return;
      _chipScrollCtrl.animateTo(
        target,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _onScroll() {
    if (!_menuScrollCtrl.hasClients) return;
    if (_menuScrollCtrl.position.extentAfter < 320 &&
        _visibleCount < _totalSectionSlots) {
      setState(() {
        _visibleCount += _batchSize;
      });
    }
    if (_isProgrammaticScroll || _sectionOrder.isEmpty) return;
    _syncCategoryWithScroll();
  }

  void _syncCategoryWithScroll() {
    if (!_menuScrollCtrl.hasClients || _sectionRanges.isEmpty) return;
    if (_menuScrollCtrl.offset <= 8) {
      final firstCat = _sectionRanges.first.id;
      if (_selectedCategory != firstCat) {
        _selectedCategory = firstCat;
        _activeCategoryNotifier.value = firstCat;
        widget.onCategoryChanged?.call(firstCat);
        _ensureChipVisible(firstCat);
      }
      return;
    }

    final scrollBox =
        _scrollViewKey.currentContext?.findRenderObject() as RenderBox?;
    final readingY = _menuScrollCtrl.offset + _pinnedHeaderHeight + 40;
    String? activeByRange;
    for (final range in _sectionRanges) {
      if (readingY >= range.start && readingY <= range.end) {
        activeByRange = range.id;
        break;
      }
      if (range.start <= readingY) {
        activeByRange = range.id;
      }
    }

    var resolved = activeByRange ?? _sectionRanges.first.id;
    final pos = _menuScrollCtrl.position;
    if (pos.maxScrollExtent > 120 &&
        pos.extentAfter <= 2 &&
        scrollBox != null &&
        scrollBox.hasSize) {
      final lastId = _sectionRanges.last.id;
      final lastDy = _sectionRanges.last.start - _menuScrollCtrl.offset;
      if (lastDy <= scrollBox.size.height * 0.65) {
        resolved = lastId;
      }
    }

    if (resolved != _selectedCategory) {
      _selectedCategory = resolved;
      _activeCategoryNotifier.value = resolved;
      widget.onCategoryChanged?.call(resolved);
      _ensureChipVisible(resolved);
    }
  }

  Future<void> _scrollToCategory(String category) async {
    final targetCat = (category == 'Semua' && _sectionOrder.isNotEmpty)
        ? _sectionOrder.first
        : category;
    if (targetCat.isEmpty) return;

    final prevCount = _visibleCount;
    _selectedCategory = targetCat;
    _activeCategoryNotifier.value = targetCat;
    _ensureCategoryLoaded(targetCat);
    if (_visibleCount != prevCount) {
      setState(() {});
    }
    widget.onCategoryChanged?.call(targetCat);
    _ensureChipVisible(targetCat);

    if (_sectionOrder.isNotEmpty && targetCat == _sectionOrder.first) {
      if (_menuScrollCtrl.hasClients) {
        final token = ++_scrollAnimToken;
        _isProgrammaticScroll = true;
        try {
          await _menuScrollCtrl.animateTo(
            0,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
          );
        } finally {
          if (_scrollAnimToken == token) {
            _isProgrammaticScroll = false;
          }
        }
      }
      return;
    }

    if (_visibleCount != prevCount ||
        !_sectionAnchorOffset.containsKey(targetCat)) {
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted || !_menuScrollCtrl.hasClients) return;

    final estimatedTarget = _sectionAnchorOffset[targetCat];
    if (estimatedTarget == null) return;

    final token = ++_scrollAnimToken;
    _isProgrammaticScroll = true;
    try {
      final clampedFirst = estimatedTarget.clamp(
        0.0,
        _menuScrollCtrl.position.maxScrollExtent,
      );
      await _menuScrollCtrl.animateTo(
        clampedFirst,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
      if (!mounted || !_menuScrollCtrl.hasClients || _scrollAnimToken != token) {
        return;
      }

      // Refine alignment after off-screen slivers have been laid out.
      final targetCtx = _sectionKeys[targetCat]?.currentContext;
      if (targetCtx != null && targetCtx.mounted) {
        final renderObj = targetCtx.findRenderObject();
        if (renderObj != null && renderObj.attached) {
          final viewport = RenderAbstractViewport.of(renderObj);
          final revealed = viewport.getOffsetToReveal(renderObj, 0.0);
          final pos = _menuScrollCtrl.position;
          final exact = (revealed.offset - 4)
              .clamp(pos.minScrollExtent, pos.maxScrollExtent);
          if ((exact - _menuScrollCtrl.offset).abs() > 4) {
            await _menuScrollCtrl.animateTo(
              exact,
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
            );
          }
        }
      }
    } finally {
      if (_scrollAnimToken == token) {
        _isProgrammaticScroll = false;
      }
    }
  }

  void _selectBranch(String branchId) {
    setState(() => _localBranchId = branchId);
    widget.onSelectBranch?.call(branchId);
  }

  List<_MenuSectionData> _buildSections(
    List<MenuItemModel> allMenus,
    List<String> customCategories, {
    required List<InventoryItem> branchInventory,
    required Map<String, InventoryItem> invById,
    required ServiceType serviceType,
  }) {
    final sections = <_MenuSectionData>[];
    final discounted = <MenuItemModel>[];
    final byCategoryLower = <String, List<MenuItemModel>>{};

    List<MenuItemModel> sortAvailableFirst(List<MenuItemModel> list) {
      final available = <MenuItemModel>[];
      final unavailable = <MenuItemModel>[];
      for (final m in list) {
        final canOrder = m.isOrderableWithInventory(
          branchInventory,
          inventoryById: invById,
          serviceType: serviceType,
        );
        if (canOrder) {
          available.add(m);
        } else {
          unavailable.add(m);
        }
      }
      return [...available, ...unavailable];
    }

    for (final m in allMenus) {
      if (m.hasAnyDiscount) discounted.add(m);
      final seenForItem = <String>{};
      for (final cat in m.resolvedCategories) {
        final key = cat.trim().toLowerCase();
        if (key.isEmpty || !seenForItem.add(key)) continue;
        (byCategoryLower[key] ??= []).add(m);
      }
    }
    if (discounted.isNotEmpty) {
      final orderableDiscounted = discounted
          .where(
            (m) => m.isOrderableWithInventory(
              branchInventory,
              inventoryById: invById,
              serviceType: serviceType,
            ),
          )
          .toList();
      final promoList = orderableDiscounted.isNotEmpty
          ? orderableDiscounted
          : discounted;
      sections.add(
        _MenuSectionData(
          id: 'Diskon',
          title: 'Promo Diskon',
          icon: Icons.local_offer_rounded,
          color: CustomerColors.danger,
          items: promoList,
        ),
      );
    }
    for (final cat in customCategories) {
      final items = byCategoryLower[cat.trim().toLowerCase()];
      if (items == null || items.isEmpty) continue;
      sections.add(
        _MenuSectionData(
          id: cat,
          title: cat,
          icon: widget.settings.iconForCategory(cat),
          color: widget.settings.colorForCategory(cat),
          items: sortAvailableFirst(items),
        ),
      );
    }
    return sections;
  }

  void _handleMobileCartTap(
    List<MenuItemModel> catalog,
    List<InventoryItem> branchInventory,
    CafeBranch activeBranch,
  ) {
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
    final q = _searchQuery.trim().toLowerCase();
    final filteredMenus = q.isEmpty
        ? allMenus
        : allMenus
            .where(
              (m) =>
                  m.nama.toLowerCase().contains(q) ||
                  m.deskripsi.toLowerCase().contains(q) ||
                  m.resolvedCategories.any((c) => c.toLowerCase().contains(q)),
            )
            .toList();
    final customCategories = widget.settings.resolveCatalogCategories(
      filteredMenus.expand((m) => m.resolvedCategories),
    );
    final sections = _buildSections(
      filteredMenus,
      customCategories,
      branchInventory: branchInventory,
      invById: invById,
      serviceType: widget.cart.serviceType,
    );

    _sectionOrder = sections.map((s) => s.id).toList();
    _sectionStartSlot.clear();
    _sectionItemCount.clear();
    var cursor = 0;
    for (final section in sections) {
      _sectionStartSlot[section.id] = cursor;
      _sectionItemCount[section.id] = section.items.length;
      cursor += section.items.length;
    }
    _totalSectionSlots = cursor;

    final categories = _sectionOrder;
    final activeCategory = categories.isEmpty
        ? ''
        : (categories.contains(_selectedCategory)
            ? _selectedCategory
            : categories.first);
    if (_activeCategoryNotifier.value != activeCategory) {
      _activeCategoryNotifier.value = activeCategory;
    }

    var remainingBudget = _visibleCount.clamp(0, _totalSectionSlots);
    var displayedCount = 0;
    final visibleSections = <({_MenuSectionData section, List<MenuItemModel> items})>[];
    for (final section in sections) {
      if (remainingBudget <= 0) break;
      final takeCount = math.min(section.items.length, remainingBudget);
      visibleSections.add((
        section: section,
        items: section.items.take(takeCount).toList(),
      ));
      remainingBudget -= takeCount;
      displayedCount += takeCount;
    }
    final hasMore = displayedCount < _totalSectionSlots;

    return Stack(
      children: [
        LayoutBuilder(
          builder: (context, menuC) {
            final viewportW = menuC.maxWidth;
            final w = viewportW > 1360 ? 1360.0 : viewportW;
            final isDesktopLayout = widget.hideMobileTopChrome && w >= 680;
            final basePad = isDesktopLayout ? 24.0 : 16.0;
            final hPad = math.max(
              basePad,
              (viewportW - 1360.0) / 2 + basePad,
            );
            final tileExtent = isDesktopLayout ? 268.0 : 220.0;
            final gridGap = isDesktopLayout ? 16.0 : _gridSpacing;
            final cols = w >= 1024
                ? 4
                : w >= 640
                    ? 3
                    : 2;

            final titleBox =
                _titleKey.currentContext?.findRenderObject() as RenderBox?;
            final titleHeight =
                (titleBox != null && titleBox.attached && titleBox.hasSize)
                    ? titleBox.size.height
                    : (isDesktopLayout ? 64.0 : 54.0);
            _sectionAnchorOffset.clear();
            _sectionRanges.clear();
            var yCursor = titleHeight + _pinnedHeaderHeight;
            for (var i = 0; i < visibleSections.length; i++) {
              final entry = visibleSections[i];
              final rows = (entry.items.length / cols).ceil();
              final bottomPad = (!hasMore && i == visibleSections.length - 1)
                  ? (widget.hideFloatingCart ? 40.0 : 108.0)
                  : 6.0;
              final gridHeight = rows * tileExtent +
                  math.max(0, rows - 1) * gridGap +
                  bottomPad;
              final sectionEnd = yCursor + _sectionHeaderHeight + gridHeight;
              _sectionAnchorOffset[entry.section.id] =
                  math.max(0.0, yCursor - _pinnedHeaderHeight);
              _sectionRanges.add((
                id: entry.section.id,
                start: yCursor,
                end: sectionEnd,
              ));
              yCursor = sectionEnd;
            }

            return CustomScrollView(
              key: _scrollViewKey,
              controller: _menuScrollCtrl,
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    key: _titleKey,
                    padding: EdgeInsets.fromLTRB(
                      hPad,
                      isDesktopLayout ? 20 : 14,
                      hPad,
                      isDesktopLayout ? 10 : 8,
                    ),
                    child: isDesktopLayout
                        ? Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Menu Kafe',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    color: CustomerColors.espresso,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 300,
                                height: 40,
                                child: TextField(
                                  key: const ValueKey(
                                    'desktop_menu_search_field',
                                  ),
                                  controller: _desktopSearchCtrl,
                                  inputFormatters: InputValidators.searchQuery(
                                    maxLength: 80,
                                  ),
                                  onChanged: (v) =>
                                      setState(() => _searchQuery = v.trim()),
                                  style: const TextStyle(fontSize: 13.5),
                                  decoration: InputDecoration(
                                    hintText: 'Cari menu...',
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    prefixIcon: const Icon(
                                      Icons.search_rounded,
                                      size: 18,
                                    ),
                                    suffixIcon: _searchQuery.isNotEmpty
                                        ? IconButton(
                                            onPressed: () {
                                              _desktopSearchCtrl.clear();
                                              setState(() => _searchQuery = '');
                                            },
                                            icon: const Icon(
                                              Icons.close_rounded,
                                              size: 16,
                                            ),
                                          )
                                        : null,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              const Text(
                                'Menu Kafe',
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                  color: CustomerColors.espresso,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: SizedBox(
                                  height: 36,
                                  child: TextField(
                                    key: const ValueKey(
                                      'mobile_menu_search_field',
                                    ),
                                    controller: _desktopSearchCtrl,
                                    inputFormatters:
                                        InputValidators.searchQuery(
                                      maxLength: 80,
                                    ),
                                    onChanged: (v) =>
                                        setState(() => _searchQuery = v.trim()),
                                    style: const TextStyle(fontSize: 13),
                                    decoration: InputDecoration(
                                      hintText: 'Cari menu...',
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 8,
                                      ),
                                      prefixIcon: const Icon(
                                        Icons.search_rounded,
                                        size: 17,
                                      ),
                                      prefixIconConstraints:
                                          const BoxConstraints(
                                        minWidth: 34,
                                        minHeight: 34,
                                      ),
                                      suffixIcon: _searchQuery.isNotEmpty
                                          ? IconButton(
                                              padding: EdgeInsets.zero,
                                              onPressed: () {
                                                _desktopSearchCtrl.clear();
                                                setState(
                                                  () => _searchQuery = '',
                                                );
                                              },
                                              icon: const Icon(
                                                Icons.close_rounded,
                                                size: 16,
                                              ),
                                            )
                                          : null,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
                SliverPersistentHeader(
                  pinned: true,
                  delegate: PinnedBranchHeaderDelegate(
                    height: _pinnedHeaderHeight,
                    child: ColoredBox(
                      color: CustomerColors.cream,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!widget.hideMobileTopChrome)
                            SizedBox(
                              height: 58,
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 1360,
                                  ),
                                  child: ListenableBuilder(
                                    listenable: widget.cart,
                                    builder: (_, _) => PinnedBranchSelectorBar(
                                      branch: activeBranch,
                                      user: widget.user,
                                      activeOrderCount: widget.activeOrderCount,
                                      cartCount: widget.cart.totalCount,
                                      onTapOrders: widget.onOpenOrders,
                                      onTapCart: () => _handleMobileCartTap(
                                        allMenus,
                                        branchInventory,
                                        activeBranch,
                                      ),
                                      onTapBranch: () => showBranchPickerSheet(
                                        context: context,
                                        settings: widget.settings,
                                        selectedBranchId:
                                            widget.selectedBranchId ??
                                                _localBranchId,
                                        onSelectBranch: _selectBranch,
                                        primaryActionLabel: 'Selesai',
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (categories.isNotEmpty)
                            SizedBox(
                              width: double.infinity,
                              height: 44,
                              child: Stack(
                                children: [
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: SingleChildScrollView(
                                      controller: _chipScrollCtrl,
                                      scrollDirection: Axis.horizontal,
                                      padding: EdgeInsets.fromLTRB(
                                        hPad,
                                        0,
                                        hPad + 24,
                                        0,
                                      ),
                                      child: ValueListenableBuilder<String>(
                                        valueListenable:
                                            _activeCategoryNotifier,
                                        builder: (_, liveActiveCategory, _) {
                                          final currentActive =
                                              categories.contains(
                                                      liveActiveCategory)
                                                  ? liveActiveCategory
                                                  : activeCategory;
                                          return Row(
                                            key: _chipRowKey,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              for (var idx = 0;
                                                  idx < categories.length;
                                                  idx++) ...[
                                                if (idx > 0)
                                                  const SizedBox(width: 24),
                                                KeyedSubtree(
                                                  key: _chipKeyFor(
                                                    categories[idx],
                                                  ),
                                                  child: _CategoryUnderlineTab(
                                                    label: sections[idx].title,
                                                    icon: sections[idx].icon,
                                                    iconColor:
                                                        sections[idx].color,
                                                    selected: categories[idx] ==
                                                        currentActive,
                                                    onTap: () =>
                                                        _scrollToCategory(
                                                      categories[idx],
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                  // Subtle right-edge fade hint for scrollable categories
                                  Positioned(
                                    top: 0,
                                    bottom: 0,
                                    right: 0,
                                    width: 28,
                                    child: IgnorePointer(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.centerLeft,
                                            end: Alignment.centerRight,
                                            colors: [
                                              CustomerColors.cream
                                                  .withValues(alpha: 0.0),
                                              CustomerColors.cream,
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          const Divider(height: 1),
                        ],
                      ),
                    ),
                  ),
                ),
                    if (widget.isLoading && allMenus.isEmpty)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (sections.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Text(
                            q.isNotEmpty
                                ? 'Menu "$_searchQuery" tidak ditemukan.'
                                : 'Belum ada menu tersedia saat ini.',
                            style: const TextStyle(
                              color: CustomerColors.mutedText,
                            ),
                          ),
                        ),
                      )
                    else ...[
                      for (var sIdx = 0;
                          sIdx < visibleSections.length;
                          sIdx++) ...[
                        SliverToBoxAdapter(
                          child: SizedBox(
                            height: _sectionHeaderHeight,
                            child: Padding(
                              key: _sectionKeyFor(
                                visibleSections[sIdx].section.id,
                              ),
                              padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 8),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      visibleSections[sIdx].section.title,
                                      style: const TextStyle(
                                        fontSize: 16.5,
                                        fontWeight: FontWeight.w700,
                                        color: CustomerColors.espresso,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${visibleSections[sIdx].section.items.length} menu',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: CustomerColors.mutedText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            hPad,
                            0,
                            hPad,
                            (!hasMore && sIdx == visibleSections.length - 1)
                                ? (widget.hideFloatingCart ? 40 : 108)
                                : 6,
                          ),
                          sliver: SliverGrid(
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: cols,
                              mainAxisSpacing: gridGap,
                              crossAxisSpacing: gridGap,
                              mainAxisExtent: tileExtent,
                            ),
                            delegate: SliverChildBuilderDelegate(
                              (context, idx) {
                                final menu = visibleSections[sIdx].items[idx];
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
                                      showDescription: isDesktopLayout,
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
                              childCount: visibleSections[sIdx].items.length,
                              addAutomaticKeepAlives: false,
                            ),
                          ),
                        ),
                      ],
                      if (hasMore)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              hPad,
                              8,
                              hPad,
                              widget.hideFloatingCart ? 40 : 108,
                            ),
                            child: Center(
                              child: OutlinedButton.icon(
                                onPressed: () => setState(
                                  () => _visibleCount += _batchSize,
                                ),
                                icon: const Icon(Icons.expand_more_rounded),
                                label: Text(
                                  'Muat lebih banyak ($displayedCount/$_totalSectionSlots)',
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ],
                );
              },
            ),
        if (!widget.hideFloatingCart)
          FloatingCartBar(
            cart: widget.cart,
            onCheckout: () => openCustomerCheckoutFlow(
              context: context,
              user: widget.user,
              authService: widget.authService,
              cart: widget.cart,
              orderRepo: widget.orderRepo,
              settings: widget.settings,
              catalog: allMenus,
              inventory: branchInventory,
              selectedBranchId: activeBranch.branchId,
              onOrderPlaced: widget.onOrderPlaced,
            ),
          ),
      ],
    );
  }
}

class _CategoryUnderlineTab extends StatefulWidget {
  const _CategoryUnderlineTab({
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color iconColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_CategoryUnderlineTab> createState() => _CategoryUnderlineTabState();
}

class _CategoryUnderlineTabState extends State<_CategoryUnderlineTab> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final activeColor = widget.selected ? CustomerColors.caramel : widget.iconColor;
    final labelColor = widget.selected
        ? CustomerColors.caramel
        : (_hovered ? CustomerColors.espresso : const Color(0xFF5A493E));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(8),
        hoverColor: Colors.transparent,
        splashColor: CustomerColors.activePill,
        child: IntrinsicWidth(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: activeColor.withValues(
                        alpha: widget.selected
                            ? 0.16
                            : (_hovered ? 0.15 : 0.10),
                      ),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Icon(
                      widget.icon,
                      size: 14,
                      color: activeColor,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    widget.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight:
                          widget.selected ? FontWeight.w700 : FontWeight.w600,
                      color: labelColor,
                    ),
                  ),
                ],
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                height: 3,
                decoration: BoxDecoration(
                  color: widget.selected
                      ? CustomerColors.caramel
                      : (_hovered
                          ? CustomerColors.caramel.withValues(alpha: 0.35)
                          : Colors.transparent),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
