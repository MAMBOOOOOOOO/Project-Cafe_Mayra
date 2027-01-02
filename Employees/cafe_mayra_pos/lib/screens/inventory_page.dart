import 'dart:async';
import 'dart:math' as math;
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import '../theme/pos_theme.dart';
import '../widgets/hover_data_row.dart';
import '../widgets/pos_action_button.dart';
import '../widgets/relation_blocked_dialog.dart';
import '../widgets/resizable_table.dart';
import '../widgets/searchable_keyword_dropdown.dart';
import '../widgets/staggered_entrance.dart';

class InventoryPage extends StatefulWidget {
  const InventoryPage({
    super.key,
    required this.inventory,
    this.menus = const [],
    this.stockLogs = const [],
    this.settings = const CafeSettings(),
    this.activeBranchId = '',
    this.inventoryRepo,
    this.settingsRepo,
    this.onSaveItem,
    this.onDeleteItem,
    this.onAdjustStock,
    this.onSaveUnits,
  });

  final List<InventoryItem> inventory;
  final List<MenuItemModel> menus;
  final List<StockMutationLog> stockLogs;
  final CafeSettings settings;
  final String activeBranchId;
  final InventoryRepository? inventoryRepo;
  final SettingsRepository? settingsRepo;
  final Future<void> Function(InventoryItem item)? onSaveItem;
  final Future<void> Function(String itemId)? onDeleteItem;
  final Future<void> Function(
    String itemId,
    double delta,
    String tipe,
    String catatan,
  )? onAdjustStock;
  final Future<void> Function(List<String> units)? onSaveUnits;

  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  static const int _logsPageStep = 25;

  String _search = '';
  bool _onlyLowStock = false;
  int _activeTab = 0; // 0 = Stok Bahan Baku, 1 = Stok Kemasan, 2 = Riwayat Mutasi
  int _logsDisplayLimit = _logsPageStep;
  Timer? _logsLazyTimer;
  bool _logsLazyLoading = false;
  List<String>? _customUnitsCache;
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _listScrollCtrl = SmoothScrollController();
  final ScrollController _logsScrollCtrl = SmoothScrollController();

