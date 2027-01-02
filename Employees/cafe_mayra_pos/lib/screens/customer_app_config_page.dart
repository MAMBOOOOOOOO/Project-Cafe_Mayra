import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';
import '../widgets/media_gallery_dialog.dart';
import '../widgets/operational_hours_field.dart';
import '../widgets/pos_action_button.dart';
import '../widgets/relation_blocked_dialog.dart';
import '../widgets/unsaved_settings_bar.dart';

/// Halaman pengaturan tampilan Beranda Aplikasi Customer (banner promo, judul & daftar menu
/// rak spesial/baru) serta daftar cabang perusahaan bagi Manager & Admin.
class CustomerAppConfigPage extends StatefulWidget {
  const CustomerAppConfigPage({
    super.key,
    required this.settings,
    required this.menus,
    this.inventory = const [],
    this.orders = const [],
    this.activeBranchId = '',
    this.settingsRepo,
    this.inventoryRepo,
    this.mediaRepo,
    this.initialMedia,
    this.onPickImage,
    this.onSaveSettings,
    this.onCloneBranchFromPrimary,
  });

  final CafeSettings settings;
  final List<MenuItemModel> menus;
  final List<InventoryItem> inventory;
  final List<OrderModel> orders;
  final String activeBranchId;
  final SettingsRepository? settingsRepo;
  final InventoryRepository? inventoryRepo;
  final MediaRepository? mediaRepo;
  final List<MediaImageItem>? initialMedia;
  final Future<String?> Function()? onPickImage;
  final Future<void> Function(CafeSettings updated)? onSaveSettings;
  final Future<({int inventoryCount, int menuCount})> Function(
    String targetBranchId,
    CafeSettings updatedSettings,
  )? onCloneBranchFromPrimary;

  @override
  State<CustomerAppConfigPage> createState() => _CustomerAppConfigPageState();
}

class _ShelfEntry {
  _ShelfEntry({
    required this.shelfId,
    required this.autoRule,
    required this.menuIds,
    required this.isActive,
    required this.titleCtrl,
  });

  final String shelfId;
  String autoRule;
  List<String> menuIds;
  bool isActive;
  final TextEditingController titleCtrl;

  CustomerHomeShelf toShelf({required int index}) {
    final cleanTitle = titleCtrl.text.trim();
    return CustomerHomeShelf(
      shelfId: shelfId,
      title: cleanTitle.isEmpty ? 'Rak ${index + 1}' : cleanTitle,
      autoRule: autoRule,
      menuIds: autoRule == CustomerHomeShelf.ruleManual
          ? List<String>.from(menuIds)
          : const <String>[],
      isActive: isActive,
    );
  }
}

class _CustomerAppConfigPageState extends State<CustomerAppConfigPage> {
  final List<_ShelfEntry> _shelves = [];

  late CafeSettings _baseline;
  late List<CafeBranch> _branches;
  final Set<String> _pendingCloneBranchIds = {};
  late bool _customerShowBanner;
  late List<DisplayCustomSlide> _customerBanners;
  late bool _customizedShelves;
  int _nextShelfSeq = 1;
  bool _saving = false;

  void _onChanged() => setState(() => _customizedShelves = true);

  @override
  void initState() {
    super.initState();
    _syncFromWidget(widget.settings);
  }

