import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';
import '../widgets/media_gallery_dialog.dart';
import '../widgets/pos_action_button.dart';
import '../widgets/relation_blocked_dialog.dart';
import '../widgets/resizable_table.dart';
import '../widgets/searchable_keyword_dropdown.dart';
import '../widgets/staggered_entrance.dart';

class MenuManagementPage extends StatefulWidget {
  const MenuManagementPage({
    super.key,
    required this.menus,
    required this.inventory,
    this.orders = const [],
    this.settings = const CafeSettings(),
    this.menuRepo,
    this.inventoryRepo,
    this.settingsRepo,
    this.activeBranchId = '',
    this.mediaRepo,
    this.initialMedia,
    this.onPickImage,
    this.onSaveMenu,
    this.onCopyMissingBranchInventory,
    this.onDeleteMenu,
    this.onToggleAvailability,
    this.onSaveCategories,
    this.onSaveCustomization,
  });

  final List<MenuItemModel> menus;
  final List<InventoryItem> inventory;
  final List<OrderModel> orders;
  final CafeSettings settings;
  final String activeBranchId;
  final MediaRepository? mediaRepo;
  final List<MediaImageItem>? initialMedia;
  final ImageBase64Picker? onPickImage;
  final MenuRepository? menuRepo;
  final InventoryRepository? inventoryRepo;
  final SettingsRepository? settingsRepo;
  final Future<void> Function(MenuItemModel item)? onSaveMenu;
  final Future<void> Function(List<InventoryItem> items)?
      onCopyMissingBranchInventory;
  final Future<void> Function(String menuId)? onDeleteMenu;
  final Future<void> Function(String menuId, bool isAvailable)?
      onToggleAvailability;
  final Future<void> Function(
    List<CatalogCategoryConfig> categories,
    Map<String, String> renamedCategories,
  )? onSaveCategories;
  final Future<void> Function(CafeSettings updated)? onSaveCustomization;

  @override
  State<MenuManagementPage> createState() => _MenuManagementPageState();
}

