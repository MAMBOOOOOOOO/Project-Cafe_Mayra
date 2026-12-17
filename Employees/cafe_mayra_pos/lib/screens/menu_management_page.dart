import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';
import '../widgets/media_gallery_dialog.dart';
import '../widgets/relation_blocked_dialog.dart';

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
  final ScrollController _listScrollCtrl = SmoothScrollController();

  @override
  void dispose() {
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
    final configuredCategories = widget.settings.resolveCatalogCategories(
      branchMenus.expand((m) => m.resolvedCategories),
    );
    final discountCount = branchMenus.where((m) => m.hasDiscount).length;

    final categories = <String>[
      'Semua',
      'Diskon',
      ...configuredCategories,
    ];

    final activeFilter =
        categories.contains(_categoryFilter) ? _categoryFilter : 'Semua';

    final filtered = branchMenus.where((m) {
      final matchCat = switch (activeFilter) {
        'Semua' => true,
        'Diskon' => m.hasDiscount,
        _ => m.hasCategory(activeFilter),
      };
      final q = _search.trim().toLowerCase();
      final matchQ = q.isEmpty ||
          m.nama.toLowerCase().contains(q) ||
          m.resolvedCategories.any((c) => c.toLowerCase().contains(q));
      return matchCat && matchQ;
    }).toList();

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              const Text(
                'Kelola Menu, Resep & Ketersediaan',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (branchMenus.isEmpty)
                    OutlinedButton.icon(
                      onPressed: _seedSampleData,
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Muat Menu Contoh'),
                    ),
                  OutlinedButton.icon(
                    onPressed: _openCategoryManager,
                    icon: const Icon(Icons.category_outlined),
                    label: const Text('Kelola Kategori'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _openMediaGallery,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Lihat Foto'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _openEditor(),
                    icon: const Icon(Icons.add),
                    label: const Text('Tambah Menu'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (v) => setState(() => _search = v),
            decoration: const InputDecoration(
              hintText: 'Cari nama menu atau kategori...',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 38,
            child: SingleChildScrollView(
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
                        selected: activeFilter == 'Diskon',
                        onTap: () => setState(() => _categoryFilter = 'Diskon'),
                      )
                    else if (categories[idx] == 'Semua')
                      CatalogCategoryChip(
                        label: 'Semua',
                        accentColor: PosColors.caramel,
                        selected: activeFilter == 'Semua',
                        onTap: () => setState(() => _categoryFilter = 'Semua'),
                      )
                    else
                      CatalogCategoryChip(
                        label: categories[idx],
                        icon: widget.settings.iconForCategory(categories[idx]),
                        accentColor:
                            widget.settings.colorForCategory(categories[idx]),
                        selected: activeFilter == categories[idx],
                        onTap: () =>
                            setState(() => _categoryFilter = categories[idx]),
                      ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      activeFilter == 'Diskon'
                          ? 'Belum ada menu dengan diskon katalog aktif.'
                          : 'Belum ada data menu.',
                      style: const TextStyle(color: PosColors.mutedText),
                    ),
                  )
                : Builder(
                    builder: (context) {
                      final invById =
                          InventoryItem.buildLookupMap(branchInventory);
                      return ListView.separated(
                        controller: _listScrollCtrl,
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final m = filtered[idx];
                          final hasRecipe = m.resep.isNotEmpty;
                          final servings = m.maxServingsFromInventory(
                            branchInventory,
                            inventoryById: invById,
                          );
                          final hpp = m.calculateHpp(
                            branchInventory,
                            inventoryById: invById,
                          );
                          final isDrink =
                              widget.settings.menuUsesDrinkOptions(m);
                          final addons =
                              widget.settings.resolveAddonsForMenu(m);
                          final variants =
                              m.effectiveVariants(isDrink: isDrink);
                          final catColor = widget.settings
                              .colorForCategory(m.kategori);
                          final catIcon = widget.settings
                              .iconForCategory(m.kategori);
                      return LayoutBuilder(
                        builder: (context, cardC) {
                          final compact = cardC.maxWidth < 640;
                          final actions = Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    m.isAvailable ? 'Tersedia' : 'Habis',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: m.isAvailable
                                          ? PosColors.sage
                                          : PosColors.danger,
                                    ),
                                  ),
                                  Switch(
                                    value: m.isAvailable,
                                    onChanged: (v) {
                                      if (widget.onToggleAvailability != null) {
                                        widget.onToggleAvailability!(
                                            m.menuId, v);
                                      } else {
                                        widget.menuRepo?.toggleAvailability(
                                            m.menuId, v);
                                      }
                                    },
                                  ),
                                ],
                              ),
                              IconButton(
                                tooltip: 'Edit Menu & Resep',
                                onPressed: () => _openEditor(m),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Hapus',
                                onPressed: () => _confirmDelete(m),
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: PosColors.danger,
                                ),
                              ),
                            ],
                          );
                          return Card(
                            child: Column(
                              children: [
                                ListTile(
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              width: 48,
                              height: 48,
                              color: m.isAvailable
                                  ? catColor.withValues(alpha: 0.14)
                                  : Colors.grey.shade200,
                              child: m.gambarUrl.isNotEmpty
                                  ? CafeImageView(
                                      source: m.gambarUrl,
                                      fit: BoxFit.cover,
                                      cacheWidth: 140,
                                      fallback: Icon(
                                        catIcon,
                                        color: m.isAvailable
                                            ? catColor
                                            : Colors.grey,
                                      ),
                                    )
                                  : Icon(
                                      catIcon,
                                      color: m.isAvailable
                                          ? catColor
                                          : Colors.grey,
                                    ),
                            ),
                          ),
                          title: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                m.nama,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (m.labelVisual.isNotEmpty)
                                _buildVisualLabelChip(m.labelVisual),
                            ],
                          ),
                          subtitle: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              for (final cat in m.resolvedCategories)
                                CatalogCategoryBadge(
                                  label: cat,
                                  icon: widget.settings.iconForCategory(cat),
                                  color: widget.settings.colorForCategory(cat),
                                ),
                              if (m.hasDiscount) ...[
                                Text(
                                  CurrencyFormatter.formatIdr(m.harga),
                                  style: const TextStyle(
                                    decoration: TextDecoration.lineThrough,
                                    color: PosColors.mutedText,
                                    fontSize: 12,
                                  ),
                                ),
                                Text(
                                  CurrencyFormatter.formatIdr(
                                      m.hargaSetelahDiskon),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: PosColors.danger,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        PosColors.danger.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    m.discountBadgeLabel,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: PosColors.danger,
                                    ),
                                  ),
                                ),
                              ] else
                                Text(CurrencyFormatter.formatIdr(m.harga)),
                              if (hpp > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: PosColors.espresso
                                        .withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    'HPP ${CurrencyFormatter.formatIdr(hpp)}',
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: PosColors.espresso,
                                    ),
                                  ),
                                ),
                              if (variants.length > 1 || addons.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: PosColors.caramel
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    [
                                      if (variants.length > 1)
                                        '${variants.length} varian',
                                      if (addons.isNotEmpty)
                                        '${addons.length} add-on',
                                    ].join(' • '),
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: PosColors.caramel,
                                    ),
                                  ),
                                ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: hasRecipe
                                      ? PosColors.sage.withValues(alpha: 0.12)
                                      : const Color(0xFFFEF08A),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  hasRecipe
                                      ? '${m.resep.length} bahan resep'
                                      : 'Belum ada resep',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: hasRecipe
                                        ? PosColors.sage
                                        : const Color(0xFFA16207),
                                  ),
                                ),
                              ),
                              if (servings != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: servings <= 0
                                        ? PosColors.danger
                                            .withValues(alpha: 0.14)
                                        : servings <= 5
                                            ? PosColors.amber
                                                .withValues(alpha: 0.16)
                                            : PosColors.softCream,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    servings <= 0
                                        ? 'Bahan habis'
                                        : servings <= 5
                                            ? 'Sisa $servings porsi'
                                            : 'Estimasi $servings porsi',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: servings <= 0
                                          ? PosColors.danger
                                          : servings <= 5
                                              ? PosColors.amber
                                              : PosColors.mutedText,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                                  trailing: compact ? null : actions,
                                ),
                                if (compact)
                                  Padding(
                                    padding:
                                        const EdgeInsets.fromLTRB(16, 0, 12, 8),
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: actions,
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  );
                    },
                  ),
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
          fontWeight: FontWeight.w800,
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
    setState(() {
      final removed = _entries.removeAt(idx);
      removed.dispose();
      _errorMsg = null;
    });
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
                            fontWeight: FontWeight.w800,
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
                  Material(
                    color: Colors.white,
                    shape: const CircleBorder(),
                    elevation: 1,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.pop(context),
                      child: const SizedBox(
                        width: 36,
                        height: 36,
                        child: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: PosColors.mutedText,
                        ),
                      ),
                    ),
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
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _newCatCtrl,
                                    onSubmitted: (_) => _addCategory(),
                                    decoration: const InputDecoration(
                                      labelText: 'Nama Kategori',
                                      hintText:
                                          'Contoh: Matcha Series, Bundling',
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
  })  : nameCtrl = TextEditingController(text: nama),
        priceCtrl = TextEditingController(text: hargaText),
        qtyCtrl = TextEditingController(text: qtyText);

  final TextEditingController nameCtrl;
  final TextEditingController priceCtrl;
  final TextEditingController qtyCtrl;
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

