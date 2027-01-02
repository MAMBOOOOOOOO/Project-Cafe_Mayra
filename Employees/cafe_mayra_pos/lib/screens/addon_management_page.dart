import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';
import '../widgets/pos_action_button.dart';
import '../widgets/searchable_keyword_dropdown.dart';

class AddonManagementPage extends StatefulWidget {
  const AddonManagementPage({
    super.key,
    required this.settings,
    required this.inventory,
    this.menus = const [],
    this.activeBranchId = '',
    this.settingsRepo,
    this.onSaveSettings,
  });

  final CafeSettings settings;
  final List<InventoryItem> inventory;
  final List<MenuItemModel> menus;
  final String activeBranchId;
  final SettingsRepository? settingsRepo;
  final Future<void> Function(CafeSettings updated)? onSaveSettings;

  @override
  State<AddonManagementPage> createState() => _AddonManagementPageState();
}

class _AddonManagementPageState extends State<AddonManagementPage> {
  String _search = '';

  List<InventoryItem> get _branchBahanBaku {
    final defaultBranch = widget.settings.primaryBranchId;
    final activeBranch = widget.activeBranchId.trim();
    final filtered = activeBranch.isEmpty
        ? widget.inventory
        : widget.inventory
            .where(
              (inv) => inv.belongsToBranch(
                activeBranch,
                defaultBranchId: defaultBranch,
              ),
            )
            .toList();
    return filtered
        .where((inv) => inv.kategori == InventoryCategory.bahanBaku)
        .toList();
  }

  String _unitFor(String invId) {
    final matched = InventoryItem.findMatch(_branchBahanBaku, invId) ??
        InventoryItem.findMatch(widget.inventory, invId);
    return matched?.satuan ?? '';
  }

  String _formatQty(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  int _usageCountFor(String groupId) {
    return widget.menus.where((m) => m.addonGroupIds.contains(groupId)).length;
  }

  Future<void> _persistSettings(CafeSettings updated, String feedback) async {
    if (widget.onSaveSettings != null) {
      await widget.onSaveSettings!(updated);
    } else {
      await widget.settingsRepo?.saveSettings(updated);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: PosColors.sage,
        content: Text(feedback),
      ),
    );
  }

  Future<void> _openGroupEditor([AddonGroupTemplate? existing]) async {
    final saved = await showDialog<AddonGroupTemplate>(
      context: context,
      builder: (_) => _AddonGroupEditorDialog(
        existing: existing,
        existingGroups: widget.settings.addonGroups,
        bahanBaku: _branchBahanBaku,
        allInventory: widget.inventory,
      ),
    );
    if (saved == null) return;

    final nextGroups = List<AddonGroupTemplate>.from(
      widget.settings.addonGroups,
    );
    final idx = nextGroups.indexWhere((g) => g.groupId == saved.groupId);
    if (idx >= 0) {
      nextGroups[idx] = saved;
    } else {
      nextGroups.add(saved);
    }
    await _persistSettings(
      widget.settings.copyWith(addonGroups: nextGroups),
      existing == null
          ? 'Template Add-On "${saved.judul}" berhasil dibuat.'
          : 'Template Add-On "${saved.judul}" berhasil diperbarui.',
    );
  }