  @override
  void didUpdateWidget(covariant CustomerAppConfigPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings != widget.settings && !_saving && !_hasChanges) {
      _syncFromWidget(widget.settings);
    }
  }

  void _disposeShelfControllers({bool defer = false}) {
    final toDispose = List<_ShelfEntry>.from(_shelves);
    _shelves.clear();
    if (toDispose.isEmpty) return;
    if (defer) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final entry in toDispose) {
          entry.titleCtrl.dispose();
        }
      });
    } else {
      for (final entry in toDispose) {
        entry.titleCtrl.dispose();
      }
    }
  }

  void _syncFromWidget(CafeSettings s) {
    _disposeShelfControllers(defer: _shelves.isNotEmpty);
    _baseline = s;
    _customerShowBanner = s.customerShowBanner;
    _customerBanners = List<DisplayCustomSlide>.from(s.customerBanners);
    _customizedShelves = s.customerHomeShelvesCustomized;
    for (final shelf in s.resolveCustomerHomeShelves()) {
      final id = shelf.shelfId.isNotEmpty
          ? shelf.shelfId
          : 'shelf_${_nextShelfSeq++}';
      _shelves.add(
        _ShelfEntry(
          shelfId: id,
          autoRule: shelf.autoRule,
          menuIds: List<String>.from(shelf.menuIds),
          isActive: shelf.isActive,
          titleCtrl: TextEditingController(text: shelf.title)
            ..addListener(_onChanged),
        ),
      );
    }
    _branches = List<CafeBranch>.from(s.resolveBranches());
  }

  @override
  void dispose() {
    _disposeShelfControllers();
    super.dispose();
  }

  List<CustomerHomeShelf> get _draftShelves => [
        for (var i = 0; i < _shelves.length; i++)
          _shelves[i].toShelf(index: i),
      ];

  CafeSettings get _draftSettings {
    final shelves = _draftShelves;
    return _baseline.copyWith(
      customerHomeShelves: shelves,
      customerHomeShelvesCustomized: _customizedShelves,
      customerSpecialTitle: shelves.isNotEmpty
          ? shelves[0].title
          : _baseline.customerSpecialTitle,
      customerSpecialMenuIds: shelves.isNotEmpty
          ? shelves[0].menuIds
          : const <String>[],
      customerNewTitle:
          shelves.length > 1 ? shelves[1].title : _baseline.customerNewTitle,
      customerNewMenuIds:
          shelves.length > 1 ? shelves[1].menuIds : const <String>[],
      customerShowBanner: _customerShowBanner,
      customerBanners: List<DisplayCustomSlide>.from(_customerBanners),
      branches: List<CafeBranch>.from(_branches),
    );
  }

  bool _bannersDiffer(
    List<DisplayCustomSlide> a,
    List<DisplayCustomSlide> b,
  ) {
    if (a.length != b.length) return true;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].badge != b[i].badge ||
          a[i].title != b[i].title ||
          a[i].subtitle != b[i].subtitle ||
          a[i].imageUrl != b[i].imageUrl ||
          a[i].isActive != b[i].isActive) {
        return true;
      }
    }
    return false;
  }

  bool _stringListDiffer(List<String> a, List<String> b) {
    if (a.length != b.length) return true;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return true;
    }
    return false;
  }

  bool _shelvesDiffer(List<CustomerHomeShelf> a, List<CustomerHomeShelf> b) {
    if (a.length != b.length) return true;
    for (var i = 0; i < a.length; i++) {
      if (a[i].shelfId != b[i].shelfId ||
          a[i].title != b[i].title ||
          a[i].autoRule != b[i].autoRule ||
          a[i].isActive != b[i].isActive ||
          _stringListDiffer(a[i].menuIds, b[i].menuIds)) {
        return true;
      }
    }
    return false;
  }

  bool _branchesDiffer(List<CafeBranch> a, List<CafeBranch> b) {
    if (a.length != b.length) return true;
    for (var i = 0; i < a.length; i++) {
      if (a[i].branchId != b[i].branchId ||
          a[i].nama != b[i].nama ||
          a[i].alamat != b[i].alamat ||
          a[i].telepon != b[i].telepon ||
          a[i].jamOperasional != b[i].jamOperasional ||
          a[i].isOpen != b[i].isOpen) {
        return true;
      }
    }
    return false;
  }

  bool get _hasChanges {
    final d = _draftSettings;
    final b = _baseline;
    return d.customerShowBanner != b.customerShowBanner ||
        _bannersDiffer(d.customerBanners, b.customerBanners) ||
        d.customerHomeShelvesCustomized !=
            b.customerHomeShelvesCustomized ||
        _shelvesDiffer(
          d.resolveCustomerHomeShelves(),
          b.resolveCustomerHomeShelves(),
        ) ||
        _branchesDiffer(d.branches, b.resolveBranches());
  }

  Future<void> _openBannerEditor([int? editIndex]) async {
    final existing = editIndex != null ? _customerBanners[editIndex] : null;
    final saved = await showDialog<DisplayCustomSlide>(
      context: context,
      builder: (_) => _CustomerBannerEditorDialog(
        existing: existing,
        settings: _draftSettings,
        menus: widget.menus,
        mediaRepo: widget.mediaRepo,
        initialMedia: widget.initialMedia,
        activeBranchId: widget.activeBranchId,
        onPickImage: widget.onPickImage,
      ),
    );
    if (!mounted || saved == null) return;
    setState(() {
      if (editIndex != null) {
        _customerBanners[editIndex] = saved;
      } else {
        _customerBanners.add(saved);
      }
    });
  }

  void _moveBanner(int from, int to) {
    setState(() {
      final item = _customerBanners.removeAt(from);
      _customerBanners.insert(to, item);
    });
  }

  void _addShelf() {
    final numLabel = _shelves.length + 1;
    final id = 'shelf_${DateTime.now().millisecondsSinceEpoch}_${_nextShelfSeq++}';
    setState(() {
      _customizedShelves = true;
      _shelves.add(
        _ShelfEntry(
          shelfId: id,
          autoRule: CustomerHomeShelf.ruleManual,
          menuIds: <String>[],
          isActive: true,
          titleCtrl: TextEditingController(text: 'Rak Pilihan $numLabel')
            ..addListener(_onChanged),
        ),
      );
    });
  }

  void _deleteShelf(int index) {
    late final _ShelfEntry removed;
    setState(() {
      _customizedShelves = true;
      removed = _shelves.removeAt(index);
    });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => removed.titleCtrl.dispose(),
    );
  }

  void _moveShelf(int from, int to) {
    setState(() {
      _customizedShelves = true;
      final item = _shelves.removeAt(from);
      _shelves.insert(to, item);
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final updated = _draftSettings;
      if (widget.onSaveSettings != null) {
        await widget.onSaveSettings!(updated);
      } else {
        final repo = widget.settingsRepo ?? SettingsRepository();
        await repo.saveSettings(updated);
      }
      int totalClonedInv = 0;
      int totalClonedMenus = 0;
      if (_pendingCloneBranchIds.isNotEmpty) {
        final targetIds = List<String>.from(_pendingCloneBranchIds);
        for (final targetId in targetIds) {
          if (!updated.branches.any((b) => b.branchId == targetId)) continue;
          if (widget.onCloneBranchFromPrimary != null) {
            final res =
                await widget.onCloneBranchFromPrimary!(targetId, updated);
            totalClonedInv += res.inventoryCount;
            totalClonedMenus += res.menuCount;
          } else if (widget.inventoryRepo != null) {
            final res = await widget.inventoryRepo!
                .clonePrimaryBranchCatalogAndStock(
              targetBranchId: targetId,
              inventory: widget.inventory,
              menus: widget.menus,
              settings: updated,
            );
            totalClonedInv += res.inventoryCount;
            totalClonedMenus += res.menuCount;
          }
        }
        _pendingCloneBranchIds.clear();
      }
      if (!mounted) return;
      setState(() => _baseline = updated);
      final cloneSuffix = (totalClonedInv > 0 || totalClonedMenus > 0)
          ? ' ($totalClonedInv stok bahan/kemasan & $totalClonedMenus menu cabang disalin, stok awal 0).'
          : '.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: PosColors.sage,
          content: Text('Pengaturan Aplikasi Customer disimpan$cloneSuffix'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: PosColors.danger,
          content: Text('Gagal menyimpan pengaturan: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickShelfMenus({
    required String shelfTitle,
    required List<String> currentIds,
    required ValueChanged<List<String>> onConfirm,
  }) async {
    final result = await showDialog<List<String>>(
      context: context,
      builder: (_) => _PickShelfMenusDialog(
        shelfTitle: shelfTitle,
        currentIds: currentIds,
        menus: widget.menus,
      ),
    );
    if (mounted && result != null) {
      onConfirm(result);
    }
  }

  Future<void> _openBranchDialog({int? editIndex}) async {
    final existing = editIndex != null ? _branches[editIndex] : null;
    final saved = await showDialog<({CafeBranch branch, bool copyFromPrimary})>(
      context: context,
      builder: (_) => _BranchEditorDialog(existing: existing),
    );
    if (mounted && saved != null) {
      setState(() {
        if (editIndex != null) {
          _branches[editIndex] = saved.branch;
        } else {
          _branches.add(saved.branch);
          if (saved.copyFromPrimary) {
            _pendingCloneBranchIds.add(saved.branch.branchId);
          }
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draftSettings;
    final draftShelves = draft.resolveCustomerHomeShelves();
    final previewRows = <({CustomerHomeShelf shelf, List<MenuItemModel> items})>[];
    final priorItems = <MenuItemModel>[];
    for (final shelf in draftShelves) {
      if (!shelf.isActive) continue;
      final items = draft.resolveItemsForShelf(
        shelf,
        widget.menus,
        priorItems: priorItems,
      );
      previewRows.add((shelf: shelf, items: items));
      priorItems.addAll(items);
    }
    final menuById = {for (final m in widget.menus) m.menuId: m};

    return Stack(
      children: [
        SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, 20, 24, _hasChanges ? 136 : 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            const Text(
              'PENGATURAN APLIKASI CUSTOMER',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.4,
                color: PosColors.espresso,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Atur banner promo, urutan & menu rak Beranda aplikasi Customer serta daftar cabang perusahaan.',
              style: TextStyle(fontSize: 12.5, color: PosColors.mutedText),
            ),
            const SizedBox(height: 16),
            _buildPreviewCard(previewRows, draft),
            const SizedBox(height: 16),
            _buildBannerConfigCard(),
            const SizedBox(height: 16),
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Susunan Rak Beranda',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: PosColors.espresso,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Setiap rak dapat diatur otomatis, dipilih manual, digeser urutannya, atau dihapus.',
                        style: TextStyle(
                          fontSize: 12,
                          color: PosColors.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.icon(
                  onPressed: _addShelf,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Tambah Rak'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_shelves.isEmpty)
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.view_agenda_outlined,
                        color: PosColors.mutedText,
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Belum ada rak Beranda aktif. Klik "Tambah Rak" untuk membuat rak baru di Beranda Customer.',
                          style: TextStyle(
                            fontSize: 13,
                            color: PosColors.mutedText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...List.generate(_shelves.length, (i) {
                final entry = _shelves[i];
                final currentTitle = entry.titleCtrl.text.trim().isEmpty
                    ? 'Rak ${i + 1}'
                    : entry.titleCtrl.text.trim();
                return Padding(
                  padding: EdgeInsets.only(
                    bottom: i < _shelves.length - 1 ? 12 : 0,
                  ),
                  child: _ShelfEditorCard(
                    key: ValueKey(entry.shelfId),
                    index: i,
                    totalShelves: _shelves.length,
                    isActive: entry.isActive,
                    titleCtrl: entry.titleCtrl,
                    autoRule: entry.autoRule,
                    selectedIds: entry.menuIds,
                    menuById: menuById,
                    onToggleActive: (val) {
                      setState(() {
                        _customizedShelves = true;
                        entry.isActive = val;
                      });
                    },
                    onMoveUp: i > 0 ? () => _moveShelf(i, i - 1) : null,
                    onMoveDown: i < _shelves.length - 1
                        ? () => _moveShelf(i, i + 1)
                        : null,
                    onDeleteShelf: () => _deleteShelf(i),
                    onChangeRule: (rule) {
                      setState(() {
                        _customizedShelves = true;
                        entry.autoRule = rule;
                      });
                    },
                    onPickMenus: () => _pickShelfMenus(
                      shelfTitle: currentTitle,
                      currentIds: entry.menuIds,
                      onConfirm: (ids) => setState(() {
                        _customizedShelves = true;
                        entry.menuIds = ids;
                        if (ids.isNotEmpty) {
                          entry.autoRule = CustomerHomeShelf.ruleManual;
                        }
                      }),
                    ),
                    onRemoveId: (id) => setState(() {
                      _customizedShelves = true;
                      entry.menuIds.remove(id);
                    }),
                    onMoveId: (from, to) {
                      setState(() {
                        _customizedShelves = true;
                        final item = entry.menuIds.removeAt(from);
                        entry.menuIds.insert(to, item);
                      });
                    },
                  ),
                );
              }),
            const SizedBox(height: 16),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Daftar Cabang Perusahaan',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: PosColors.espresso,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Muncul di pemilih cabang pada Beranda Aplikasi Customer.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: PosColors.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: () => _openBranchDialog(),
                          icon: const Icon(Icons.add_business_rounded, size: 18),
                          label: const Text('Tambah Cabang'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ...List.generate(_branches.length, (i) {
                      final b = _branches[i];
                      return Container(
                        margin: EdgeInsets.only(
                          bottom: i < _branches.length - 1 ? 8 : 0,
                        ),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: PosColors.softCream,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: PosColors.border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        b.nama,
                                        style: const TextStyle(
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
                                          color: (b.isOpen
                                                  ? PosColors.sage
                                                  : PosColors.danger)
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          b.isOpen ? 'Buka' : 'Tutup',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: b.isOpen
                                                ? PosColors.sage
                                                : PosColors.danger,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (b.alamat.isNotEmpty)
                                    Text(
                                      b.alamat,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: PosColors.mutedText,
                                      ),
                                    ),
                                  Text(
                                    [
                                      if (b.jamOperasional.isNotEmpty)
                                        b.jamOperasional,
                                      if (b.telepon.isNotEmpty)
                                        'Telp: ${b.telepon}',
                                    ].join(' • '),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: PosColors.mutedText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Edit cabang',
                              onPressed: () => _openBranchDialog(editIndex: i),
                              icon: const Icon(Icons.edit_outlined, size: 19),
                            ),
                            if (_branches.length > 1)
                              IconButton(
                                tooltip: 'Hapus cabang',
                                onPressed: () async {
                                  final branch = _branches[i];
                                  final check = RelationGuards.checkBranchDelete(
                                    branchId: branch.branchId,
                                    branchName: branch.nama,
                                    branches: _branches,
                                    menus: widget.menus,
                                    inventory: widget.inventory,
                                    orders: widget.orders,
                                    defaultBranchId:
                                        widget.settings.primaryBranchId,
                                  );
                                  if (check.hasRelations) {
                                    await showRelationBlockedDialog(
                                      context,
                                      title: 'Cabang Tidak Dapat Dihapus',
                                      message: check.message,
                                    );
                                    return;
                                  }
                                  if (!mounted) return;
                                  setState(() => _branches.removeAt(i));
                                },
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  color: PosColors.danger,
                                  size: 19,
                                ),
                              ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ],
        ),
        ),
        UnsavedSettingsBar(
          visible: _hasChanges,
          saving: _saving,
          onSave: _save,
          onReset: () => setState(() => _syncFromWidget(_baseline)),
        ),
      ],
    );
  }

  Widget _buildBannerConfigCard() {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.view_carousel_outlined,
                  color: PosColors.caramel,
                  size: 20,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Banner Beranda Customer',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: PosColors.espresso,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Kelola slide gambar & teks promo yang tampil di bagian atas Beranda Customer.',
                        style: TextStyle(
                          fontSize: 12,
                          color: PosColors.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  onPressed: () => _openBannerEditor(),
                  icon: const Icon(
                    Icons.add_photo_alternate_rounded,
                    size: 18,
                  ),
                  label: const Text('Tambah Banner'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Material(
              color: PosColors.softCream,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: PosColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 2,
                ),
                title: const Text(
                  'Tampilkan Banner di Beranda Customer',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: PosColors.espresso,
                  ),
                ),
                subtitle: Text(
                  _customerShowBanner
                      ? (_customerBanners.isEmpty
                          ? 'Aktif • Menggunakan banner default kafe bila belum ada banner kustom.'
                          : '${_customerBanners.where((b) => b.isActive).length} dari ${_customerBanners.length} banner aktif.')
                      : 'Disembunyikan • Banner promo tidak muncul di Beranda Customer.',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: PosColors.mutedText,
                  ),
                ),
                activeTrackColor: PosColors.caramel,
                value: _customerShowBanner,
                onChanged: (v) => setState(() => _customerShowBanner = v),
              ),
            ),
            const SizedBox(height: 12),
            if (_customerBanners.isEmpty)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: PosColors.canvas,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: PosColors.border),
                ),
                child: const Text(
                  'Belum ada banner kustom Customer. Klik "Tambah Banner" untuk memilih gambar dari Galeri Database atau mengatur promo khusus.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: PosColors.mutedText,
                  ),
                ),
              )
            else
              ...List.generate(_customerBanners.length, (i) {
                final banner = _customerBanners[i];
                final titleText = banner.title.trim().isNotEmpty
                    ? banner.title.trim()
                    : '(Banner Foto)';
                final badgeText = banner.badge.trim();
                return Container(
                  margin: EdgeInsets.only(
                    bottom: i < _customerBanners.length - 1 ? 8 : 0,
                  ),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PosColors.canvas,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PosColors.border),
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          width: 72,
                          height: 48,
                          color: PosColors.softCream,
                          child: banner.imageUrl.trim().isNotEmpty
                              ? CafeImageView(
                                  source: banner.imageUrl.trim(),
                                  fit: BoxFit.cover,
                                  cacheWidth: 200,
                                  fallback: const Icon(
                                    Icons.image_outlined,
                                    color: PosColors.caramel,
                                  ),
                                )
                              : const Icon(
                                  Icons.image_outlined,
                                  color: PosColors.caramel,
                                ),
                        ),
                      ),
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
                                if (badgeText.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: PosColors.caramel
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      badgeText,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: PosColors.caramel,
                                      ),
                                    ),
                                  ),
                                Text(
                                  titleText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                    color: PosColors.espresso,
                                  ),
                                ),
                              ],
                            ),
                            if (banner.subtitle.trim().isNotEmpty)
                              Text(
                                banner.subtitle.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: PosColors.mutedText,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Switch(
                        value: banner.isActive,
                        activeTrackColor: PosColors.caramel,
                        onChanged: (v) => setState(() {
                          _customerBanners[i] = banner.copyWith(isActive: v);
                        }),
                      ),
                      IconButton(
                        tooltip: 'Geser banner ke atas',
                        onPressed: i > 0 ? () => _moveBanner(i, i - 1) : null,
                        icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Geser banner ke bawah',
                        onPressed: i < _customerBanners.length - 1
                            ? () => _moveBanner(i, i + 1)
                            : null,
                        icon:
                            const Icon(Icons.arrow_downward_rounded, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Edit banner',
                        onPressed: () => _openBannerEditor(i),
                        icon: const Icon(Icons.edit_outlined, size: 19),
                      ),
                      IconButton(
                        tooltip: 'Hapus banner',
                        onPressed: () =>
                            setState(() => _customerBanners.removeAt(i)),
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: PosColors.danger,
                          size: 19,
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewCard(
    List<({CustomerHomeShelf shelf, List<MenuItemModel> items})> previewRows,
    CafeSettings draft,
  ) {
    final activeBanners = draft.resolveCustomerBanners();
    return Card(
      margin: EdgeInsets.zero,
      color: PosColors.softCream,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.phone_iphone_rounded,
                  size: 18,
                  color: PosColors.caramel,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Pratinjau Susunan Beranda Customer',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: PosColors.espresso,
                    ),
                  ),
                ),
                Text(
                  '${_customerShowBanner ? activeBanners.length : 0} Banner • ${previewRows.length} Rak Aktif • ${_branches.length} Cabang',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: PosColors.mutedText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (!_customerShowBanner)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: PosColors.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: PosColors.border),
                ),
                child: const Text(
                  'Banner promo dinonaktifkan',
                  style: TextStyle(fontSize: 11.5, color: PosColors.mutedText),
                ),
              )
            else if (activeBanners.isNotEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: activeBanners.map((b) {
                  final lbl = b.title.trim().isNotEmpty
                      ? b.title.trim()
                      : 'Banner Foto';
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: PosColors.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: PosColors.border),
                    ),
                    child: Text(
                      'Banner: $lbl',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: PosColors.espresso,
                      ),
                    ),
                  );
                }).toList(),
              ),
            if (previewRows.isNotEmpty || _customerShowBanner)
              const SizedBox(height: 8),
            if (previewRows.isEmpty)
              const Text(
                'Tidak ada rak Beranda tampil di aplikasi Customer.',
                style: TextStyle(fontSize: 12, color: PosColors.mutedText),
              )
            else
              ...List.generate(previewRows.length, (i) {
                final row = previewRows[i];
                return Padding(
                  padding: EdgeInsets.only(
                    bottom: i < previewRows.length - 1 ? 8 : 0,
                  ),
                  child: _previewShelfRow(row.shelf.title, row.items),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _previewShelfRow(String title, List<MenuItemModel> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: PosColors.espresso,
          ),
        ),
        const SizedBox(height: 4),
        if (items.isEmpty)
          const Text(
            'Belum ada item tampil',
            style: TextStyle(fontSize: 11.5, color: PosColors.mutedText),
          )
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: items
                .map(
                  (m) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: PosColors.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: PosColors.border),
                    ),
                    child: Text(
                      m.nama,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: PosColors.espresso,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
      ],
    );
  }
}