  @override
  void didUpdateWidget(covariant InventoryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(
      widget.settings.inventoryUnits,
      oldWidget.settings.inventoryUnits,
    )) {
      _customUnitsCache = null;
    }
  }

  @override
  void dispose() {
    _logsLazyTimer?.cancel();
    _searchCtrl.dispose();
    _listScrollCtrl.dispose();
    _logsScrollCtrl.dispose();
    super.dispose();
  }

  String _formatQty(double value) {
    if (value == value.roundToDouble()) {
      final intVal = value.round();
      final neg = intVal < 0;
      final digits = intVal.abs().toString();
      final buf = StringBuffer();
      for (int i = 0; i < digits.length; i++) {
        final fromEnd = digits.length - i;
        if (i > 0 && fromEnd % 3 == 0) buf.write('.');
        buf.write(digits[i]);
      }
      return neg ? '-$buf' : buf.toString();
    }
    return CurrencyFormatter.formatNumber(value);
  }

  void _scheduleLogsLazyLoad() {
    if (_logsLazyLoading) return;
    setState(() => _logsLazyLoading = true);
    _logsLazyTimer?.cancel();
    _logsLazyTimer = Timer(const Duration(milliseconds: 150), () {
      if (!mounted) return;
      _loadNextLogsBatch();
    });
  }

  void _loadNextLogsBatch() {
    _logsLazyTimer?.cancel();
    setState(() {
      _logsLazyLoading = false;
      _logsDisplayLimit += _logsPageStep;
    });
  }

  List<String> _resolvedUnitOptions() {
    final result = <String>[];
    final seenLower = <String>{};
    void addUnit(String raw) {
      final clean = raw.trim();
      if (clean.isEmpty) return;
      if (seenLower.add(clean.toLowerCase())) {
        result.add(clean);
      }
    }

    for (final u in (_customUnitsCache ?? widget.settings.inventoryUnits)) {
      addUnit(u);
    }
    for (final item in widget.inventory) {
      addUnit(item.satuan);
    }
    if (result.isEmpty) {
      for (final u in CafeSettings.defaultInventoryUnits) {
        addUnit(u);
      }
    }
    return result;
  }

  String get _defaultBranchId => widget.settings.primaryBranchId;

  CafeBranch get _activeBranch => widget.settings.resolveBranchById(
        widget.activeBranchId.trim().isNotEmpty
            ? widget.activeBranchId
            : _defaultBranchId,
      );

  List<InventoryItem> get _branchInventory {
    if (widget.activeBranchId.trim().isEmpty) return widget.inventory;
    final branchId = _activeBranch.branchId;
    return widget.inventory
        .where(
          (item) =>
              item.belongsToBranch(branchId, defaultBranchId: _defaultBranchId),
        )
        .toList();
  }

  List<StockMutationLog> get _branchStockLogs {
    if (widget.activeBranchId.trim().isEmpty) return widget.stockLogs;
    final branchId = _activeBranch.branchId;
    return widget.stockLogs
        .where(
          (log) =>
              log.belongsToBranch(branchId, defaultBranchId: _defaultBranchId),
        )
        .toList();
  }

  Set<String> _usedUnitsLower() => _branchInventory
      .map((item) => item.satuan.trim().toLowerCase())
      .where((u) => u.isNotEmpty)
      .toSet();

  Future<void> _saveUnits(List<String> units) async {
    setState(() => _customUnitsCache = List<String>.from(units));
    if (widget.onSaveUnits != null) {
      await widget.onSaveUnits!(units);
      return;
    }
    await widget.settingsRepo?.saveSettings(
      widget.settings.copyWith(inventoryUnits: units),
    );
  }

  Future<void> _openPageUnitsDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ManageUnitsDialog(
        initialUnits: _resolvedUnitOptions(),
        usedUnitsLower: _usedUnitsLower(),
        focusAddInput: false,
        onUnitsChanged: (updatedUnits, _) async => _saveUnits(updatedUnits),
      ),
    );
  }

  Map<InventoryCategory, List<String>> _existingBrandSuggestionsByCategory() {
    final byCategory = <InventoryCategory, List<String>>{
      InventoryCategory.bahanBaku: <String>[],
      InventoryCategory.kemasan: <String>[],
    };
    final seenByCategory = <InventoryCategory, Set<String>>{
      InventoryCategory.bahanBaku: <String>{},
      InventoryCategory.kemasan: <String>{},
    };
    for (final item in _branchInventory) {
      final clean = item.namaBrand.trim();
      if (clean.isEmpty) continue;
      if (seenByCategory[item.kategori]!.add(clean.toLowerCase())) {
        byCategory[item.kategori]!.add(clean);
      }
    }
    for (final list in byCategory.values) {
      list.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    }
    return byCategory;
  }

  Future<void> _openManageDialog([InventoryItem? existing]) async {
    final defaultCategory = _activeTab == 1
        ? InventoryCategory.kemasan
        : InventoryCategory.bahanBaku;
    final brandsByCategory = _existingBrandSuggestionsByCategory();
    final result = await showDialog<
        ({InventoryItem? savedItem, double? delta, String? tipe, String? catatan})>(
      context: context,
      builder: (_) => _InventoryManageDialog(
        existing: existing,
        initialCategory: existing?.kategori ?? defaultCategory,
        existingBrands: brandsByCategory[existing?.kategori ?? defaultCategory] ??
            const <String>[],
        existingBrandsByCategory: brandsByCategory,
        initialUnits: _resolvedUnitOptions(),
        usedUnitsLower: _usedUnitsLower(),
        activeBranchId: _activeBranch.branchId,
        onSaveUnits: _saveUnits,
      ),
    );
    if (result == null) return;

    if (result.savedItem != null) {
      if (widget.onSaveItem != null) {
        await widget.onSaveItem!(result.savedItem!);
      } else {
        await widget.inventoryRepo?.upsertItem(result.savedItem!);
      }
      return;
    }

    if (existing != null && result.delta != null) {
      final tipe = result.tipe ?? 'restock';
      final catatan = result.catatan ?? '';
      if (widget.onAdjustStock != null) {
        await widget.onAdjustStock!(existing.itemId, result.delta!, tipe, catatan);
      } else {
        await widget.inventoryRepo?.adjustStock(
          existing.itemId,
          result.delta!,
          tipe: tipe,
          catatan: catatan,
        );
      }
    }
  }

  Future<void> _confirmDelete(InventoryItem item) async {
    final relationCheck = RelationGuards.checkInventoryDelete(
      itemId: item.itemId,
      sourceItemId: item.sourceItemId,
      branchId: item.branchId.trim().isNotEmpty
          ? item.branchId
          : _activeBranch.branchId,
      itemName: item.namaBahan,
      menus: widget.menus,
      settings: widget.settings,
    );
    if (relationCheck.hasRelations) {
      await showRelationBlockedDialog(
        context,
        title: 'Bahan Tidak Dapat Dihapus',
        message: relationCheck.message,
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          item.kategori == InventoryCategory.kemasan
              ? 'Hapus Kemasan?'
              : 'Hapus Bahan Baku?',
        ),
        content: Text(
          'Item "${item.namaBahan}" akan dihapus permanen dari inventori.',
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
      if (widget.onDeleteItem != null) {
        await widget.onDeleteItem!(item.itemId);
      } else {
        await widget.inventoryRepo?.deleteItem(item.itemId);
      }
    } on StateError catch (err) {
      if (!mounted) return;
      await showRelationBlockedDialog(
        context,
        title: 'Bahan Tidak Dapat Dihapus',
        message: err.message,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final branchInventory = _branchInventory;
    final branchLogs = _branchStockLogs;
    final bahanItems = branchInventory
        .where((i) => i.kategori == InventoryCategory.bahanBaku)
        .toList();
    final kemasanItems = branchInventory
        .where((i) => i.kategori == InventoryCategory.kemasan)
        .toList();
    final activeCategory = _activeTab == 1
        ? InventoryCategory.kemasan
        : InventoryCategory.bahanBaku;
    final categoryItems =
        _activeTab == 1 ? kemasanItems : bahanItems;
    final lowCount = categoryItems.where((i) => i.isLowStock).length;
    final totalStockValue = branchInventory.fold<double>(
      0,
      (sum, item) => sum + item.nilaiTotalStok,
    );
    final categoryStockValue = categoryItems.fold<double>(
      0,
      (sum, item) => sum + item.nilaiTotalStok,
    );
    final q = _search.trim().toLowerCase();
    final filtered = categoryItems.where((i) {
      if (_onlyLowStock && !i.isLowStock) return false;
      if (q.isNotEmpty &&
          !i.namaBahan.toLowerCase().contains(q) &&
          !i.namaBrand.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();

    final filteredLogs = branchLogs.where((log) {
      if (q.isEmpty) return true;
      return log.namaBahan.toLowerCase().contains(q) ||
          log.catatan.toLowerCase().contains(q) ||
          log.tipeLabel.toLowerCase().contains(q);
    }).toList();
    final branches = widget.settings.resolveBranches();
    final healthyCount = (categoryItems.length - lowCount).clamp(0, categoryItems.length);
    final activeKpiValue = _activeTab == 2 ? totalStockValue : categoryStockValue;
    final activeKpiTitle = _activeTab == 2
        ? 'Estimasi Nilai Persediaan Aktif'
        : 'Estimasi Nilai Persediaan Aktif (${activeCategory.label})';

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Clean Editorial Header (Title + Actions only)
          StaggeredFadeSlideIn(
            order: 0,
            child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 10,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Manajemen Stok & Kartu Stok',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: PosColors.espresso,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.activeBranchId.trim().isNotEmpty &&
                            branches.length > 1
                        ? 'Cabang Aktif: ${_activeBranch.nama}'
                        : 'Pantau saldo bahan baku, kemasan, nilai persediaan, dan mutasi stok.',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: widget.activeBranchId.trim().isNotEmpty &&
                              branches.length > 1
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: widget.activeBranchId.trim().isNotEmpty &&
                              branches.length > 1
                          ? PosColors.espresso
                          : PosColors.mutedText,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (branchInventory.isEmpty)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      onPressed: () =>
                          widget.inventoryRepo?.seedDefaultInventoryIfEmpty(),
                      icon: const Icon(Icons.auto_awesome, size: 16),
                      label: const Text('Muat Stok Contoh'),
                    ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: PosColors.espresso,
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: _openPageUnitsDialog,
                    icon: const Icon(Icons.straighten_rounded, size: 16),
                    label: const Text('Kelola Satuan'),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.espresso,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: () => _openManageDialog(),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(
                      _activeTab == 1 ? 'Tambah Kemasan' : 'Tambah Bahan',
                    ),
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
                _buildKpiCard(
                  title: activeKpiTitle,
                  icon: Icons.account_balance_wallet_outlined,
                  accentColor: PosColors.caramel,
                  value: CurrencyFormatter.formatIdr(activeKpiValue),
                  subtitle:
                      'Total semua persediaan: ${CurrencyFormatter.formatIdr(totalStockValue)}',
                  highlight: true,
                ),
                _buildKpiCard(
                  title: _activeTab == 1 ? 'Item Kemasan' : 'Item Bahan Baku',
                  icon: _activeTab == 1
                      ? Icons.takeout_dining_outlined
                      : Icons.inventory_2_outlined,
                  accentColor: PosColors.espresso,
                  value: '${categoryItems.length} item',
                  subtitle:
                      '${bahanItems.length} Bahan Baku • ${kemasanItems.length} Kemasan',
                ),
                _buildKpiCard(
                  title: 'Stok Aman',
                  icon: Icons.check_circle_outline_rounded,
                  accentColor: PosColors.sage,
                  value: '$healthyCount item',
                  valueColor: PosColors.sage,
                  subtitle: 'Di atas batas minimum',
                ),
                _buildKpiCard(
                  title: 'Perlu Restock',
                  icon: Icons.warning_amber_rounded,
                  accentColor: lowCount > 0 ? PosColors.danger : PosColors.sage,
                  value: '$lowCount item',
                  valueColor: lowCount > 0 ? PosColors.danger : PosColors.sage,
                  subtitle: lowCount > 0
                      ? 'Klik untuk filter stok menipis'
                      : 'Semua stok mencukupi',
                  onTap: _activeTab == 2
                      ? null
                      : () => setState(() => _onlyLowStock = !_onlyLowStock),
                  activeBorder: _activeTab != 2 && _onlyLowStock,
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

          // Unified White Card: Segmented Tabs + Search/Filter + Structured Table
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
                  // Integrated Toolbar (Segmented Tabs + Search + Filter)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _buildTabPill(
                              label: 'Stok Bahan Baku (${bahanItems.length})',
                              icon: Icons.inventory_2_outlined,
                              index: 0,
                            ),
                            _buildTabPill(
                              label: 'Stok Kemasan (${kemasanItems.length})',
                              icon: Icons.takeout_dining_outlined,
                              index: 1,
                            ),
                            _buildTabPill(
                              label: 'Riwayat Mutasi (${branchLogs.length})',
                              icon: Icons.history_rounded,
                              index: 2,
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            SizedBox(
                              width: 240,
                              height: 36,
                              child: TextField(
                                controller: _searchCtrl,
                                inputFormatters:
                                    InputValidators.searchQuery(maxLength: 80),
                                onChanged: (v) =>
                                    setState(() => _search = v.trim()),
                                style: const TextStyle(fontSize: 13),
                                decoration: InputDecoration(
                                  hintText: _activeTab == 2
                                      ? 'Cari mutasi...'
                                      : _activeTab == 1
                                          ? 'Cari kemasan...'
                                          : 'Cari bahan baku...',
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
                                          padding:
                                              const EdgeInsets.only(right: 6),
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
                            ),
                            if (_activeTab != 2) ...[
                              ChoiceChip(
                                label: Text('Semua (${categoryItems.length})'),
                                selected: !_onlyLowStock,
                                visualDensity: VisualDensity.compact,
                                onSelected: (_) =>
                                    setState(() => _onlyLowStock = false),
                              ),
                              ChoiceChip(
                                label: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.warning_amber_rounded,
                                      size: 15,
                                      color: _onlyLowStock
                                          ? Colors.white
                                          : PosColors.danger,
                                    ),
                                    const SizedBox(width: 5),
                                    Text('Stok Menipis ($lowCount)'),
                                  ],
                                ),
                                selected: _onlyLowStock,
                                visualDensity: VisualDensity.compact,
                                onSelected: (_) =>
                                    setState(() => _onlyLowStock = true),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: PosColors.border),

                  // Structured Content Area
                  Expanded(
                    child: _activeTab == 2
                        ? _buildMutationLogsView(filteredLogs)
                        : filtered.isEmpty
                            ? _buildEmptyState(
                                icon: _activeTab == 1
                                    ? Icons.takeout_dining_outlined
                                    : Icons.inventory_2_outlined,
                                message: _activeTab == 1
                                    ? (_onlyLowStock
                                        ? 'Semua stok kemasan masih aman.'
                                        : 'Belum ada data stok kemasan.')
                                    : (_onlyLowStock
                                        ? 'Semua stok bahan baku masih aman.'
                                        : 'Belum ada data stok bahan baku.'),
                              )
                            : _buildInventoryTable(filtered),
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

  Widget _buildKpiCard({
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
              ? PosColors.danger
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

  Widget _buildTabPill({
    required String label,
    required IconData icon,
    required int index,
  }) {
    final selected = _activeTab == index;
    return ChoiceChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 15,
            color: selected ? Colors.white : PosColors.espresso,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? Colors.white : PosColors.espresso,
            ),
          ),
        ],
      ),
      selected: selected,
      showCheckmark: false,
      selectedColor: PosColors.espresso,
      backgroundColor: Colors.white,
      shape: const StadiumBorder(),
      side: BorderSide(
        color: selected ? PosColors.espresso : PosColors.border,
      ),
      visualDensity: VisualDensity.compact,
      onSelected: (_) => setState(() => _activeTab = index),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String message,
  }) {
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
            child: Icon(icon, size: 22, color: PosColors.mutedText),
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

  Widget _buildInventoryTable(List<InventoryItem> items) {
    return LayoutBuilder(
      builder: (context, box) {
        final isTable = box.maxWidth >= 900;
        if (!isTable) {
          return ListView.separated(
            controller: _listScrollCtrl,
            padding: EdgeInsets.zero,
            itemCount: items.length,
            separatorBuilder: (_, _) =>
                const Divider(height: 1, color: PosColors.border),
            itemBuilder: (_, idx) => _buildCompactInventoryRow(items[idx]),
          );
        }

        return ResizableDataTable(
          columns: const [
            ResizableTableColumn(
              label: 'NAMA ITEM & BRAND',
              initialFraction: 0.30,
              minWidth: 210,
            ),
            ResizableTableColumn(
              label: 'STOK & BATAS MINIMUM',
              initialFraction: 0.22,
              minWidth: 185,
            ),
            ResizableTableColumn(
              label: 'HARGA SATUAN',
              initialFraction: 0.12,
              minWidth: 100,
              align: TextAlign.right,
            ),
            ResizableTableColumn(
              label: 'NILAI STOK',
              initialFraction: 0.13,
              minWidth: 100,
              align: TextAlign.right,
            ),
            ResizableTableColumn(
              label: 'AKSI',
              initialFraction: 0.23,
              minWidth: 264,
              align: TextAlign.right,
            ),
          ],
          itemCount: items.length,
          scrollController: _listScrollCtrl,
          rowVerticalPadding: 12,
          rowBackgroundBuilder: (idx) => items[idx].isLowStock
              ? PosColors.danger.withValues(alpha: 0.025)
              : null,
          rowCellsBuilder: (_, idx) => _buildDesktopInventoryCells(items[idx]),
        );
      },
    );
  }

  double _stockHealthRatio(InventoryItem item) {
    if (item.stokSaatIni <= 0) return 0.0;
    final ceiling = item.batasMinimum > 0
        ? math.max(item.batasMinimum * 3.0, item.stokSaatIni)
        : math.max(item.stokSaatIni, 1.0);
    return (item.stokSaatIni / ceiling).clamp(0.06, 1.0);
  }

  Color _stockHealthColor(InventoryItem item) {
    if (item.stokSaatIni <= 0 || item.isLowStock) return PosColors.danger;
    if (item.batasMinimum > 0 && item.stokSaatIni <= item.batasMinimum * 1.5) {
      return PosColors.amber;
    }
    return PosColors.sage;
  }

  List<Widget> _buildDesktopInventoryCells(InventoryItem item) {
    final healthColor = _stockHealthColor(item);
    final ratio = _stockHealthRatio(item);
    final isEmpty = item.stokSaatIni <= 0;

    return [
      // Col 1: Name, Brand & Pack Price
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: healthColor,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.namaBahan,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: PosColors.espresso,
                        ),
                      ),
                    ),
                    if (item.namaBrand.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: PosColors.softCream,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: PosColors.border),
                        ),
                        child: Text(
                          item.namaBrand,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: PosColors.mutedText,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (item.hargaBeliPerBrand > 0 && item.isiPerBrand > 0) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Brand: ${CurrencyFormatter.formatIdr(item.hargaBeliPerBrand)} / ${CurrencyFormatter.formatNumber(item.isiPerBrand)} ${item.satuan}',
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
          ),
        ],
      ),

      // Col 2: Stock level + Min + Progress Bar
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        '${_formatQty(item.stokSaatIni)} ${item.satuan}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: item.isLowStock
                              ? PosColors.danger
                              : PosColors.espresso,
                          fontFeatures: const [
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                    if (item.isLowStock) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: PosColors.danger.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          isEmpty ? 'Habis' : 'Menipis',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: PosColors.danger,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'Min ${_formatQty(item.batasMinimum)}',
                style: const TextStyle(
                  fontSize: 11,
                  color: PosColors.mutedText,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 5,
              backgroundColor: PosColors.softCream,
              valueColor: AlwaysStoppedAnimation<Color>(healthColor),
            ),
          ),
        ],
      ),

      // Col 3: Unit Cost
      Text(
        item.hargaPerSatuan > 0
            ? '${CurrencyFormatter.formatIdr(item.hargaPerSatuan)}/${item.satuan}'
            : '—',
        textAlign: TextAlign.right,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 12.5,
          color: PosColors.mutedText,
          fontWeight: FontWeight.w500,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),

      // Col 4: Stock Value
      Text(
        item.nilaiTotalStok > 0
            ? CurrencyFormatter.formatIdr(item.nilaiTotalStok)
            : 'Rp 0',
        textAlign: TextAlign.right,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: item.nilaiTotalStok > 0
              ? PosColors.espresso
              : PosColors.mutedText,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),

      // Col 5: Actions
      Row(
        mainAxisAlignment: MainAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: PosColors.espresso,
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            onPressed: () => _openManageDialog(item),
            icon: const Icon(Icons.edit_outlined, size: 15),
            label: const Text('Restock / Edit'),
          ),
          const SizedBox(width: 6),
          PosIconActionButton.remove(
            tooltip: 'Hapus',
            icon: Icons.delete_outline,
            size: 34,
            onPressed: () => _confirmDelete(item),
          ),
        ],
      ),
    ];
  }

  Widget _buildCompactInventoryRow(InventoryItem item) {
    final healthColor = _stockHealthColor(item);
    final ratio = _stockHealthRatio(item);
    return Container(
      color: item.isLowStock
          ? PosColors.danger.withValues(alpha: 0.025)
          : Colors.transparent,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: healthColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.namaBahan,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: PosColors.espresso,
                  ),
                ),
              ),
              if (item.namaBrand.isNotEmpty) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: PosColors.softCream,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: PosColors.border),
                  ),
                  child: Text(
                    item.namaBrand,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: PosColors.mutedText,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '${_formatQty(item.stokSaatIni)} ${item.satuan}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: item.isLowStock ? PosColors.danger : PosColors.espresso,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Min ${_formatQty(item.batasMinimum)}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: PosColors.mutedText,
                ),
              ),
              const Spacer(),
              Text(
                CurrencyFormatter.formatIdr(item.nilaiTotalStok),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: PosColors.espresso,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 4,
              backgroundColor: PosColors.softCream,
              valueColor: AlwaysStoppedAnimation<Color>(healthColor),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: PosColors.espresso,
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
                onPressed: () => _openManageDialog(item),
                icon: const Icon(Icons.edit_outlined, size: 15),
                label: const Text('Restock / Edit'),
              ),
              const SizedBox(width: 6),
              PosIconActionButton.remove(
                tooltip: 'Hapus',
                icon: Icons.delete_outline,
                size: 34,
                onPressed: () => _confirmDelete(item),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMutationLogsView(List<StockMutationLog> logs) {
    if (logs.isEmpty) {
      return _buildEmptyState(
        icon: Icons.history_rounded,
        message:
            'Belum ada riwayat mutasi stok (restock, penjualan, opname, atau void).',
      );
    }

    final visibleCount = math.min(_logsDisplayLimit, logs.length);
    final remaining = (logs.length - visibleCount).clamp(0, logs.length);
    final hasMore = remaining > 0;

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (hasMore &&
            !_logsLazyLoading &&
            notification.metrics.axis == Axis.vertical &&
            notification.metrics.maxScrollExtent > 0 &&
            notification.metrics.extentAfter <= 120) {
          _scheduleLogsLazyLoad();
        }
        return false;
      },
      child: ListView.separated(
        controller: _logsScrollCtrl,
        scrollCacheExtent: const ScrollCacheExtent.pixels(200),
        padding: EdgeInsets.zero,
        itemCount: visibleCount + (hasMore ? 1 : 0),
        separatorBuilder: (_, _) =>
            const Divider(height: 1, color: PosColors.border),
        itemBuilder: (_, idx) {
          if (idx >= visibleCount) {
            return InkWell(
              onTap: _loadNextLogsBatch,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 16,
                  horizontal: 20,
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_logsLazyLoading) ...[
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: PosColors.caramel,
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Text(
                      _logsLazyLoading
                          ? 'Memuat mutasi berikutnya ($remaining lagi)...'
                          : 'Tampilkan lebih banyak ($remaining lagi)',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: PosColors.caramel,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }
          final log = logs[idx];
          final isPositive = log.delta >= 0;
          final accent = isPositive ? PosColors.sage : PosColors.danger;
          final deltaStr =
              '${isPositive ? '+' : ''}${_formatQty(log.delta)} ${log.satuan}';

          return HoverDataRow(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isPositive
                          ? Icons.south_west_rounded
                          : Icons.north_east_rounded,
                      color: accent,
                      size: 17,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              log.namaBahan,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: PosColors.espresso,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: PosColors.softCream,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: PosColors.border),
                              ),
                              child: Text(
                                log.tipeLabel,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: PosColors.espresso,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          [
                            'Stok: ${_formatQty(log.stokSebelum)} → ${_formatQty(log.stokSesudah)} ${log.satuan}',
                            if (log.catatan.isNotEmpty) log.catatan,
                            DateFormatter.dateTime(log.createdAt),
                          ].join(' • '),
                          style: const TextStyle(
                            fontSize: 12,
                            color: PosColors.mutedText,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      deltaStr,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: accent,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _InventoryManageDialog extends StatefulWidget {
  const _InventoryManageDialog({
    this.existing,
    this.initialCategory = InventoryCategory.bahanBaku,
    this.existingBrands = const <String>[],
    this.existingBrandsByCategory = const <InventoryCategory, List<String>>{},
    this.initialUnits = CafeSettings.defaultInventoryUnits,
    this.usedUnitsLower = const <String>{},
    this.activeBranchId = '',
    this.onSaveUnits,
  });

  final InventoryItem? existing;
  final InventoryCategory initialCategory;
  final List<String> existingBrands;
  final Map<InventoryCategory, List<String>> existingBrandsByCategory;
  final List<String> initialUnits;
  final Set<String> usedUnitsLower;
  final String activeBranchId;
  final Future<void> Function(List<String> units)? onSaveUnits;

  @override
  State<_InventoryManageDialog> createState() => _InventoryManageDialogState();
}

class _InventoryManageDialogState extends State<_InventoryManageDialog> {
  static final List<TextInputFormatter> _unsignedDecimalFormatters =
      InputValidators.unsignedDecimal();
  static final List<TextInputFormatter> _signedDecimalFormatters =
      InputValidators.signedDecimal();
  static final List<TextInputFormatter> _rupiahFormatters =
      InputValidators.integerOnly();

  List<String> get _activeCategoryBrands {
    final scoped = widget.existingBrandsByCategory[_selectedCategory];
    if (scoped != null) return scoped;
    return widget.existingBrands;
  }

  // 0 = Restock / Mutasi (khusus item existing), 1 = Edit Info & Brand
  late int _activeTab;

  // Controllers tab Edit / Tambah Bahan / Kemasan
  late final TextEditingController _nameCtrl;
  late final TextEditingController _brandNameCtrl;
  final FocusNode _brandFocusNode = FocusNode();
  late final TextEditingController _stockCtrl;
  late InventoryCategory _selectedCategory;
  late String _selectedUnit;
  late List<String> _unitOptions;
  late final TextEditingController _minCtrl;
  late final TextEditingController _brandPriceCtrl;
  late final TextEditingController _brandQtyCtrl;

  // Controllers & state tab Restock / Mutasi
  final _adjustCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  String _selectedTipe = 'restock';
  late bool _restockByBrand;

  String? _errorMsg;

  bool get _hasBrandPack => (widget.existing?.isiPerBrand ?? 0) > 0;

  static String _formatPlainNumber(double value) {
    if (value <= 0) return '';
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  static String _formatPlainQty(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _activeTab = e == null ? 1 : 0;
    _selectedCategory = e?.kategori ?? widget.initialCategory;
    _restockByBrand = (e?.isiPerBrand ?? 0) > 0;

    final baseUnits = widget.initialUnits.isNotEmpty
        ? List<String>.from(widget.initialUnits)
        : List<String>.from(CafeSettings.defaultInventoryUnits);
    final rawUnit = (e?.satuan ?? '').trim();
    final matchedPreset = baseUnits.firstWhere(
      (u) => u.toLowerCase() == rawUnit.toLowerCase(),
      orElse: () => '',
    );
    if (rawUnit.isEmpty) {
      _selectedUnit = baseUnits.first;
      _unitOptions = baseUnits;
    } else if (matchedPreset.isNotEmpty) {
      _selectedUnit = matchedPreset;
      _unitOptions = baseUnits;
    } else {
      _selectedUnit = rawUnit;
      _unitOptions = [...baseUnits, rawUnit];
    }

    _nameCtrl = TextEditingController(text: e?.namaBahan ?? '');
    _brandNameCtrl = TextEditingController(text: e?.namaBrand ?? '');
    _stockCtrl = TextEditingController(
      text: e != null
          ? (e.stokSaatIni == 0 ? '0' : _formatPlainNumber(e.stokSaatIni))
          : '',
    );
    _minCtrl = TextEditingController(
      text: e != null
          ? (e.batasMinimum == 0 ? '0' : _formatPlainNumber(e.batasMinimum))
          : '100',
    );
    final legacyOnlyUnitCost = e != null &&
        e.hargaBeliPerBrand <= 0 &&
        e.isiPerBrand <= 0 &&
        e.hargaPerSatuan > 0;
    _brandPriceCtrl = TextEditingController(
      text: e != null
          ? _formatPlainNumber(
              legacyOnlyUnitCost ? e.hargaPerSatuan : e.hargaBeliPerBrand,
            )
          : '',
    );
    _brandQtyCtrl = TextEditingController(
      text: e != null
          ? _formatPlainNumber(legacyOnlyUnitCost ? 1 : e.isiPerBrand)
          : '',
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _brandNameCtrl.dispose();
    _brandFocusNode.dispose();
    _stockCtrl.dispose();
    _minCtrl.dispose();
    _brandPriceCtrl.dispose();
    _brandQtyCtrl.dispose();
    _adjustCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _clearError() {
    if (_errorMsg != null) setState(() => _errorMsg = null);
  }

  Future<void> _openManageUnitsDialog({required bool focusAddInput}) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ManageUnitsDialog(
        initialUnits: _unitOptions,
        usedUnitsLower: widget.usedUnitsLower,
        focusAddInput: focusAddInput,
        onUnitsChanged: (updatedUnits, addedUnit) async {
          if (mounted) {
            setState(() {
              _unitOptions = updatedUnits;
              if (addedUnit != null) {
                _selectedUnit = addedUnit;
              } else if (!_unitOptions.contains(_selectedUnit) &&
                  _unitOptions.isNotEmpty) {
                _selectedUnit = _unitOptions.first;
              }
              _errorMsg = null;
            });
          }
          await widget.onSaveUnits?.call(updatedUnits);
        },
      ),
    );
  }

  void _recalculateUnitPrice() {
    setState(() => _errorMsg = null);
  }

  void _submitMutation() {
    final item = widget.existing;
    if (item == null) return;
    final useBrandMode =
        _selectedTipe == 'restock' && _hasBrandPack && _restockByBrand;
    final brandLabel = item.namaBrand.isNotEmpty ? item.namaBrand : 'Brand';
    final rawVal = InputValidators.parseDecimal(_adjustCtrl.text);
    if (rawVal == null || rawVal == 0) {
      setState(() => _errorMsg = 'Masukkan jumlah mutasi yang valid.');
      return;
    }
    if (_selectedTipe != 'koreksi' && rawVal < 0) {
      setState(
        () => _errorMsg = 'Jumlah tidak boleh bernilai negatif (< 0).',
      );
      return;
    }
    final delta = useBrandMode
        ? rawVal * item.isiPerBrand
        : (_selectedTipe == 'waste' ? -rawVal : rawVal);
    if (item.stokSaatIni + delta < 0) {
      setState(
        () => _errorMsg =
            'Stok setelah mutasi tidak boleh kurang dari 0 (${CurrencyFormatter.formatNumber(item.stokSaatIni)} ${item.satuan} tersedia).',
      );
      return;
    }
    final userNote = _noteCtrl.text.trim();
    final resolvedNote = useBrandMode
        ? (userNote.isEmpty
            ? '${_formatPlainQty(rawVal)}x $brandLabel (${CurrencyFormatter.formatNumber(item.isiPerBrand)} ${item.satuan})'
            : '${_formatPlainQty(rawVal)}x $brandLabel (${CurrencyFormatter.formatNumber(item.isiPerBrand)} ${item.satuan}) • $userNote')
        : userNote;
    Navigator.pop(
      context,
      (
        savedItem: null,
        delta: delta,
        tipe: _selectedTipe,
        catatan: resolvedNote,
      ),
    );
  }

  void _submitSaveItem() {
    final nama = _nameCtrl.text.trim();
    if (nama.isEmpty) {
      setState(
        () => _errorMsg = _selectedCategory == InventoryCategory.kemasan
            ? 'Nama kemasan wajib diisi.'
            : 'Nama bahan baku wajib diisi.',
      );
      return;
    }
    double? parseValidNonNegative(String raw) {
      final clean = raw.trim();
      if (clean.isEmpty) return 0.0;
      final v = InputValidators.parseDecimal(clean);
      if (v == null || v < 0) return null;
      return v;
    }

    double? parseValidRupiah(String raw) {
      final clean = raw.trim();
      if (clean.isEmpty) return 0.0;
      return InputValidators.parseRupiah(clean);
    }

    final parsedStock = parseValidNonNegative(_stockCtrl.text);
    final parsedMin = parseValidNonNegative(_minCtrl.text);
    final brandPriceVal = parseValidRupiah(_brandPriceCtrl.text);
    final brandQtyVal = parseValidNonNegative(_brandQtyCtrl.text);

    if (parsedStock == null || parsedMin == null) {
      setState(
        () => _errorMsg =
            'Stok saat ini dan batas minimum harus angka valid (>= 0).',
      );
      return;
    }
    if (brandPriceVal == null || brandQtyVal == null) {
      setState(
        () => _errorMsg =
            'Harga beli per brand dan isi per brand harus angka valid (>= 0).',
      );
      return;
    }
    if (brandPriceVal > 0 && brandQtyVal <= 0) {
      setState(
        () => _errorMsg =
            'Isi per Brand harus lebih dari 0 agar harga satuan dapat dihitung.',
      );
      return;
    }
    if (brandQtyVal > 0 && brandPriceVal <= 0) {
      setState(
        () => _errorMsg =
            'Harga Beli per Brand harus lebih dari 0 jika Isi per Brand diisi.',
      );
      return;
    }

    final effectiveUnitCost = InventoryItem.calculateUnitCost(
      brandPrice: brandPriceVal,
      brandQuantity: brandQtyVal,
    );

    Navigator.pop(
      context,
      (
        savedItem: InventoryItem(
          itemId: widget.existing?.itemId ?? '',
          namaBahan: nama,
          namaBrand: _brandNameCtrl.text.trim(),
          kategori: _selectedCategory,
          stokSaatIni: parsedStock,
          satuan: _selectedUnit,
          batasMinimum: parsedMin,
          hargaBeliPerBrand: brandPriceVal,
          isiPerBrand: brandQtyVal,
          hargaPerSatuan: effectiveUnitCost,
          branchId: widget.existing?.branchId.trim().isNotEmpty == true
              ? widget.existing!.branchId
              : widget.activeBranchId,
          sourceItemId: widget.existing?.sourceItemId ?? '',
          updatedAt: DateTime.now(),
        ),
        delta: null,
        tipe: null,
        catatan: null,
      ),
    );
  }

  List<Widget> _buildMutationSection(InventoryItem item) {
    final useBrandMode =
        _selectedTipe == 'restock' && _hasBrandPack && _restockByBrand;
    final parsedInput = InputValidators.parseDecimal(_adjustCtrl.text);
    final previewDelta = (parsedInput != null && parsedInput > 0)
        ? (useBrandMode ? parsedInput * item.isiPerBrand : parsedInput)
        : 0.0;
    final brandLabel = item.namaBrand.isNotEmpty ? item.namaBrand : 'Brand';

    return [
      const Text(
        'Jenis Mutasi Stok',
        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          ChoiceChip(
            label: const Text('Restock Masuk (+)'),
            selected: _selectedTipe == 'restock',
            onSelected: (_) => setState(() {
              _selectedTipe = 'restock';
              if (_adjustCtrl.text.startsWith('-')) {
                _adjustCtrl.text = _adjustCtrl.text.replaceFirst('-', '');
              }
              _errorMsg = null;
            }),
          ),
          ChoiceChip(
            label: const Text('Koreksi Opname (+/-)'),
            selected: _selectedTipe == 'koreksi',
            onSelected: (_) => setState(() {
              _selectedTipe = 'koreksi';
              _errorMsg = null;
            }),
          ),
          ChoiceChip(
            label: const Text('Waste / Rusak (-)'),
            selected: _selectedTipe == 'waste',
            onSelected: (_) => setState(() {
              _selectedTipe = 'waste';
              if (_adjustCtrl.text.startsWith('-')) {
                _adjustCtrl.text = _adjustCtrl.text.replaceFirst('-', '');
              }
              _errorMsg = null;
            }),
          ),
        ],
      ),
      if (_selectedTipe == 'restock' && _hasBrandPack) ...[
        const SizedBox(height: 12),
        const Text(
          'Cara Input Restock',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: Text(
                'Kemasan $brandLabel (${CurrencyFormatter.formatNumber(item.isiPerBrand)} ${item.satuan})',
              ),
              selected: _restockByBrand,
              onSelected: (_) => setState(() {
                _restockByBrand = true;
                _errorMsg = null;
              }),
            ),
            ChoiceChip(
              label: Text('Satuan (${item.satuan})'),
              selected: !_restockByBrand,
              onSelected: (_) => setState(() {
                _restockByBrand = false;
                _errorMsg = null;
              }),
            ),
          ],
        ),
      ],
      const SizedBox(height: 12),
      TextField(
        controller: _adjustCtrl,
        inputFormatters: _selectedTipe == 'koreksi'
            ? _signedDecimalFormatters
            : _unsignedDecimalFormatters,
        keyboardType: TextInputType.numberWithOptions(
          signed: _selectedTipe == 'koreksi',
          decimal: true,
        ),
        onChanged: (_) => setState(() => _errorMsg = null),
        decoration: InputDecoration(
          labelText: useBrandMode
              ? 'Jumlah Kemasan ($brandLabel)'
              : (_selectedTipe == 'restock'
                  ? 'Jumlah Masuk'
                  : _selectedTipe == 'waste'
                      ? 'Jumlah Terbuang'
                      : 'Selisih Opname (+/-)'),
          suffixText: useBrandMode ? ' kemasan' : ' ${item.satuan}',
          hintText: useBrandMode
              ? 'Contoh: 2'
              : (_selectedTipe == 'koreksi'
                  ? 'Contoh: 250 atau -100'
                  : 'Contoh: 500'),
        ),
      ),
      if (useBrandMode) ...[
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: PosColors.softCream,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: PosColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                previewDelta > 0
                    ? 'Total masuk otomatis: +${CurrencyFormatter.formatNumber(previewDelta)} ${item.satuan} '
                        '(${_formatPlainQty(parsedInput!)} × ${CurrencyFormatter.formatNumber(item.isiPerBrand)} ${item.satuan})'
                    : '1 kemasan $brandLabel = ${CurrencyFormatter.formatNumber(item.isiPerBrand)} ${item.satuan}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: previewDelta > 0 ? PosColors.sage : PosColors.mutedText,
                ),
              ),
              if (previewDelta > 0) ...[
                const SizedBox(height: 2),
                Text(
                  [
                    'Stok: ${CurrencyFormatter.formatNumber(item.stokSaatIni)} → ${CurrencyFormatter.formatNumber(item.stokSaatIni + previewDelta)} ${item.satuan}',
                    if (item.hargaBeliPerBrand > 0)
                      'Total belanja: ${CurrencyFormatter.formatIdr(parsedInput! * item.hargaBeliPerBrand)}',
                  ].join(' • '),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: PosColors.espresso,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
      const SizedBox(height: 10),
      TextField(
        controller: _noteCtrl,
        inputFormatters: InputValidators.maxLength(160),
        decoration: const InputDecoration(
          labelText: 'Catatan Mutasi (opsional)',
          hintText: 'Mis. Faktur supplier, tumpah, stock opname',
        ),
      ),
    ];
  }

  List<Widget> _buildEditInfoSection() {
    final unitLabel = _selectedUnit;
    final parsedBrandPrice =
        InputValidators.parseRupiah(_brandPriceCtrl.text) ?? 0;
    final parsedBrandQty =
        InputValidators.parseDecimal(_brandQtyCtrl.text) ?? 0;
    final computedUnitCost = InventoryItem.calculateUnitCost(
      brandPrice: parsedBrandPrice,
      brandQuantity: parsedBrandQty,
    );

    return [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Kategori Stok',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: PosColors.espresso,
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<InventoryCategory>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: InventoryCategory.bahanBaku,
                icon: Icon(Icons.inventory_2_outlined, size: 16),
                label: Text('Stok Bahan Baku'),
              ),
              ButtonSegment(
                value: InventoryCategory.kemasan,
                icon: Icon(Icons.takeout_dining_outlined, size: 16),
                label: Text('Stok Kemasan'),
              ),
            ],
            selected: {_selectedCategory},
            onSelectionChanged: (s) {
              setState(() {
                _selectedCategory = s.first;
                _errorMsg = null;
              });
            },
          ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              controller: _nameCtrl,
              inputFormatters: InputValidators.maxLength(80),
              onChanged: (_) => _clearError(),
              decoration: InputDecoration(
                labelText: _selectedCategory == InventoryCategory.kemasan
                    ? 'Nama Kemasan'
                    : 'Nama Bahan Baku',
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: LayoutBuilder(
              builder: (context, brandBox) => RawAutocomplete<String>(
                textEditingController: _brandNameCtrl,
                focusNode: _brandFocusNode,
                optionsBuilder: (textEditingValue) {
                  final q = textEditingValue.text.trim().toLowerCase();
                  final brands = _activeCategoryBrands;
                  if (q.isEmpty || brands.isEmpty) {
                    return const Iterable<String>.empty();
                  }
                  final starts = brands
                      .where((b) => b.toLowerCase().startsWith(q))
                      .toList();
                  final contains = brands
                      .where(
                        (b) =>
                            !b.toLowerCase().startsWith(q) &&
                            b.toLowerCase().contains(q),
                      )
                      .toList();
                  return [...starts, ...contains];
                },
                onSelected: (_) => _clearError(),
                fieldViewBuilder: (
                  context,
                  controller,
                  focusNode,
                  onFieldSubmitted,
                ) {
                  return TextField(
                    controller: controller,
                    focusNode: focusNode,
                    inputFormatters: InputValidators.maxLength(60),
                    onChanged: (_) => _clearError(),
                    onSubmitted: (_) => onFieldSubmitted(),
                    decoration: const InputDecoration(
                      labelText: 'Nama Brand',
                      hintText: 'Mis. Starside, Oatside',
                    ),
                  );
                },
                optionsViewBuilder: (context, onSelected, options) {
                  return Align(
                    alignment: Alignment.topLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Material(
                        elevation: 6,
                        color: PosColors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: const BorderSide(color: PosColors.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: brandBox.maxWidth,
                            maxHeight: 190,
                          ),
                          child: ListView.separated(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            shrinkWrap: true,
                            itemCount: options.length,
                            separatorBuilder: (_, _) => const Divider(
                              height: 1,
                              color: PosColors.border,
                            ),
                            itemBuilder: (context, index) {
                              final opt = options.elementAt(index);
                              final highlighted =
                                  AutocompleteHighlightedOption.of(context) ==
                                      index;
                              return InkWell(
                                onTap: () => onSelected(opt),
                                child: Container(
                                  color: highlighted
                                      ? PosColors.softCream
                                      : Colors.transparent,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.local_offer_outlined,
                                        size: 15,
                                        color: PosColors.caramel,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          opt,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: PosColors.espresso,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              controller: _stockCtrl,
              inputFormatters: _unsignedDecimalFormatters,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => _clearError(),
              decoration: InputDecoration(
                labelText: 'Stok Saat Ini',
                hintText: '0',
                suffixText: ' $unitLabel',
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _minCtrl,
              inputFormatters: _unsignedDecimalFormatters,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => _clearError(),
              decoration: InputDecoration(
                labelText: 'Batas Minimum',
                hintText: '0',
                suffixText: ' $unitLabel',
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SearchableKeywordDropdown<String>(
                key: ValueKey(
                  'unit_${_selectedUnit}_${_unitOptions.join("|")}',
                ),
                value: _selectedUnit,
                decoration: const InputDecoration(
                  labelText: 'Satuan',
                  hintText: 'Ketik mis. gr, ml, pcs...',
                ),
                options: _unitOptions
                    .map(
                      (u) => SearchableKeywordOption<String>(
                        value: u,
                        label: u,
                      ),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val == null) return;
                  setState(() {
                    _selectedUnit = val;
                    _errorMsg = null;
                  });
                },
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: 'Kelola Satuan',
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _openManageUnitsDialog(focusAddInput: true),
                child: Ink(
                  width: 48,
                  decoration: BoxDecoration(
                    color: PosColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PosColors.border),
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.settings_outlined,
                      size: 20,
                      color: PosColors.espresso,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: PosColors.softCream.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: PosColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.calculate_outlined,
                  size: 16,
                  color: PosColors.caramel,
                ),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'Kalkulator Kemasan Brand',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: PosColors.espresso,
                    ),
                  ),
                ),
                if (computedUnitCost > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: PosColors.sage.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${CurrencyFormatter.formatIdr(computedUnitCost)} / $unitLabel',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: PosColors.sage,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _brandPriceCtrl,
                    inputFormatters: _rupiahFormatters,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => _recalculateUnitPrice(),
                    decoration: const InputDecoration(
                      labelText: 'Harga Beli per Brand',
                      prefixText: 'Rp ',
                      hintText: 'Mis. 270000',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _brandQtyCtrl,
                    inputFormatters: _unsignedDecimalFormatters,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => _recalculateUnitPrice(),
                    decoration: InputDecoration(
                      labelText: 'Isi per Brand',
                      hintText: 'Mis. 1000',
                      suffixText: ' $unitLabel',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (computedUnitCost > 0)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: PosColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: PosColors.sage.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle_outline_rounded,
                      size: 16,
                      color: PosColors.sage,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Otomatis: ${CurrencyFormatter.formatIdr(computedUnitCost)} / $unitLabel '
                        '(${CurrencyFormatter.formatIdr(parsedBrandPrice)} ÷ ${CurrencyFormatter.formatNumber(parsedBrandQty)} $unitLabel)',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: PosColors.sage,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              Text(
                'Isi Harga Beli per Brand & Isi per Brand ($unitLabel) untuk kalkulasi harga beli per satuan otomatis.',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: PosColors.mutedText,
                ),
              ),
          ],
        ),
      ),
    ];
  }

  Widget _buildDialogTabButton({
    required int value,
    required IconData icon,
    required String label,
  }) {
    final selected = _activeTab == value;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => setState(() {
          _activeTab = value;
          _errorMsg = null;
        }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? PosColors.espresso : PosColors.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? PosColors.espresso : PosColors.border,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : PosColors.espresso,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? Colors.white : PosColors.espresso,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    final isMutationTab = existing != null && _activeTab == 0;

    return Dialog(
      backgroundColor: PosColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 18, 16, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          existing == null
                              ? (_selectedCategory == InventoryCategory.kemasan
                                  ? 'Tambah Kemasan'
                                  : 'Tambah Bahan Baku')
                              : 'Restock / Edit: ${existing.namaBahan}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: PosColors.espresso,
                          ),
                        ),
                        if (existing != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            [
                              'Stok saat ini: ${CurrencyFormatter.formatNumber(existing.stokSaatIni)} ${existing.satuan}',
                              if (existing.namaBrand.isNotEmpty)
                                existing.namaBrand,
                            ].join(' • '),
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: PosColors.mutedText,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  PosIconActionButton.close(
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (existing != null) ...[
                      Row(
                        children: [
                          _buildDialogTabButton(
                            value: 0,
                            icon: Icons.add_box_outlined,
                            label: 'Restock / Mutasi',
                          ),
                          const SizedBox(width: 8),
                          _buildDialogTabButton(
                            value: 1,
                            icon: Icons.edit_outlined,
                            label: 'Edit Info & Brand',
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (isMutationTab)
                      ..._buildMutationSection(existing)
                    else
                      ..._buildEditInfoSection(),
                    if (_errorMsg != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: PosColors.danger.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: PosColors.danger.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Text(
                          _errorMsg!,
                          style: const TextStyle(
                            color: PosColors.danger,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(88, 44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Batal'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(116, 44),
                    ),
                    onPressed:
                        isMutationTab ? _submitMutation : _submitSaveItem,
                    child: Text(isMutationTab ? 'Terapkan' : 'Simpan'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ManageUnitsDialog extends StatefulWidget {
  const _ManageUnitsDialog({
    required this.initialUnits,
    required this.usedUnitsLower,
    required this.focusAddInput,
    required this.onUnitsChanged,
  });

  final List<String> initialUnits;
  final Set<String> usedUnitsLower;
  final bool focusAddInput;
  final Future<void> Function(List<String> updatedUnits, String? addedUnit)
      onUnitsChanged;

  @override
  State<_ManageUnitsDialog> createState() => _ManageUnitsDialogState();
}

class _ManageUnitsDialogState extends State<_ManageUnitsDialog> {
  final _ctrl = TextEditingController();
  late List<String> _units;
  String? _unitError;

  @override
  void initState() {
    super.initState();
    _units = List<String>.from(widget.initialUnits);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _addUnit() async {
    final clean = _ctrl.text.trim();
    if (clean.isEmpty) {
      setState(() => _unitError = 'Nama satuan wajib diisi.');
      return;
    }
    final existingMatch = _units.firstWhere(
      (u) => u.toLowerCase() == clean.toLowerCase(),
      orElse: () => '',
    );
    if (existingMatch.isNotEmpty) {
      setState(() => _unitError = 'Satuan "$existingMatch" sudah ada.');
      return;
    }
    final next = [..._units, clean];
    setState(() {
      _units = next;
      _ctrl.clear();
      _unitError = null;
    });
    await widget.onUnitsChanged(next, clean);
  }

  Future<void> _deleteUnit(String unit) async {
    if (widget.usedUnitsLower.contains(unit.toLowerCase())) {
      setState(
        () => _unitError =
            'Satuan "$unit" masih dipakai oleh bahan baku aktif dan tidak bisa dihapus.',
      );
      return;
    }
    if (_units.length <= 1) {
      setState(() => _unitError = 'Minimal harus tersisa 1 satuan.');
      return;
    }
    final next = _units.where((u) => u != unit).toList();
    setState(() {
      _units = next;
      _unitError = null;
    });
    await widget.onUnitsChanged(next, null);
  }

  @override
  Widget build(BuildContext context) {
    final hasLockedUnit = _units.any(
      (u) => widget.usedUnitsLower.contains(u.toLowerCase()),
    );

    return Dialog(
      backgroundColor: PosColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 18, 16, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kelola Satuan Bahan',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: PosColors.espresso,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Tambah satuan baru atau hapus satuan yang tidak digunakan.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: PosColors.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PosIconActionButton.close(
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _ctrl,
                          autofocus: widget.focusAddInput,
                          inputFormatters: InputValidators.maxLength(20),
                          onChanged: (_) {
                            if (_unitError != null) {
                              setState(() => _unitError = null);
                            }
                          },
                          onSubmitted: (_) => _addUnit(),
                          decoration: const InputDecoration(
                            labelText: 'Nama Satuan Baru',
                            hintText: 'Contoh: galon, box, butir, ikat',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        onPressed: _addUnit,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Tambahkan'),
                      ),
                    ],
                  ),
                  if (_unitError != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: PosColors.danger.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: PosColors.danger.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Text(
                        _unitError!,
                        style: const TextStyle(
                          color: PosColors.danger,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Text(
                    'Daftar Satuan (${_units.length})',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: PosColors.espresso,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 200),
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _units.map((u) {
                          final isInUse =
                              widget.usedUnitsLower.contains(u.toLowerCase());
                          return InputChip(
                            label: Text(
                              u,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: isInUse ? PosColors.espresso : null,
                              ),
                            ),
                            backgroundColor:
                                isInUse ? PosColors.softCream : PosColors.surface,
                            side: BorderSide(
                              color: isInUse
                                  ? PosColors.caramel.withValues(alpha: 0.45)
                                  : PosColors.border,
                            ),
                            deleteIcon: Icon(
                              isInUse
                                  ? Icons.lock_outline_rounded
                                  : Icons.close_rounded,
                              size: 16,
                              color: isInUse
                                  ? PosColors.mutedText
                                  : PosColors.danger,
                            ),
                            deleteButtonTooltipMessage: isInUse
                                ? 'Satuan $u dipakai bahan baku aktif'
                                : 'Hapus satuan $u',
                            onDeleted: () => _deleteUnit(u),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  if (hasLockedUnit) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Satuan bertanda gembok sedang dipakai bahan baku aktif.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: PosColors.mutedText,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(104, 44),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Selesai'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