class _EditableCombinationRuleRow {
  _EditableCombinationRuleRow({
    Map<String, String>? selections,
    this.isAvailable = true,
    this.dineInPackagingInventoryItemId = '',
    this.dineInPackagingNamaBahan = '',
    this.takeawayPackagingInventoryItemId = '',
    this.takeawayPackagingNamaBahan = '',
  }) : selections = Map<String, String>.from(selections ?? const {});

  final Map<String, String> selections;
  bool isAvailable;
  String dineInPackagingInventoryItemId;
  String dineInPackagingNamaBahan;
  String takeawayPackagingInventoryItemId;
  String takeawayPackagingNamaBahan;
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
  late final List<_EditableCombinationRuleRow> _combinationRules = [];
  String _defaultDineInPackagingId = '';
  String _defaultDineInPackagingName = '';
  String _defaultTakeawayPackagingId = '';
  String _defaultTakeawayPackagingName = '';
  late Set<String> _enabledAddonGroupIds;
  late List<MenuAddonOption> _addons;
  late List<MenuAddonOption> _availableTemplates;
  final List<MenuAddonOption> _addedTemplates = [];
  bool _saveCustomAsTemplate = true;
  late bool _isAvailable;
  late String _branchId;
  late _MenuDiscountMode _discountMode;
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
      _defaultDineInPackagingId =
          firstVariant?.effectiveDineInPackagingId ?? '';
      _defaultDineInPackagingName =
          firstVariant?.effectiveDineInPackagingName ?? '';
      final firstTakeId = firstVariant?.effectiveTakeawayPackagingId ?? '';
      _defaultTakeawayPackagingId =
          firstTakeId.isNotEmpty ? firstTakeId : legacyTakeawayId;
      _defaultTakeawayPackagingName = firstTakeId.isNotEmpty
          ? (firstVariant?.effectiveTakeawayPackagingName ?? '')
          : legacyTakeawayName;
    }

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
                ),
              )
              .toList(),
        ),
      );
    }

    for (final rule
        in e?.requiredCombinationRules ??
            const <RequiredCombinationPackagingRule>[]) {
      _combinationRules.add(
        _EditableCombinationRuleRow(
          selections: rule.selections,
          isAvailable: rule.isAvailable,
          dineInPackagingInventoryItemId: rule.dineInPackagingInventoryItemId,
          dineInPackagingNamaBahan: rule.dineInPackagingNamaBahan,
          takeawayPackagingInventoryItemId:
              rule.takeawayPackagingInventoryItemId,
          takeawayPackagingNamaBahan: rule.takeawayPackagingNamaBahan,
        ),
      );
    }

    _enabledAddonGroupIds = Set<String>.from(e?.addonGroupIds ?? const []);
    _availableTemplates =
        List<MenuAddonOption>.from(widget.settings.allAddonTemplates);
    _addons = List<MenuAddonOption>.from(
      e?.customAddons ?? const <MenuAddonOption>[],
    );
    _isAvailable = e?.isAvailable ?? true;
    final existingBranch = e?.branchId.trim() ?? '';
    _branchId = existingBranch.isNotEmpty
        ? existingBranch
        : (widget.existing == null ? widget.activeBranchId.trim() : '');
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

  DropdownMenuItem<String> _buildInventoryDropdownItem(
    InventoryItem inv,
    InventoryCategory preferred,
  ) {
    final suffix = inv.kategori == preferred ? '' : ' • ${inv.kategori.label}';
    return DropdownMenuItem(
      value: inv.itemId,
      child: Text(
        '${inv.namaBahan} (${inv.satuan})$suffix',
        overflow: TextOverflow.ellipsis,
      ),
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
    final result = <AddonGroupTemplate>[];
    for (int i = 0; i < _requiredGroupRows.length; i++) {
      final group = _requiredGroupRows[i];
      final display = group.displayCtrl.text.trim();
      if (display.isEmpty) continue;
      final options = <MenuAddonOption>[];
      for (final opt in group.options) {
        final nama = opt.nameCtrl.text.trim();
        if (nama.isEmpty) continue;
        final harga = InputValidators.parseRupiah(opt.priceCtrl.text) ?? 0;
        final invId = opt.inventoryItemId.trim();
        final qty = InputValidators.parseDecimal(opt.qtyCtrl.text) ?? 0;
        final dineId = opt.dineInPackagingInventoryItemId.trim();
        final takeId = opt.takeawayPackagingInventoryItemId.trim();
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
            dineInPackagingNamaBahan:
                dineId.isNotEmpty ? opt.dineInPackagingNamaBahan : '',
            dineInPackagingQty: 1,
            takeawayPackagingInventoryItemId:
                takeId.isNotEmpty ? _canonicalizeIdForMenu(takeId) : '',
            takeawayPackagingNamaBahan:
                takeId.isNotEmpty ? opt.takeawayPackagingNamaBahan : '',
            takeawayPackagingQty: 1,
          ),
        );
      }
      if (options.isEmpty) continue;
      result.add(
        AddonGroupTemplate(
          groupId: group.groupId.isNotEmpty ? group.groupId : 'req_${i + 1}',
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
            _EditableRequiredOptionRow(
              nama: 'Regular',
              hargaText: '0',
              dineInPackagingInventoryItemId: cup16?.itemId ?? '',
              dineInPackagingNamaBahan: cup16?.namaBahan ?? '',
              takeawayPackagingInventoryItemId: cup16?.itemId ?? '',
              takeawayPackagingNamaBahan: cup16?.namaBahan ?? '',
            ),
            _EditableRequiredOptionRow(
              nama: 'Medium',
              hargaText: '3000',
              dineInPackagingInventoryItemId: cup18?.itemId ?? '',
              dineInPackagingNamaBahan: cup18?.namaBahan ?? '',
              takeawayPackagingInventoryItemId: cup18?.itemId ?? '',
              takeawayPackagingNamaBahan: cup18?.namaBahan ?? '',
            ),
            _EditableRequiredOptionRow(
              nama: 'Large',
              hargaText: '5000',
              dineInPackagingInventoryItemId: cup22?.itemId ?? '',
              dineInPackagingNamaBahan: cup22?.namaBahan ?? '',
              takeawayPackagingInventoryItemId: cup22?.itemId ?? '',
              takeawayPackagingNamaBahan: cup22?.namaBahan ?? '',
            ),
          ],
        ),
      );
    });
  }

  Widget _buildRequiredCustomerGroupsSectionCard() {
    final allStock = _scopedInventory;
    return _buildSectionCard(
      icon: Icons.fact_check_outlined,
      title: 'Pilihan Wajib Customer',
      subtitle:
          'Buat grup pilihan wajib per produk (mis. Display: Ukuran -> Normal/Medium/Large, Display: Temperatur -> Ice/Hot, Beans, Level Gula).',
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
                  foregroundColor: PosColors.caramel,
                  side: const BorderSide(color: PosColors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('Tambah Grup Pilihan'),
              ),
              OutlinedButton.icon(
                onPressed: _addTemperaturePresetGroup,
                style: OutlinedButton.styleFrom(
                  foregroundColor: PosColors.espresso,
                  side: const BorderSide(color: PosColors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.thermostat_rounded, size: 16),
                label: const Text('Tambah Temperatur'),
              ),
              OutlinedButton.icon(
                onPressed: _addSizePresetGroup,
                style: OutlinedButton.styleFrom(
                  foregroundColor: PosColors.espresso,
                  side: const BorderSide(color: PosColors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.straighten_rounded, size: 16),
                label: const Text('Tambah Ukuran'),
              ),
            ],
          ),
          if (_requiredGroupRows.isEmpty) ...[
            const SizedBox(height: 10),
            const Text(
              'Belum ada pilihan wajib customer. Klik "Tambah Grup Pilihan" untuk membuat grup kustom seperti Temperatur, Ukuran, atau Beans.',
              style: TextStyle(fontSize: 12, color: PosColors.mutedText),
            ),
          ] else ...[
            const SizedBox(height: 12),
            ..._requiredGroupRows.asMap().entries.map((groupEntry) {
              final gIdx = groupEntry.key;
              final group = groupEntry.value;
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: PosColors.softCream,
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
                        IconButton(
                          tooltip: 'Hapus grup pilihan',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () => setState(() {
                            final removed = _requiredGroupRows.removeAt(gIdx);
                            removed.dispose();
                          }),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 19,
                            color: PosColors.danger,
                          ),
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
                        fillColor: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...group.options.asMap().entries.map((optEntry) {
                      final oIdx = optEntry.key;
                      final opt = optEntry.value;
                      final validInv = _resolveDropdownInvId(opt.inventoryItemId);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: PosColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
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
                                      fillColor: PosColors.softCream,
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
                                      fillColor: PosColors.softCream,
                                    ),
                                  ),
                                ),
                                if (group.options.length > 1) ...[
                                  const SizedBox(width: 4),
                                  IconButton(
                                    tooltip: 'Hapus opsi',
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    onPressed: () => setState(() {
                                      final removed =
                                          group.options.removeAt(oIdx);
                                      removed.dispose();
                                    }),
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                      color: PosColors.danger,
                                    ),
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
                                        child: DropdownButtonFormField<String>(
                                          initialValue: validInv,
                                          isExpanded: true,
                                          decoration: _cleanInputDecoration(
                                            labelText: 'Potong Bahan (Opsional)',
                                            fillColor: PosColors.softCream,
                                          ),
                                          items: [
                                            const DropdownMenuItem<String>(
                                              value: '',
                                              child: Text(
                                                'Tanpa potong bahan',
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            ...bahanItems.map(
                                              (inv) =>
                                                  _buildInventoryDropdownItem(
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
                                            inputFormatters: InputValidators
                                                .unsignedDecimal(),
                                            keyboardType: const TextInputType
                                                .numberWithOptions(
                                              decimal: true,
                                            ),
                                            decoration: _cleanInputDecoration(
                                              labelText: 'Takaran',
                                              fillColor: PosColors.softCream,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  );
                                },
                              ),
                              const SizedBox(height: 8),
                              Builder(
                                builder: (context) {
                                  final validDineInv = _resolveDropdownInvId(
                                    opt.dineInPackagingInventoryItemId,
                                  );
                                  final validTakeInv = _resolveDropdownInvId(
                                    opt.takeawayPackagingInventoryItemId,
                                  );
                                  final dineKemasanItems =
                                      _inventoryForCategory(
                                    InventoryCategory.kemasan,
                                    includeItemId: validDineInv,
                                  );
                                  final takeKemasanItems =
                                      _inventoryForCategory(
                                    InventoryCategory.kemasan,
                                    includeItemId: validTakeInv,
                                  );
                                  final dineDropdown =
                                      DropdownButtonFormField<String>(
                                    initialValue: validDineInv,
                                    isExpanded: true,
                                    decoration: _cleanInputDecoration(
                                      labelText: 'Kemasan Dine-In',
                                      fillColor: PosColors.softCream,
                                    ),
                                    items: [
                                      const DropdownMenuItem<String>(
                                        value: '',
                                        child: Text(
                                          'Tanpa Kemasan Dine-In',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      ...dineKemasanItems.map(
                                        (inv) => _buildInventoryDropdownItem(
                                          inv,
                                          InventoryCategory.kemasan,
                                        ),
                                      ),
                                    ],
                                    onChanged: (v) {
                                      if (v == null) return;
                                      setState(() {
                                        opt.dineInPackagingInventoryItemId = v;
                                        opt.dineInPackagingNamaBahan =
                                            _inventoryNameById(v);
                                      });
                                    },
                                  );
                                  final takeDropdown =
                                      DropdownButtonFormField<String>(
                                    initialValue: validTakeInv,
                                    isExpanded: true,
                                    decoration: _cleanInputDecoration(
                                      labelText: 'Kemasan Takeaway',
                                      fillColor: PosColors.softCream,
                                    ),
                                    items: [
                                      const DropdownMenuItem<String>(
                                        value: '',
                                        child: Text(
                                          'Tanpa Kemasan Takeaway',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      ...takeKemasanItems.map(
                                        (inv) => _buildInventoryDropdownItem(
                                          inv,
                                          InventoryCategory.kemasan,
                                        ),
                                      ),
                                    ],
                                    onChanged: (v) {
                                      if (v == null) return;
                                      setState(() {
                                        opt.takeawayPackagingInventoryItemId =
                                            v;
                                        opt.takeawayPackagingNamaBahan =
                                            _inventoryNameById(v);
                                      });
                                    },
                                  );
                                  return LayoutBuilder(
                                    builder: (context, packBox) {
                                      if (packBox.maxWidth >= 420) {
                                        return Row(
                                          children: [
                                            Expanded(child: dineDropdown),
                                            const SizedBox(width: 8),
                                            Expanded(child: takeDropdown),
                                          ],
                                        );
                                      }
                                      return Column(
                                        children: [
                                          dineDropdown,
                                          const SizedBox(height: 8),
                                          takeDropdown,
                                        ],
                                      );
                                    },
                                  );
                                },
                              ),
                            ],
                          ],
                        ),
                      );
                    }),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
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
          _buildCombinationRulesSubSection(),
        ],
      ),
    );
  }

  List<RequiredCombinationPackagingRule> get _parsedCombinationRules {
    final activeGroups = _parsedRequiredGroups;
    if (activeGroups.length < 2) return const [];
    final validOptionsByGroup = <String, Set<String>>{
      for (final g in activeGroups)
        g.groupId: g.options.map((o) => o.nama.trim()).toSet(),
    };
    final result = <RequiredCombinationPackagingRule>[];
    for (final rule in _combinationRules) {
      final cleanSel = <String, String>{};
      for (final entry in rule.selections.entries) {
        final opts = validOptionsByGroup[entry.key];
        final val = entry.value.trim();
        if (opts != null && opts.contains(val)) {
          cleanSel[entry.key] = val;
        }
      }
      if (cleanSel.length < 2) continue;
      final dineId = rule.dineInPackagingInventoryItemId.trim();
      final takeId = rule.takeawayPackagingInventoryItemId.trim();
      result.add(
        RequiredCombinationPackagingRule(
          selections: cleanSel,
          isAvailable: rule.isAvailable,
          dineInPackagingInventoryItemId:
              dineId.isNotEmpty ? _canonicalizeIdForMenu(dineId) : '',
          dineInPackagingNamaBahan:
              dineId.isNotEmpty ? rule.dineInPackagingNamaBahan : '',
          dineInPackagingQty: 1,
          takeawayPackagingInventoryItemId:
              takeId.isNotEmpty ? _canonicalizeIdForMenu(takeId) : '',
          takeawayPackagingNamaBahan:
              takeId.isNotEmpty ? rule.takeawayPackagingNamaBahan : '',
          takeawayPackagingQty: 1,
        ),
      );
    }
    return result;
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

  void _addCombinationRule() {
    final groups = _combinableRequiredGroups;
    if (groups.length < 2) return;
    setState(() {
      _combinationRules.add(
        _EditableCombinationRuleRow(
          selections: {for (final g in groups) g.groupId: g.options.first},
        ),
      );
    });
  }

  void _generateAllCombinationRules() {
    final groups = _combinableRequiredGroups;
    if (groups.length < 2) return;
    List<Map<String, String>> combos = [const {}];
    for (final g in groups) {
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
    String sig(Map<String, String> m) => groups
        .map((g) => '${g.groupId}:${(m[g.groupId] ?? '').toLowerCase()}')
        .join('|');
    final existingSigs = {for (final r in _combinationRules) sig(r.selections)};
    setState(() {
      for (final combo in combos) {
        if (!existingSigs.contains(sig(combo))) {
          _combinationRules.add(_EditableCombinationRuleRow(selections: combo));
        }
      }
    });
  }

  Widget _buildCombinationRulesSubSection() {
    final groups = _combinableRequiredGroups;
    if (groups.length < 2) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 24),
        _sectionLabel('Aturan Kemasan Kombinasi (Opsional)'),
        const Text(
          'Atur kemasan khusus saat customer memilih kombinasi dari 2+ grup (mis. ICE + NORMAL -> ICE CUP 20oz, HOT + NORMAL -> HOT CUP 15oz).',
          style: TextStyle(fontSize: 12, color: PosColors.mutedText),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _addCombinationRule,
              style: OutlinedButton.styleFrom(
                foregroundColor: PosColors.caramel,
                side: const BorderSide(color: PosColors.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.add_rounded, size: 17),
              label: const Text('Tambah Kombinasi'),
            ),
            OutlinedButton.icon(
              onPressed: _generateAllCombinationRules,
              style: OutlinedButton.styleFrom(
                foregroundColor: PosColors.espresso,
                side: const BorderSide(color: PosColors.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.grid_on_rounded, size: 16),
              label: const Text('Generate Semua Kombinasi'),
            ),
          ],
        ),
        if (_combinationRules.isNotEmpty) ...[
          const SizedBox(height: 12),
          ..._combinationRules.asMap().entries.map((entry) {
            final idx = entry.key;
            final rule = entry.value;
            final validDineInv =
                _resolveDropdownInvId(rule.dineInPackagingInventoryItemId);
            final validTakeInv =
                _resolveDropdownInvId(rule.takeawayPackagingInventoryItemId);
            final dineItems = _inventoryForCategory(
              InventoryCategory.kemasan,
              includeItemId: validDineInv,
            );
            final takeItems = _inventoryForCategory(
              InventoryCategory.kemasan,
              includeItemId: validTakeInv,
            );
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: PosColors.softCream,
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
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: PosColors.border),
                        ),
                        child: Text(
                          'Kombinasi ${idx + 1}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: PosColors.espresso,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            rule.isAvailable ? 'Tersedia' : 'Tidak Tersedia',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: rule.isAvailable
                                  ? PosColors.espresso
                                  : PosColors.danger,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Switch(
                            value: rule.isAvailable,
                            onChanged: (v) =>
                                setState(() => rule.isAvailable = v),
                          ),
                        ],
                      ),
                      IconButton(
                        tooltip: 'Hapus kombinasi',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => setState(() {
                          _combinationRules.removeAt(idx);
                        }),
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: PosColors.danger,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: groups.map((g) {
                      final currentVal = g.options
                              .contains(rule.selections[g.groupId])
                          ? rule.selections[g.groupId]!
                          : g.options.first;
                      rule.selections[g.groupId] = currentVal;
                      return SizedBox(
                        width: 170,
                        child: DropdownButtonFormField<String>(
                          initialValue: currentVal,
                          isExpanded: true,
                          decoration: _cleanInputDecoration(
                            labelText: g.title,
                            fillColor: Colors.white,
                          ),
                          items: g.options
                              .map(
                                (opt) => DropdownMenuItem<String>(
                                  value: opt,
                                  child: Text(
                                    opt,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v == null) return;
                            setState(() => rule.selections[g.groupId] = v);
                          },
                        ),
                      );
                    }).toList(),
                  ),
                  if (rule.isAvailable && _scopedInventory.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    LayoutBuilder(
                      builder: (context, packBox) {
                        final dineDrop = DropdownButtonFormField<String>(
                          initialValue: validDineInv,
                          isExpanded: true,
                          decoration: _cleanInputDecoration(
                            labelText: 'Kemasan Dine-In',
                            fillColor: Colors.white,
                          ),
                          items: [
                            const DropdownMenuItem<String>(
                              value: '',
                              child: Text(
                                'Tanpa Kemasan Dine-In',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            ...dineItems.map(
                              (inv) => _buildInventoryDropdownItem(
                                inv,
                                InventoryCategory.kemasan,
                              ),
                            ),
                          ],
                          onChanged: (v) {
                            if (v == null) return;
                            setState(() {
                              rule.dineInPackagingInventoryItemId = v;
                              rule.dineInPackagingNamaBahan =
                                  _inventoryNameById(v);
                            });
                          },
                        );
                        final takeDrop = DropdownButtonFormField<String>(
                          initialValue: validTakeInv,
                          isExpanded: true,
                          decoration: _cleanInputDecoration(
                            labelText: 'Kemasan Takeaway',
                            fillColor: Colors.white,
                          ),
                          items: [
                            const DropdownMenuItem<String>(
                              value: '',
                              child: Text(
                                'Tanpa Kemasan Takeaway',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            ...takeItems.map(
                              (inv) => _buildInventoryDropdownItem(
                                inv,
                                InventoryCategory.kemasan,
                              ),
                            ),
                          ],
                          onChanged: (v) {
                            if (v == null) return;
                            setState(() {
                              rule.takeawayPackagingInventoryItemId = v;
                              rule.takeawayPackagingNamaBahan =
                                  _inventoryNameById(v);
                            });
                          },
                        );
                        if (packBox.maxWidth >= 420) {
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
                    ),
                  ],
                ],
              ),
            );
          }),
        ],
      ],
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

  MenuItemModel _buildMenuModel({double? overrideDiscount}) {
    final price = _parsedPrice;
    final dinePackId = _canonicalizeIdForMenu(_defaultDineInPackagingId);
    final takePackId = _canonicalizeIdForMenu(_defaultTakeawayPackagingId);
    final hasDefaultDinePack = dinePackId.isNotEmpty;
    final cats = MenuItemModel.normalizeCategoryList(
      _selectedCategories,
      fallback: _categories.first.nama,
    );
    return MenuItemModel(
      menuId: widget.existing?.menuId ?? '',
      nama: _nameCtrl.text.trim(),
      kategori: cats.first,
      kategoriList: cats,
      harga: price,
      diskonTipe: _effectiveDiscountType,
      diskonNilai: overrideDiscount ?? _effectiveDiscountInput,
      labelVisual: _labelVisual,
      hasSizeOption: false,
      useDrinkOptions: false,
      variants: hasDefaultDinePack
          ? [
              MenuVariantOption(
                nama: 'Regular',
                harga: price,
                dineInPackagingInventoryItemId: dinePackId,
                dineInPackagingNamaBahan: _defaultDineInPackagingName,
                dineInPackagingQty: 1,
                takeawayPackagingInventoryItemId: takePackId,
                takeawayPackagingNamaBahan: _defaultTakeawayPackagingName,
                takeawayPackagingQty: 1,
              ),
            ]
          : const [],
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
      takeawayPackagingInventoryItemId:
          hasDefaultDinePack ? '' : takePackId,
      takeawayPackagingNamaBahan:
          hasDefaultDinePack ? '' : _defaultTakeawayPackagingName,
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
                  fontWeight: FontWeight.w800,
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
                                    fontWeight: FontWeight.w800,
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
                  fontWeight: FontWeight.w800,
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

  String? get _discountValidationError {
    if (_discountMode == _MenuDiscountMode.none) return null;
    final raw = _discountCtrl.text.trim();
    if (raw.isEmpty) return null;
    final parsed = _discountMode == _MenuDiscountMode.nominal
        ? InputValidators.parseRupiah(raw)
        : InputValidators.parseDecimal(raw);
    if (parsed == null || parsed < 0) {
      return 'Masukkan nilai diskon yang valid.';
    }
    if (parsed <= 0) return null;
    if (_discountMode == _MenuDiscountMode.persen && parsed >= 100) {
      return 'Diskon persen harus kurang dari 100%.';
    }
    if (_discountMode == _MenuDiscountMode.nominal &&
        _parsedPrice > 0 &&
        parsed >= _parsedPrice) {
      return 'Diskon nominal harus lebih kecil dari harga normal.';
    }
    return null;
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
          fontWeight: FontWeight.w800,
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
    required Widget child,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: PosColors.softCream,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: PosColors.border),
                ),
                child: Icon(icon, size: 17, color: PosColors.caramel),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: PosColors.espresso,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          if (subtitle != null && subtitle.isNotEmpty) ...[
            const SizedBox(height: 6),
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
      ),
    );
  }

  InputDecoration _cleanInputDecoration({
    String? labelText,
    String? hintText,
    String? prefixText,
    String? suffixText,
    Color fillColor = const Color(0xFFFAF6F0),
  }) {
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      prefixText: prefixText,
      suffixText: suffixText,
      labelStyle: const TextStyle(
        color: PosColors.espresso,
        fontSize: 13,
        fontWeight: FontWeight.w600,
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
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PosColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PosColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PosColors.caramel, width: 1.6),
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
      backgroundColor: const Color(0xFFF6F0E8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 780),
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
                      color: PosColors.caramel.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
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
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: PosColors.espresso,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Atur nama menu, ketersediaan cabang, varian ukuran & kemasan, serta resep HPP.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: PosColors.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Material(
                    color: Colors.white,
                    shape: const CircleBorder(
                      side: BorderSide(color: PosColors.border),
                    ),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.pop(context),
                      child: const SizedBox(
                        width: 34,
                        height: 34,
                        child: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: PosColors.espresso,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: PosColors.border),

            // Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Informasi Dasar & Cabang
                    _buildSectionCard(
                      icon: Icons.storefront_outlined,
                      title: 'Informasi Dasar & Cabang',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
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
                          const SizedBox(height: 12),
                          _sectionLabel('Ketersediaan Cabang'),
                          DropdownButtonFormField<String>(
                            initialValue: effectiveBranchValue,
                            isExpanded: true,
                            decoration: _cleanInputDecoration(
                              labelText: 'Target Cabang',
                            ),
                            items: [
                              const DropdownMenuItem<String>(
                                value: '',
                                child: Text('Semua Cabang (Global)'),
                              ),
                              ...configuredBranches.map(
                                (b) => DropdownMenuItem<String>(
                                  value: b.branchId,
                                  child: Text(
                                    'Khusus: ${b.nama}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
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

                    // 2. Foto Produk
                    _buildSectionCard(
                      icon: Icons.photo_camera_outlined,
                      title: 'Foto Produk',
                      child: Row(
                        children: [
                          Container(
                            width: 112,
                            height: 84,
                            decoration: BoxDecoration(
                              color: PosColors.softCream,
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
                                      size: 32,
                                    ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Gunakan PNG atau JPG yang jelas. Pilih foto dari Galeri Database atau upload langsung tanpa memasukkan URL.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: PosColors.mutedText,
                                    height: 1.35,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    FilledButton.tonal(
                                      onPressed: () async {
                                        final picked =
                                            await showMediaGalleryDialog(
                                          context,
                                          settings: widget.settings,
                                          menus: widget.menus,
                                          mediaRepo: widget.mediaRepo,
                                          initialMedia: widget.initialMedia,
                                          activeBranchId: widget.activeBranchId,
                                          pickerMode: true,
                                          onPickImage: widget.onPickImage,
                                        );
                                        if (picked != null && mounted) {
                                          setState(() => _imgCtrl.text = picked);
                                        }
                                      },
                                      child: const Text('Ubah'),
                                    ),
                                    if (_imgCtrl.text.trim().isNotEmpty)
                                      OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: PosColors.danger,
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
                    ),

                    // 3. Resep Normal & HPP
                    _buildSectionCard(
                      icon: Icons.restaurant_menu_outlined,
                      title: 'Resep Normal & HPP',
                      trailing: previewHpp > 0
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: PosColors.sage.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'HPP: ${CurrencyFormatter.formatIdr(previewHpp)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: PosColors.sage,
                                ),
                              ),
                            )
                          : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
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
                                  child: DropdownButtonFormField<String>(
                                    initialValue: _inventoryForCategory(
                                            InventoryCategory.bahanBaku)
                                        .any((i) => i.itemId == _selectedInvId)
                                        ? _selectedInvId
                                        : _inventoryForCategory(
                                                InventoryCategory.bahanBaku)
                                            .first
                                            .itemId,
                                    isExpanded: true,
                                    decoration: _cleanInputDecoration(
                                      labelText: 'Pilih Bahan',
                                    ),
                                    items: _inventoryForCategory(
                                            InventoryCategory.bahanBaku)
                                        .map(
                                          (inv) => _buildInventoryDropdownItem(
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
                                  width: 104,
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
                                const SizedBox(width: 6),
                                IconButton.filledTonal(
                                  tooltip: 'Tambah Bahan ke Resep',
                                  onPressed: _addIngredient,
                                  icon: const Icon(Icons.add_rounded),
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
                                  color: PosColors.softCream,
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
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      onPressed: () =>
                                          setState(() => _recipes.removeAt(idx)),
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                        color: PosColors.danger,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                          if (scopedInventory.isNotEmpty) ...[
                            const Divider(height: 22),
                            _sectionLabel('Kemasan Bawaan (Opsional)'),
                            Builder(
                              builder: (context) {
                                final validDineInv = _resolveDropdownInvId(
                                  _defaultDineInPackagingId,
                                );
                                final validTakeInv = _resolveDropdownInvId(
                                  _defaultTakeawayPackagingId,
                                );
                                final dineItems = _inventoryForCategory(
                                  InventoryCategory.kemasan,
                                  includeItemId: validDineInv,
                                );
                                final takeItems = _inventoryForCategory(
                                  InventoryCategory.kemasan,
                                  includeItemId: validTakeInv,
                                );
                                final dineDrop =
                                    DropdownButtonFormField<String>(
                                  initialValue: validDineInv,
                                  isExpanded: true,
                                  decoration: _cleanInputDecoration(
                                    labelText: 'Kemasan Dine-In',
                                  ),
                                  items: [
                                    const DropdownMenuItem<String>(
                                      value: '',
                                      child: Text(
                                        'Tanpa Kemasan Dine-In',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    ...dineItems.map(
                                      (inv) => _buildInventoryDropdownItem(
                                        inv,
                                        InventoryCategory.kemasan,
                                      ),
                                    ),
                                  ],
                                  onChanged: (v) {
                                    if (v == null) return;
                                    setState(() {
                                      _defaultDineInPackagingId = v;
                                      _defaultDineInPackagingName =
                                          _inventoryNameById(v);
                                    });
                                  },
                                );
                                final takeDrop =
                                    DropdownButtonFormField<String>(
                                  initialValue: validTakeInv,
                                  isExpanded: true,
                                  decoration: _cleanInputDecoration(
                                    labelText: 'Kemasan Takeaway',
                                  ),
                                  items: [
                                    const DropdownMenuItem<String>(
                                      value: '',
                                      child: Text(
                                        'Tanpa Kemasan Takeaway',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    ...takeItems.map(
                                      (inv) => _buildInventoryDropdownItem(
                                        inv,
                                        InventoryCategory.kemasan,
                                      ),
                                    ),
                                  ],
                                  onChanged: (v) {
                                    if (v == null) return;
                                    setState(() {
                                      _defaultTakeawayPackagingId = v;
                                      _defaultTakeawayPackagingName =
                                          _inventoryNameById(v);
                                    });
                                  },
                                );
                                return LayoutBuilder(
                                  builder: (context, box) {
                                    if (box.maxWidth >= 420) {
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
                              },
                            ),
                          ],
                        ],
                      ),
                    ),

                    // 4. Pilihan Wajib Customer (Custom per produk, Pilih 1)
                    _buildRequiredCustomerGroupsSectionCard(),

                    // 6. Diskon Katalog
                    _buildSectionCard(
                      icon: Icons.local_offer_outlined,
                      title: 'Diskon Katalog (Opsional)',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                flex: 6,
                                child: DropdownButtonFormField<_MenuDiscountMode>(
                                  initialValue: _discountMode,
                                  isExpanded: true,
                                  decoration: _cleanInputDecoration(
                                    labelText: 'Jenis Diskon',
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                      value: _MenuDiscountMode.none,
                                      child: Text(
                                        'Tanpa Diskon',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    DropdownMenuItem(
                                      value: _MenuDiscountMode.persen,
                                      child: Text(
                                        'Diskon Persen (%)',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    DropdownMenuItem(
                                      value: _MenuDiscountMode.nominal,
                                      child: Text(
                                        'Potongan Nominal (Rp)',
                                        overflow: TextOverflow.ellipsis,
                                      ),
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
                              if (_discountMode != _MenuDiscountMode.none) ...[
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
                                        ? const TextInputType.numberWithOptions(
                                            decimal: true,
                                          )
                                        : TextInputType.number,
                                    decoration: _cleanInputDecoration(
                                      labelText:
                                          _discountMode ==
                                                  _MenuDiscountMode.persen
                                              ? 'Diskon (%)'
                                              : 'Potongan (Rp)',
                                      prefixText:
                                          _discountMode ==
                                                  _MenuDiscountMode.nominal
                                              ? 'Rp '
                                              : null,
                                      suffixText:
                                          _discountMode ==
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
                                    fontWeight: FontWeight.w800,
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
                                      fontWeight: FontWeight.w800,
                                      color: PosColors.danger,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),

                    // 7. Kategori & Tampilan
                    _buildSectionCard(
                      icon: Icons.category_outlined,
                      title: 'Kategori & Tampilan',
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
                          const SizedBox(height: 14),
                          _sectionLabel('Label Visual'),
                          DropdownButtonFormField<String>(
                            initialValue: _labelVisual,
                            isExpanded: true,
                            decoration: _cleanInputDecoration(
                              labelText: 'Badge Promo / Sorotan',
                            ),
                            items: labelOptions
                                .map(
                                  (lbl) => DropdownMenuItem(
                                    value: lbl,
                                    child: Text(
                                      lbl.isEmpty ? 'Tanpa Label' : lbl,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _labelVisual = v);
                              }
                            },
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _descCtrl,
                            inputFormatters: InputValidators.maxLength(300),
                            maxLines: 2,
                            decoration: _cleanInputDecoration(
                              labelText: 'Deskripsi Menu',
                              hintText: 'Tulis deskripsi singkat menu...',
                            ),
                          ),
                        ],
                      ),
                    ),

                    // 8. Add-On Produk (Template Grup Toggle + Custom)
                    _buildSectionCard(
                      icon: Icons.tune_rounded,
                      title: 'Add-On Produk',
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
                                  child: DropdownButtonFormField<String>(
                                    initialValue: scopedInventory.any(
                                            (i) => i.itemId == _addonInvId)
                                        ? _addonInvId
                                        : '',
                                    isExpanded: true,
                                    decoration: _cleanInputDecoration(
                                      labelText: 'Bahan Baku Add-On',
                                    ),
                                    items: [
                                      const DropdownMenuItem(
                                        value: '',
                                        child: Text(
                                          'Tanpa Potong Stok',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      ..._inventoryForCategory(
                                        InventoryCategory.bahanBaku,
                                        includeItemId: _addonInvId,
                                      ).map(
                                        (inv) => _buildInventoryDropdownItem(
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
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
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
          hintText: 'Contoh: Matcha Series, Bundling',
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