class _ShelfEditorCard extends StatelessWidget {
  const _ShelfEditorCard({
    super.key,
    required this.index,
    required this.totalShelves,
    required this.isActive,
    required this.titleCtrl,
    required this.autoRule,
    required this.selectedIds,
    required this.menuById,
    required this.onToggleActive,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onDeleteShelf,
    required this.onChangeRule,
    required this.onPickMenus,
    required this.onRemoveId,
    required this.onMoveId,
  });

  final int index;
  final int totalShelves;
  final bool isActive;
  final TextEditingController titleCtrl;
  final String autoRule;
  final List<String> selectedIds;
  final Map<String, MenuItemModel> menuById;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback onDeleteShelf;
  final ValueChanged<String> onChangeRule;
  final VoidCallback onPickMenus;
  final ValueChanged<String> onRemoveId;
  final void Function(int from, int to) onMoveId;

  String get _autoHint {
    if (autoRule == CustomerHomeShelf.ruleSpecial) {
      return 'Mode Otomatis: menampilkan menu Diskon Katalog & Label Visual (Best Seller / Favorit / Rekomendasi Barista).';
    }
    if (autoRule == CustomerHomeShelf.ruleNew) {
      return 'Mode Otomatis: memprioritaskan menu berlabel "Baru" lalu dilengkapi menu tersedia lainnya.';
    }
    return 'Mode Manual: belum ada menu dipilih. Tekan "Pilih Menu Manual" untuk memilih isi rak.';
  }