class _MenuManagementPageState extends State<MenuManagementPage> {
  String _search = '';
  String _categoryFilter = 'Semua';
  bool _onlyNeedsAttention = false;
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _listScrollCtrl = SmoothScrollController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    _listScrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _seedSampleData() async {
    await widget.inventoryRepo?.seedDefaultInventoryIfEmpty();
    await widget.menuRepo?.seedDefaultMenusIfEmpty();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Data menu & bahan baku contoh berhasil dimuat.'),
        ),
      );
    }
  }

  List<CatalogCategoryConfig> _resolvedCategoryConfigs() {
    final configs =
        List<CatalogCategoryConfig>.from(widget.settings.catalogCategories);
    final seenLower =
        configs.map((c) => c.nama.trim().toLowerCase()).toSet();

    for (final m in widget.menus) {
      for (final raw in m.resolvedCategories) {
        if (raw.isEmpty) continue;
        if (seenLower.add(raw.toLowerCase())) {
          configs.add(
            CatalogCategoryConfig(
              nama: raw,
              useDrinkOptions: widget.settings.categoryUsesDrinkOptions(raw),
            ),
          );
        }
      }
    }
    if (configs.isEmpty) {
      configs.addAll(CatalogCategoryConfig.defaults);
    }
    return configs;
  }

  Future<void> _saveCategoryConfigs(
    List<CatalogCategoryConfig> updated, {
    Map<String, String> renamedCategories = const {},
  }) async {
    if (widget.onSaveCategories != null) {
      await widget.onSaveCategories!(updated, renamedCategories);
      return;
    }

    await widget.settingsRepo?.saveSettings(
      widget.settings.copyWith(catalogCategories: updated),
    );

    if (renamedCategories.isNotEmpty && widget.menuRepo != null) {
      for (final menu in widget.menus) {
        final currentCats = menu.resolvedCategories;
        var changed = false;
        final updatedCats = <String>[];
        for (final cat in currentCats) {
          final nextCat = renamedCategories[cat];
          if (nextCat != null && nextCat != cat) {
            changed = true;
            updatedCats.add(nextCat);
          } else {
            updatedCats.add(cat);
          }
        }
        final normalizedCats = MenuItemModel.normalizeCategoryList(updatedCats);
        if (changed && normalizedCats.isNotEmpty) {
          await widget.menuRepo!.upsertMenu(
            menu.copyWith(
              kategori: normalizedCats.first,
              kategoriList: normalizedCats,
            ),
          );
        }
      }
    }
  }

  Future<void> _openCategoryManager() async {
    final res = await showDialog<_CategoryManagerResult>(
      context: context,
      builder: (_) => _CategoryManagerDialog(
        initialCategories: _resolvedCategoryConfigs(),
        menus: widget.menus,
      ),
    );
    if (res == null) return;

    await _saveCategoryConfigs(
      res.categories,
      renamedCategories: res.renamedCategories,
    );

    if (!mounted) return;
    final renamedFilter = res.renamedCategories[_categoryFilter];
    if (renamedFilter != null) {
      setState(() => _categoryFilter = renamedFilter);
    } else if (_categoryFilter != 'Semua' &&
        _categoryFilter != 'Diskon' &&
        !res.categories.any((c) => c.nama == _categoryFilter) &&
        !widget.menus.any((m) => m.hasCategory(_categoryFilter))) {
      setState(() => _categoryFilter = 'Semua');
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Kategori katalog berhasil diperbarui.'),
      ),
    );
  }

  String get _defaultBranchId => widget.settings.primaryBranchId;

  CafeBranch get _activeBranch => widget.settings.resolveBranchById(
        widget.activeBranchId.trim().isNotEmpty
            ? widget.activeBranchId
            : _defaultBranchId,
      );

  List<MenuItemModel> get _branchMenus {
    if (widget.activeBranchId.trim().isEmpty) return widget.menus;
    return widget.menus
        .where((m) => m.isAvailableInBranch(_activeBranch.branchId))
        .toList();
  }

  List<InventoryItem> get _branchInventory {
    if (widget.activeBranchId.trim().isEmpty) return widget.inventory;
    final branchId = _activeBranch.branchId;
    return widget.inventory
        .where(
          (inv) =>
              inv.belongsToBranch(branchId, defaultBranchId: _defaultBranchId),
        )
        .toList();
  }

  Future<void> _openMediaGallery() async {
    await showMediaGalleryDialog(
      context,
      settings: widget.settings,
      menus: widget.menus,
      mediaRepo: widget.mediaRepo,
      initialMedia: widget.initialMedia,
      activeBranchId: _activeBranch.branchId,
      pickerMode: false,
      onPickImage: widget.onPickImage,
    );
  }

  Future<void> _openEditor([MenuItemModel? existing]) async {
    final configs = _resolvedCategoryConfigs();
    final result = await showDialog<_MenuEditorResult>(
      context: context,
      builder: (_) => _MenuEditorDialog(
        existing: existing,
        inventory: _branchInventory,
        allInventory: widget.inventory,
        initialCategories: configs,
        settings: widget.settings,
        menus: widget.menus,
        mediaRepo: widget.mediaRepo,
        initialMedia: widget.initialMedia,
        onPickImage: widget.onPickImage,
        activeBranchId: widget.activeBranchId.trim().isNotEmpty
            ? _activeBranch.branchId
            : '',
      ),
    );
    if (result == null) return;

    if (result.addedCategories.isNotEmpty || result.addedTemplates.isNotEmpty) {
      var updatedSettings = widget.settings;
      if (result.addedCategories.isNotEmpty) {
        final mergedCats = List<CatalogCategoryConfig>.from(configs);
        final seenCats =
            mergedCats.map((c) => c.nama.trim().toLowerCase()).toSet();
        for (final c in result.addedCategories) {
          if (seenCats.add(c.nama.trim().toLowerCase())) {
            mergedCats.add(c);
          }
        }
        updatedSettings =
            updatedSettings.copyWith(catalogCategories: mergedCats);
        if (widget.onSaveCategories != null) {
          await widget.onSaveCategories!(mergedCats, const {});
        }
      }
      if (result.addedTemplates.isNotEmpty) {
        final mergedTemplates =
            List<MenuAddonOption>.from(widget.settings.allAddonTemplates);
        for (final tpl in result.addedTemplates) {
          final key = tpl.nama.trim().toLowerCase();
          final idx = mergedTemplates.indexWhere(
            (existingTpl) => existingTpl.nama.trim().toLowerCase() == key,
          );
          if (idx >= 0) {
            mergedTemplates[idx] = tpl;
          } else {
            mergedTemplates.add(tpl);
          }
        }
        updatedSettings = updatedSettings.copyWith(
          addonTemplates: mergedTemplates,
          presetDrinkAddons: const [],
          presetFoodAddons: const [],
        );
        if (widget.onSaveCustomization != null) {
          await widget.onSaveCustomization!(updatedSettings);
        }
      }
      if (widget.onSaveCategories == null &&
          widget.onSaveCustomization == null) {
        await widget.settingsRepo?.saveSettings(updatedSettings);
      } else if (result.addedCategories.isNotEmpty &&
          widget.onSaveCategories == null) {
        await widget.settingsRepo?.saveSettings(updatedSettings);
      } else if (result.addedTemplates.isNotEmpty &&
          widget.onSaveCustomization == null) {
        await widget.settingsRepo?.saveSettings(updatedSettings);
      }
    }

    if (widget.onSaveMenu != null) {
      await widget.onSaveMenu!(result.menu);
    } else {
      await widget.menuRepo?.upsertMenu(result.menu);
    }

    if (result.menu.isGlobal) {
      final missingCopies = InventoryRepository.buildMissingGlobalBranchCopies(
        menus: [result.menu],
        inventory: widget.inventory,
        settings: widget.settings,
      );
      if (missingCopies.isNotEmpty) {
        if (widget.onCopyMissingBranchInventory != null) {
          await widget.onCopyMissingBranchInventory!(missingCopies);
        } else if (widget.inventoryRepo != null) {
          await widget.inventoryRepo!.syncGlobalMenuIngredientsToBranches(
            menus: [result.menu],
            inventory: widget.inventory,
            settings: widget.settings,
          );
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: PosColors.sage,
              content: Text(
                '${missingCopies.length} bahan/kemasan produk global disalin ke cabang lain (stok awal 0).',
              ),
            ),
          );
        }
      }
    }
  }

  Future<void> _confirmDelete(MenuItemModel menu) async {
    final relationCheck = RelationGuards.checkMenuDelete(
      menuId: menu.menuId,
      menuName: menu.nama,
      settings: widget.settings,
      orders: widget.orders,
    );
    if (relationCheck.hasRelations) {
      await showRelationBlockedDialog(
        context,
        title: 'Menu Tidak Dapat Dihapus',
        message: relationCheck.message,
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Menu?'),
        content: Text(
          'Menu "${menu.nama}" akan dihapus permanen dari katalog POS dan aplikasi Customer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: PosColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      if (widget.onDeleteMenu != null) {
        await widget.onDeleteMenu!(menu.menuId);
      } else {
        await widget.menuRepo?.deleteMenu(menu.menuId);
      }
    } on StateError catch (err) {
      if (!mounted) return;
      await showRelationBlockedDialog(
        context,
        title: 'Menu Tidak Dapat Dihapus',
        message: err.message,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final branchMenus = _branchMenus;
    final branchInventory = _branchInventory;
    final invById = InventoryItem.buildLookupMap(branchInventory);
    final configuredCategories = widget.settings.resolveCatalogCategories(
      branchMenus.expand((m) => m.resolvedCategories),
    );
    final discountCount = branchMenus.where((m) => m.hasAnyDiscount).length;
    final availableCount = branchMenus.where((m) => m.isAvailable).length;

    int missingRecipeCount = 0;
    int outOfStockCount = 0;
    final servingsById = <String, int?>{};
    final hppById = <String, double>{};
    bool needsAttention(MenuItemModel m) {
      final noRecipe = m.resep.isEmpty;
      final s = servingsById[m.menuId];
      final outOfStock = !noRecipe && s != null && s <= 0;
      return noRecipe || outOfStock;
    }

    for (final m in branchMenus) {
      final s = m.maxServingsFromInventory(
        branchInventory,
        inventoryById: invById,
      );
      servingsById[m.menuId] = s;
      hppById[m.menuId] = m.calculateHpp(
        branchInventory,
        inventoryById: invById,
      );
      if (m.resep.isEmpty) {
        missingRecipeCount++;
      } else if (s != null && s <= 0) {
        outOfStockCount++;
      }
    }
    final attentionCount = missingRecipeCount + outOfStockCount;

    final categories = <String>[
      'Semua',
      'Diskon',
      ...configuredCategories,
    ];

    final activeFilter =
        categories.contains(_categoryFilter) ? _categoryFilter : 'Semua';

    final filtered = branchMenus.where((m) {
      if (_onlyNeedsAttention && !needsAttention(m)) return false;
      final matchCat = switch (activeFilter) {
        'Semua' => true,
        'Diskon' => m.hasAnyDiscount,
        _ => m.hasCategory(activeFilter),
      };
      final q = _search.trim().toLowerCase();
      final matchQ = q.isEmpty ||
          m.nama.toLowerCase().contains(q) ||
          m.resolvedCategories.any((c) => c.toLowerCase().contains(q));
      return matchCat && matchQ;
    }).toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Clean Editorial Header (aligned with Laporan & HPP and Manajemen Stok)
          StaggeredFadeSlideIn(
            order: 0,
            child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 10,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Katalog Menu',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: PosColors.espresso,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Kelola daftar menu, resep HPP, margin jual, promo, dan ketersediaan cabang.',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: PosColors.mutedText,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (branchMenus.isEmpty)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      onPressed: _seedSampleData,
                      icon: const Icon(Icons.auto_awesome, size: 16),
                      label: const Text('Muat Menu Contoh'),
                    ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: PosColors.espresso,
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: _openCategoryManager,
                    icon: const Icon(Icons.category_outlined, size: 16),
                    label: const Text('Kelola Kategori'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: PosColors.espresso,
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: _openMediaGallery,
                    icon: const Icon(Icons.photo_library_outlined, size: 16),
                    label: const Text('Lihat Foto'),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.espresso,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: () => _openEditor(),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Tambah Menu'),
                  ),
                ],
              ),
            ],
          ),
          ),
          const SizedBox(height: 14),

          // 4 Balanced Quiet KPI Cards
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 880;
              final cards = [
                _buildMenuKpiCard(
                  title: 'Total Menu',
                  icon: Icons.restaurant_menu_outlined,
                  accentColor: PosColors.caramel,
                  value: '${branchMenus.length} menu',
                  subtitle: '${configuredCategories.length} kategori terdaftar',
                  highlight: true,
                  onTap: () => setState(() {
                    _categoryFilter = 'Semua';
                    _onlyNeedsAttention = false;
                  }),
                ),
                _buildMenuKpiCard(
                  title: 'Menu Tersedia',
                  icon: Icons.check_circle_outline_rounded,
                  accentColor: PosColors.sage,
                  value: '$availableCount tersedia',
                  valueColor: PosColors.sage,
                  subtitle:
                      '${branchMenus.length - availableCount} nonaktif / habis',
                ),
                _buildMenuKpiCard(
                  title: 'Sedang Diskon',
                  icon: Icons.local_offer_outlined,
                  accentColor:
                      discountCount > 0 ? PosColors.danger : PosColors.mutedText,
                  value: '$discountCount menu',
                  valueColor:
                      discountCount > 0 ? PosColors.danger : PosColors.espresso,
                  subtitle: discountCount > 0
                      ? 'Klik untuk filter menu promo'
                      : 'Belum ada promo aktif',
                  activeBorder: activeFilter == 'Diskon' && !_onlyNeedsAttention,
                  onTap: () => setState(() {
                    _onlyNeedsAttention = false;
                    _categoryFilter =
                        _categoryFilter == 'Diskon' ? 'Semua' : 'Diskon';
                  }),
                ),
                _buildMenuKpiCard(
                  title: 'Perlu Perhatian',
                  icon: Icons.warning_amber_rounded,
                  accentColor:
                      attentionCount > 0 ? PosColors.amber : PosColors.sage,
                  value: '$attentionCount menu',
                  valueColor:
                      attentionCount > 0 ? PosColors.danger : PosColors.sage,
                  subtitle: attentionCount > 0
                      ? '$missingRecipeCount belum resep • $outOfStockCount bahan habis'
                      : 'Semua resep & stok siap',
                  activeBorder: _onlyNeedsAttention,
                  onTap: () => setState(() {
                    _onlyNeedsAttention = !_onlyNeedsAttention;
                    if (_onlyNeedsAttention) _categoryFilter = 'Semua';
                  }),
                ),
              ];
              if (isWide) {
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (int i = 0; i < cards.length; i++) ...[
                        if (i > 0) const SizedBox(width: 12),
                        Expanded(
                          child: StaggeredFadeSlideIn(
                            order: i + 1,
                            child: cards[i],
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              }
              final cols = constraints.maxWidth >= 520 ? 2 : 1;
              const gap = 10.0;
              final cardW = (constraints.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (int i = 0; i < cards.length; i++)
                    SizedBox(
                      width: cardW,
                      child: StaggeredFadeSlideIn(
                        order: i + 1,
                        child: cards[i],
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),

          // Unified White Card: Category Chips + Compact Search + Structured Table
          Expanded(
            child: StaggeredFadeSlideIn(
              order: 5,
              child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: PosColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Integrated Toolbar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: LayoutBuilder(
                      builder: (context, tb) {
                        final wideBar = tb.maxWidth >= 760;
                        final chipsRow = SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (int idx = 0; idx < categories.length; idx++) ...[
                                if (idx > 0) const SizedBox(width: 8),
                                if (categories[idx] == 'Diskon')
                                  CatalogCategoryChip(
                                    label: 'Diskon',
                                    icon: Icons.local_offer_rounded,
                                    accentColor: PosColors.danger,
                                    badgeCount: discountCount,
                                    selected: activeFilter == 'Diskon' &&
                                        !_onlyNeedsAttention,
                                    onTap: () => setState(() {
                                      _onlyNeedsAttention = false;
                                      _categoryFilter = 'Diskon';
                                    }),
                                  )
                                else if (categories[idx] == 'Semua')
                                  CatalogCategoryChip(
                                    label: 'Semua',
                                    accentColor: PosColors.caramel,
                                    selected: activeFilter == 'Semua' &&
                                        !_onlyNeedsAttention,
                                    onTap: () => setState(() {
                                      _onlyNeedsAttention = false;
                                      _categoryFilter = 'Semua';
                                    }),
                                  )
                                else
                                  CatalogCategoryChip(
                                    label: categories[idx],
                                    icon: widget.settings
                                        .iconForCategory(categories[idx]),
                                    accentColor: widget.settings
                                        .colorForCategory(categories[idx]),
                                    selected: activeFilter == categories[idx] &&
                                        !_onlyNeedsAttention,
                                    onTap: () => setState(() {
                                      _onlyNeedsAttention = false;
                                      _categoryFilter = categories[idx];
                                    }),
                                  ),
                              ],
                              if (_onlyNeedsAttention) ...[
                                const SizedBox(width: 8),
                                InputChip(
                                  selected: true,
                                  showCheckmark: false,
                                  selectedColor: PosColors.danger,
                                  deleteIconColor: Colors.white,
                                  visualDensity: VisualDensity.compact,
                                  label: const Text(
                                    'Filter: Perlu Perhatian',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  onDeleted: () => setState(
                                    () => _onlyNeedsAttention = false,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );

                        final searchField = SizedBox(
                          width: wideBar ? 260 : double.infinity,
                          height: 36,
                          child: TextField(
                            controller: _searchCtrl,
                            inputFormatters: InputValidators.searchQuery(maxLength: 80),
                            onChanged: (v) =>
                                setState(() => _search = v.trim()),
                            style: const TextStyle(fontSize: 13),
                            decoration: InputDecoration(
                              hintText: 'Cari nama menu atau kategori...',
                              hintStyle: const TextStyle(
                                fontSize: 12.5,
                                color: PosColors.mutedText,
                              ),
                              isDense: true,
                              filled: true,
                              fillColor: const Color(0xFFFAF7F2),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                size: 17,
                                color: PosColors.mutedText,
                              ),
                              prefixIconConstraints: const BoxConstraints(
                                minWidth: 34,
                                minHeight: 34,
                              ),
                              suffixIcon: _search.isNotEmpty
                                  ? Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: Center(
                                        widthFactor: 1,
                                        child: PosIconActionButton.clear(
                                          tooltip: 'Hapus pencarian',
                                          onPressed: () {
                                            _searchCtrl.clear();
                                            setState(() => _search = '');
                                          },
                                        ),
                                      ),
                                    )
                                  : null,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(
                                  color: PosColors.border,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(
                                  color: PosColors.border,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: const BorderSide(
                                  color: PosColors.caramel,
                                  width: 1.4,
                                ),
                              ),
                            ),
                          ),
                        );

                        if (wideBar) {
                          return Row(
                            children: [
                              Expanded(child: chipsRow),
                              const SizedBox(width: 12),
                              searchField,
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            searchField,
                            const SizedBox(height: 10),
                            chipsRow,
                          ],
                        );
                      },
                    ),
                  ),
                  const Divider(height: 1, color: PosColors.border),

                  // Structured Menu Table / Compact List
                  Expanded(
                    child: filtered.isEmpty
                        ? _buildMenuEmptyState(
                            activeFilter == 'Diskon'
                                ? 'Belum ada menu dengan diskon katalog aktif.'
                                : _onlyNeedsAttention
                                    ? 'Semua menu sudah memiliki resep dan stok bahan cukup.'
                                    : 'Belum ada data menu.',
                          )
                        : _buildMenuTable(
                            filtered,
                            hppById: hppById,
                            servingsById: servingsById,
                          ),
                  ),
                ],
              ),
            ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuKpiCard({
    required String title,
    required IconData icon,
    required Color accentColor,
    required String value,
    required String subtitle,
    Color? valueColor,
    bool highlight = false,
    bool activeBorder = false,
    VoidCallback? onTap,
  }) {
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        color: highlight ? const Color(0xFFFFFBF7) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: activeBorder
              ? PosColors.espresso
              : highlight
                  ? PosColors.caramel.withValues(alpha: 0.42)
                  : PosColors.border,
          width: activeBorder ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(icon, size: 14, color: accentColor),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: PosColors.mutedText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              color: valueColor ?? PosColors.espresso,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              color: PosColors.mutedText,
              fontWeight: FontWeight.w500,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: content),
    );
  }

  Widget _buildMenuEmptyState(String message) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: PosColors.softCream,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.restaurant_menu_outlined,
              size: 22,
              color: PosColors.mutedText,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: PosColors.mutedText,
            ),
          ),
        ],
      ),
    );
  }

  void _toggleMenuAvailability(MenuItemModel m, bool next) {
    if (widget.onToggleAvailability != null) {
      widget.onToggleAvailability!(m.menuId, next);
    } else {
      widget.menuRepo?.toggleAvailability(m.menuId, next);
    }
  }

  Widget _buildMenuTable(
    List<MenuItemModel> items, {
    required Map<String, double> hppById,
    required Map<String, int?> servingsById,
  }) {
    return LayoutBuilder(
      builder: (context, box) {
        final isTable = box.maxWidth >= 920;
        if (!isTable) {
          return ListView.separated(
            controller: _listScrollCtrl,
            padding: EdgeInsets.zero,
            itemCount: items.length,
            separatorBuilder: (_, _) =>
                const Divider(height: 1, color: PosColors.border),
            itemBuilder: (_, idx) => _buildCompactMenuRow(
              items[idx],
              hpp: hppById[items[idx].menuId] ?? 0,
              servings: servingsById[items[idx].menuId],
            ),
          );
        }

        return ResizableDataTable(
          columns: const [
            ResizableTableColumn(
              label: 'PRODUK & KATEGORI',
              initialFraction: 0.34,
              minWidth: 210,
            ),
            ResizableTableColumn(
              label: 'HARGA JUAL',
              initialFraction: 0.14,
              minWidth: 110,
              align: TextAlign.right,
            ),
            ResizableTableColumn(
              label: 'HPP & MARGIN',
              initialFraction: 0.14,
              minWidth: 110,
              align: TextAlign.right,
            ),
            ResizableTableColumn(
              label: 'RESEP & STOK',
              initialFraction: 0.16,
              minWidth: 125,
            ),
            ResizableTableColumn(
              label: 'STATUS',
              initialFraction: 0.13,
              minWidth: 140,
              align: TextAlign.center,
            ),
            ResizableTableColumn(
              label: 'AKSI',
              initialFraction: 0.09,
              minWidth: 88,
              align: TextAlign.right,
            ),
          ],
          itemCount: items.length,
          scrollController: _listScrollCtrl,
          rowBackgroundBuilder: (idx) {
            final m = items[idx];
            final s = servingsById[m.menuId];
            final isAttention = m.resep.isEmpty || (s != null && s <= 0);
            return isAttention
                ? PosColors.amber.withValues(alpha: 0.03)
                : null;
          },
          rowCellsBuilder: (_, idx) => _buildDesktopMenuCells(
            items[idx],
            hpp: hppById[items[idx].menuId] ?? 0,
            servings: servingsById[items[idx].menuId],
          ),
        );
      },
    );
  }

  Widget _buildMenuThumbnail(MenuItemModel m) {
    final catColor = widget.settings.colorForCategory(m.kategori);
    final catIcon = widget.settings.iconForCategory(m.kategori);
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 44,
        height: 44,
        color: m.isAvailable
            ? catColor.withValues(alpha: 0.12)
            : Colors.grey.shade200,
        child: m.gambarUrl.isNotEmpty
            ? CafeImageView(
                source: m.gambarUrl,
                fit: BoxFit.cover,
                cacheWidth: 120,
                fallback: Icon(
                  catIcon,
                  size: 20,
                  color: m.isAvailable ? catColor : Colors.grey,
                ),
              )
            : Icon(
                catIcon,
                size: 20,
                color: m.isAvailable ? catColor : Colors.grey,
              ),
      ),
    );
  }

  List<Widget> _buildDesktopMenuCells(
    MenuItemModel m, {
    required double hpp,
    required int? servings,
  }) {
    final hasRecipe = m.resep.isNotEmpty;
    final effectivePrice = m.hasDiscount ? m.hargaSetelahDiskon : m.harga;
    final marginPct = (hpp > 0 && effectivePrice > 0)
        ? ((effectivePrice - hpp) / effectivePrice * 100)
        : null;

    return [
      // Col 1: Photo + Name + Label + Categories
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _buildMenuThumbnail(m),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        m.nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: m.isAvailable
                              ? PosColors.espresso
                              : PosColors.mutedText,
                        ),
                      ),
                    ),
                    if (m.labelVisual.isNotEmpty) ...[
                      const SizedBox(width: 7),
                      _buildVisualLabelChip(m.labelVisual),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final cat in m.resolvedCategories)
                      CatalogCategoryBadge(
                        label: cat,
                        icon: widget.settings.iconForCategory(cat),
                        color: widget.settings.colorForCategory(cat),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),

      // Col 2: Selling Price & Discount
      Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (m.hasDiscount) ...[
            Text(
              CurrencyFormatter.formatIdr(m.hargaSetelahDiskon),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: PosColors.danger,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    CurrencyFormatter.formatIdr(m.harga),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      decoration: TextDecoration.lineThrough,
                      fontSize: 11,
                      color: PosColors.mutedText,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: PosColors.danger.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    m.discountBadgeLabel,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: PosColors.danger,
                    ),
                  ),
                ),
              ],
            ),
          ] else if (m.hasSizeSpecificDiscount) ...[
            Text(
              CurrencyFormatter.formatIdr(m.harga),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: PosColors.espresso,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 1,
              ),
              decoration: BoxDecoration(
                color: PosColors.danger.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'Per Size ${m.effectiveDiscountBadgeLabel}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: PosColors.danger,
                ),
              ),
            ),
          ] else
            Text(
              CurrencyFormatter.formatIdr(m.harga),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: PosColors.espresso,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),

      // Col 3: HPP & Margin
      hpp > 0
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  CurrencyFormatter.formatIdr(hpp),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: PosColors.espresso,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                if (marginPct != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Margin ${marginPct.toStringAsFixed(0)}%',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: marginPct >= 50
                          ? PosColors.sage
                          : marginPct >= 25
                              ? PosColors.amber
                              : PosColors.danger,
                      fontFeatures: const [
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ],
              ],
            )
          : const Text(
              '—',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12.5,
                color: PosColors.mutedText,
              ),
            ),

      // Col 4: Recipe & Estimated Servings
      !hasRecipe
          ? Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 3,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF08A),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'Belum ada resep',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFA16207),
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${m.resep.length} bahan resep',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: PosColors.espresso,
                  ),
                ),
                if (servings != null) ...[
                  const SizedBox(height: 3),
                  if (servings <= 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: PosColors.danger.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'Bahan habis',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: PosColors.danger,
                        ),
                      ),
                    )
                  else if (servings <= 5)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: PosColors.amber.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Sisa $servings porsi',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: PosColors.amber,
                        ),
                      ),
                    )
                  else
                    Text(
                      'Estimasi $servings porsi',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: PosColors.mutedText,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ],
            ),

      // Col 5: Availability Toggle
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              m.isAvailable ? 'Tersedia' : 'Habis',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: m.isAvailable ? PosColors.sage : PosColors.danger,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Transform.scale(
            scale: 0.86,
            child: Switch(
              value: m.isAvailable,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: (v) => _toggleMenuAvailability(m, v),
            ),
          ),
        ],
      ),

      // Col 6: Actions
      Row(
        mainAxisAlignment: MainAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          PosIconActionButton.neutral(
            tooltip: 'Edit Menu & Resep',
            icon: Icons.edit_outlined,
            size: 34,
            iconSize: 17,
            onPressed: () => _openEditor(m),
          ),
          const SizedBox(width: 6),
          PosIconActionButton.remove(
            tooltip: 'Hapus',
            icon: Icons.delete_outline,
            size: 34,
            onPressed: () => _confirmDelete(m),
          ),
        ],
      ),
    ];
  }

  Widget _buildCompactMenuRow(
    MenuItemModel m, {
    required double hpp,
    required int? servings,
  }) {
    final hasRecipe = m.resep.isNotEmpty;
    final effectivePrice = m.hasDiscount ? m.hargaSetelahDiskon : m.harga;
    final marginPct = (hpp > 0 && effectivePrice > 0)
        ? ((effectivePrice - hpp) / effectivePrice * 100)
        : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildMenuThumbnail(m),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          m.nama,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: PosColors.espresso,
                          ),
                        ),
                        if (m.labelVisual.isNotEmpty)
                          _buildVisualLabelChip(m.labelVisual),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final cat in m.resolvedCategories)
                          CatalogCategoryBadge(
                            label: cat,
                            icon: widget.settings.iconForCategory(cat),
                            color: widget.settings.colorForCategory(cat),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    CurrencyFormatter.formatIdr(effectivePrice),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color:
                          m.hasDiscount ? PosColors.danger : PosColors.espresso,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (m.hasDiscount)
                    Text(
                      m.discountBadgeLabel,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: PosColors.danger,
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (hpp > 0)
                Text(
                  'HPP ${CurrencyFormatter.formatIdr(hpp)}${marginPct != null ? ' • Margin ${marginPct.toStringAsFixed(0)}%' : ''}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: PosColors.mutedText,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              Text(
                !hasRecipe
                    ? 'Belum ada resep'
                    : (servings != null && servings <= 0)
                        ? 'Bahan habis'
                        : '${m.resep.length} bahan resep${servings != null ? ' • Est. $servings porsi' : ''}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: !hasRecipe
                      ? const Color(0xFFA16207)
                      : (servings != null && servings <= 0)
                          ? PosColors.danger
                          : PosColors.mutedText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                m.isAvailable ? 'Tersedia' : 'Habis',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: m.isAvailable ? PosColors.sage : PosColors.danger,
                ),
              ),
              const SizedBox(width: 4),
              Transform.scale(
                scale: 0.86,
                child: Switch(
                  value: m.isAvailable,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: (v) => _toggleMenuAvailability(m, v),
                ),
              ),
              const Spacer(),
              PosIconActionButton.neutral(
                tooltip: 'Edit Menu & Resep',
                icon: Icons.edit_outlined,
                size: 34,
                iconSize: 17,
                onPressed: () => _openEditor(m),
              ),
              const SizedBox(width: 6),
              PosIconActionButton.remove(
                tooltip: 'Hapus',
                icon: Icons.delete_outline,
                size: 34,
                onPressed: () => _confirmDelete(m),
              ),
            ],
          ),
        ],
      ),
    );
  }
  Widget _buildVisualLabelChip(String label) {
    final lower = label.toLowerCase();
    final Color color = lower.contains('baru')
        ? PosColors.sage
        : lower.contains('best')
            ? PosColors.amber
            : lower.contains('barista')
                ? PosColors.espresso
                : PosColors.caramel;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _EditableCategoryEntry {
  _EditableCategoryEntry({
    required this.id,
    this.originalName,
    required this.nama,
    required this.useDrinkOptions,
    required this.iconKey,
    required this.colorValue,
  }) : controller = TextEditingController(text: nama);

  final String id;
  final String? originalName;
  final TextEditingController controller;
  String nama;
  bool useDrinkOptions;
  String iconKey;
  int colorValue;

  void dispose() => controller.dispose();
}

class _CategoryManagerResult {
  const _CategoryManagerResult({
    required this.categories,
    required this.renamedCategories,
  });

  final List<CatalogCategoryConfig> categories;
  final Map<String, String> renamedCategories;
}

class _CategoryManagerDialog extends StatefulWidget {
  const _CategoryManagerDialog({
    required this.initialCategories,
    required this.menus,
  });

  final List<CatalogCategoryConfig> initialCategories;
  final List<MenuItemModel> menus;

  @override
  State<_CategoryManagerDialog> createState() => _CategoryManagerDialogState();
}

class _CategoryManagerDialogState extends State<_CategoryManagerDialog> {
  late final List<_EditableCategoryEntry> _entries;
  final _newCatCtrl = TextEditingController();
  int _nextEntrySeq = 0;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _entries = widget.initialCategories
        .map(
          (c) => _EditableCategoryEntry(
            id: 'cat_${_nextEntrySeq++}',
            originalName: c.nama,
            nama: c.nama,
            useDrinkOptions: c.useDrinkOptions,
            iconKey: c.iconKey,
            colorValue: c.colorValue,
          ),
        )
        .toList();
  }

  @override
  void dispose() {
    for (final e in _entries) {
      e.dispose();
    }
    _newCatCtrl.dispose();
    super.dispose();
  }

  int _menuCountFor(_EditableCategoryEntry entry) {
    final targetName = entry.originalName ?? entry.nama;
    return widget.menus.where((m) => m.hasCategory(targetName)).length;
  }

  bool _existsCategoryName(String name, {int? exceptIdx}) {
    final target = name.trim().toLowerCase();
    for (int i = 0; i < _entries.length; i++) {
      if (i == exceptIdx) continue;
      if (_entries[i].nama.trim().toLowerCase() == target) return true;
    }
    return false;
  }

  void _addCategory() {
    final raw = _newCatCtrl.text.trim();
    if (raw.isEmpty) {
      setState(() => _errorMsg = 'Nama kategori tidak boleh kosong.');
      return;
    }
    if (raw.toLowerCase() == 'semua' || raw.toLowerCase() == 'diskon') {
      setState(() => _errorMsg = '"$raw" sudah dipakai sebagai filter sistem.');
      return;
    }
    if (_existsCategoryName(raw)) {
      setState(() => _errorMsg = 'Kategori "$raw" sudah ada.');
      return;
    }
    final colorPalette = CatalogCategoryConfig.colorPalette;
    final iconOptions = CatalogCategoryConfig.iconOptions;
    final nextColor = colorPalette[_entries.length % colorPalette.length];
    final nextIcon = iconOptions[_entries.length % iconOptions.length].key;
    setState(() {
      _entries.add(
        _EditableCategoryEntry(
          id: 'cat_${_nextEntrySeq++}',
          nama: raw,
          useDrinkOptions: false,
          iconKey: nextIcon,
          colorValue: nextColor,
        ),
      );
      _newCatCtrl.clear();
      _errorMsg = null;
    });
  }

  void _moveUp(int idx) {
    if (idx <= 0) return;
    setState(() {
      final item = _entries.removeAt(idx);
      _entries.insert(idx - 1, item);
    });
  }

  void _moveDown(int idx) {
    if (idx >= _entries.length - 1) return;
    setState(() {
      final item = _entries.removeAt(idx);
      _entries.insert(idx + 1, item);
    });
  }

  void _deleteEntry(int idx) {
    final entry = _entries[idx];
    final menuCount = _menuCountFor(entry);
    if (menuCount > 0) {
      setState(() {
        _errorMsg =
            'Kategori "${entry.nama}" masih dipakai $menuCount produk dan tidak bisa dihapus.';
      });
      return;
    }
    if (_entries.length <= 1) {
      setState(() => _errorMsg = 'Minimal harus ada 1 kategori katalog.');
      return;
    }
    late final _EditableCategoryEntry removed;
    setState(() {
      removed = _entries.removeAt(idx);
      _errorMsg = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  void _saveAll() {
    final seenLower = <String>{};
    for (int i = 0; i < _entries.length; i++) {
      final trimmed = _entries[i].controller.text.trim();
      if (trimmed.isEmpty) {
        setState(() => _errorMsg = 'Nama kategori tidak boleh kosong.');
        return;
      }
      final lower = trimmed.toLowerCase();
      if (lower == 'semua' || lower == 'diskon') {
        setState(
          () => _errorMsg = '"$trimmed" sudah dipakai sebagai filter sistem.',
        );
        return;
      }
      if (!seenLower.add(lower)) {
        setState(() => _errorMsg = 'Kategori "$trimmed" terduplikasi.');
        return;
      }
      _entries[i].nama = trimmed;
    }

    final renamed = <String, String>{};
    final configs = <CatalogCategoryConfig>[];
    for (final e in _entries) {
      configs.add(
        CatalogCategoryConfig(
          nama: e.nama.trim(),
          useDrinkOptions: e.useDrinkOptions,
          iconKey: e.iconKey,
          colorValue: e.colorValue,
        ),
      );
      if (e.originalName != null && e.originalName != e.nama.trim()) {
        renamed[e.originalName!] = e.nama.trim();
      }
    }
    Navigator.pop(
      context,
      _CategoryManagerResult(
        categories: configs,
        renamedCategories: renamed,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: PosColors.canvas,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 740),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kelola Kategori',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: PosColors.espresso,
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Ubah nama, ikon, dan warna kategori. Kategori yang masih dipakai produk tidak bisa dihapus.',
                          style: TextStyle(
                            fontSize: 13,
                            color: PosColors.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  PosIconActionButton.close(
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: ListView(
                  children: [
                    ..._entries.asMap().entries.map((mapEntry) {
                      final idx = mapEntry.key;
                      final entry = mapEntry.value;
                      final menuCount = _menuCountFor(entry);
                      final catColor = Color(entry.colorValue);
                      final catIcon =
                          CatalogCategoryConfig.resolveIcon(entry.iconKey);
                      return Container(
                        key: ValueKey(entry.id),
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: PosColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: catColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    catIcon,
                                    color: catColor,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: entry.controller,
                                    inputFormatters:
                                        InputValidators.maxLength(60),
                                    onChanged: (v) {
                                      entry.nama = v;
                                      if (_errorMsg != null) {
                                        setState(() => _errorMsg = null);
                                      }
                                    },
                                    decoration: InputDecoration(
                                      hintText: 'Nama kategori',
                                      isDense: true,
                                      filled: true,
                                      fillColor: Colors.white,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 11,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: const BorderSide(
                                          color: PosColors.border,
                                        ),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: const BorderSide(
                                          color: PosColors.border,
                                        ),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: BorderSide(
                                          color: catColor,
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                IconButton(
                                  tooltip: 'Naikkan urutan',
                                  visualDensity: VisualDensity.compact,
                                  onPressed:
                                      idx > 0 ? () => _moveUp(idx) : null,
                                  icon: Icon(
                                    Icons.arrow_upward_rounded,
                                    size: 18,
                                    color: idx > 0
                                        ? PosColors.espresso
                                        : Colors.grey.shade400,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Turunkan urutan',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: idx < _entries.length - 1
                                      ? () => _moveDown(idx)
                                      : null,
                                  icon: Icon(
                                    Icons.arrow_downward_rounded,
                                    size: 18,
                                    color: idx < _entries.length - 1
                                        ? PosColors.espresso
                                        : Colors.grey.shade400,
                                  ),
                                ),
                                IconButton(
                                  tooltip: menuCount > 0
                                      ? 'Dipakai $menuCount produk'
                                      : 'Hapus kategori',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => _deleteEntry(idx),
                                  icon: Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: menuCount > 0
                                        ? PosColors.danger.withValues(alpha: 0.45)
                                        : PosColors.danger,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                ...CatalogCategoryConfig.iconOptions.map((opt) {
                                  final selected = entry.iconKey == opt.key;
                                  return Tooltip(
                                    message: opt.label,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: () => setState(
                                        () => entry.iconKey = opt.key,
                                      ),
                                      child: Container(
                                        width: 38,
                                        height: 38,
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? catColor.withValues(alpha: 0.1)
                                              : Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                            color: selected
                                                ? catColor
                                                : PosColors.border,
                                            width: selected ? 1.8 : 1,
                                          ),
                                        ),
                                        child: Icon(
                                          opt.icon,
                                          size: 20,
                                          color: selected
                                              ? catColor
                                              : catColor.withValues(alpha: 0.78),
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                                const SizedBox(width: 4),
                                ...CatalogCategoryConfig.colorPalette
                                    .map((colorInt) {
                                  final swatch = Color(colorInt);
                                  final selected = entry.colorValue == colorInt;
                                  return InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: () => setState(
                                      () => entry.colorValue = colorInt,
                                    ),
                                    child: Container(
                                      width: 28,
                                      height: 28,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: swatch.withValues(
                                          alpha: selected ? 0.28 : 0.14,
                                        ),
                                        border: selected
                                            ? Border.all(
                                                color: swatch,
                                                width: 1.8,
                                              )
                                            : null,
                                      ),
                                      alignment: Alignment.center,
                                      child: Container(
                                        width: 20,
                                        height: 20,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: swatch,
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              '$menuCount produk',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: PosColors.mutedText,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 4),
                    Material(
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(color: PosColors.border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Tambah Kategori Baru',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _newCatCtrl,
                                    inputFormatters:
                                        InputValidators.maxLength(60),
                                    onSubmitted: (_) => _addCategory(),
                                    decoration: const InputDecoration(
                                      labelText: 'Nama Kategori',
                                      hintText:
                                          'Contoh: Matcha Series, Cold Brew',
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton.tonalIcon(
                                  onPressed: _addCategory,
                                  icon: const Icon(Icons.add_rounded, size: 18),
                                  label: const Text('Tambah'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_errorMsg != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _errorMsg!,
                    style: const TextStyle(
                      color: PosColors.danger,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Batal'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: _saveAll,
                    child: const Text('Simpan Kategori'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuEditorResult {
  const _MenuEditorResult({
    required this.menu,
    required this.addedCategories,
    this.addedTemplates = const [],
  });

  final MenuItemModel menu;
  final List<CatalogCategoryConfig> addedCategories;
  final List<MenuAddonOption> addedTemplates;
}

class _MenuEditorDialog extends StatefulWidget {
  const _MenuEditorDialog({
    this.existing,
    required this.inventory,
    this.allInventory = const [],
    required this.initialCategories,
    required this.settings,
    this.menus = const [],
    this.mediaRepo,
    this.initialMedia,
    this.onPickImage,
    this.activeBranchId = '',
  });

  final MenuItemModel? existing;
  final List<InventoryItem> inventory;
  final List<InventoryItem> allInventory;
  final List<CatalogCategoryConfig> initialCategories;
  final CafeSettings settings;
  final List<MenuItemModel> menus;
  final MediaRepository? mediaRepo;
  final List<MediaImageItem>? initialMedia;
  final ImageBase64Picker? onPickImage;
  final String activeBranchId;

  @override
  State<_MenuEditorDialog> createState() => _MenuEditorDialogState();
}

enum _MenuDiscountMode { none, persen, nominal }

class _EditableRequiredOptionRow {
  _EditableRequiredOptionRow({
    String nama = '',
    String hargaText = '0',
    this.inventoryItemId = '',
    this.namaBahan = '',
    String qtyText = '1',
    this.dineInPackagingInventoryItemId = '',
    this.dineInPackagingNamaBahan = '',
    this.takeawayPackagingInventoryItemId = '',
    this.takeawayPackagingNamaBahan = '',
    this.discountMode = _MenuDiscountMode.none,
    String discountText = '',
  })  : nameCtrl = TextEditingController(text: nama),
        priceCtrl = TextEditingController(text: hargaText),
        qtyCtrl = TextEditingController(text: qtyText),
        discountCtrl = TextEditingController(text: discountText);

  final TextEditingController nameCtrl;
  final TextEditingController priceCtrl;
  final TextEditingController qtyCtrl;
  final TextEditingController discountCtrl;
  _MenuDiscountMode discountMode;
  String inventoryItemId;
  String namaBahan;
  String dineInPackagingInventoryItemId;
  String dineInPackagingNamaBahan;
  String takeawayPackagingInventoryItemId;
  String takeawayPackagingNamaBahan;

  void dispose() {
    nameCtrl.dispose();
    priceCtrl.dispose();
    qtyCtrl.dispose();
    discountCtrl.dispose();
  }
}

class _EditableVariantDiscountRow {
  _EditableVariantDiscountRow({
    required this.variant,
    required this.discountMode,
    String discountText = '',
  }) : discountCtrl = TextEditingController(text: discountText);

  final MenuVariantOption variant;
  _MenuDiscountMode discountMode;
  final TextEditingController discountCtrl;

  void dispose() {
    discountCtrl.dispose();
  }
}

class _EditableRequiredGroupRow {
  _EditableRequiredGroupRow({
    required this.groupId,
    String displayName = '',
    List<_EditableRequiredOptionRow>? options,
  })  : displayCtrl = TextEditingController(text: displayName),
        options = options ?? [_EditableRequiredOptionRow()];

  final String groupId;
  final TextEditingController displayCtrl;
  final List<_EditableRequiredOptionRow> options;

  void dispose() {
    displayCtrl.dispose();
    for (final opt in options) {
      opt.dispose();
    }
  }
}

enum _MenuPackagingMode {
  none,
  takeaway,
  bothSame,
  separate,
}

class _PackagingSlot {
  _PackagingSlot({
    this.dineInId = '',
    this.dineInName = '',
    this.takeawayId = '',
    this.takeawayName = '',
    this.isAvailable = true,
  });

  String dineInId;
  String dineInName;
  String takeawayId;
  String takeawayName;
  bool isAvailable;
}

class _MenuEditorDialogState extends State<_MenuEditorDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _discountCtrl;
  late final TextEditingController _addonNameCtrl;
  late final TextEditingController _addonPriceCtrl;
  late final TextEditingController _addonQtyCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _imgCtrl;
  late final TextEditingController _qtyCtrl;

  late List<CatalogCategoryConfig> _categories;
  final List<CatalogCategoryConfig> _addedCategories = [];
  late List<String> _selectedCategories;
  late String _labelVisual;
  late final List<_EditableRequiredGroupRow> _requiredGroupRows = [];
  _MenuPackagingMode _packagingMode = _MenuPackagingMode.none;
  final Set<String> _packagingGroupIds = {};
  bool _packagingGroupTouched = false;
  final Map<String, _PackagingSlot> _packagingMatrix = {};
  final _PackagingSlot _defaultPackagingSlot = _PackagingSlot();
  late Set<String> _enabledAddonGroupIds;
  late List<MenuAddonOption> _addons;
  late List<MenuAddonOption> _availableTemplates;
  final List<MenuAddonOption> _addedTemplates = [];
  bool _saveCustomAsTemplate = true;
  late bool _isAvailable;
  late String _branchId;
  late _MenuDiscountMode _discountMode;
  bool _perSizeDiscount = false;
  final List<_EditableVariantDiscountRow> _variantDiscountRows = [];
  late List<RecipeIngredient> _recipes;
  String? _selectedInvId;
  String _addonInvId = '';
  String? _formError;

  List<InventoryItem> get _scopedInventory {
    final cleanBranch = _branchId.trim();
    if (cleanBranch.isNotEmpty && widget.allInventory.isNotEmpty) {
      return widget.allInventory
          .where(
            (inv) => inv.belongsToBranch(
              cleanBranch,
              defaultBranchId: widget.settings.primaryBranchId,
            ),
          )
          .toList();
    }
    return widget.inventory;
  }

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _categories = List<CatalogCategoryConfig>.from(widget.initialCategories);
    if (_categories.isEmpty) {
      _categories.addAll(CatalogCategoryConfig.defaults);
    }

    final existingCategories = e?.resolvedCategories ?? const <String>[];
    for (final catName in existingCategories) {
      final clean = catName.trim();
      if (clean.isEmpty) continue;
      if (!_categories.any(
          (c) => c.nama.trim().toLowerCase() == clean.toLowerCase())) {
        _categories.add(
          CatalogCategoryConfig(nama: clean, useDrinkOptions: true),
        );
      }
    }

    _nameCtrl = TextEditingController(text: e?.nama ?? '');
    final initialPrice = (e != null && e.harga > 0)
        ? e.harga
        : ((e?.variants?.isNotEmpty ?? false) ? e!.variants!.first.harga : 0);
    _priceCtrl = TextEditingController(
      text: initialPrice > 0 ? initialPrice.round().toString() : '',
    );
    _addonNameCtrl = TextEditingController();
    _addonPriceCtrl = TextEditingController(text: '0');
    _addonQtyCtrl = TextEditingController(text: '1');
    _descCtrl = TextEditingController(text: e?.deskripsi ?? '');
    _imgCtrl = TextEditingController(text: e?.gambarUrl ?? '');
    _qtyCtrl = TextEditingController(text: '1');

    if (e != null && e.diskonNilai > 0) {
      _discountMode = e.diskonTipe == PromoType.nominal
          ? _MenuDiscountMode.nominal
          : _MenuDiscountMode.persen;
      _discountCtrl = TextEditingController(
        text: CurrencyFormatter.formatNumber(e.diskonNilai),
      );
    } else {
      _discountMode = _MenuDiscountMode.none;
      _discountCtrl = TextEditingController();
    }

    _selectedCategories = existingCategories.isNotEmpty
        ? List<String>.from(existingCategories)
        : [_categories.first.nama];
    _labelVisual = e?.labelVisual.trim() ?? '';

    if (e != null) {
      final legacyTakeawayId = e.takeawayPackagingInventoryItemId.trim();
      final legacyTakeawayName = e.takeawayPackagingNamaBahan.trim();
      final firstVariant =
          (e.variants?.isNotEmpty ?? false) ? e.variants!.first : null;
      _defaultPackagingSlot.dineInId =
          firstVariant?.effectiveDineInPackagingId ?? '';
      _defaultPackagingSlot.dineInName =
          firstVariant?.effectiveDineInPackagingName ?? '';
      final firstTakeId = firstVariant?.effectiveTakeawayPackagingId ?? '';
      _defaultPackagingSlot.takeawayId =
          firstTakeId.isNotEmpty ? firstTakeId : legacyTakeawayId;
      _defaultPackagingSlot.takeawayName = firstTakeId.isNotEmpty
          ? (firstVariant?.effectiveTakeawayPackagingName ?? '')
          : legacyTakeawayName;
    }

    if (e != null && (e.variants?.length ?? 0) > 1) {
      for (final v in e.variants!) {
        final mode = v.hasVariantDiscount
            ? (v.diskonTipe == PromoType.nominal
                ? _MenuDiscountMode.nominal
                : _MenuDiscountMode.persen)
            : _MenuDiscountMode.none;
        _variantDiscountRows.add(
          _EditableVariantDiscountRow(
            variant: v,
            discountMode: mode,
            discountText: v.hasVariantDiscount
                ? CurrencyFormatter.formatNumber(v.diskonNilai)
                : '',
          ),
        );
      }
    }
    _perSizeDiscount = e?.hasSizeSpecificDiscount ?? false;

    for (final group in e?.requiredGroups ?? const <AddonGroupTemplate>[]) {
      _requiredGroupRows.add(
        _EditableRequiredGroupRow(
          groupId: group.groupId.isNotEmpty
              ? group.groupId
              : 'req_${_requiredGroupRows.length + 1}',
          displayName: group.judul,
          options: group.options
              .map(
                (opt) => _EditableRequiredOptionRow(
                  nama: opt.nama,
                  hargaText: opt.harga > 0 ? opt.harga.round().toString() : '0',
                  inventoryItemId: opt.inventoryItemId,
                  namaBahan: opt.namaBahan,
                  qtyText: opt.jumlahPakai > 0
                      ? _formatRecipeQty(opt.jumlahPakai)
                      : '1',
                  dineInPackagingInventoryItemId:
                      opt.dineInPackagingInventoryItemId,
                  dineInPackagingNamaBahan: opt.dineInPackagingNamaBahan,
                  takeawayPackagingInventoryItemId:
                      opt.takeawayPackagingInventoryItemId,
                  takeawayPackagingNamaBahan: opt.takeawayPackagingNamaBahan,
                  discountMode: opt.hasOptionDiscount
                      ? (opt.diskonTipe == PromoType.nominal
                          ? _MenuDiscountMode.nominal
                          : _MenuDiscountMode.persen)
                      : _MenuDiscountMode.none,
                  discountText: opt.hasOptionDiscount
                      ? CurrencyFormatter.formatNumber(opt.diskonNilai)
                      : '',
                ),
              )
              .toList(),
        ),
      );
    }

    _initPackagingStateFromExisting(e);

    _enabledAddonGroupIds = Set<String>.from(e?.addonGroupIds ?? const []);
    _availableTemplates =
        List<MenuAddonOption>.from(widget.settings.allAddonTemplates);
    _addons = List<MenuAddonOption>.from(
      e?.customAddons ?? const <MenuAddonOption>[],
    );
    _isAvailable = e?.isAvailable ?? true;
    final existingBranch = e?.branchId.trim() ?? '';
    // Default otomatis Global ('') untuk produk baru; produk lama tetap menjaga cabangnya.
    _branchId = existingBranch;
    _recipes = List<RecipeIngredient>.from(e?.resep ?? const []);
    if (_scopedInventory.isNotEmpty) {
      final bahanBakuItems = _inventoryForCategory(InventoryCategory.bahanBaku);
      _selectedInvId =
          bahanBakuItems.isNotEmpty ? bahanBakuItems.first.itemId : null;
    }
  }

  String _canonicalizeIdForMenu(String rawId) {
    final clean = rawId.trim();
    if (clean.isEmpty || _branchId.trim().isNotEmpty) return clean;
    final matched = InventoryItem.findMatch(_scopedInventory, clean) ??
        InventoryItem.findMatch(widget.allInventory, clean);
    return matched?.canonicalId ?? clean;
  }

  String _resolveDropdownInvId(String savedId) {
    final clean = savedId.trim();
    if (clean.isEmpty) return '';
    final matched = InventoryItem.findMatch(_scopedInventory, clean);
    return matched?.itemId ?? '';
  }

  /// Strictly filters [_scopedInventory] to [category]. If [includeItemId]
  /// belongs to an already-saved legacy menu referencing another category,
  /// only that single item is appended so the dropdown stays valid.
  List<InventoryItem> _inventoryForCategory(
    InventoryCategory category, {
    String includeItemId = '',
  }) {
    final source = _scopedInventory;
    final filtered = source.where((i) => i.kategori == category).toList();
    final cleanId = includeItemId.trim();
    if (cleanId.isNotEmpty && !filtered.any((i) => i.itemId == cleanId)) {
      final matched = InventoryItem.findMatch(source, cleanId);
      if (matched != null && !filtered.any((i) => i.itemId == matched.itemId)) {
        filtered.add(matched);
      }
    }
    return filtered;
  }

  SearchableKeywordOption<String> _buildInventoryKeywordOption(
    InventoryItem inv,
    InventoryCategory preferred,
  ) {
    final suffix = inv.kategori == preferred ? '' : ' • ${inv.kategori.label}';
    return SearchableKeywordOption<String>(
      value: inv.itemId,
      label: '${inv.namaBahan} (${inv.satuan})$suffix',
      subtitle: inv.namaBrand.isNotEmpty ? inv.namaBrand : null,
      keywords: [inv.namaBahan, inv.namaBrand, inv.satuan],
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _priceCtrl.dispose();
    _discountCtrl.dispose();
    for (final group in _requiredGroupRows) {
      group.dispose();
    }
    for (final row in _variantDiscountRows) {
      row.dispose();
    }
    _addonNameCtrl.dispose();
    _addonPriceCtrl.dispose();
    _addonQtyCtrl.dispose();
    _descCtrl.dispose();
    _imgCtrl.dispose();
    _qtyCtrl.dispose();
    super.dispose();
  }

  String _formatRecipeQty(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  String _unitFor(String invId) {
    final matched = InventoryItem.findMatch(_scopedInventory, invId) ??
        InventoryItem.findMatch(widget.allInventory, invId);
    return matched?.satuan ?? '';
  }

  double get _parsedPrice => InputValidators.parseRupiah(_priceCtrl.text) ?? 0;

  List<AddonGroupTemplate> get _parsedRequiredGroups {
    final activePackGroups = _activePackagingGroups;
    final singlePackGroupId = _packagingMode != _MenuPackagingMode.none &&
            activePackGroups.length == 1
        ? activePackGroups.first.groupId
        : '';
    final result = <AddonGroupTemplate>[];
    for (int i = 0; i < _requiredGroupRows.length; i++) {
      final group = _requiredGroupRows[i];
      final display = group.displayCtrl.text.trim();
      if (display.isEmpty) continue;
      final groupId = group.groupId.isNotEmpty ? group.groupId : 'req_${i + 1}';
      final options = <MenuAddonOption>[];
      for (final opt in group.options) {
        final nama = opt.nameCtrl.text.trim();
        if (nama.isEmpty) continue;
        final harga = InputValidators.parseRupiah(opt.priceCtrl.text) ?? 0;
        final invId = opt.inventoryItemId.trim();
        final qty = InputValidators.parseDecimal(opt.qtyCtrl.text) ?? 0;
        String dineId = '';
        String dineName = '';
        String takeId = '';
        String takeName = '';
        if (singlePackGroupId.isNotEmpty && singlePackGroupId == groupId) {
          final slot = _packagingMatrix[_packagingComboKey(
            activePackGroups,
            {groupId: nama},
          )];
          if (slot != null) {
            final resolved = _resolveSlotForSave(slot);
            dineId = resolved.dineId;
            dineName = resolved.dineName;
            takeId = resolved.takeId;
            takeName = resolved.takeName;
          }
        }
        final optDiscVal = _perSizeDiscount &&
                opt.discountMode != _MenuDiscountMode.none
            ? (opt.discountMode == _MenuDiscountMode.nominal
                ? (InputValidators.parseRupiah(opt.discountCtrl.text) ?? 0)
                : (InputValidators.parseDecimal(opt.discountCtrl.text) ?? 0))
            : 0.0;
        final optDiscTipe = opt.discountMode == _MenuDiscountMode.nominal
            ? PromoType.nominal
            : PromoType.persen;
        options.add(
          MenuAddonOption(
            nama: nama,
            harga: harga,
            inventoryItemId:
                invId.isNotEmpty ? _canonicalizeIdForMenu(invId) : '',
            namaBahan: invId.isNotEmpty ? opt.namaBahan : '',
            jumlahPakai: invId.isNotEmpty && qty > 0 ? qty : 0,
            dineInPackagingInventoryItemId:
                dineId.isNotEmpty ? _canonicalizeIdForMenu(dineId) : '',
            dineInPackagingNamaBahan: dineId.isNotEmpty ? dineName : '',
            dineInPackagingQty: 1,
            takeawayPackagingInventoryItemId:
                takeId.isNotEmpty ? _canonicalizeIdForMenu(takeId) : '',
            takeawayPackagingNamaBahan: takeId.isNotEmpty ? takeName : '',
            takeawayPackagingQty: 1,
            diskonTipe: optDiscTipe,
            diskonNilai: optDiscVal > 0 ? optDiscVal : 0,
          ),
        );
      }
      if (options.isEmpty) continue;
      result.add(
        AddonGroupTemplate(
          groupId: groupId,
          judul: display,
          allowMultiple: false,
          isRequired: true,
          showAtTop: true,
          options: options,
        ),
      );
    }
    return result;
  }

  InventoryItem? _findScopedInventory(List<String> keys) {
    for (final item in _scopedInventory) {
      final lower = item.namaBahan.toLowerCase();
      if (keys.any(lower.contains)) return item;
    }
    return null;
  }

  void _addCustomRequiredGroup() {
    setState(() {
      _requiredGroupRows.add(
        _EditableRequiredGroupRow(
          groupId: 'req_${DateTime.now().microsecondsSinceEpoch}',
        ),
      );
    });
  }

  void _addTemperaturePresetGroup() {
    if (_requiredGroupRows.any(
      (g) => g.displayCtrl.text.trim().toLowerCase() == 'temperatur',
    )) {
      return;
    }
    final esBatu = _findScopedInventory(const ['es batu']);
    setState(() {
      _requiredGroupRows.add(
        _EditableRequiredGroupRow(
          groupId: 'req_temperatur',
          displayName: 'Temperatur',
          options: [
            _EditableRequiredOptionRow(
              nama: 'Ice',
              hargaText: '0',
              inventoryItemId: esBatu?.itemId ?? '',
              namaBahan: esBatu?.namaBahan ?? '',
              qtyText: esBatu != null ? '100' : '1',
            ),
            _EditableRequiredOptionRow(nama: 'Hot', hargaText: '0'),
          ],
        ),
      );
    });
  }

  void _addSizePresetGroup() {
    if (_requiredGroupRows.any(
      (g) => g.displayCtrl.text.trim().toLowerCase() == 'ukuran',
    )) {
      return;
    }
    final cup16 = _findScopedInventory(const ['16oz', 'iced pet 16']);
    final cup18 = _findScopedInventory(const ['18oz', 'medium']);
    final cup22 = _findScopedInventory(const ['22oz', 'iced pet 22']);
    setState(() {
      _requiredGroupRows.add(
        _EditableRequiredGroupRow(
          groupId: 'req_ukuran',
          displayName: 'Ukuran',
          options: [
            _EditableRequiredOptionRow(nama: 'Regular', hargaText: '0'),
            _EditableRequiredOptionRow(nama: 'Medium', hargaText: '3000'),
            _EditableRequiredOptionRow(nama: 'Large', hargaText: '5000'),
          ],
        ),
      );
      if (cup16 != null || cup18 != null || cup22 != null) {
        if (_packagingMode == _MenuPackagingMode.none) {
          _packagingMode = _MenuPackagingMode.bothSame;
        }
        if (!_packagingGroupTouched && _packagingGroupIds.isEmpty) {
          _packagingGroupIds.add('req_ukuran');
        }
        if (_packagingGroupIds.length == 1 &&
            _packagingGroupIds.contains('req_ukuran')) {
          void seedSlot(String optName, InventoryItem? cup) {
            if (cup == null) return;
            _packagingMatrix['req_ukuran:${optName.toLowerCase()}'] =
                _PackagingSlot(
              dineInId: cup.itemId,
              dineInName: cup.namaBahan,
              takeawayId: cup.itemId,
              takeawayName: cup.namaBahan,
            );
          }

          seedSlot('Regular', cup16);
          seedSlot('Medium', cup18);
          seedSlot('Large', cup22);
        }
      }
    });
  }

  Widget _buildRequiredCustomerGroupsSectionCard() {
    final allStock = _scopedInventory;
    final hasTempPreset = _requiredGroupRows.any(
      (g) => g.displayCtrl.text.trim().toLowerCase() == 'temperatur',
    );
    final hasSizePreset = _requiredGroupRows.any(
      (g) => g.displayCtrl.text.trim().toLowerCase() == 'ukuran',
    );
    return _buildSectionCard(
      icon: Icons.tune_rounded,
      title: 'Varian',
      subtitle:
          'Pilihan wajib customer per produk (mis. Ukuran, Temperatur, Beans, Level Gula).',
      trailing: _requiredGroupRows.isNotEmpty
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: PosColors.espresso,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '${_requiredGroupRows.length} grup',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _addCustomRequiredGroup,
                style: OutlinedButton.styleFrom(
                  backgroundColor: PosColors.sidebarActive,
                  foregroundColor: PosColors.caramel,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  side: BorderSide(
                    color: PosColors.caramel.withValues(alpha: 0.35),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Tambah Grup Pilihan'),
              ),
              OutlinedButton.icon(
                onPressed: hasTempPreset ? null : _addTemperaturePresetGroup,
                style: OutlinedButton.styleFrom(
                  backgroundColor:
                      hasTempPreset ? PosColors.softCream : Colors.white,
                  foregroundColor:
                      hasTempPreset ? PosColors.mutedText : PosColors.espresso,
                  disabledBackgroundColor: PosColors.softCream,
                  disabledForegroundColor: PosColors.mutedText,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  side: const BorderSide(color: PosColors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                icon: Icon(
                  hasTempPreset
                      ? Icons.check_rounded
                      : Icons.thermostat_rounded,
                  size: 15,
                ),
                label: Text(hasTempPreset ? 'Temperatur' : 'Tambah Temperatur'),
              ),
              OutlinedButton.icon(
                onPressed: hasSizePreset ? null : _addSizePresetGroup,
                style: OutlinedButton.styleFrom(
                  backgroundColor:
                      hasSizePreset ? PosColors.softCream : Colors.white,
                  foregroundColor:
                      hasSizePreset ? PosColors.mutedText : PosColors.espresso,
                  disabledBackgroundColor: PosColors.softCream,
                  disabledForegroundColor: PosColors.mutedText,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  side: const BorderSide(color: PosColors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                icon: Icon(
                  hasSizePreset
                      ? Icons.check_rounded
                      : Icons.straighten_rounded,
                  size: 15,
                ),
                label: Text(hasSizePreset ? 'Ukuran' : 'Tambah Ukuran'),
              ),
            ],
          ),
          if (_requiredGroupRows.isEmpty) ...[
            const SizedBox(height: 10),
            const Text(
              'Belum ada varian wajib. Klik "Tambah Grup Pilihan" atau pilih preset Temperatur / Ukuran.',
              style: TextStyle(fontSize: 12, color: PosColors.mutedText),
            ),
          ] else ...[
            const SizedBox(height: 12),
            ..._requiredGroupRows.asMap().entries.map((groupEntry) {
              final gIdx = groupEntry.key;
              final group = groupEntry.value;
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFAF7F2),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: PosColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: PosColors.espresso,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Grup ${gIdx + 1} • Pilih 1',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const Spacer(),
                        PosIconActionButton.remove(
                          tooltip: 'Hapus grup pilihan',
                          onPressed: () {
                            late final _EditableRequiredGroupRow removed;
                            setState(() {
                              removed = _requiredGroupRows.removeAt(gIdx);
                            });
                            WidgetsBinding.instance.addPostFrameCallback(
                              (_) => removed.dispose(),
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: group.displayCtrl,
                      inputFormatters: InputValidators.maxLength(40),
                      onChanged: (_) => setState(() => _formError = null),
                      decoration: _cleanInputDecoration(
                        labelText: 'Nama Display',
                        hintText: 'mis. Ukuran, Temperatur, Beans, Sugar Level',
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...group.options.asMap().entries.map((optEntry) {
                      final oIdx = optEntry.key;
                      final opt = optEntry.value;
                      final validInv = _resolveDropdownInvId(opt.inventoryItemId);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (oIdx > 0)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 10),
                              child: Divider(
                                height: 1,
                                color: PosColors.border,
                              ),
                            ),
                          Row(
                            children: [
                              Expanded(
                                flex: 5,
                                child: TextField(
                                  controller: opt.nameCtrl,
                                  inputFormatters:
                                      InputValidators.maxLength(40),
                                  onChanged: (_) =>
                                      setState(() => _formError = null),
                                  decoration: _cleanInputDecoration(
                                    labelText: 'Opsi ${oIdx + 1}',
                                    hintText: 'mis. Regular / Ice / Hot',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 4,
                                child: TextField(
                                  controller: opt.priceCtrl,
                                  inputFormatters:
                                      InputValidators.integerOnly(),
                                  keyboardType: TextInputType.number,
                                  decoration: _cleanInputDecoration(
                                    labelText: 'Harga + (0 = Gratis)',
                                    prefixText: 'Rp ',
                                  ),
                                ),
                              ),
                              if (group.options.length > 1) ...[
                                const SizedBox(width: 8),
                                PosIconActionButton.remove(
                                  tooltip: 'Hapus opsi',
                                  icon: Icons.close_rounded,
                                  onPressed: () {
                                    late final _EditableRequiredOptionRow removed;
                                    setState(() {
                                      removed = group.options.removeAt(oIdx);
                                    });
                                    WidgetsBinding.instance
                                        .addPostFrameCallback(
                                      (_) => removed.dispose(),
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                          if (allStock.isNotEmpty || validInv.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Builder(
                              builder: (context) {
                                final bahanItems = _inventoryForCategory(
                                  InventoryCategory.bahanBaku,
                                  includeItemId: validInv,
                                );
                                return Row(
                                  children: [
                                    Expanded(
                                      flex: 5,
                                      child: SearchableKeywordDropdown<String>(
                                        value: validInv,
                                        decoration: _cleanInputDecoration(
                                          labelText: 'Potong Bahan (Opsional)',
                                          hintText:
                                              'Ketik mis. Be untuk Beans...',
                                        ),
                                        options: [
                                          const SearchableKeywordOption<String>(
                                            value: '',
                                            label: 'Tanpa potong bahan',
                                            isPlaceholder: true,
                                          ),
                                          ...bahanItems.map(
                                            (inv) =>
                                                _buildInventoryKeywordOption(
                                              inv,
                                              InventoryCategory.bahanBaku,
                                            ),
                                          ),
                                        ],
                                        onChanged: (v) {
                                          if (v == null) return;
                                          setState(() {
                                            opt.inventoryItemId = v;
                                            opt.namaBahan =
                                                _inventoryNameById(v);
                                          });
                                        },
                                      ),
                                    ),
                                    if (validInv.isNotEmpty) ...[
                                      const SizedBox(width: 8),
                                      SizedBox(
                                        width: 88,
                                        child: TextField(
                                          controller: opt.qtyCtrl,
                                          inputFormatters:
                                              InputValidators.unsignedDecimal(),
                                          keyboardType: const TextInputType
                                              .numberWithOptions(
                                            decimal: true,
                                          ),
                                          decoration: _cleanInputDecoration(
                                            labelText: 'Takaran',
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                );
                              },
                            ),
                          ],
                        ],
                      );
                    }),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: PosColors.caramel,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                        ),
                        onPressed: () => setState(() {
                          group.options.add(_EditableRequiredOptionRow());
                        }),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text(
                          'Tambah Opsi',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  _MenuPackagingMode _detectPackagingMode(Iterable<_PackagingSlot> slots) {
    bool hasAnyDine = false;
    bool hasAnyTake = false;
    bool hasDiff = false;
    for (final s in slots) {
      final d = s.dineInId.trim();
      final t = s.takeawayId.trim();
      if (d.isNotEmpty) hasAnyDine = true;
      if (t.isNotEmpty) hasAnyTake = true;
      if (d.isNotEmpty && d != t) hasDiff = true;
    }
    if (!hasAnyDine && !hasAnyTake) return _MenuPackagingMode.none;
    if (hasDiff) return _MenuPackagingMode.separate;
    if (hasAnyDine && hasAnyTake) return _MenuPackagingMode.bothSame;
    return _MenuPackagingMode.takeaway;
  }

  void _initPackagingStateFromExisting(MenuItemModel? e) {
    if (e == null) {
      _packagingMode = _MenuPackagingMode.none;
      return;
    }
    final validGroupIds = _requiredGroupRows.map((g) => g.groupId).toSet();
    final comboRules = e.requiredCombinationRules;
    if (comboRules.isNotEmpty) {
      for (final rule in comboRules) {
        for (final gId in rule.selections.keys) {
          if (validGroupIds.contains(gId)) {
            _packagingGroupIds.add(gId);
          }
        }
      }
      final activeGroups = _activePackagingGroups;
      if (activeGroups.isNotEmpty) {
        _packagingGroupTouched = true;
        final loadedSlots = <_PackagingSlot>[];
        for (final rule in comboRules) {
          final key = _packagingComboKey(activeGroups, rule.selections);
          final slot = _PackagingSlot(
            dineInId: rule.dineInPackagingInventoryItemId,
            dineInName: rule.dineInPackagingNamaBahan,
            takeawayId: rule.takeawayPackagingInventoryItemId,
            takeawayName: rule.takeawayPackagingNamaBahan,
            isAvailable: rule.isAvailable,
          );
          _packagingMatrix[key] = slot;
          loadedSlots.add(slot);
        }
        _packagingMode = _detectPackagingMode(loadedSlots);
        return;
      }
    }

    final optionSlots = <_PackagingSlot>[];
    for (final g in _requiredGroupRows) {
      final hasOptPack = g.options.any(
        (o) =>
            o.dineInPackagingInventoryItemId.trim().isNotEmpty ||
            o.takeawayPackagingInventoryItemId.trim().isNotEmpty,
      );
      if (hasOptPack) {
        _packagingGroupIds.add(g.groupId);
        _packagingGroupTouched = true;
        for (final o in g.options) {
          final nama = o.nameCtrl.text.trim();
          if (nama.isEmpty) continue;
          final slot = _PackagingSlot(
            dineInId: o.dineInPackagingInventoryItemId,
            dineInName: o.dineInPackagingNamaBahan,
            takeawayId: o.takeawayPackagingInventoryItemId,
            takeawayName: o.takeawayPackagingNamaBahan,
          );
          _packagingMatrix['${g.groupId}:${nama.toLowerCase()}'] = slot;
          optionSlots.add(slot);
        }
      }
    }
    if (optionSlots.isNotEmpty) {
      _packagingMode = _detectPackagingMode(optionSlots);
      return;
    }

    _packagingMode = _detectPackagingMode([_defaultPackagingSlot]);
  }

  List<({String groupId, String title, List<String> options})>
      get _combinableRequiredGroups {
    final out = <({String groupId, String title, List<String> options})>[];
    for (int i = 0; i < _requiredGroupRows.length; i++) {
      final g = _requiredGroupRows[i];
      final title = g.displayCtrl.text.trim().isNotEmpty
          ? g.displayCtrl.text.trim()
          : 'Grup ${i + 1}';
      final opts = g.options
          .map((o) => o.nameCtrl.text.trim())
          .where((n) => n.isNotEmpty)
          .toList();
      if (opts.isNotEmpty) {
        out.add((groupId: g.groupId, title: title, options: opts));
      }
    }
    return out;
  }

  List<({String groupId, String title, List<String> options})>
      get _activePackagingGroups {
    final all = _combinableRequiredGroups;
    return all.where((g) => _packagingGroupIds.contains(g.groupId)).toList();
  }

  String _packagingComboKey(
    List<({String groupId, String title, List<String> options})> activeGroups,
    Map<String, String> selections,
  ) {
    return activeGroups
        .map(
          (g) =>
              '${g.groupId}:${(selections[g.groupId] ?? '').trim().toLowerCase()}',
        )
        .join('|');
  }

  List<Map<String, String>> _buildPackagingCombinations(
    List<({String groupId, String title, List<String> options})> activeGroups,
  ) {
    if (activeGroups.isEmpty) return const [];
    List<Map<String, String>> combos = [const {}];
    for (final g in activeGroups) {
      final next = <Map<String, String>>[];
      for (final prefix in combos) {
        for (final opt in g.options) {
          next.add({...prefix, g.groupId: opt});
          if (next.length >= 30) break;
        }
        if (next.length >= 30) break;
      }
      combos = next;
    }
    return combos;
  }

  ({String dineId, String dineName, String takeId, String takeName})
      _resolveSlotForSave(_PackagingSlot slot) {
    switch (_packagingMode) {
      case _MenuPackagingMode.none:
        return (dineId: '', dineName: '', takeId: '', takeName: '');
      case _MenuPackagingMode.takeaway:
        return (
          dineId: '',
          dineName: '',
          takeId: slot.takeawayId.trim(),
          takeName: slot.takeawayName.trim(),
        );
      case _MenuPackagingMode.bothSame:
        final id = slot.takeawayId.trim().isNotEmpty
            ? slot.takeawayId.trim()
            : slot.dineInId.trim();
        final name = slot.takeawayId.trim().isNotEmpty
            ? slot.takeawayName.trim()
            : slot.dineInName.trim();
        return (dineId: id, dineName: name, takeId: id, takeName: name);
      case _MenuPackagingMode.separate:
        return (
          dineId: slot.dineInId.trim(),
          dineName: slot.dineInName.trim(),
          takeId: slot.takeawayId.trim(),
          takeName: slot.takeawayName.trim(),
        );
    }
  }

  List<RequiredCombinationPackagingRule> get _parsedCombinationRules {
    if (_packagingMode == _MenuPackagingMode.none) return const [];
    final activeGroups = _activePackagingGroups;
    if (activeGroups.length < 2) return const [];
    final combos = _buildPackagingCombinations(activeGroups);
    final result = <RequiredCombinationPackagingRule>[];
    for (final combo in combos) {
      final key = _packagingComboKey(activeGroups, combo);
      final slot = _packagingMatrix[key];
      if (slot == null) continue;
      final resolved = _resolveSlotForSave(slot);
      if (resolved.dineId.isEmpty &&
          resolved.takeId.isEmpty &&
          slot.isAvailable) {
        continue;
      }
      result.add(
        RequiredCombinationPackagingRule(
          selections: combo,
          isAvailable: slot.isAvailable,
          dineInPackagingInventoryItemId: resolved.dineId.isNotEmpty
              ? _canonicalizeIdForMenu(resolved.dineId)
              : '',
          dineInPackagingNamaBahan:
              resolved.dineId.isNotEmpty ? resolved.dineName : '',
          dineInPackagingQty: 1,
          takeawayPackagingInventoryItemId: resolved.takeId.isNotEmpty
              ? _canonicalizeIdForMenu(resolved.takeId)
              : '',
          takeawayPackagingNamaBahan:
              resolved.takeId.isNotEmpty ? resolved.takeName : '',
          takeawayPackagingQty: 1,
        ),
      );
    }
    return result;
  }

  void _selectPackagingMode(_MenuPackagingMode mode) {
    setState(() {
      _packagingMode = mode;
      if (mode != _MenuPackagingMode.none &&
          !_packagingGroupTouched &&
          _packagingGroupIds.isEmpty) {
        final groups = _combinableRequiredGroups;
        for (final g in groups.take(2)) {
          _packagingGroupIds.add(g.groupId);
        }
      }
    });
  }

  Widget _buildPackagingDropdown({
    required String value,
    required String placeholder,
    String? label,
    required ValueChanged<String> onChanged,
  }) {
    final validId = _resolveDropdownInvId(value);
    final items = _inventoryForCategory(
      InventoryCategory.kemasan,
      includeItemId: validId,
    );
    return SearchableKeywordDropdown<String>(
      value: validId,
      decoration: _cleanInputDecoration(
        labelText: label,
        hintText: 'Ketik mis. Cup...',
        fillColor: Colors.white,
      ),
      options: [
        SearchableKeywordOption<String>(
          value: '',
          label: placeholder,
          isPlaceholder: true,
        ),
        ...items.map(
          (inv) =>
              _buildInventoryKeywordOption(inv, InventoryCategory.kemasan),
        ),
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }

  Widget _buildPackagingSlotInputs(_PackagingSlot slot) {
    if (_packagingMode == _MenuPackagingMode.takeaway) {
      return _buildPackagingDropdown(
        value: slot.takeawayId,
        placeholder: 'Pilih kemasan takeaway',
        onChanged: (v) => setState(() {
          slot.takeawayId = v;
          slot.takeawayName = _inventoryNameById(v);
        }),
      );
    }
    if (_packagingMode == _MenuPackagingMode.bothSame) {
      final current =
          slot.takeawayId.isNotEmpty ? slot.takeawayId : slot.dineInId;
      return _buildPackagingDropdown(
        value: current,
        placeholder: 'Pilih kemasan',
        onChanged: (v) => setState(() {
          final name = _inventoryNameById(v);
          slot.dineInId = v;
          slot.dineInName = name;
          slot.takeawayId = v;
          slot.takeawayName = name;
        }),
      );
    }
    final dineDrop = _buildPackagingDropdown(
      value: slot.dineInId,
      placeholder: 'Tanpa Dine-In',
      label: 'Dine-In',
      onChanged: (v) => setState(() {
        slot.dineInId = v;
        slot.dineInName = _inventoryNameById(v);
      }),
    );
    final takeDrop = _buildPackagingDropdown(
      value: slot.takeawayId,
      placeholder: 'Tanpa Takeaway',
      label: 'Takeaway',
      onChanged: (v) => setState(() {
        slot.takeawayId = v;
        slot.takeawayName = _inventoryNameById(v);
      }),
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth >= 360) {
          return Row(
            children: [
              Expanded(child: dineDrop),
              const SizedBox(width: 8),
              Expanded(child: takeDrop),
            ],
          );
        }
        return Column(
          children: [
            dineDrop,
            const SizedBox(height: 8),
            takeDrop,
          ],
        );
      },
    );
  }

  Widget _buildPackagingSectionCard() {
    if (_scopedInventory.isEmpty) return const SizedBox.shrink();
    final allGroups = _combinableRequiredGroups;
    final activeGroups = _activePackagingGroups;
    final combos = _buildPackagingCombinations(activeGroups);

    const modes = [
      (_MenuPackagingMode.none, 'Tanpa'),
      (_MenuPackagingMode.takeaway, 'Takeaway'),
      (_MenuPackagingMode.bothSame, 'Semua'),
      (_MenuPackagingMode.separate, 'Terpisah'),
    ];

    return _buildSectionCard(
      icon: Icons.inventory_2_outlined,
      title: 'Kemasan',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: modes.map((entry) {
              final selected = _packagingMode == entry.$1;
              return ChoiceChip(
                selected: selected,
                showCheckmark: false,
                selectedColor: PosColors.espresso,
                backgroundColor: PosColors.softCream,
                shape: const StadiumBorder(),
                side: BorderSide(
                  color: selected ? PosColors.espresso : PosColors.border,
                ),
                label: Text(
                  entry.$2,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : PosColors.espresso,
                  ),
                ),
                onSelected: (_) => _selectPackagingMode(entry.$1),
              );
            }).toList(),
          ),
          if (_packagingMode != _MenuPackagingMode.none) ...[
            if (allGroups.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    'Ikut varian:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: PosColors.mutedText,
                    ),
                  ),
                  ...allGroups.map((g) {
                    final checked = _packagingGroupIds.contains(g.groupId);
                    return FilterChip(
                      selected: checked,
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      selectedColor: PosColors.espresso,
                      backgroundColor: PosColors.softCream,
                      shape: const StadiumBorder(),
                      side: BorderSide(
                        color: checked ? PosColors.espresso : PosColors.border,
                      ),
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            checked
                                ? Icons.check_rounded
                                : Icons.add_rounded,
                            size: 14,
                            color: checked
                                ? Colors.white
                                : PosColors.mutedText,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            g.title,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color:
                                  checked ? Colors.white : PosColors.espresso,
                            ),
                          ),
                        ],
                      ),
                      onSelected: (v) {
                        setState(() {
                          _packagingGroupTouched = true;
                          if (v) {
                            _packagingGroupIds.add(g.groupId);
                          } else {
                            _packagingGroupIds.remove(g.groupId);
                          }
                        });
                      },
                    );
                  }),
                ],
              ),
            ],
            const SizedBox(height: 12),
            if (activeGroups.isEmpty)
              _buildPackagingSlotInputs(_defaultPackagingSlot)
            else
              ...combos.map((combo) {
                final key = _packagingComboKey(activeGroups, combo);
                final slot = _packagingMatrix.putIfAbsent(
                  key,
                  () => _PackagingSlot(),
                );
                final comboLabel = activeGroups
                    .map((g) => combo[g.groupId] ?? '')
                    .where((v) => v.isNotEmpty)
                    .join(' · ');
                final isSeparate =
                    _packagingMode == _MenuPackagingMode.separate;
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF7F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PosColors.border),
                  ),
                  child: isSeparate
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              comboLabel,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: PosColors.espresso,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _buildPackagingSlotInputs(slot),
                          ],
                        )
                      : LayoutBuilder(
                          builder: (context, rowBox) {
                            final labelWidget = Text(
                              comboLabel,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: PosColors.espresso,
                              ),
                            );
                            if (rowBox.maxWidth >= 340) {
                              return Row(
                                children: [
                                  SizedBox(width: 132, child: labelWidget),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _buildPackagingSlotInputs(slot),
                                  ),
                                ],
                              );
                            }
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                labelWidget,
                                const SizedBox(height: 6),
                                _buildPackagingSlotInputs(slot),
                              ],
                            );
                          },
                        ),
                );
              }),
          ],
        ],
      ),
    );
  }

  double get _parsedDiscountValue {
    if (_discountMode == _MenuDiscountMode.nominal) {
      return InputValidators.parseRupiah(_discountCtrl.text) ?? 0;
    }
    return InputValidators.parseDecimal(_discountCtrl.text) ?? 0;
  }

  PromoType get _effectiveDiscountType =>
      _discountMode == _MenuDiscountMode.nominal
          ? PromoType.nominal
          : PromoType.persen;

  double get _effectiveDiscountInput =>
      _discountMode == _MenuDiscountMode.none ? 0 : _parsedDiscountValue;

  _EditableRequiredGroupRow? get _customSizeGroupRow {
    for (final g in _requiredGroupRows) {
      final lower = g.displayCtrl.text.trim().toLowerCase();
      if (lower.contains('ukuran') || lower.contains('size')) {
        return g;
      }
    }
    return null;
  }

  List<MenuVariantOption> _buildPreservedVariants(double basePrice) {
    if (_variantDiscountRows.isEmpty || _customSizeGroupRow != null) {
      return const [];
    }
    final oldBase = _variantDiscountRows.first.variant.harga;
    final priceDelta = basePrice - oldBase;
    return _variantDiscountRows.map((row) {
      final v = row.variant;
      final adjustedPrice =
          (v.harga + priceDelta).clamp(0.0, double.infinity).toDouble();
      final discVal = _perSizeDiscount &&
              row.discountMode != _MenuDiscountMode.none
          ? (row.discountMode == _MenuDiscountMode.nominal
              ? (InputValidators.parseRupiah(row.discountCtrl.text) ?? 0)
              : (InputValidators.parseDecimal(row.discountCtrl.text) ?? 0))
          : 0.0;
      final discTipe = row.discountMode == _MenuDiscountMode.nominal
          ? PromoType.nominal
          : PromoType.persen;
      return v.copyWith(
        harga: adjustedPrice,
        diskonTipe: discTipe,
        diskonNilai: discVal > 0 ? discVal : 0,
      );
    }).toList();
  }

  MenuItemModel _buildMenuModel({double? overrideDiscount}) {
    final price = _parsedPrice;
    final useDefaultPackaging = _packagingMode != _MenuPackagingMode.none &&
        _activePackagingGroups.isEmpty;
    final resolvedDefault = useDefaultPackaging
        ? _resolveSlotForSave(_defaultPackagingSlot)
        : (dineId: '', dineName: '', takeId: '', takeName: '');
    final dinePackId = _canonicalizeIdForMenu(resolvedDefault.dineId);
    final takePackId = _canonicalizeIdForMenu(resolvedDefault.takeId);
    final hasDefaultDinePack = dinePackId.isNotEmpty;
    final preservedVariants = _buildPreservedVariants(price);
    final effectiveVariants = preservedVariants.isNotEmpty
        ? preservedVariants
        : (hasDefaultDinePack
            ? [
                MenuVariantOption(
                  nama: 'Regular',
                  harga: price,
                  dineInPackagingInventoryItemId: dinePackId,
                  dineInPackagingNamaBahan: resolvedDefault.dineName,
                  dineInPackagingQty: 1,
                  takeawayPackagingInventoryItemId: takePackId,
                  takeawayPackagingNamaBahan: resolvedDefault.takeName,
                  takeawayPackagingQty: 1,
                ),
              ]
            : const <MenuVariantOption>[]);
    final cats = MenuItemModel.normalizeCategoryList(
      _selectedCategories,
      fallback: _categories.first.nama,
    );
    final effectiveGlobalDiscount = _perSizeDiscount
        ? 0.0
        : (overrideDiscount ?? _effectiveDiscountInput);
    return MenuItemModel(
      menuId: widget.existing?.menuId ?? '',
      nama: _nameCtrl.text.trim(),
      kategori: cats.first,
      kategoriList: cats,
      harga: price,
      diskonTipe: _effectiveDiscountType,
      diskonNilai: effectiveGlobalDiscount,
      labelVisual: _labelVisual,
      hasSizeOption: preservedVariants.length > 1,
      useDrinkOptions: false,
      variants: effectiveVariants,
      requiredGroups: _parsedRequiredGroups,
      requiredCombinationRules: _parsedCombinationRules,
      addonGroupIds: widget.settings.addonGroups
          .where((g) => _enabledAddonGroupIds.contains(g.groupId))
          .map((g) => g.groupId)
          .toList(),
      customAddons: _addons
          .map(
            (a) => a.hasInventoryLink
                ? a.copyWith(
                    inventoryItemId: _canonicalizeIdForMenu(a.inventoryItemId),
                  )
                : a,
          )
          .toList(),
      deskripsi: _descCtrl.text.trim(),
      gambarUrl: widget.settings.resolveMediaImageUrl(_imgCtrl.text),
      isAvailable: _isAvailable,
      branchId: _branchId,
      resep: _recipes
          .map(
            (r) => RecipeIngredient(
              inventoryItemId: _canonicalizeIdForMenu(r.inventoryItemId),
              namaBahan: r.namaBahan,
              jumlahPakai: r.jumlahPakai,
            ),
          )
          .toList(),
      takeawayPackagingInventoryItemId: hasDefaultDinePack ? '' : takePackId,
      takeawayPackagingNamaBahan:
          hasDefaultDinePack ? '' : resolvedDefault.takeName,
      takeawayPackagingQty: 1,
    );
  }

  void _upsertAddon(MenuAddonOption addon) {
    final cleanName = addon.nama.trim();
    if (cleanName.isEmpty || addon.harga < 0) return;
    setState(() {
      final idx = _addons.indexWhere(
        (a) => a.nama.toLowerCase() == cleanName.toLowerCase(),
      );
      final normalized = addon.copyWith(nama: cleanName);
      if (idx >= 0) {
        _addons[idx] = normalized;
      } else {
        _addons.add(normalized);
      }
    });
  }

  bool _isAddonActive(MenuAddonOption addon) {
    final key = addon.nama.trim().toLowerCase();
    return _addons.any((a) => a.nama.trim().toLowerCase() == key);
  }

  void _togglePresetAddon(MenuAddonOption preset) {
    final key = preset.nama.trim().toLowerCase();
    setState(() {
      final idx =
          _addons.indexWhere((a) => a.nama.trim().toLowerCase() == key);
      if (idx >= 0) {
        _addons.removeAt(idx);
      } else {
        _addons.add(preset);
      }
    });
  }

  void _toggleAllPresetGroup(List<MenuAddonOption> group) {
    if (group.isEmpty) return;
    final allSelected = group.every(_isAddonActive);
    setState(() {
      if (allSelected) {
        final keys = group.map((g) => g.nama.trim().toLowerCase()).toSet();
        _addons.removeWhere((a) => keys.contains(a.nama.trim().toLowerCase()));
      } else {
        for (final preset in group) {
          if (!_isAddonActive(preset)) {
            _addons.add(preset);
          }
        }
      }
    });
  }

  Widget _buildAddonGroupsToggleSection() {
    final groups = widget.settings.addonGroups;
    if (groups.isEmpty) return const SizedBox.shrink();
    final allSelected =
        groups.every((g) => _enabledAddonGroupIds.contains(g.groupId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'TEMPLATE GRUP ADD-ON',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: PosColors.mutedText,
                ),
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () {
                setState(() {
                  if (allSelected) {
                    _enabledAddonGroupIds.clear();
                  } else {
                    _enabledAddonGroupIds
                      ..clear()
                      ..addAll(groups.map((g) => g.groupId));
                  }
                });
              },
              child: Text(
                allSelected ? 'Matikan Semua' : 'Pilih Semua',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ...groups.map((group) {
          final active = _enabledAddonGroupIds.contains(group.groupId);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: active ? Colors.white : PosColors.softCream,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: active ? PosColors.caramel : PosColors.border,
                  width: active ? 1.5 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => setState(() {
                  if (active) {
                    _enabledAddonGroupIds.remove(group.groupId);
                  } else {
                    _enabledAddonGroupIds.add(group.groupId);
                  }
                }),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                Text(
                                  group.judul,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: PosColors.espresso,
                                  ),
                                ),
                                Text(
                                  group.ruleBadgeLabel,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: PosColors.mutedText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: active,
                            onChanged: (v) => setState(() {
                              if (v) {
                                _enabledAddonGroupIds.add(group.groupId);
                              } else {
                                _enabledAddonGroupIds.remove(group.groupId);
                              }
                            }),
                          ),
                        ],
                      ),
                      if (group.options.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: group.options.map((opt) {
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: active
                                    ? PosColors.softCream
                                    : Colors.white.withValues(alpha: 0.7),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: PosColors.border),
                              ),
                              child: Text(
                                '${opt.nama} (${opt.formattedPriceLabel})',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: active
                                      ? PosColors.espresso
                                      : PosColors.mutedText,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildTemplateAddonToggleSection() {
    if (_availableTemplates.isEmpty) {
      if (widget.settings.addonGroups.isNotEmpty) {
        return const SizedBox.shrink();
      }
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: PosColors.softCream,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: PosColors.border),
        ),
        child: const Row(
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 16,
              color: PosColors.caramel,
            ),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Belum ada Template Add-On. Buat grup add-on (mis. Level Gula, Es / Suhu, Topping) lewat menu "Add-On" di navbar kiri, atau tambahkan add-on kustom di bawah.',
                style: TextStyle(
                  fontSize: 12,
                  color: PosColors.mutedText,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      );
    }
    final allSelected = _availableTemplates.every(_isAddonActive);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'TEMPLATE ADD-ON',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: PosColors.mutedText,
                ),
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () => _toggleAllPresetGroup(_availableTemplates),
              child: Text(
                allSelected ? 'Matikan Semua' : 'Pilih Semua',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: _availableTemplates.map((tpl) {
            final active = _isAddonActive(tpl);
            final unit = tpl.hasInventoryLink ? _unitFor(tpl.inventoryItemId) : '';
            final invNote = tpl.hasInventoryLink
                ? ' • ${tpl.namaBahan} ${_formatRecipeQty(tpl.jumlahPakai)}${unit.isNotEmpty ? ' $unit' : ''}'
                : '';
            return FilterChip(
              selected: active,
              showCheckmark: false,
              selectedColor: PosColors.espresso,
              backgroundColor: PosColors.softCream,
              shape: const StadiumBorder(),
              side: BorderSide(
                color: active ? PosColors.espresso : PosColors.border,
              ),
              visualDensity: VisualDensity.compact,
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    active ? Icons.check_rounded : Icons.add_rounded,
                    size: 14,
                    color: active ? Colors.white : PosColors.caramel,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      '${tpl.nama} (${tpl.formattedPriceLabel})$invNote',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                        color: active ? Colors.white : PosColors.espresso,
                      ),
                    ),
                  ),
                ],
              ),
              onSelected: (_) => _togglePresetAddon(tpl),
            );
          }).toList(),
        ),
      ],
    );
  }

  void _addCustomAddonFromInputs() {
    final nama = _addonNameCtrl.text.trim();
    final rawPrice = _addonPriceCtrl.text.trim();
    final harga =
        rawPrice.isEmpty ? 0.0 : (InputValidators.parseRupiah(rawPrice) ?? -1);
    if (nama.isEmpty || harga < 0) {
      setState(() {
        _formError = nama.isEmpty
            ? 'Nama Add-On tidak boleh kosong.'
            : 'Harga Add-On harus angka bulat >= 0 (isi 0 jika Gratis).';
      });
      return;
    }
    InventoryItem? linkedInv;
    if (_addonInvId.isNotEmpty) {
      for (final inv in _scopedInventory) {
        if (inv.itemId == _addonInvId) {
          linkedInv = inv;
          break;
        }
      }
    }
    final rawQty = InputValidators.parseDecimal(_addonQtyCtrl.text) ?? 0;
    final created = MenuAddonOption(
      nama: nama,
      harga: harga,
      inventoryItemId: linkedInv != null && rawQty > 0
          ? _canonicalizeIdForMenu(linkedInv.itemId)
          : '',
      namaBahan: linkedInv != null && rawQty > 0 ? linkedInv.namaBahan : '',
      jumlahPakai: linkedInv != null && rawQty > 0 ? rawQty : 0,
    );
    _formError = null;
    _upsertAddon(created);
    if (_saveCustomAsTemplate) {
      setState(() {
        final key = created.nama.trim().toLowerCase();
        final tplIdx = _availableTemplates.indexWhere(
          (t) => t.nama.trim().toLowerCase() == key,
        );
        if (tplIdx >= 0) {
          _availableTemplates[tplIdx] = created;
        } else {
          _availableTemplates.add(created);
        }
        final addedIdx = _addedTemplates.indexWhere(
          (t) => t.nama.trim().toLowerCase() == key,
        );
        if (addedIdx >= 0) {
          _addedTemplates[addedIdx] = created;
        } else {
          _addedTemplates.add(created);
        }
      });
    }
    _addonNameCtrl.clear();
  }

  String? _validateSingleDiscount({
    required _MenuDiscountMode mode,
    required String rawText,
    required double basePrice,
    String? sizeLabel,
  }) {
    if (mode == _MenuDiscountMode.none) return null;
    final raw = rawText.trim();
    if (raw.isEmpty) return null;
    final parsed = mode == _MenuDiscountMode.nominal
        ? InputValidators.parseRupiah(raw)
        : InputValidators.parseDecimal(raw);
    final labelPrefix = sizeLabel != null ? 'Diskon $sizeLabel: ' : '';
    if (parsed == null || parsed < 0) {
      return '${labelPrefix}Masukkan nilai diskon yang valid.';
    }
    if (parsed <= 0) return null;
    if (mode == _MenuDiscountMode.persen && parsed >= 100) {
      return '${labelPrefix}Diskon persen harus kurang dari 100%.';
    }
    if (mode == _MenuDiscountMode.nominal &&
        basePrice > 0 &&
        parsed >= basePrice) {
      return '${labelPrefix}Diskon nominal harus lebih kecil dari harga normal.';
    }
    return null;
  }

  String? get _discountValidationError {
    if (_perSizeDiscount) {
      final customSizeGroup = _customSizeGroupRow;
      if (_variantDiscountRows.isNotEmpty && customSizeGroup == null) {
        final baseDelta =
            _parsedPrice - _variantDiscountRows.first.variant.harga;
        for (final row in _variantDiscountRows) {
          final sizePrice = (row.variant.harga + baseDelta)
              .clamp(0.0, double.infinity)
              .toDouble();
          final err = _validateSingleDiscount(
            mode: row.discountMode,
            rawText: row.discountCtrl.text,
            basePrice: sizePrice,
            sizeLabel: row.variant.nama,
          );
          if (err != null) return err;
        }
        return null;
      }
      if (customSizeGroup != null) {
        for (final opt in customSizeGroup.options) {
          final nama = opt.nameCtrl.text.trim();
          if (nama.isEmpty) continue;
          final optPrice =
              _parsedPrice + (InputValidators.parseRupiah(opt.priceCtrl.text) ?? 0);
          final err = _validateSingleDiscount(
            mode: opt.discountMode,
            rawText: opt.discountCtrl.text,
            basePrice: optPrice,
            sizeLabel: nama,
          );
          if (err != null) return err;
        }
      }
      return null;
    }
    return _validateSingleDiscount(
      mode: _discountMode,
      rawText: _discountCtrl.text,
      basePrice: _parsedPrice,
    );
  }

  Future<void> _openQuickAddCategory() async {
    final created = await showDialog<CatalogCategoryConfig>(
      context: context,
      builder: (_) => const _QuickAddCategoryDialog(),
    );
    if (!mounted || created == null) return;

    setState(() {
      final existingIdx = _categories.indexWhere(
        (c) => c.nama.trim().toLowerCase() == created.nama.toLowerCase(),
      );
      final targetName =
          existingIdx >= 0 ? _categories[existingIdx].nama : created.nama;
      if (existingIdx < 0) {
        _categories.add(created);
        _addedCategories.add(created);
      }
      if (!_selectedCategories.any(
        (s) => s.trim().toLowerCase() == targetName.trim().toLowerCase(),
      )) {
        _selectedCategories.add(targetName);
      }
    });
  }

  Future<void> _editIngredientQty(int idx) async {
    if (idx < 0 || idx >= _recipes.length) return;
    final ing = _recipes[idx];
    final unit = _unitFor(ing.inventoryItemId);
    final ctrl = TextEditingController(text: _formatRecipeQty(ing.jumlahPakai));
    String? err;
    final updated = await showDialog<double>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Ubah Takaran — ${ing.namaBahan}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                inputFormatters: InputValidators.unsignedDecimal(),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: unit.isNotEmpty ? 'Takaran ($unit)' : 'Takaran',
                  errorText: err,
                ),
                onSubmitted: (_) {
                  final val = InputValidators.parseDecimal(ctrl.text) ?? 0;
                  if (val <= 0) {
                    setDlg(() => err = 'Takaran harus lebih dari 0.');
                    return;
                  }
                  Navigator.pop(ctx, val);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                final val = InputValidators.parseDecimal(ctrl.text) ?? 0;
                if (val <= 0) {
                  setDlg(() => err = 'Takaran harus lebih dari 0.');
                  return;
                }
                Navigator.pop(ctx, val);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => ctrl.dispose());
    if (updated != null && mounted && idx < _recipes.length) {
      setState(() {
        _recipes[idx] = RecipeIngredient(
          inventoryItemId: ing.inventoryItemId,
          namaBahan: ing.namaBahan,
          jumlahPakai: updated,
        );
      });
    }
  }

  void _addIngredient() {
    final bahanBakuItems = _inventoryForCategory(InventoryCategory.bahanBaku);
    if (bahanBakuItems.isEmpty) return;
    final chosenId = (_selectedInvId != null &&
            bahanBakuItems.any((i) => i.itemId == _selectedInvId))
        ? _selectedInvId!
        : bahanBakuItems.first.itemId;
    final amount = InputValidators.parseDecimal(_qtyCtrl.text) ?? 0;
    if (amount <= 0) {
      setState(
        () => _formError = 'Takaran bahan resep harus lebih dari 0.',
      );
      return;
    }

    InventoryItem? inv;
    for (final item in bahanBakuItems) {
      if (item.itemId == chosenId) {
        inv = item;
        break;
      }
    }
    if (inv == null) return;
    final selected = inv;
    final storedId = _canonicalizeIdForMenu(selected.itemId);

    setState(() {
      _formError = null;
      final existingIdx = _recipes.indexWhere(
        (r) =>
            r.inventoryItemId == storedId ||
            r.inventoryItemId == selected.itemId,
      );
      final next = RecipeIngredient(
        inventoryItemId: storedId,
        namaBahan: selected.namaBahan,
        jumlahPakai: amount,
      );
      if (existingIdx >= 0) {
        _recipes[existingIdx] = next;
      } else {
        _recipes.add(next);
      }
    });
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: PosColors.espresso,
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required IconData icon,
    required String title,
    String? subtitle,
    Widget? trailing,
    bool showDivider = true,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showDivider)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Divider(height: 1, color: PosColors.border),
          ),
        Row(
          children: [
            Icon(icon, size: 18, color: PosColors.caramel),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: PosColors.espresso,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
        if (subtitle != null && subtitle.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 12,
              color: PosColors.mutedText,
              height: 1.35,
            ),
          ),
        ],
        const SizedBox(height: 12),
        child,
      ],
    );
  }

  InputDecoration _cleanInputDecoration({
    String? labelText,
    String? hintText,
    String? prefixText,
    String? suffixText,
    Color fillColor = Colors.white,
  }) {
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      prefixText: prefixText,
      suffixText: suffixText,
      labelStyle: const TextStyle(
        color: PosColors.mutedText,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      floatingLabelStyle: const TextStyle(
        color: PosColors.espresso,
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
      ),
      hintStyle: const TextStyle(
        color: PosColors.mutedText,
        fontSize: 13,
      ),
      filled: true,
      fillColor: fillColor,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: PosColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: PosColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: PosColors.caramel, width: 1.5),
      ),
    );
  }

  String _inventoryNameById(String id) {
    if (id.isEmpty) return '';
    final matched = InventoryItem.findMatch(_scopedInventory, id) ??
        InventoryItem.findMatch(widget.allInventory, id);
    return matched?.namaBahan ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final scopedInventory = _scopedInventory;
    final previewMenu = _buildMenuModel();
    final discountError = _discountValidationError;
    final labelOptions = <String>[
      ...MenuItemModel.visualLabelPresets,
      if (_labelVisual.isNotEmpty &&
          !MenuItemModel.visualLabelPresets.contains(_labelVisual))
        _labelVisual,
    ];
    final previewHpp = previewMenu.calculateHpp(scopedInventory);
    final configuredBranches = widget.settings.resolveBranches();
    final effectiveBranchValue =
        configuredBranches.any((b) => b.branchId == _branchId) ? _branchId : '';

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 800),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 18, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: PosColors.softCream,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: PosColors.border),
                    ),
                    child: const Icon(
                      Icons.local_cafe_rounded,
                      size: 20,
                      color: PosColors.caramel,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.existing == null
                              ? 'Tambah Menu Baru'
                              : 'Edit Produk',
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: PosColors.espresso,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Atur informasi produk, resep HPP, varian, kemasan, kategori, dan add-on.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: PosColors.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  PosIconActionButton.close(
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: PosColors.border),

            // Body (Flat White Surface — No Box-in-a-Box)
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Informasi Produk (Foto, Nama, Deskripsi, Label Visual, Resep & HPP, Harga Normal, Cabang)
                    _buildSectionCard(
                      icon: Icons.storefront_outlined,
                      title: 'Informasi Produk',
                      showDivider: false,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Foto Produk
                          _sectionLabel('Foto Produk'),
                          Row(
                            children: [
                              Container(
                                width: 96,
                                height: 76,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFAF7F2),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: PosColors.border),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(11),
                                  child: _imgCtrl.text.trim().isNotEmpty
                                      ? CafeImageView(
                                          source: _imgCtrl.text.trim(),
                                          fit: BoxFit.cover,
                                          cacheWidth: 240,
                                          fallback: const Icon(
                                            Icons.image_not_supported_outlined,
                                            color: PosColors.mutedText,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.local_cafe_outlined,
                                          color: PosColors.caramel,
                                          size: 28,
                                        ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Pilih foto PNG/JPG dari Galeri Database atau upload langsung.',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: PosColors.mutedText,
                                        height: 1.35,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            minimumSize: const Size(0, 34),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                          ),
                                          onPressed: () async {
                                            final picked =
                                                await showMediaGalleryDialog(
                                              context,
                                              settings: widget.settings,
                                              menus: widget.menus,
                                              mediaRepo: widget.mediaRepo,
                                              initialMedia: widget.initialMedia,
                                              activeBranchId:
                                                  widget.activeBranchId,
                                              pickerMode: true,
                                              suggestedName:
                                                  _nameCtrl.text.trim(),
                                              onPickImage: widget.onPickImage,
                                            );
                                            if (picked != null && mounted) {
                                              setState(
                                                  () => _imgCtrl.text = picked);
                                            }
                                          },
                                          icon: const Icon(
                                            Icons.photo_library_outlined,
                                            size: 15,
                                          ),
                                          label: const Text('Ubah'),
                                        ),
                                        if (_imgCtrl.text.trim().isNotEmpty)
                                          OutlinedButton(
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: PosColors.danger,
                                              minimumSize: const Size(0, 34),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 12,
                                              ),
                                              side: BorderSide(
                                                color: PosColors.danger
                                                    .withValues(alpha: 0.3),
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                            ),
                                            onPressed: () =>
                                                setState(() => _imgCtrl.clear()),
                                            child: const Text('Hapus'),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // Nama Produk
                          TextField(
                            controller: _nameCtrl,
                            inputFormatters: InputValidators.maxLength(80),
                            onChanged: (_) {
                              if (_formError != null) {
                                setState(() => _formError = null);
                              }
                            },
                            decoration: _cleanInputDecoration(
                              labelText: 'Nama Menu',
                              hintText: 'Contoh: Butterscotch Sea Salt Latte',
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Deskripsi Produk
                          TextField(
                            controller: _descCtrl,
                            inputFormatters: InputValidators.maxLength(300),
                            maxLines: 2,
                            decoration: _cleanInputDecoration(
                              labelText: 'Deskripsi Menu',
                              hintText: 'Tulis deskripsi singkat menu...',
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Label Visual
                          _sectionLabel('Label Visual'),
                          SearchableKeywordDropdown<String>(
                            value: _labelVisual,
                            decoration: _cleanInputDecoration(
                              labelText: 'Badge Promo / Sorotan',
                            ),
                            options: labelOptions
                                .map(
                                  (lbl) => SearchableKeywordOption<String>(
                                    value: lbl,
                                    label: lbl.isEmpty ? 'Tanpa Label' : lbl,
                                    isPlaceholder: lbl.isEmpty,
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _labelVisual = v);
                              }
                            },
                          ),
                          const SizedBox(height: 16),

                          // Resep Produk & HPP
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'RESEP PRODUK & HPP',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.6,
                                    color: PosColors.espresso,
                                  ),
                                ),
                              ),
                              if (previewHpp > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        PosColors.sage.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    'HPP: ${CurrencyFormatter.formatIdr(previewHpp)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: PosColors.sage,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (_inventoryForCategory(InventoryCategory.bahanBaku)
                              .isEmpty)
                            const Text(
                              'Belum ada bahan baku di inventori.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: PosColors.amber,
                                fontWeight: FontWeight.w600,
                              ),
                            )
                          else
                            Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: SearchableKeywordDropdown<String>(
                                    value: _inventoryForCategory(
                                            InventoryCategory.bahanBaku)
                                        .any((i) => i.itemId == _selectedInvId)
                                        ? _selectedInvId
                                        : _inventoryForCategory(
                                                InventoryCategory.bahanBaku)
                                            .first
                                            .itemId,
                                    decoration: _cleanInputDecoration(
                                      labelText: 'Pilih Bahan',
                                      hintText: 'Ketik mis. Be untuk Beans...',
                                    ),
                                    options: _inventoryForCategory(
                                            InventoryCategory.bahanBaku)
                                        .map(
                                          (inv) => _buildInventoryKeywordOption(
                                            inv,
                                            InventoryCategory.bahanBaku,
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (v) =>
                                        setState(() => _selectedInvId = v),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                SizedBox(
                                  width: 100,
                                  child: TextField(
                                    controller: _qtyCtrl,
                                    inputFormatters:
                                        InputValidators.unsignedDecimal(),
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    decoration: _cleanInputDecoration(
                                      labelText: 'Takaran',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                PosIconActionButton.neutral(
                                  tooltip: 'Tambah Bahan ke Resep',
                                  icon: Icons.add_rounded,
                                  size: 40,
                                  iconSize: 20,
                                  iconColor: PosColors.caramel,
                                  onPressed: _addIngredient,
                                ),
                              ],
                            ),
                          if (_recipes.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            ..._recipes.asMap().entries.map((entry) {
                              final idx = entry.key;
                              final ing = entry.value;
                              final unit = _unitFor(ing.inventoryItemId);
                              final amtText = _formatRecipeQty(ing.jumlahPakai);
                              return Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFAF7F2),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: PosColors.border),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${ing.namaBahan}: $amtText${unit.isNotEmpty ? ' $unit' : ''}',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    PosIconActionButton.neutral(
                                      tooltip: 'Ubah Takaran',
                                      icon: Icons.edit_outlined,
                                      iconColor: PosColors.caramel,
                                      onPressed: () => _editIngredientQty(idx),
                                    ),
                                    const SizedBox(width: 6),
                                    PosIconActionButton.remove(
                                      tooltip: 'Hapus Bahan',
                                      icon: Icons.close_rounded,
                                      onPressed: () =>
                                          setState(() => _recipes.removeAt(idx)),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                          const SizedBox(height: 14),

                          // Harga Normal
                          TextField(
                            controller: _priceCtrl,
                            inputFormatters: InputValidators.integerOnly(),
                            onChanged: (_) => setState(() => _formError = null),
                            keyboardType: TextInputType.number,
                            decoration: _cleanInputDecoration(
                              labelText: 'Harga Normal (Rp)',
                              prefixText: 'Rp ',
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Cabang (Otomatis Global)
                          _sectionLabel('Ketersediaan Cabang'),
                          SearchableKeywordDropdown<String>(
                            value: effectiveBranchValue,
                            decoration: _cleanInputDecoration(
                              labelText: 'Target Cabang',
                            ),
                            options: [
                              const SearchableKeywordOption<String>(
                                value: '',
                                label: 'Semua Cabang (Global)',
                                keywords: ['global', 'semua', 'cabang'],
                              ),
                              ...configuredBranches.map(
                                (b) => SearchableKeywordOption<String>(
                                  value: b.branchId,
                                  label: 'Khusus: ${b.nama}',
                                  keywords: [b.nama, b.branchId],
                                ),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) {
                                setState(() {
                                  _branchId = v;
                                  final nextBahan = _inventoryForCategory(
                                    InventoryCategory.bahanBaku,
                                  );
                                  if (!nextBahan
                                      .any((i) => i.itemId == _selectedInvId)) {
                                    _selectedInvId = nextBahan.isNotEmpty
                                        ? nextBahan.first.itemId
                                        : null;
                                  }
                                });
                              }
                            },
                          ),
                        ],
                      ),
                    ),

                    // 2. Varian (Custom per produk, Pilih 1)
                    _buildRequiredCustomerGroupsSectionCard(),

                    // 3. Kemasan (Terpusat: Tanpa / Takeaway / Semua / Terpisah)
                    _buildPackagingSectionCard(),

                    // 4. Diskon Katalog (Semua Ukuran atau Per Ukuran)
                    _buildSectionCard(
                      icon: Icons.local_offer_outlined,
                      title: 'Diskon Katalog (Opsional)',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ChoiceChip(
                                label: const Text('Semua Ukuran'),
                                selected: !_perSizeDiscount,
                                onSelected: (_) => setState(() {
                                  _perSizeDiscount = false;
                                  _formError = null;
                                }),
                              ),
                              ChoiceChip(
                                label: const Text('Diskon Per Ukuran'),
                                selected: _perSizeDiscount,
                                onSelected: (_) => setState(() {
                                  _perSizeDiscount = true;
                                  _formError = null;
                                }),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (!_perSizeDiscount) ...[
                            Row(
                              children: [
                                Expanded(
                                  flex: 6,
                                  child: SearchableKeywordDropdown<
                                      _MenuDiscountMode>(
                                    value: _discountMode,
                                    decoration: _cleanInputDecoration(
                                      labelText: 'Jenis Diskon',
                                    ),
                                    options: const [
                                      SearchableKeywordOption(
                                        value: _MenuDiscountMode.none,
                                        label: 'Tanpa Diskon',
                                      ),
                                      SearchableKeywordOption(
                                        value: _MenuDiscountMode.persen,
                                        label: 'Diskon Persen (%)',
                                      ),
                                      SearchableKeywordOption(
                                        value: _MenuDiscountMode.nominal,
                                        label: 'Potongan Nominal (Rp)',
                                      ),
                                    ],
                                    onChanged: (v) {
                                      if (v == null) return;
                                      setState(() {
                                        _discountMode = v;
                                        if (v == _MenuDiscountMode.none) {
                                          _discountCtrl.clear();
                                        }
                                      });
                                    },
                                  ),
                                ),
                                if (_discountMode !=
                                    _MenuDiscountMode.none) ...[
                                  const SizedBox(width: 10),
                                  Expanded(
                                    flex: 5,
                                    child: TextField(
                                      controller: _discountCtrl,
                                      inputFormatters: _discountMode ==
                                              _MenuDiscountMode.persen
                                          ? InputValidators.unsignedDecimal(
                                              maxLength: 6,
                                            )
                                          : InputValidators.integerOnly(),
                                      onChanged: (_) =>
                                          setState(() => _formError = null),
                                      keyboardType: _discountMode ==
                                              _MenuDiscountMode.persen
                                          ? const TextInputType
                                              .numberWithOptions(
                                              decimal: true,
                                            )
                                          : TextInputType.number,
                                      decoration: _cleanInputDecoration(
                                        labelText: _discountMode ==
                                                _MenuDiscountMode.persen
                                            ? 'Diskon (%)'
                                            : 'Potongan (Rp)',
                                        prefixText: _discountMode ==
                                                _MenuDiscountMode.nominal
                                            ? 'Rp '
                                            : null,
                                        suffixText: _discountMode ==
                                                _MenuDiscountMode.persen
                                            ? '%'
                                            : null,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (discountError != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                discountError,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: PosColors.danger,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ] else if (previewMenu.hasDiscount) ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Text(
                                    CurrencyFormatter.formatIdr(
                                        previewMenu.harga),
                                    style: const TextStyle(
                                      decoration: TextDecoration.lineThrough,
                                      color: PosColors.mutedText,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    CurrencyFormatter.formatIdr(
                                        previewMenu.hargaSetelahDiskon),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: PosColors.danger,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: PosColors.danger
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      previewMenu.discountBadgeLabel,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: PosColors.danger,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ] else ...[
                            Builder(
                              builder: (context) {
                                final customSizeGroup = _customSizeGroupRow;
                                final usePreserved =
                                    _variantDiscountRows.isNotEmpty &&
                                        customSizeGroup == null;
                                if (!usePreserved && customSizeGroup == null) {
                                  return Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: PosColors.softCream,
                                      borderRadius: BorderRadius.circular(12),
                                      border:
                                          Border.all(color: PosColors.border),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Belum ada pilihan Ukuran pada produk ini.',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: PosColors.espresso,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        OutlinedButton.icon(
                                          onPressed: _addSizePresetGroup,
                                          icon: const Icon(
                                            Icons.straighten_rounded,
                                            size: 16,
                                          ),
                                          label: const Text(
                                            'Tambah Ukuran (Regular / Medium / Large)',
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }

                                Widget buildPerSizeRow({
                                  required String sizeLabel,
                                  required double baseSizePrice,
                                  required _MenuDiscountMode mode,
                                  required TextEditingController ctrl,
                                  required ValueChanged<_MenuDiscountMode>
                                      onModeChanged,
                                }) {
                                  final rawVal = mode ==
                                          _MenuDiscountMode.nominal
                                      ? (InputValidators.parseRupiah(
                                              ctrl.text) ??
                                          0)
                                      : (InputValidators.parseDecimal(
                                              ctrl.text) ??
                                          0);
                                  final previewOpt = MenuAddonOption(
                                    nama: sizeLabel,
                                    harga: 0,
                                    diskonTipe: mode ==
                                            _MenuDiscountMode.nominal
                                        ? PromoType.nominal
                                        : PromoType.persen,
                                    diskonNilai:
                                        mode == _MenuDiscountMode.none
                                            ? 0
                                            : rawVal,
                                  );
                                  final discPrice =
                                      previewOpt.discountedPriceFor(
                                          baseSizePrice);
                                  final hasDisc =
                                      mode != _MenuDiscountMode.none &&
                                          discPrice < baseSizePrice;
                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: PosColors.softCream,
                                      borderRadius: BorderRadius.circular(12),
                                      border:
                                          Border.all(color: PosColors.border),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '$sizeLabel • ${CurrencyFormatter.formatIdr(baseSizePrice)}',
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                  color: PosColors.espresso,
                                                ),
                                              ),
                                            ),
                                            if (hasDisc) ...[
                                              Text(
                                                CurrencyFormatter.formatIdr(
                                                    discPrice),
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                  color: PosColors.danger,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: PosColors.danger
                                                      .withValues(alpha: 0.14),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  previewOpt
                                                      .discountBadgeLabelFor(
                                                          baseSizePrice),
                                                  style: const TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: PosColors.danger,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            Expanded(
                                              flex: 6,
                                              child: SearchableKeywordDropdown<
                                                  _MenuDiscountMode>(
                                                value: mode,
                                                decoration:
                                                    _cleanInputDecoration(
                                                  labelText: 'Diskon $sizeLabel',
                                                  fillColor: Colors.white,
                                                ),
                                                options: const [
                                                  SearchableKeywordOption(
                                                    value:
                                                        _MenuDiscountMode.none,
                                                    label: 'Tanpa Diskon',
                                                  ),
                                                  SearchableKeywordOption(
                                                    value: _MenuDiscountMode
                                                        .persen,
                                                    label: 'Persen (%)',
                                                  ),
                                                  SearchableKeywordOption(
                                                    value: _MenuDiscountMode
                                                        .nominal,
                                                    label: 'Nominal (Rp)',
                                                  ),
                                                ],
                                                onChanged: (v) {
                                                  if (v == null) return;
                                                  onModeChanged(v);
                                                },
                                              ),
                                            ),
                                            if (mode !=
                                                _MenuDiscountMode.none) ...[
                                              const SizedBox(width: 8),
                                              Expanded(
                                                flex: 5,
                                                child: TextField(
                                                  controller: ctrl,
                                                  inputFormatters: mode ==
                                                          _MenuDiscountMode
                                                              .persen
                                                      ? InputValidators
                                                          .unsignedDecimal(
                                                          maxLength: 6,
                                                        )
                                                      : InputValidators
                                                          .integerOnly(),
                                                  onChanged: (_) =>
                                                      setState(() {
                                                    _formError = null;
                                                  }),
                                                  keyboardType: mode ==
                                                          _MenuDiscountMode
                                                              .persen
                                                      ? const TextInputType
                                                          .numberWithOptions(
                                                          decimal: true,
                                                        )
                                                      : TextInputType.number,
                                                  decoration:
                                                      _cleanInputDecoration(
                                                    labelText: mode ==
                                                            _MenuDiscountMode
                                                                .persen
                                                        ? 'Nilai (%)'
                                                        : 'Potongan (Rp)',
                                                    prefixText: mode ==
                                                            _MenuDiscountMode
                                                                .nominal
                                                        ? 'Rp '
                                                        : null,
                                                    suffixText: mode ==
                                                            _MenuDiscountMode
                                                                .persen
                                                        ? '%'
                                                        : null,
                                                    fillColor: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                }

                                if (usePreserved) {
                                  final baseDelta = _parsedPrice -
                                      _variantDiscountRows.first.variant.harga;
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      for (final row in _variantDiscountRows)
                                        buildPerSizeRow(
                                          sizeLabel: row.variant.nama,
                                          baseSizePrice: (row.variant.harga +
                                                  baseDelta)
                                              .clamp(0.0, double.infinity)
                                              .toDouble(),
                                          mode: row.discountMode,
                                          ctrl: row.discountCtrl,
                                          onModeChanged: (v) => setState(() {
                                            row.discountMode = v;
                                            if (v == _MenuDiscountMode.none) {
                                              row.discountCtrl.clear();
                                            }
                                          }),
                                        ),
                                    ],
                                  );
                                }

                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    for (final opt in customSizeGroup!.options)
                                      if (opt.nameCtrl.text.trim().isNotEmpty)
                                        buildPerSizeRow(
                                          sizeLabel: opt.nameCtrl.text.trim(),
                                          baseSizePrice: _parsedPrice +
                                              (InputValidators.parseRupiah(
                                                      opt.priceCtrl.text) ??
                                                  0),
                                          mode: opt.discountMode,
                                          ctrl: opt.discountCtrl,
                                          onModeChanged: (v) => setState(() {
                                            opt.discountMode = v;
                                            if (v == _MenuDiscountMode.none) {
                                              opt.discountCtrl.clear();
                                            }
                                          }),
                                        ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),

                    // 5. Kategori
                    _buildSectionCard(
                      icon: Icons.category_outlined,
                      title: 'Kategori',
                      trailing: TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                        ),
                        onPressed: _openQuickAddCategory,
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text(
                          'Kategori Baru',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _sectionLabel('Kategori (Bisa Pilih > 1)'),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _categories.map((cat) {
                              final selected = _selectedCategories.any(
                                (s) =>
                                    s.trim().toLowerCase() ==
                                    cat.nama.trim().toLowerCase(),
                              );
                              final accent = Color(cat.colorValue);
                              return FilterChip(
                                selected: selected,
                                showCheckmark: false,
                                selectedColor: PosColors.espresso,
                                backgroundColor: Colors.white,
                                side: BorderSide(
                                  color: selected
                                      ? PosColors.espresso
                                      : PosColors.border,
                                ),
                                shape: const StadiumBorder(),
                                label: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      cat.iconData,
                                      size: 16,
                                      color: selected ? Colors.white : accent,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      cat.nama,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: selected
                                            ? FontWeight.w700
                                            : FontWeight.w600,
                                        color: selected
                                            ? Colors.white
                                            : PosColors.espresso,
                                      ),
                                    ),
                                  ],
                                ),
                                onSelected: (next) {
                                  setState(() {
                                    if (next) {
                                      if (!selected) {
                                        _selectedCategories.add(cat.nama);
                                      }
                                    } else {
                                      _selectedCategories.removeWhere(
                                        (s) =>
                                            s.trim().toLowerCase() ==
                                            cat.nama.trim().toLowerCase(),
                                      );
                                    }
                                  });
                                },
                              );
                            }).toList(),
                          ),
                          if (_selectedCategories.isEmpty) ...[
                            const SizedBox(height: 6),
                            const Text(
                              'Pilih minimal 1 kategori untuk produk ini.',
                              style: TextStyle(
                                fontSize: 12,
                                color: PosColors.danger,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    // 6. Add-On (Template Grup Toggle + Custom)
                    _buildSectionCard(
                      icon: Icons.extension_outlined,
                      title: 'Add-On',
                      subtitle:
                          'Nyalakan template grup add-on (mis. Level Gula, Es / Suhu, Topping) yang berlaku untuk produk ini, atau tambah add-on kustom.',
                      trailing: (_enabledAddonGroupIds.length + _addons.length) >
                              0
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: PosColors.espresso,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${_enabledAddonGroupIds.length + _addons.length} aktif',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            )
                          : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildAddonGroupsToggleSection(),
                          if (widget.settings.addonGroups.isNotEmpty &&
                              _availableTemplates.isNotEmpty)
                            const SizedBox(height: 8),
                          _buildTemplateAddonToggleSection(),
                          const Divider(height: 22),
                          _sectionLabel('Tambah Add-On Kustom (Opsional)'),
                          Row(
                            children: [
                              Expanded(
                                flex: 5,
                                child: TextField(
                                  controller: _addonNameCtrl,
                                  inputFormatters:
                                      InputValidators.maxLength(50),
                                  decoration: _cleanInputDecoration(
                                    labelText: 'Nama Add-On',
                                    hintText: 'Mis. Gula, Es Batu, Espresso',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 3,
                                child: TextField(
                                  controller: _addonPriceCtrl,
                                  inputFormatters:
                                      InputValidators.integerOnly(),
                                  keyboardType: TextInputType.number,
                                  decoration: _cleanInputDecoration(
                                    labelText: 'Harga (0 = Gratis)',
                                    prefixText: 'Rp ',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              IconButton.filledTonal(
                                tooltip: 'Tambah Add-On',
                                onPressed: _addCustomAddonFromInputs,
                                icon: const Icon(Icons.add_rounded),
                              ),
                            ],
                          ),
                          if (scopedInventory.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: SearchableKeywordDropdown<String>(
                                    value: scopedInventory.any(
                                            (i) => i.itemId == _addonInvId)
                                        ? _addonInvId
                                        : '',
                                    decoration: _cleanInputDecoration(
                                      labelText: 'Bahan Baku Add-On',
                                      hintText: 'Ketik mis. Be untuk Beans...',
                                    ),
                                    options: [
                                      const SearchableKeywordOption<String>(
                                        value: '',
                                        label: 'Tanpa Potong Stok',
                                        isPlaceholder: true,
                                      ),
                                      ..._inventoryForCategory(
                                        InventoryCategory.bahanBaku,
                                        includeItemId: _addonInvId,
                                      ).map(
                                        (inv) => _buildInventoryKeywordOption(
                                          inv,
                                          InventoryCategory.bahanBaku,
                                        ),
                                      ),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) {
                                        setState(() => _addonInvId = v);
                                      }
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                SizedBox(
                                  width: 96,
                                  child: TextField(
                                    controller: _addonQtyCtrl,
                                    inputFormatters:
                                        InputValidators.unsignedDecimal(),
                                    keyboardType: const TextInputType
                                        .numberWithOptions(decimal: true),
                                    decoration: _cleanInputDecoration(
                                      labelText: 'Qty Pakai',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 6),
                          Material(
                            color: Colors.transparent,
                            child: CheckboxListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              title: const Text(
                                'Simpan juga sebagai Template Add-On (bisa di-toggle di produk lain)',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: PosColors.espresso,
                                ),
                              ),
                              value: _saveCustomAsTemplate,
                              onChanged: (v) => setState(
                                () => _saveCustomAsTemplate = v ?? true,
                              ),
                            ),
                          ),
                          Builder(
                            builder: (_) {
                              final templateNames = _availableTemplates
                                  .map((p) => p.nama.trim().toLowerCase())
                                  .toSet();
                              final customOnlyEntries = _addons
                                  .asMap()
                                  .entries
                                  .where(
                                    (e) => !templateNames.contains(
                                      e.value.nama.trim().toLowerCase(),
                                    ),
                                  )
                                  .toList();
                              if (customOnlyEntries.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: customOnlyEntries.map((entry) {
                                    final idx = entry.key;
                                    final a = entry.value;
                                    final unit = a.hasInventoryLink
                                        ? _unitFor(a.inventoryItemId)
                                        : '';
                                    final invNote = a.hasInventoryLink
                                        ? ' • ${a.namaBahan} ${_formatRecipeQty(a.jumlahPakai)}${unit.isNotEmpty ? ' $unit' : ''}'
                                        : '';
                                    return InputChip(
                                      visualDensity: VisualDensity.compact,
                                      backgroundColor: PosColors.softCream,
                                      label: Text(
                                        '${a.nama} (${a.formattedPriceLabel})$invNote',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      onDeleted: () =>
                                          setState(() => _addons.removeAt(idx)),
                                    );
                                  }).toList(),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const Divider(height: 1, color: PosColors.border),
            if (_formError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Text(
                  _formError!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: PosColors.danger,
                  ),
                ),
              ),
            // Full-width bottom Simpan button
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: PosColors.caramel,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: discountError != null || _selectedCategories.isEmpty
                    ? null
                    : () {
                        final nameError = InputValidators.validateText(
                          _nameCtrl.text,
                          label: 'Nama Menu',
                          minLength: 2,
                          maxLength: 80,
                        );
                        if (nameError != null) {
                          setState(() => _formError = nameError);
                          return;
                        }
                        final price = _parsedPrice;
                        if (price <= 0) {
                          setState(
                            () => _formError =
                                'Harga menu minimal Rp 1 dan hanya boleh angka bulat.',
                          );
                          return;
                        }
                        final cats = MenuItemModel.normalizeCategoryList(
                          _selectedCategories,
                        );
                        if (cats.isEmpty) {
                          setState(
                            () => _formError =
                                'Pilih minimal 1 kategori untuk produk ini.',
                          );
                          return;
                        }
                        final diskonVal = switch (_discountMode) {
                          _MenuDiscountMode.none => 0.0,
                          _MenuDiscountMode.persen =>
                            _parsedDiscountValue.clamp(0.0, 99.0).toDouble(),
                          _MenuDiscountMode.nominal =>
                            _parsedDiscountValue.clamp(0.0, price).toDouble(),
                        };
                        Navigator.pop(
                          context,
                          _MenuEditorResult(
                            menu: _buildMenuModel(overrideDiscount: diskonVal),
                            addedCategories: _addedCategories,
                            addedTemplates: _addedTemplates,
                          ),
                        );
                      },
                child: const Text(
                  'Simpan',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickAddCategoryDialog extends StatefulWidget {
  const _QuickAddCategoryDialog();

  @override
  State<_QuickAddCategoryDialog> createState() =>
      _QuickAddCategoryDialogState();
}

class _QuickAddCategoryDialogState extends State<_QuickAddCategoryDialog> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _ctrl.text.trim();
    if (name.length < 2) {
      setState(() => _error = 'Nama kategori minimal 2 karakter.');
      return;
    }
    if (name.toLowerCase() == 'semua' || name.toLowerCase() == 'diskon') {
      setState(
        () => _error = 'Nama kategori tidak boleh memakai "Semua" atau "Diskon".',
      );
      return;
    }
    Navigator.pop(
      context,
      CatalogCategoryConfig(
        nama: name,
        useDrinkOptions: false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tambah Kategori Katalog'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        inputFormatters: InputValidators.maxLength(40),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: 'Nama Kategori',
          hintText: 'Contoh: Matcha Series, Cold Brew',
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Tambahkan'),
        ),
      ],
    );
  }
}
