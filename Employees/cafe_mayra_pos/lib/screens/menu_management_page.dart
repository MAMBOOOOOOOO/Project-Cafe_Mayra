import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';

class MenuManagementPage extends StatefulWidget {
  const MenuManagementPage({
    super.key,
    required this.menus,
    required this.inventory,
    this.settings = const CafeSettings(),
    this.menuRepo,
    this.inventoryRepo,
    this.settingsRepo,
    this.onSaveMenu,
    this.onDeleteMenu,
    this.onToggleAvailability,
    this.onSaveCategories,
  });

  final List<MenuItemModel> menus;
  final List<InventoryItem> inventory;
  final CafeSettings settings;
  final MenuRepository? menuRepo;
  final InventoryRepository? inventoryRepo;
  final SettingsRepository? settingsRepo;
  final Future<void> Function(MenuItemModel item)? onSaveMenu;
  final Future<void> Function(String menuId)? onDeleteMenu;
  final Future<void> Function(String menuId, bool isAvailable)?
      onToggleAvailability;
  final Future<void> Function(
    List<CatalogCategoryConfig> categories,
    Map<String, String> renamedCategories,
  )? onSaveCategories;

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
      final raw = m.kategori.trim();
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
        final nextCategory = renamedCategories[menu.kategori];
        if (nextCategory != null && nextCategory != menu.kategori) {
          await widget.menuRepo!.upsertMenu(
            menu.copyWith(kategori: nextCategory),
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
        !widget.menus.any((m) => m.kategori == _categoryFilter)) {
      setState(() => _categoryFilter = 'Semua');
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Kategori katalog berhasil diperbarui.'),
      ),
    );
  }

  Future<void> _openEditor([MenuItemModel? existing]) async {
    final configs = _resolvedCategoryConfigs();
    final result = await showDialog<_MenuEditorResult>(
      context: context,
      builder: (_) => _MenuEditorDialog(
        existing: existing,
        inventory: widget.inventory,
        initialCategories: configs,
      ),
    );
    if (result == null) return;

    if (result.addedCategories.isNotEmpty) {
      final merged = List<CatalogCategoryConfig>.from(configs);
      final seen = merged.map((c) => c.nama.trim().toLowerCase()).toSet();
      for (final c in result.addedCategories) {
        if (seen.add(c.nama.trim().toLowerCase())) {
          merged.add(c);
        }
      }
      await _saveCategoryConfigs(merged);
    }

    if (widget.onSaveMenu != null) {
      await widget.onSaveMenu!(result.menu);
    } else {
      await widget.menuRepo?.upsertMenu(result.menu);
    }
  }

  Future<void> _confirmDelete(MenuItemModel menu) async {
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
    if (widget.onDeleteMenu != null) {
      await widget.onDeleteMenu!(menu.menuId);
    } else {
      await widget.menuRepo?.deleteMenu(menu.menuId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final configuredCategories = widget.settings.resolveCatalogCategories(
      widget.menus.map((m) => m.kategori),
    );
    final discountCount = widget.menus.where((m) => m.hasDiscount).length;

    final categories = <String>[
      'Semua',
      'Diskon',
      ...configuredCategories,
    ];

    final activeFilter =
        categories.contains(_categoryFilter) ? _categoryFilter : 'Semua';

    final filtered = widget.menus.where((m) {
      final matchCat = switch (activeFilter) {
        'Semua' => true,
        'Diskon' => m.hasDiscount,
        _ => m.kategori == activeFilter,
      };
      final q = _search.trim().toLowerCase();
      final matchQ = q.isEmpty ||
          m.nama.toLowerCase().contains(q) ||
          m.kategori.toLowerCase().contains(q);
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
                  if (widget.menus.isEmpty)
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
                : ListView.separated(
                    controller: _listScrollCtrl,
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final m = filtered[idx];
                      final hasRecipe = m.resep.isNotEmpty;
                      final servings =
                          m.maxServingsFromInventory(widget.inventory);
                      final hpp = m.calculateHpp(widget.inventory);
                      final isDrink =
                          widget.settings.categoryUsesDrinkOptions(m.kategori);
                      final addons = m.effectiveAddons(isDrink: isDrink);
                      final catColor =
                          widget.settings.colorForCategory(m.kategori);
                      final catIcon =
                          widget.settings.iconForCategory(m.kategori);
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
                                  ? Image.network(
                                      m.gambarUrl,
                                      fit: BoxFit.cover,
                                      cacheWidth: 140,
                                      gaplessPlayback: true,
                                      errorBuilder: (_, _, _) => Icon(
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
                              CatalogCategoryBadge(
                                label: m.kategori,
                                icon: widget.settings.iconForCategory(
                                  m.kategori,
                                ),
                                color: widget.settings.colorForCategory(
                                  m.kategori,
                                ),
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
                              if (m.effectiveVariants(isDrink: isDrink).length >
                                      1 ||
                                  addons.isNotEmpty)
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
                                      if (m
                                              .effectiveVariants(
                                                  isDrink: isDrink)
                                              .length >
                                          1)
                                        '${m.effectiveVariants(isDrink: isDrink).length} varian',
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
                                      : PosColors.amber.withValues(alpha: 0.14),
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
                                        : PosColors.amber,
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
  bool _newUseDrinkOptions = true;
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
    return widget.menus.where((m) => m.kategori == targetName).length;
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
    final nextIcon = _newUseDrinkOptions
        ? iconOptions[_entries.length % 4].key
        : 'bento';
    setState(() {
      _entries.add(
        _EditableCategoryEntry(
          id: 'cat_${_nextEntrySeq++}',
          nama: raw,
          useDrinkOptions: _newUseDrinkOptions,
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
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '$menuCount produk',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: PosColors.mutedText,
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text(
                                      'Opsi Gula & Es',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: PosColors.mutedText,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    SizedBox(
                                      height: 26,
                                      child: Transform.scale(
                                        scale: 0.78,
                                        child: Switch(
                                          value: entry.useDrinkOptions,
                                          onChanged: (v) => setState(
                                            () => entry.useDrinkOptions = v,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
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
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              title: const Text(
                                'Tampilkan opsi Gula & Es untuk kategori baru ini',
                                style: TextStyle(fontSize: 12.5),
                              ),
                              value: _newUseDrinkOptions,
                              onChanged: (v) =>
                                  setState(() => _newUseDrinkOptions = v),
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
  });

  final MenuItemModel menu;
  final List<CatalogCategoryConfig> addedCategories;
}

class _MenuEditorDialog extends StatefulWidget {
  const _MenuEditorDialog({
    this.existing,
    required this.inventory,
    required this.initialCategories,
  });

  final MenuItemModel? existing;
  final List<InventoryItem> inventory;
  final List<CatalogCategoryConfig> initialCategories;

  @override
  State<_MenuEditorDialog> createState() => _MenuEditorDialogState();
}

enum _MenuDiscountMode { none, persen, nominal }

class _EditableVariantRow {
  _EditableVariantRow({String nama = '', String hargaText = ''})
      : nameCtrl = TextEditingController(text: nama),
        priceCtrl = TextEditingController(text: hargaText);

  final TextEditingController nameCtrl;
  final TextEditingController priceCtrl;

  void dispose() {
    nameCtrl.dispose();
    priceCtrl.dispose();
  }
}

class _MenuEditorDialogState extends State<_MenuEditorDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _discountCtrl;
  late final TextEditingController _addonNameCtrl;
  late final TextEditingController _addonPriceCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _imgCtrl;
  late final TextEditingController _qtyCtrl;
  bool _showImageUrlInput = false;

  late List<CatalogCategoryConfig> _categories;
  final List<CatalogCategoryConfig> _addedCategories = [];
  late String _category;
  late String _labelVisual;
  late final List<_EditableVariantRow> _variantRows = [];
  late List<MenuAddonOption> _addons;
  late bool _isAvailable;
  late _MenuDiscountMode _discountMode;
  late List<RecipeIngredient> _recipes;
  String? _selectedInvId;

  bool _categoryIsDrink(String categoryName) {
    final target = categoryName.trim().toLowerCase();
    for (final c in _categories) {
      if (c.nama.trim().toLowerCase() == target) {
        return c.useDrinkOptions;
      }
    }
    return !(target.contains('makan') ||
        target.contains('snack') ||
        target.contains('pastry'));
  }

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _categories = List<CatalogCategoryConfig>.from(widget.initialCategories);
    if (_categories.isEmpty) {
      _categories.addAll(CatalogCategoryConfig.defaults);
    }

    final existingCategory = e?.kategori.trim() ?? '';
    if (existingCategory.isNotEmpty &&
        !_categories.any((c) => c.nama == existingCategory)) {
      _categories.add(
        CatalogCategoryConfig(nama: existingCategory, useDrinkOptions: true),
      );
    }

    _nameCtrl = TextEditingController(text: e?.nama ?? '');
    _addonNameCtrl = TextEditingController();
    _addonPriceCtrl = TextEditingController(text: '5000');
    _descCtrl = TextEditingController(text: e?.deskripsi ?? '');
    _imgCtrl = TextEditingController(text: e?.gambarUrl ?? '');
    _showImageUrlInput = (e?.gambarUrl.trim() ?? '').isEmpty;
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

    _category = existingCategory.isNotEmpty
        ? existingCategory
        : _categories.first.nama;
    final isDrink = _categoryIsDrink(_category);
    _labelVisual = e?.labelVisual.trim() ?? '';

    if (e != null) {
      final existingVariants = e.effectiveVariants(isDrink: isDrink);
      if (existingVariants.isNotEmpty) {
        for (final v in existingVariants) {
          _variantRows.add(
            _EditableVariantRow(
              nama: v.nama,
              hargaText: v.harga > 0 ? v.harga.round().toString() : '',
            ),
          );
        }
      } else {
        _variantRows.add(
          _EditableVariantRow(
            nama: 'Regular',
            hargaText: e.harga > 0 ? e.harga.round().toString() : '',
          ),
        );
      }
    } else {
      _variantRows.add(_EditableVariantRow(nama: 'Regular', hargaText: ''));
    }

    _addons = List<MenuAddonOption>.from(
      e != null
          ? e.effectiveAddons(isDrink: isDrink)
          : (isDrink
              ? MenuAddonOption.defaultDrinkAddons
              : (_category.toLowerCase().contains('makan')
                  ? MenuAddonOption.defaultFoodAddons
                  : const [])),
    );
    _isAvailable = e?.isAvailable ?? true;
    _recipes = List<RecipeIngredient>.from(e?.resep ?? const []);
    if (widget.inventory.isNotEmpty) {
      _selectedInvId = widget.inventory.first.itemId;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _discountCtrl.dispose();
    for (final row in _variantRows) {
      row.dispose();
    }
    _addonNameCtrl.dispose();
    _addonPriceCtrl.dispose();
    _descCtrl.dispose();
    _imgCtrl.dispose();
    _qtyCtrl.dispose();
    super.dispose();
  }

  String _unitFor(String invId) {
    for (final inv in widget.inventory) {
      if (inv.itemId == invId) return inv.satuan;
    }
    return '';
  }

  double get _parsedPrice {
    for (final row in _variantRows) {
      final p = double.tryParse(row.priceCtrl.text.trim()) ?? 0;
      if (p > 0) return p;
    }
    return 0;
  }

  List<MenuVariantOption> get _parsedVariants {
    final result = <MenuVariantOption>[];
    for (final row in _variantRows) {
      final nama = row.nameCtrl.text.trim();
      final harga = double.tryParse(row.priceCtrl.text.trim()) ?? 0;
      if (nama.isNotEmpty && harga > 0) {
        result.add(MenuVariantOption(nama: nama, harga: harga));
      }
    }
    return result;
  }

  double get _parsedDiscountValue =>
      double.tryParse(_discountCtrl.text.trim()) ?? 0;

  PromoType get _effectiveDiscountType =>
      _discountMode == _MenuDiscountMode.nominal
          ? PromoType.nominal
          : PromoType.persen;

  double get _effectiveDiscountInput =>
      _discountMode == _MenuDiscountMode.none ? 0 : _parsedDiscountValue;

  MenuItemModel _buildPreviewModel() {
    final variants = _parsedVariants;
    final hasMultiVariants = variants.length > 1;
    return MenuItemModel(
      menuId: widget.existing?.menuId ?? '',
      nama: _nameCtrl.text.trim(),
      kategori: _category,
      harga: _parsedPrice,
      diskonTipe: _effectiveDiscountType,
      diskonNilai: _effectiveDiscountInput,
      labelVisual: _labelVisual,
      hasSizeOption: hasMultiVariants,
      variants: hasMultiVariants ? variants : const [],
      customAddons: _addons,
      deskripsi: _descCtrl.text.trim(),
      gambarUrl: _imgCtrl.text.trim(),
      isAvailable: _isAvailable,
      resep: _recipes,
    );
  }

  void _upsertAddon(MenuAddonOption addon) {
    final cleanName = addon.nama.trim();
    if (cleanName.isEmpty || addon.harga < 0) return;
    setState(() {
      final idx = _addons.indexWhere(
        (a) => a.nama.toLowerCase() == cleanName.toLowerCase(),
      );
      final normalized = MenuAddonOption(nama: cleanName, harga: addon.harga);
      if (idx >= 0) {
        _addons[idx] = normalized;
      } else {
        _addons.add(normalized);
      }
    });
  }

  void _addCustomAddonFromInputs() {
    final nama = _addonNameCtrl.text.trim();
    final harga = double.tryParse(_addonPriceCtrl.text.trim()) ?? 0;
    if (nama.isEmpty || harga < 0) return;
    _upsertAddon(MenuAddonOption(nama: nama, harga: harga));
    _addonNameCtrl.clear();
  }

  String? get _discountValidationError {
    if (_discountMode == _MenuDiscountMode.none) return null;
    final val = _parsedDiscountValue;
    if (val <= 0) return null;
    if (_discountMode == _MenuDiscountMode.persen && val >= 100) {
      return 'Diskon persen harus kurang dari 100%.';
    }
    if (_discountMode == _MenuDiscountMode.nominal &&
        _parsedPrice > 0 &&
        val >= _parsedPrice) {
      return 'Diskon nominal harus lebih kecil dari harga normal.';
    }
    return null;
  }

  Future<void> _openQuickAddCategory() async {
    final ctrl = TextEditingController();
    bool useDrinkOptions = true;
    final created = await showDialog<CatalogCategoryConfig>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setInner) => AlertDialog(
          title: const Text('Tambah Kategori Katalog'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Nama Kategori',
                  hintText: 'Contoh: Matcha Series, Bundling',
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Tampilkan opsi Gula & Es',
                  style: TextStyle(fontSize: 13),
                ),
                value: useDrinkOptions,
                onChanged: (v) => setInner(() => useDrinkOptions = v),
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
                final name = ctrl.text.trim();
                if (name.isEmpty ||
                    name.toLowerCase() == 'semua' ||
                    name.toLowerCase() == 'diskon') {
                  return;
                }
                Navigator.pop(
                  ctx,
                  CatalogCategoryConfig(
                    nama: name,
                    useDrinkOptions: useDrinkOptions,
                  ),
                );
              },
              child: const Text('Tambahkan'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (created == null) return;

    setState(() {
      final existingIdx = _categories.indexWhere(
        (c) => c.nama.trim().toLowerCase() == created.nama.toLowerCase(),
      );
      if (existingIdx >= 0) {
        _category = _categories[existingIdx].nama;
      } else {
        _categories.add(created);
        _addedCategories.add(created);
        _category = created.nama;
      }
    });
  }

  void _addIngredient() {
    if (_selectedInvId == null) return;
    final amount = double.tryParse(_qtyCtrl.text.trim()) ?? 0;
    if (amount <= 0) return;

    InventoryItem? inv;
    for (final item in widget.inventory) {
      if (item.itemId == _selectedInvId) {
        inv = item;
        break;
      }
    }
    if (inv == null) return;
    final selected = inv;

    setState(() {
      final existingIdx =
          _recipes.indexWhere((r) => r.inventoryItemId == selected.itemId);
      final next = RecipeIngredient(
        inventoryItemId: selected.itemId,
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
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.7,
          color: PosColors.mutedText,
        ),
      ),
    );
  }

  InputDecoration _cleanInputDecoration({
    String? labelText,
    String? hintText,
    String? prefixText,
    String? suffixText,
  }) {
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      prefixText: prefixText,
      suffixText: suffixText,
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: PosColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: PosColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: PosColors.caramel, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final previewMenu = _buildPreviewModel();
    final discountError = _discountValidationError;
    final labelOptions = <String>[
      ...MenuItemModel.visualLabelPresets,
      if (_labelVisual.isNotEmpty &&
          !MenuItemModel.visualLabelPresets.contains(_labelVisual))
        _labelVisual,
    ];
    final presetAddons = <MenuAddonOption>[
      ...MenuAddonOption.defaultDrinkAddons,
      ...MenuAddonOption.defaultFoodAddons,
    ];
    final previewHpp = previewMenu.calculateHpp(widget.inventory);

    return Dialog(
      backgroundColor: const Color(0xFFFBF7F2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 740),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 18, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.existing == null ? 'Tambah Menu Baru' : 'Edit Produk',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: PosColors.espresso,
                      ),
                    ),
                  ),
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

            // Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 6, 22, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _sectionLabel('Nama Produk'),
                    TextField(
                      controller: _nameCtrl,
                      decoration: _cleanInputDecoration(
                        labelText: 'Nama Menu',
                        hintText: 'Contoh: Butterscotch Sea Salt Latte',
                      ),
                    ),
                    const SizedBox(height: 14),

                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 6,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _sectionLabel('Kategori'),
                              Row(
                                children: [
                                  Expanded(
                                    child: DropdownButtonFormField<String>(
                                      initialValue: _category,
                                      isExpanded: true,
                                      decoration: _cleanInputDecoration(),
                                      items: _categories
                                          .map(
                                            (c) => DropdownMenuItem(
                                              value: c.nama,
                                              child: Text(
                                                c.nama,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          )
                                          .toList(),
                                      onChanged: (v) {
                                        if (v == null) return;
                                        setState(() => _category = v);
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  IconButton.filledTonal(
                                    tooltip: 'Tambah Kategori Baru',
                                    onPressed: _openQuickAddCategory,
                                    icon: const Icon(Icons.add_rounded),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 5,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _sectionLabel('Label Visual'),
                              DropdownButtonFormField<String>(
                                initialValue: _labelVisual,
                                isExpanded: true,
                                decoration: _cleanInputDecoration(),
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
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    _sectionLabel('Ukuran / Varian & Harga'),
                    ..._variantRows.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final row = entry.value;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 4,
                              child: TextField(
                                controller: row.nameCtrl,
                                onChanged: (_) => setState(() {}),
                                decoration: _cleanInputDecoration(
                                  hintText: idx == 0
                                      ? 'mis. Regular'
                                      : 'mis. Medium / Large',
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 5,
                              child: TextField(
                                controller: row.priceCtrl,
                                onChanged: (_) => setState(() {}),
                                keyboardType: TextInputType.number,
                                decoration: _cleanInputDecoration(
                                  labelText:
                                      idx == 0 ? 'Harga Normal (Rp)' : null,
                                  hintText: idx == 0 ? null : 'Harga',
                                  prefixText: 'Rp ',
                                ),
                              ),
                            ),
                            if (_variantRows.length > 1) ...[
                              const SizedBox(width: 6),
                              Material(
                                color: Colors.white,
                                shape: const CircleBorder(
                                  side: BorderSide(color: PosColors.border),
                                ),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: () => setState(() {
                                    final removed = _variantRows.removeAt(idx);
                                    removed.dispose();
                                  }),
                                  child: const SizedBox(
                                    width: 34,
                                    height: 34,
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 16,
                                      color: PosColors.mutedText,
                                    ),
                                  ),
                                ),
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
                          _variantRows.add(_EditableVariantRow());
                        }),
                        style: TextButton.styleFrom(
                          foregroundColor: PosColors.caramel,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                        ),
                        icon: const Icon(Icons.add_rounded, size: 17),
                        label: const Text(
                          'Tambah varian',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    _sectionLabel('Foto Produk'),
                    Row(
                      children: [
                        Container(
                          width: 94,
                          height: 68,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: PosColors.border),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(13),
                            child: _imgCtrl.text.trim().isNotEmpty
                                ? Image.network(
                                    _imgCtrl.text.trim(),
                                    fit: BoxFit.cover,
                                    cacheWidth: 220,
                                    filterQuality: FilterQuality.low,
                                    gaplessPlayback: true,
                                    errorBuilder: (_, _, _) => const Icon(
                                      Icons.image_not_supported_outlined,
                                      color: PosColors.mutedText,
                                    ),
                                  )
                                : const Icon(
                                    Icons.local_cafe_outlined,
                                    color: PosColors.caramel,
                                  ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: PosColors.espresso,
                            side: const BorderSide(color: PosColors.border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () => setState(
                            () => _showImageUrlInput = !_showImageUrlInput,
                          ),
                          child: Text(
                            _showImageUrlInput ? 'Tutup URL' : 'Ganti foto',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    if (_showImageUrlInput) ...[
                      const SizedBox(height: 8),
                      TextField(
                        controller: _imgCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: _cleanInputDecoration(
                          labelText: 'URL Gambar Produk',
                          hintText: 'https://...',
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),

                    _sectionLabel('Deskripsi & Ketersediaan'),
                    TextField(
                      controller: _descCtrl,
                      maxLines: 2,
                      decoration: _cleanInputDecoration(
                        hintText: 'Tulis deskripsi singkat menu...',
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text(
                        'Menu Tersedia untuk Dipesan',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      value: _isAvailable,
                      onChanged: (v) => setState(() => _isAvailable = v),
                    ),
                    const SizedBox(height: 8),

                    // Diskon Katalog
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _sectionLabel('Diskon Katalog (Opsional)'),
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
                                    onChanged: (_) => setState(() {}),
                                    keyboardType: TextInputType.number,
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
                            const SizedBox(height: 6),
                            Text(
                              discountError,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: PosColors.danger,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ] else if (previewMenu.hasDiscount) ...[
                            const SizedBox(height: 8),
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
                    const SizedBox(height: 12),

                    // Add-On / Topping Berbayar
                    Material(
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: PosColors.border),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _sectionLabel('Add-On / Topping Berbayar'),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: presetAddons.map((preset) {
                                final active = _addons.any(
                                  (a) =>
                                      a.nama.toLowerCase() ==
                                      preset.nama.toLowerCase(),
                                );
                                return FilterChip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    '${preset.nama} (+${CurrencyFormatter.formatIdr(preset.harga)})',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  selected: active,
                                  onSelected: (sel) {
                                    setState(() {
                                      if (sel) {
                                        _upsertAddon(preset);
                                      } else {
                                        _addons.removeWhere(
                                          (a) =>
                                              a.nama.toLowerCase() ==
                                              preset.nama.toLowerCase(),
                                        );
                                      }
                                    });
                                  },
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: TextField(
                                    controller: _addonNameCtrl,
                                    decoration: _cleanInputDecoration(
                                      labelText: 'Add-On Kustom',
                                      hintText: 'Mis. Vanilla Syrup',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 3,
                                  child: TextField(
                                    controller: _addonPriceCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: _cleanInputDecoration(
                                      labelText: 'Harga',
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
                            if (_addons.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: _addons.asMap().entries.map((entry) {
                                  final idx = entry.key;
                                  final a = entry.value;
                                  return InputChip(
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: PosColors.softCream,
                                    label: Text(
                                      '${a.nama} (+${CurrencyFormatter.formatIdr(a.harga)})',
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
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Resep / HPP
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _sectionLabel('Resep Bahan Baku'),
                              if (previewHpp > 0)
                                Text(
                                  'HPP: ${CurrencyFormatter.formatIdr(previewHpp)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: PosColors.sage,
                                  ),
                                ),
                            ],
                          ),
                          if (widget.inventory.isEmpty)
                            const Text(
                              'Belum ada bahan baku di inventori.',
                              style: TextStyle(
                                fontSize: 12,
                                color: PosColors.amber,
                              ),
                            )
                          else
                            Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: DropdownButtonFormField<String>(
                                    initialValue: _selectedInvId,
                                    isExpanded: true,
                                    decoration: _cleanInputDecoration(
                                      labelText: 'Pilih Bahan',
                                    ),
                                    items: widget.inventory
                                        .map(
                                          (inv) => DropdownMenuItem(
                                            value: inv.itemId,
                                            child: Text(
                                              '${inv.namaBahan} (${inv.satuan})',
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (v) =>
                                        setState(() => _selectedInvId = v),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                SizedBox(
                                  width: 90,
                                  child: TextField(
                                    controller: _qtyCtrl,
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
                            const SizedBox(height: 8),
                            ..._recipes.asMap().entries.map((entry) {
                              final idx = entry.key;
                              final ing = entry.value;
                              final unit = _unitFor(ing.inventoryItemId);
                              final amtText = ing.jumlahPakai ==
                                      ing.jumlahPakai.roundToDouble()
                                  ? ing.jumlahPakai.toInt().toString()
                                  : ing.jumlahPakai.toStringAsFixed(1);
                              return Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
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
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Full-width bottom Simpan button
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 18),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: PosColors.caramel,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: discountError != null
                    ? null
                    : () {
                        final price = _parsedPrice;
                        if (_nameCtrl.text.trim().isEmpty || price <= 0) return;
                        final diskonVal = switch (_discountMode) {
                          _MenuDiscountMode.none => 0.0,
                          _MenuDiscountMode.persen =>
                            _parsedDiscountValue.clamp(0.0, 99.0).toDouble(),
                          _MenuDiscountMode.nominal =>
                            _parsedDiscountValue.clamp(0.0, price).toDouble(),
                        };
                        final variants = _parsedVariants;
                        final hasMultiVariants = variants.length > 1;
                        Navigator.pop(
                          context,
                          _MenuEditorResult(
                            menu: MenuItemModel(
                              menuId: widget.existing?.menuId ?? '',
                              nama: _nameCtrl.text.trim(),
                              kategori: _category,
                              harga: price,
                              diskonTipe: _effectiveDiscountType,
                              diskonNilai: diskonVal,
                              labelVisual: _labelVisual,
                              hasSizeOption: hasMultiVariants,
                              variants: hasMultiVariants ? variants : const [],
                              customAddons: _addons,
                              deskripsi: _descCtrl.text.trim(),
                              gambarUrl: _imgCtrl.text.trim(),
                              isAvailable: _isAvailable,
                              resep: _recipes,
                            ),
                            addedCategories: _addedCategories,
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