  @override
  Widget build(BuildContext context) {
    final isManual = selectedIds.isNotEmpty ||
        autoRule == CustomerHomeShelf.ruleManual;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Rak Beranda ${index + 1}',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: PosColors.espresso,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: (isActive ? PosColors.sage : PosColors.mutedText)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isActive ? 'Aktif' : 'Nonaktif',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isActive
                                ? PosColors.sage
                                : PosColors.mutedText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Tooltip(
                  message: isActive ? 'Nonaktifkan rak' : 'Aktifkan rak',
                  child: Switch.adaptive(
                    value: isActive,
                    activeTrackColor: PosColors.sage,
                    onChanged: onToggleActive,
                  ),
                ),
                IconButton(
                  tooltip: 'Geser rak ke atas',
                  onPressed: onMoveUp,
                  icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                ),
                IconButton(
                  tooltip: 'Geser rak ke bawah',
                  onPressed: onMoveDown,
                  icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                ),
                IconButton(
                  tooltip: 'Hapus rak',
                  onPressed: onDeleteShelf,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    size: 19,
                    color: PosColors.danger,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 180),
              opacity: isActive ? 1.0 : 0.6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: titleCtrl,
                    inputFormatters: InputValidators.maxLength(40),
                    decoration: InputDecoration(
                      labelText: 'Judul Rak ${index + 1} di Beranda Customer',
                    ),
                  ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChoiceChip(
                  label: const Text('Manual'),
                  selected: isManual,
                  onSelected: (_) => onChangeRule(CustomerHomeShelf.ruleManual),
                ),
                ChoiceChip(
                  label: const Text('Otomatis: Spesial'),
                  selected:
                      selectedIds.isEmpty &&
                      autoRule == CustomerHomeShelf.ruleSpecial,
                  onSelected: (_) =>
                      onChangeRule(CustomerHomeShelf.ruleSpecial),
                ),
                ChoiceChip(
                  label: const Text('Otomatis: Baru'),
                  selected:
                      selectedIds.isEmpty &&
                      autoRule == CustomerHomeShelf.ruleNew,
                  onSelected: (_) => onChangeRule(CustomerHomeShelf.ruleNew),
                ),
                FilledButton.icon(
                  onPressed: onPickMenus,
                  icon: const Icon(Icons.playlist_add_check_rounded, size: 18),
                  label: Text(
                    selectedIds.isNotEmpty
                        ? 'Ubah Menu Pilihan (${selectedIds.length})'
                        : 'Pilih Menu Manual',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (selectedIds.isEmpty)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: PosColors.softCream,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _autoHint,
                  style: const TextStyle(
                    fontSize: 12,
                    color: PosColors.mutedText,
                  ),
                ),
              )
            else
              Column(
                children: List.generate(selectedIds.length, (i) {
                  final id = selectedIds[i];
                  final menu = menuById[id];
                  return Container(
                    margin: EdgeInsets.only(
                      bottom: i < selectedIds.length - 1 ? 6 : 0,
                    ),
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
                        Text(
                          '${i + 1}.',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: PosColors.caramel,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            menu?.nama ?? 'Menu ($id)',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: PosColors.espresso,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Geser atas',
                          onPressed: i > 0 ? () => onMoveId(i, i - 1) : null,
                          icon: const Icon(Icons.arrow_upward_rounded, size: 17),
                        ),
                        IconButton(
                          tooltip: 'Geser bawah',
                          onPressed: i < selectedIds.length - 1
                              ? () => onMoveId(i, i + 1)
                              : null,
                          icon:
                              const Icon(Icons.arrow_downward_rounded, size: 17),
                        ),
                        const SizedBox(width: 4),
                        PosIconActionButton.remove(
                          tooltip: 'Hapus dari rak',
                          icon: Icons.close_rounded,
                          onPressed: () => onRemoveId(id),
                        ),
                      ],
                    ),
                  );
                }),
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

class _PickShelfMenusDialog extends StatefulWidget {
  const _PickShelfMenusDialog({
    required this.shelfTitle,
    required this.currentIds,
    required this.menus,
  });