  Future<void> _confirmDeleteGroup(AddonGroupTemplate group) async {
    final usedBy = _usageCountFor(group.groupId);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Template Add-On?'),
        content: Text(
          usedBy > 0
              ? 'Template "${group.judul}" sedang aktif di $usedBy produk. Jika dihapus, opsi ini tidak akan tampil lagi pada produk tersebut. Lanjutkan?'
              : 'Template "${group.judul}" akan dihapus permanen.',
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
    final nextGroups = widget.settings.addonGroups
        .where((g) => g.groupId != group.groupId)
        .toList();
    await _persistSettings(
      widget.settings.copyWith(addonGroups: nextGroups),
      'Template Add-On "${group.judul}" dihapus.',
    );
  }

  Future<void> _openQuickNotesEditor() async {
    final updatedNotes = await showDialog<List<String>>(
      context: context,
      builder: (_) => _QuickNotesEditorDialog(
        initialNotes: widget.settings.quickNotePresets,
      ),
    );
    if (updatedNotes == null) return;
    await _persistSettings(
      widget.settings.copyWith(quickNotePresets: updatedNotes),
      'Catatan cepat kasir berhasil diperbarui.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final groups = widget.settings.addonGroups;
    final q = _search.trim().toLowerCase();
    final filtered = q.isEmpty
        ? groups
        : groups.where((g) {
            if (g.judul.toLowerCase().contains(q)) return true;
            return g.options.any(
              (o) =>
                  o.nama.toLowerCase().contains(q) ||
                  o.namaBahan.toLowerCase().contains(q),
            );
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
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Template Add-On',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: PosColors.espresso,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Buat grup add-on (judul + pilihan + bahan baku) untuk langsung di-toggle pada setiap produk.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: PosColors.mutedText,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _openQuickNotesEditor,
                    icon: const Icon(Icons.edit_note_rounded, size: 18),
                    label: const Text('Catatan Cepat'),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.caramel,
                    ),
                    onPressed: () => _openGroupEditor(),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Buat Template'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            inputFormatters: InputValidators.searchQuery(maxLength: 80),
            onChanged: (v) => setState(() => _search = v.trim()),
            decoration: const InputDecoration(
              hintText: 'Cari judul template, pilihan, atau bahan baku...',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 460),
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: PosColors.softCream,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Icon(
                              Icons.tune_rounded,
                              color: PosColors.caramel,
                              size: 26,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            q.isEmpty
                                ? 'Belum ada Template Add-On'
                                : 'Template tidak ditemukan',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: PosColors.espresso,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            q.isEmpty
                                ? 'Buat template seperti "Level Gula", "Es / Suhu", atau "Topping Minuman" lengkap dengan pilihan dan bahan bakunya agar bisa langsung dinyalakan di setiap produk.'
                                : 'Coba kata kunci lain atau buat template add-on baru.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: PosColors.mutedText,
                              height: 1.4,
                            ),
                          ),
                          if (q.isEmpty) ...[
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: PosColors.caramel,
                              ),
                              onPressed: () => _openGroupEditor(),
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('Buat Template Pertama'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, idx) {
                      final group = filtered[idx];
                      final usedCount = _usageCountFor(group.groupId);
                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: PosColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      Text(
                                        group.judul,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: PosColors.espresso,
                                        ),
                                      ),
                                      Text(
                                        group.ruleBadgeLabel,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: PosColors.mutedText,
                                        ),
                                      ),
                                      if (group.isTopGroup)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: PosColors.caramel
                                                .withValues(alpha: 0.14),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: const Text(
                                            'Paling Atas',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: PosColors.caramel,
                                            ),
                                          ),
                                        ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: usedCount > 0
                                              ? PosColors.sage
                                                  .withValues(alpha: 0.14)
                                              : PosColors.softCream,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          usedCount > 0
                                              ? 'Dipakai $usedCount produk'
                                              : 'Belum dipakai',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: usedCount > 0
                                                ? PosColors.sage
                                                : PosColors.mutedText,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Edit Template',
                                  onPressed: () => _openGroupEditor(group),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 20,
                                    color: PosColors.espresso,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Hapus Template',
                                  onPressed: () => _confirmDeleteGroup(group),
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 20,
                                    color: PosColors.danger,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: List.generate(group.options.length, (i) {
                                final opt = group.options[i];
                                final highlighted = i == 0;
                                final unit = opt.hasInventoryLink
                                    ? _unitFor(opt.inventoryItemId)
                                    : '';
                                final stockText = opt.hasInventoryLink
                                    ? '${opt.namaBahan} (${_formatQty(opt.jumlahPakai)}${unit.isNotEmpty ? ' $unit' : ''})'
                                    : 'Tanpa potong stok';
                                return Container(
                                  constraints: const BoxConstraints(
                                    minWidth: 122,
                                    maxWidth: 210,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 11,
                                  ),
                                  decoration: BoxDecoration(
                                    color: highlighted
                                        ? Colors.white
                                        : PosColors.softCream,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: highlighted
                                          ? PosColors.caramel
                                          : Colors.transparent,
                                      width: highlighted ? 1.6 : 1,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        opt.nama,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: highlighted
                                              ? FontWeight.w700
                                              : FontWeight.w600,
                                          color: highlighted
                                              ? PosColors.espresso
                                              : PosColors.mutedText,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        opt.formattedPriceLabel,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: highlighted
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: highlighted
                                              ? PosColors.caramel
                                              : PosColors.mutedText,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        stockText,
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          color: PosColors.mutedText,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _AddonGroupEditorDialog extends StatefulWidget {
  const _AddonGroupEditorDialog({
    this.existing,
    required this.existingGroups,
    required this.bahanBaku,
    required this.allInventory,
  });

  final AddonGroupTemplate? existing;
  final List<AddonGroupTemplate> existingGroups;
  final List<InventoryItem> bahanBaku;
  final List<InventoryItem> allInventory;

  @override
  State<_AddonGroupEditorDialog> createState() =>
      _AddonGroupEditorDialogState();
}

class _AddonGroupEditorDialogState extends State<_AddonGroupEditorDialog> {
  late final TextEditingController _judulCtrl;
  late bool _allowMultiple;
  late bool _isRequired;
  late bool _showAtTop;
  late List<MenuAddonOption> _options;

  final _optNameCtrl = TextEditingController();
  final _optPriceCtrl = TextEditingController(text: '0');
  final _optQtyCtrl = TextEditingController(text: '1');
  String _selectedInvId = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _judulCtrl = TextEditingController(text: e?.judul ?? '');
    _allowMultiple = e?.allowMultiple ?? false;
    _isRequired = e?.isRequired ?? true;
    _showAtTop = e?.isTopGroup ?? false;
    _options = List<MenuAddonOption>.from(e?.options ?? const []);
  }

  @override
  void dispose() {
    _judulCtrl.dispose();
    _optNameCtrl.dispose();
    _optPriceCtrl.dispose();
    _optQtyCtrl.dispose();
    super.dispose();
  }

  String _unitFor(String invId) {
    final matched = InventoryItem.findMatch(widget.bahanBaku, invId) ??
        InventoryItem.findMatch(widget.allInventory, invId);
    return matched?.satuan ?? '';
  }

  String _formatQty(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  InputDecoration _inputDec({
    required String label,
    String? hint,
    String? prefix,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefix,
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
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
        borderSide: const BorderSide(color: PosColors.caramel, width: 1.5),
      ),
    );
  }

  void _addOption() {
    final name = _optNameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Nama pilihan tidak boleh kosong.');
      return;
    }
    final rawPrice = _optPriceCtrl.text.trim();
    final price =
        rawPrice.isEmpty ? 0.0 : (InputValidators.parseRupiah(rawPrice) ?? -1);
    if (price < 0) {
      setState(() => _error = 'Harga harus angka bulat >= 0 (0 = Gratis).');
      return;
    }

    InventoryItem? inv;
    if (_selectedInvId.isNotEmpty) {
      for (final item in widget.bahanBaku) {
        if (item.itemId == _selectedInvId) {
          inv = item;
          break;
        }
      }
    }
    final qty = InputValidators.parseDecimal(_optQtyCtrl.text) ?? 0;
    if (inv != null && qty <= 0) {
      setState(() => _error = 'Takaran bahan baku harus lebih dari 0.');
      return;
    }

    final nextOpt = MenuAddonOption(
      nama: name,
      harga: price,
      inventoryItemId: inv != null ? inv.canonicalId : '',
      namaBahan: inv != null ? inv.namaBahan : '',
      jumlahPakai: inv != null ? qty : 0,
    );

    setState(() {
      _error = null;
      final idx = _options.indexWhere(
        (o) => o.nama.trim().toLowerCase() == name.toLowerCase(),
      );
      if (idx >= 0) {
        _options[idx] = nextOpt;
      } else {
        _options.add(nextOpt);
      }
      _optNameCtrl.clear();
      _optPriceCtrl.text = '0';
      _selectedInvId = '';
      _optQtyCtrl.text = '1';
    });
  }

  void _editOption(MenuAddonOption opt) {
    setState(() {
      _error = null;
      _optNameCtrl.text = opt.nama;
      _optPriceCtrl.text = opt.harga.round().toString();
      final matched = widget.bahanBaku.where(
        (i) =>
            i.itemId == opt.inventoryItemId ||
            i.canonicalId == opt.inventoryItemId ||
            (opt.namaBahan.trim().isNotEmpty &&
                i.namaBahan.trim().toLowerCase() ==
                    opt.namaBahan.trim().toLowerCase()),
      );
      _selectedInvId = matched.isNotEmpty ? matched.first.itemId : '';
      _optQtyCtrl.text =
          opt.hasInventoryLink ? _formatQty(opt.jumlahPakai) : '1';
    });
  }

  void _save() {
    final judulErr = InputValidators.validateText(
      _judulCtrl.text,
      label: 'Judul Add-On',
      minLength: 2,
      maxLength: 50,
    );
    if (judulErr != null) {
      setState(() => _error = judulErr);
      return;
    }
    final cleanJudul = _judulCtrl.text.trim();
    final duplicate = widget.existingGroups.any(
      (g) =>
          g.groupId != widget.existing?.groupId &&
          g.judul.trim().toLowerCase() == cleanJudul.toLowerCase(),
    );
    if (duplicate) {
      setState(() => _error = 'Template dengan judul "$cleanJudul" sudah ada.');
      return;
    }
    if (_options.isEmpty) {
      setState(() => _error = 'Tambahkan minimal 1 pilihan add-on.');
      return;
    }

    final groupId = widget.existing?.groupId ??
        'grp_${DateTime.now().millisecondsSinceEpoch}';
    Navigator.pop(
      context,
      AddonGroupTemplate(
        groupId: groupId,
        judul: cleanJudul,
        allowMultiple: _allowMultiple,
        isRequired: !_allowMultiple && _isRequired,
        showAtTop: _showAtTop,
        options: _options,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final previewJudul = _judulCtrl.text.trim().isEmpty
        ? 'Judul Add-On'
        : _judulCtrl.text.trim();
    final previewBadge = _allowMultiple
        ? 'Opsional'
        : (_isRequired ? 'Pilih 1' : 'Pilih 1 • Opsional');

    return Dialog(
      backgroundColor: PosColors.canvas,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 780),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.existing == null
                              ? 'Buat Template Add-On'
                              : 'Edit Template Add-On',
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: PosColors.espresso,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Tentukan judul grup, aturan pilih, dan daftar pilihan beserta bahan bakunya.',
                          style: TextStyle(
                            fontSize: 12,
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
            const Divider(height: 1, color: PosColors.border),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _judulCtrl,
                      inputFormatters: InputValidators.maxLength(50),
                      onChanged: (v) => setState(() {
                        _error = null;
                        final lower = v.trim().toLowerCase();
                        if (lower == 'varian' || lower.startsWith('varian ')) {
                          _showAtTop = true;
                        }
                      }),
                      decoration: _inputDec(
                        label: 'Judul Add-On',
                        hint: 'Mis. Varian, Level Gula, Topping Minuman',
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'ATURAN PILIHAN',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                        color: PosColors.mutedText,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          selected: !_allowMultiple,
                          showCheckmark: false,
                          selectedColor: PosColors.espresso,
                          backgroundColor: Colors.white,
                          shape: const StadiumBorder(),
                          side: BorderSide(
                            color: !_allowMultiple
                                ? PosColors.espresso
                                : PosColors.border,
                          ),
                          label: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.radio_button_checked_rounded,
                                size: 15,
                                color: !_allowMultiple
                                    ? Colors.white
                                    : PosColors.caramel,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Pilih 1',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: !_allowMultiple
                                      ? Colors.white
                                      : PosColors.espresso,
                                ),
                              ),
                            ],
                          ),
                          onSelected: (_) =>
                              setState(() => _allowMultiple = false),
                        ),
                        ChoiceChip(
                          selected: _allowMultiple,
                          showCheckmark: false,
                          selectedColor: PosColors.espresso,
                          backgroundColor: Colors.white,
                          shape: const StadiumBorder(),
                          side: BorderSide(
                            color: _allowMultiple
                                ? PosColors.espresso
                                : PosColors.border,
                          ),
                          label: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.checklist_rounded,
                                size: 15,
                                color: _allowMultiple
                                    ? Colors.white
                                    : PosColors.caramel,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Bisa Pilih Banyak',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: _allowMultiple
                                      ? Colors.white
                                      : PosColors.espresso,
                                ),
                              ),
                            ],
                          ),
                          onSelected: (_) =>
                              setState(() => _allowMultiple = true),
                        ),
                      ],
                    ),
                    if (!_allowMultiple) ...[
                      const SizedBox(height: 10),
                      Material(
                        color: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: const BorderSide(color: PosColors.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: SwitchListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 2,
                          ),
                          title: const Text(
                            'Wajib pilih 1 (otomatis pilih opsi pertama)',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: PosColors.espresso,
                            ),
                          ),
                          value: _isRequired,
                          onChanged: (v) => setState(() => _isRequired = v),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Material(
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: PosColors.border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: SwitchListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 2,
                        ),
                        title: const Text(
                          'Prioritaskan di urutan atas pilihan',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: PosColors.espresso,
                          ),
                        ),
                        subtitle: const Text(
                          'Tampilkan grup ini di bagian paling atas daftar add-on.',
                          style: TextStyle(
                            fontSize: 11,
                            color: PosColors.mutedText,
                          ),
                        ),
                        value: _showAtTop,
                        onChanged: (v) => setState(() => _showAtTop = v),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Tambah Pilihan ke Grup Ini',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: PosColors.espresso,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                flex: 5,
                                child: TextField(
                                  controller: _optNameCtrl,
                                  inputFormatters:
                                      InputValidators.maxLength(50),
                                  onSubmitted: (_) => _addOption(),
                                  decoration: _inputDec(
                                    label: 'Nama Pilihan',
                                    hint: 'Mis. Normal, Less Sugar, Extra Shot',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 3,
                                child: TextField(
                                  controller: _optPriceCtrl,
                                  inputFormatters:
                                      InputValidators.integerOnly(),
                                  keyboardType: TextInputType.number,
                                  decoration: _inputDec(
                                    label: 'Harga (0 = Gratis)',
                                    prefix: 'Rp ',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              IconButton.filledTonal(
                                tooltip: 'Tambah Pilihan',
                                onPressed: _addOption,
                                icon: const Icon(Icons.add_rounded),
                              ),
                            ],
                          ),
                          if (widget.bahanBaku.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: SearchableKeywordDropdown<String>(
                                    value: widget.bahanBaku.any(
                                            (i) => i.itemId == _selectedInvId)
                                        ? _selectedInvId
                                        : '',
                                    decoration: _inputDec(
                                      label: 'Bahan Baku (Opsional)',
                                      hint: 'Ketik mis. Be untuk Beans...',
                                    ),
                                    options: [
                                      const SearchableKeywordOption<String>(
                                        value: '',
                                        label: 'Tanpa Potong Stok',
                                        isPlaceholder: true,
                                      ),
                                      ...widget.bahanBaku.map(
                                        (inv) =>
                                            SearchableKeywordOption<String>(
                                          value: inv.itemId,
                                          label:
                                              '${inv.namaBahan} (${inv.satuan})',
                                          subtitle: inv.namaBrand.isNotEmpty
                                              ? inv.namaBrand
                                              : null,
                                          keywords: [
                                            inv.namaBahan,
                                            inv.namaBrand,
                                            inv.satuan,
                                          ],
                                        ),
                                      ),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) {
                                        setState(() => _selectedInvId = v);
                                      }
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                SizedBox(
                                  width: 96,
                                  child: TextField(
                                    controller: _optQtyCtrl,
                                    inputFormatters:
                                        InputValidators.unsignedDecimal(),
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    decoration: _inputDec(label: 'Takaran'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (_options.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            ..._options.asMap().entries.map((entry) {
                              final idx = entry.key;
                              final opt = entry.value;
                              final unit = opt.hasInventoryLink
                                  ? _unitFor(opt.inventoryItemId)
                                  : '';
                              final stockNote = opt.hasInventoryLink
                                  ? '${opt.namaBahan} (${_formatQty(opt.jumlahPakai)}${unit.isNotEmpty ? ' $unit' : ''})'
                                  : 'Tanpa potong stok';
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
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${opt.nama} • ${opt.formattedPriceLabel}',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                              color: PosColors.espresso,
                                            ),
                                          ),
                                          Text(
                                            stockNote,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: PosColors.mutedText,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Edit Pilihan',
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      onPressed: () => _editOption(opt),
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 17,
                                        color: PosColors.caramel,
                                      ),
                                    ),
                                    if (idx > 0) ...[
                                      const SizedBox(width: 6),
                                      IconButton(
                                        tooltip: 'Naikkan',
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        onPressed: () => setState(() {
                                          final moved = _options.removeAt(idx);
                                          _options.insert(idx - 1, moved);
                                        }),
                                        icon: const Icon(
                                          Icons.arrow_upward_rounded,
                                          size: 17,
                                          color: PosColors.mutedText,
                                        ),
                                      ),
                                    ],
                                    if (idx < _options.length - 1) ...[
                                      const SizedBox(width: 6),
                                      IconButton(
                                        tooltip: 'Turunkan',
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        onPressed: () => setState(() {
                                          final moved = _options.removeAt(idx);
                                          _options.insert(idx + 1, moved);
                                        }),
                                        icon: const Icon(
                                          Icons.arrow_downward_rounded,
                                          size: 17,
                                          color: PosColors.mutedText,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(width: 6),
                                    PosIconActionButton.remove(
                                      tooltip: 'Hapus Pilihan',
                                      icon: Icons.close_rounded,
                                      onPressed: () => setState(
                                        () => _options.removeAt(idx),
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
                    const SizedBox(height: 14),
                    // Live Preview (exact same style as Ukuran / Varian in Customer & POS)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'PREVIEW TAMPILAN',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              color: PosColors.mutedText,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Text(
                                previewJudul,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: PosColors.espresso,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                previewBadge,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: PosColors.mutedText,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (_options.isEmpty)
                            const Text(
                              'Tambahkan pilihan di atas untuk melihat preview kartu pilihan.',
                              style: TextStyle(
                                fontSize: 12,
                                color: PosColors.mutedText,
                              ),
                            )
                          else
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: List.generate(_options.length, (i) {
                                final opt = _options[i];
                                final isFirst = i == 0;
                                return Container(
                                  constraints:
                                      const BoxConstraints(minWidth: 112),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isFirst
                                        ? Colors.white
                                        : PosColors.softCream,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isFirst
                                          ? PosColors.caramel
                                          : Colors.transparent,
                                      width: isFirst ? 1.6 : 1,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        opt.nama,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: isFirst
                                              ? FontWeight.w700
                                              : FontWeight.w600,
                                          color: isFirst
                                              ? PosColors.espresso
                                              : PosColors.mutedText,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        opt.formattedPriceLabel,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: isFirst
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: isFirst
                                              ? PosColors.caramel
                                              : PosColors.mutedText,
                                        ),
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
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 6, 22, 0),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: PosColors.danger,
                  ),
                ),
              ),
            const Divider(height: 1, color: PosColors.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 10, 22, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Batal'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.caramel,
                    ),
                    onPressed: _save,
                    child: const Text('Simpan Template'),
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

class _QuickNotesEditorDialog extends StatefulWidget {
  const _QuickNotesEditorDialog({required this.initialNotes});

  final List<String> initialNotes;

  @override
  State<_QuickNotesEditorDialog> createState() =>
      _QuickNotesEditorDialogState();
}

class _QuickNotesEditorDialogState extends State<_QuickNotesEditorDialog> {
  late List<String> _notes;
  final _ctrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _notes = List<String>.from(widget.initialNotes);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _addNote() {
    final val = _ctrl.text.trim();
    if (val.isEmpty) return;
    setState(() {
      if (!_notes.any((e) => e.toLowerCase() == val.toLowerCase())) {
        _notes.add(val);
      }
      _ctrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Catatan Cepat Kasir'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Chip catatan satu klik saat kasir menerima pesanan.',
              style: TextStyle(fontSize: 12, color: PosColors.mutedText),
            ),
            const SizedBox(height: 10),
            if (_notes.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: List.generate(_notes.length, (i) {
                  return InputChip(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: PosColors.softCream,
                    label: Text(
                      _notes[i],
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onDeleted: () => setState(() => _notes.removeAt(i)),
                  );
                }),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    inputFormatters: InputValidators.maxLength(150),
                    onSubmitted: (_) => _addNote(),
                    decoration: const InputDecoration(
                      labelText: 'Tambah Catatan Cepat',
                      hintText: 'Mis. Tanpa Sedotan',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Tambah Catatan',
                  onPressed: _addNote,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => setState(
            () => _notes = List<String>.from(CafeSettings.defaultQuickNotes),
          ),
          child: const Text('Reset Default'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: PosColors.caramel),
          onPressed: () => Navigator.pop(context, _notes),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