  final String shelfTitle;
  final List<String> currentIds;
  final List<MenuItemModel> menus;

  @override
  State<_PickShelfMenusDialog> createState() => _PickShelfMenusDialogState();
}

class _PickShelfMenusDialogState extends State<_PickShelfMenusDialog> {
  final _queryCtrl = TextEditingController();
  late final List<String> _selected = List<String>.from(widget.currentIds);

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _queryCtrl.text.trim().toLowerCase();
    final filtered = widget.menus.where((m) {
      if (q.isEmpty) return true;
      return m.nama.toLowerCase().contains(q) ||
          m.resolvedCategories.any((c) => c.toLowerCase().contains(q));
    }).toList();
    return AlertDialog(
      title: Text('Pilih Menu — ${widget.shelfTitle}'),
      content: SizedBox(
        width: 460,
        height: 430,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _queryCtrl,
              inputFormatters: InputValidators.searchQuery(maxLength: 80),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Cari menu atau kategori...',
                prefixIcon: Icon(Icons.search),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  'Terpilih ${_selected.length} / 12 menu',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _selected.length >= 12
                        ? PosColors.amber
                        : PosColors.mutedText,
                  ),
                ),
                if (_selected.length >= 12) ...[
                  const SizedBox(width: 8),
                  const Text(
                    '(Batas maks. tercapai)',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: PosColors.amber,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            if (filtered.isEmpty)
              const Expanded(
                child: Center(
                  child: Text(
                    'Tidak ada menu yang cocok.',
                    style: TextStyle(color: PosColors.mutedText),
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, idx) {
                    final m = filtered[idx];
                    final checked = _selected.contains(m.menuId);
                    return ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                      leading: Icon(
                        checked
                            ? Icons.check_box_rounded
                            : Icons.check_box_outline_blank_rounded,
                        color:
                            checked ? PosColors.caramel : PosColors.mutedText,
                      ),
                      title: Text(
                        m.nama,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${m.categoriesLabel} • ${CurrencyFormatter.formatIdr(m.hargaSetelahDiskon)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: m.labelVisual.isNotEmpty
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: PosColors.softCream,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                m.labelVisual,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            )
                          : null,
                      onTap: () {
                        setState(() {
                          if (checked) {
                            _selected.remove(m.menuId);
                          } else if (_selected.length < 12) {
                            _selected.add(m.menuId);
                          }
                        });
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _selected),
          child: Text('Terapkan (${_selected.length})'),
        ),
      ],
    );
  }
}

class _BranchEditorDialog extends StatefulWidget {
  const _BranchEditorDialog({this.existing});

  final CafeBranch? existing;

  @override
  State<_BranchEditorDialog> createState() => _BranchEditorDialogState();
}

class _BranchEditorDialogState extends State<_BranchEditorDialog> {
  late final _nameCtrl =
      TextEditingController(text: widget.existing?.nama ?? '');
  late final _addrCtrl =
      TextEditingController(text: widget.existing?.alamat ?? '');
  late final _phoneCtrl =
      TextEditingController(text: widget.existing?.telepon ?? '');
  late String _hours =
      widget.existing?.jamOperasional.trim().isNotEmpty == true
          ? widget.existing!.jamOperasional.trim()
          : '08.00 - 22.00 WIB';
  late bool _isOpen = widget.existing?.isOpen ?? true;
  bool _copyFromPrimary = true;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addrCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Tambah Cabang Baru' : 'Edit Cabang',
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _nameCtrl,
                inputFormatters: InputValidators.maxLength(80),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                decoration: const InputDecoration(
                  labelText: 'Nama Cabang',
                  hintText: 'Contoh: Cafe Mayra — Cabang Bekasi',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _addrCtrl,
                inputFormatters: InputValidators.maxLength(160),
                decoration: const InputDecoration(
                  labelText: 'Alamat Cabang',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                inputFormatters: InputValidators.phone(),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                decoration: const InputDecoration(
                  labelText: 'Telepon / WhatsApp',
                  hintText: 'Mis. 0812-xxxx-xxxx',
                ),
              ),
              const SizedBox(height: 10),
              OperationalHoursField(
                value: _hours,
                onChanged: (v) => setState(() => _hours = v),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Status Cabang Buka'),
                value: _isOpen,
                activeTrackColor: PosColors.caramel,
                onChanged: (v) => setState(() => _isOpen = v),
              ),
              if (widget.existing == null) ...[
                const SizedBox(height: 6),
                Material(
                  color: PosColors.softCream,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: PosColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: SwitchListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    value: _copyFromPrimary,
                    activeTrackColor: PosColors.caramel,
                    onChanged: (v) => setState(() => _copyFromPrimary = v),
                    title: const Text(
                      'Samakan menu & bahan baku dengan cabang utama?',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: PosColors.espresso,
                      ),
                    ),
                    subtitle: Text(
                      _copyFromPrimary
                          ? 'Semua menu cabang utama & seluruh stok bahan baku/kemasan akan disalin ke cabang ini (stok awal 0).'
                          : 'Cabang baru mulai kosong (hanya menu Global yang tetap tampil).',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: PosColors.mutedText,
                      ),
                    ),
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: PosColors.danger,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            final nameError = InputValidators.validateText(
              _nameCtrl.text,
              label: 'Nama cabang',
              minLength: 2,
              maxLength: 80,
            );
            if (nameError != null) {
              setState(() => _error = nameError);
              return;
            }
            final phoneError = InputValidators.validatePhone(
              _phoneCtrl.text,
              required: false,
              label: 'Telepon / WhatsApp',
            );
            if (phoneError != null) {
              setState(() => _error = phoneError);
              return;
            }
            final cleanName = _nameCtrl.text.trim();
            final id = widget.existing?.branchId.isNotEmpty == true
                ? widget.existing!.branchId
                : 'cabang_${DateTime.now().millisecondsSinceEpoch}';
            Navigator.pop(
              context,
              (
                branch: CafeBranch(
                  branchId: id,
                  nama: cleanName,
                  alamat: _addrCtrl.text.trim(),
                  telepon: _phoneCtrl.text.trim(),
                  jamOperasional: _hours.trim(),
                  isOpen: _isOpen,
                ),
                copyFromPrimary: widget.existing == null && _copyFromPrimary,
              ),
            );
          },
          child: const Text('Simpan Cabang'),
        ),
      ],
    );
  }
}

class _CustomerBannerEditorDialog extends StatefulWidget {
  const _CustomerBannerEditorDialog({
    this.existing,
    required this.settings,
    required this.menus,
    this.mediaRepo,
    this.initialMedia,
    this.activeBranchId = '',
    this.onPickImage,
  });

  final DisplayCustomSlide? existing;
  final CafeSettings settings;
  final List<MenuItemModel> menus;
  final MediaRepository? mediaRepo;
  final List<MediaImageItem>? initialMedia;
  final String activeBranchId;
  final Future<String?> Function()? onPickImage;

  @override
  State<_CustomerBannerEditorDialog> createState() =>
      _CustomerBannerEditorDialogState();
}

class _CustomerBannerEditorDialogState
    extends State<_CustomerBannerEditorDialog> {
  late final TextEditingController _badgeCtrl;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _subtitleCtrl;
  late final TextEditingController _imageCtrl;
  late bool _active;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _badgeCtrl = TextEditingController(text: widget.existing?.badge ?? 'PROMO');
    _titleCtrl = TextEditingController(text: widget.existing?.title ?? '');
    _subtitleCtrl = TextEditingController(
      text: widget.existing?.subtitle ?? '',
    );
    _imageCtrl = TextEditingController(text: widget.existing?.imageUrl ?? '');
    _active = widget.existing?.isActive ?? true;
  }

  @override
  void dispose() {
    _badgeCtrl.dispose();
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    _imageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final previewSrc = widget.settings.resolveMediaImageUrl(_imageCtrl.text);
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Tambah Banner Customer' : 'Edit Banner Customer',
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _badgeCtrl,
                inputFormatters: InputValidators.maxLength(30),
                decoration: const InputDecoration(
                  labelText: 'Label Badge (Opsional)',
                  hintText: 'Mis. PROMO, BARU, SIGNATURE',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _titleCtrl,
                inputFormatters: InputValidators.maxLength(80),
                onChanged: (_) {
                  if (_errorMsg != null) setState(() => _errorMsg = null);
                },
                decoration: const InputDecoration(
                  labelText: 'Judul Banner (Opsional jika pakai foto)',
                  hintText: 'Mis. Promo Kopi Susu Gula Aren Hemat 20%',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _subtitleCtrl,
                inputFormatters: InputValidators.maxLength(160),
                decoration: const InputDecoration(
                  labelText: 'Subjudul Banner (Opsional)',
                  hintText: 'Mis. Berlaku untuk pemesanan Dine-In & Takeaway',
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: PosColors.canvas,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: PosColors.border),
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        width: 96,
                        height: 64,
                        color: PosColors.softCream,
                        child: previewSrc.isNotEmpty
                            ? CafeImageView(
                                source: previewSrc,
                                fit: BoxFit.cover,
                                cacheWidth: 260,
                                fallback: const Icon(
                                  Icons.broken_image_outlined,
                                  color: PosColors.mutedText,
                                ),
                              )
                            : const Icon(
                                Icons.view_carousel_outlined,
                                size: 30,
                                color: PosColors.caramel,
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Foto Banner',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Pilih atau upload foto dari Galeri Database untuk tampilan Beranda Customer.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: PosColors.mutedText,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              FilledButton.tonal(
                                onPressed: () async {
                                  final picked = await showMediaGalleryDialog(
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
                                    setState(() {
                                      _imageCtrl.text = picked;
                                      _errorMsg = null;
                                    });
                                  }
                                },
                                child: const Text('Ubah Foto'),
                              ),
                              if (_imageCtrl.text.trim().isNotEmpty)
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: PosColors.danger,
                                  ),
                                  onPressed: () =>
                                      setState(() => _imageCtrl.clear()),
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
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeTrackColor: PosColors.caramel,
                title: const Text('Aktifkan Banner Ini'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
              if (_errorMsg != null) ...[
                const SizedBox(height: 6),
                Text(
                  _errorMsg!,
                  style: const TextStyle(
                    color: PosColors.danger,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            final title = _titleCtrl.text.trim();
            final imageUrl =
                widget.settings.resolveMediaImageUrl(_imageCtrl.text);
            if (title.isEmpty && imageUrl.isEmpty) {
              setState(
                () => _errorMsg =
                    'Isi Judul Banner atau pilih Foto Banner terlebih dahulu.',
              );
              return;
            }
            Navigator.pop(
              context,
              DisplayCustomSlide(
                id: widget.existing?.id ??
                    'cust_banner_${DateTime.now().microsecondsSinceEpoch}',
                badge: _badgeCtrl.text.trim(),
                title: title,
                subtitle: _subtitleCtrl.text.trim(),
                imageUrl: imageUrl,
                isActive: _active,
              ),
            );
          },
          child: const Text('Simpan Banner'),
        ),
      ],
    );
  }
}
