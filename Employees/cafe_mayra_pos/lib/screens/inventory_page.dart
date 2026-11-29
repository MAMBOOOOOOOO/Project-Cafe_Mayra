import 'dart:async';
import 'dart:math' as math;
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../theme/pos_theme.dart';
import '../widgets/hover_data_row.dart';

class InventoryPage extends StatefulWidget {
  const InventoryPage({
    super.key,
    required this.inventory,
    this.stockLogs = const [],
    this.inventoryRepo,
    this.onDeleteItem,
    this.onAdjustStock,
  });

  final List<InventoryItem> inventory;
  final List<StockMutationLog> stockLogs;
  final InventoryRepository? inventoryRepo;
  final Future<void> Function(String itemId)? onDeleteItem;
  final Future<void> Function(
    String itemId,
    double delta,
    String tipe,
    String catatan,
  )? onAdjustStock;

  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  static const int _logsPageStep = 25;

  String _search = '';
  bool _onlyLowStock = false;
  int _activeTab = 0; // 0 = Daftar Stok & HPP, 1 = Riwayat Mutasi Stok
  int _logsDisplayLimit = _logsPageStep;
  Timer? _logsLazyTimer;
  bool _logsLazyLoading = false;
  final ScrollController _listScrollCtrl = SmoothScrollController();
  final ScrollController _logsScrollCtrl = SmoothScrollController();

  @override
  void dispose() {
    _logsLazyTimer?.cancel();
    _listScrollCtrl.dispose();
    _logsScrollCtrl.dispose();
    super.dispose();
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

  Future<void> _openEditor([InventoryItem? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.namaBahan ?? '');
    final stockCtrl = TextEditingController(
      text: existing != null
          ? CurrencyFormatter.formatNumber(existing.stokSaatIni)
          : '',
    );
    final unitCtrl = TextEditingController(text: existing?.satuan ?? 'gram');
    final minCtrl = TextEditingController(
      text: existing != null
          ? CurrencyFormatter.formatNumber(existing.batasMinimum)
          : '100',
    );
    final costCtrl = TextEditingController(
      text: existing != null && existing.hargaPerSatuan > 0
          ? CurrencyFormatter.formatNumber(existing.hargaPerSatuan)
          : '',
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title:
            Text(existing == null ? 'Tambah Bahan Baku' : 'Edit Bahan Baku'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Nama Bahan Baku'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: stockCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration:
                              const InputDecoration(labelText: 'Stok Saat Ini'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: unitCtrl,
                          decoration: const InputDecoration(
                              labelText: 'Satuan (gram/ml/pcs)'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: minCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                              labelText: 'Batas Minimum'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: costCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Harga Beli / Satuan',
                            prefixText: 'Rp ',
                            helperText: 'Untuk hitung HPP resep',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (ok != true || nameCtrl.text.trim().isEmpty) return;

    await widget.inventoryRepo?.upsertItem(
      InventoryItem(
        itemId: existing?.itemId ?? '',
        namaBahan: nameCtrl.text.trim(),
        stokSaatIni: double.tryParse(stockCtrl.text.trim()) ?? 0,
        satuan: unitCtrl.text.trim().isEmpty ? 'pcs' : unitCtrl.text.trim(),
        batasMinimum: double.tryParse(minCtrl.text.trim()) ?? 0,
        hargaPerSatuan:
            (double.tryParse(costCtrl.text.trim()) ?? 0).clamp(0, double.infinity).toDouble(),
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<void> _adjustStockDialog(InventoryItem item) async {
    final ctrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String selectedTipe = 'restock';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Mutasi Stok: ${item.namaBahan}'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Jenis Mutasi Stok',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          label: const Text('Restock Masuk (+)'),
                          selected: selectedTipe == 'restock',
                          onSelected: (_) =>
                              setDialogState(() => selectedTipe = 'restock'),
                        ),
                        ChoiceChip(
                          label: const Text('Koreksi Opname (+/-)'),
                          selected: selectedTipe == 'koreksi',
                          onSelected: (_) =>
                              setDialogState(() => selectedTipe = 'koreksi'),
                        ),
                        ChoiceChip(
                          label: const Text('Waste / Rusak (-)'),
                          selected: selectedTipe == 'waste',
                          onSelected: (_) =>
                              setDialogState(() => selectedTipe = 'waste'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: ctrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        signed: true,
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: selectedTipe == 'restock'
                            ? 'Jumlah Masuk (${item.satuan})'
                            : selectedTipe == 'waste'
                                ? 'Jumlah Terbuang (${item.satuan})'
                                : 'Selisih Opname +/- (${item.satuan})',
                        hintText: selectedTipe == 'koreksi'
                            ? 'Contoh: 250 atau -100'
                            : 'Contoh: 500',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: noteCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Catatan Mutasi (opsional)',
                        hintText: 'Mis. Faktur supplier, tumpah, stock opname',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Terapkan'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    final rawVal = double.tryParse(ctrl.text.trim());
    if (rawVal == null || rawVal == 0) return;

    final effectiveDelta = switch (selectedTipe) {
      'restock' => rawVal.abs(),
      'waste' => -rawVal.abs(),
      _ => rawVal,
    };
    final catatan = noteCtrl.text.trim();
    if (widget.onAdjustStock != null) {
      await widget.onAdjustStock!(
        item.itemId,
        effectiveDelta,
        selectedTipe,
        catatan,
      );
    } else {
      await widget.inventoryRepo?.adjustStock(
        item.itemId,
        effectiveDelta,
        tipe: selectedTipe,
        catatan: catatan,
      );
    }
  }

  Future<void> _confirmDelete(InventoryItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Bahan Baku?'),
        content: Text(
          'Bahan "${item.namaBahan}" akan dihapus dari inventori. Pastikan tidak ada resep aktif yang masih memakainya.',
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
    if (widget.onDeleteItem != null) {
      await widget.onDeleteItem!(item.itemId);
    } else {
      await widget.inventoryRepo?.deleteItem(item.itemId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lowCount = widget.inventory.where((i) => i.isLowStock).length;
    final totalStockValue = widget.inventory.fold<double>(
      0,
      (sum, item) => sum + item.nilaiTotalStok,
    );
    final q = _search.trim().toLowerCase();
    final filtered = widget.inventory.where((i) {
      if (_onlyLowStock && !i.isLowStock) return false;
      if (q.isNotEmpty && !i.namaBahan.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();

    final filteredLogs = widget.stockLogs.where((log) {
      if (q.isEmpty) return true;
      return log.namaBahan.toLowerCase().contains(q) ||
          log.catatan.toLowerCase().contains(q) ||
          log.tipeLabel.toLowerCase().contains(q);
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
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Manajemen Stok Bahan Baku & Kartu Stok',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                  if (totalStockValue > 0)
                    Text(
                      'Estimasi Nilai Persediaan Aktif: ${CurrencyFormatter.formatIdr(totalStockValue)}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: PosColors.caramel,
                      ),
                    ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SegmentedButton<int>(
                    segments: [
                      const ButtonSegment(
                        value: 0,
                        icon: Icon(Icons.inventory_2_outlined, size: 17),
                        label: Text('Daftar Stok'),
                      ),
                      ButtonSegment(
                        value: 1,
                        icon: const Icon(Icons.history_rounded, size: 17),
                        label: Text('Riwayat Mutasi (${widget.stockLogs.length})'),
                      ),
                    ],
                    selected: {_activeTab},
                    onSelectionChanged: (s) =>
                        setState(() => _activeTab = s.first),
                  ),
                  if (widget.inventory.isEmpty)
                    OutlinedButton.icon(
                      onPressed: () =>
                          widget.inventoryRepo?.seedDefaultInventoryIfEmpty(),
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Muat Stok Contoh'),
                    ),
                  FilledButton.icon(
                    onPressed: () => _openEditor(),
                    icon: const Icon(Icons.add),
                    label: const Text('Tambah Bahan'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(
                    hintText: _activeTab == 0
                        ? 'Cari bahan baku...'
                        : 'Cari bahan, nomor order, atau jenis mutasi...',
                    prefixIcon: const Icon(Icons.search),
                  ),
                ),
              ),
              if (_activeTab == 0) ...[
                ChoiceChip(
                  label: Text('Semua (${widget.inventory.length})'),
                  selected: !_onlyLowStock,
                  onSelected: (_) => setState(() => _onlyLowStock = false),
                ),
                ChoiceChip(
                  avatar: Icon(
                    Icons.warning_amber_rounded,
                    size: 16,
                    color:
                        _onlyLowStock ? PosColors.espresso : PosColors.danger,
                  ),
                  label: Text('Stok Menipis ($lowCount)'),
                  selected: _onlyLowStock,
                  onSelected: (_) => setState(() => _onlyLowStock = true),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: _activeTab == 1
                ? _buildMutationLogsView(filteredLogs)
                : filtered.isEmpty
                    ? Center(
                        child: Text(
                          _onlyLowStock
                              ? 'Semua stok bahan baku masih aman.'
                              : 'Belum ada data stok bahan baku.',
                          style: const TextStyle(color: PosColors.mutedText),
                        ),
                      )
                    : ListView.separated(
                        controller: _listScrollCtrl,
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final item = filtered[idx];
                          return LayoutBuilder(
                            builder: (context, cardC) {
                              final compact = cardC.maxWidth < 680;
                              final actionStrip = Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: item.isLowStock
                                          ? PosColors.danger
                                              .withValues(alpha: 0.12)
                                          : PosColors.softCream,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '${CurrencyFormatter.formatNumber(item.stokSaatIni)} ${item.satuan}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: item.isLowStock
                                            ? PosColors.danger
                                            : PosColors.espresso,
                                      ),
                                    ),
                                  ),
                                  OutlinedButton(
                                    onPressed: () => _adjustStockDialog(item),
                                    child: const Text('Restock / Ubah'),
                                  ),
                                  IconButton(
                                    tooltip: 'Edit',
                                    onPressed: () => _openEditor(item),
                                    icon: const Icon(Icons.edit_outlined),
                                  ),
                                  IconButton(
                                    tooltip: 'Hapus',
                                    onPressed: () => _confirmDelete(item),
                                    icon: const Icon(Icons.delete_outline,
                                        color: PosColors.danger),
                                  ),
                                ],
                              );
                              return Card(
                                clipBehavior: Clip.antiAlias,
                                child: HoverDataRow(
                                  child: Column(
                                    children: [
                                      ListTile(
                                        leading: CircleAvatar(
                                          backgroundColor: item.isLowStock
                                              ? PosColors.danger
                                                  .withValues(alpha: 0.14)
                                              : PosColors.sage
                                                  .withValues(alpha: 0.14),
                                          child: Icon(
                                            item.isLowStock
                                                ? Icons.warning_amber_rounded
                                                : Icons.inventory_2_outlined,
                                            color: item.isLowStock
                                                ? PosColors.danger
                                                : PosColors.sage,
                                          ),
                                        ),
                                        title: Text(
                                          item.namaBahan,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700),
                                        ),
                                        subtitle: Text(
                                          [
                                            'Batas minimum: ${CurrencyFormatter.formatNumber(item.batasMinimum)} ${item.satuan}',
                                            if (item.hargaPerSatuan > 0)
                                              'Harga beli: ${CurrencyFormatter.formatIdr(item.hargaPerSatuan)}/${item.satuan} • Nilai: ${CurrencyFormatter.formatIdr(item.nilaiTotalStok)}',
                                          ].join(' • '),
                                        ),
                                        trailing: compact ? null : actionStrip,
                                      ),
                                      if (compact)
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                              16, 0, 12, 10),
                                          child: Align(
                                            alignment: Alignment.centerRight,
                                            child: actionStrip,
                                          ),
                                        ),
                                    ],
                                  ),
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

  Widget _buildMutationLogsView(List<StockMutationLog> logs) {
    if (logs.isEmpty) {
      return const Center(
        child: Text(
          'Belum ada riwayat mutasi stok (restock, penjualan, opname, atau void).',
          style: TextStyle(color: PosColors.mutedText),
        ),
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
        itemCount: visibleCount + (hasMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, idx) {
          if (idx >= visibleCount) {
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _loadNextLogsBatch,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 18,
                  horizontal: 20,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: PosColors.border),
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
                        fontSize: 13.5,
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
              '${isPositive ? '+' : ''}${CurrencyFormatter.formatNumber(log.delta)} ${log.satuan}';

          return Card(
            clipBehavior: Clip.antiAlias,
            child: HoverDataRow(
              child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 10,
              ),
              leading: CircleAvatar(
              backgroundColor: accent.withValues(alpha: 0.14),
              child: Icon(
                isPositive
                    ? Icons.south_west_rounded
                    : Icons.north_east_rounded,
                color: accent,
                size: 19,
              ),
            ),
            title: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  log.namaBahan,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: PosColors.softCream,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: PosColors.border),
                  ),
                  child: Text(
                    log.tipeLabel,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: PosColors.espresso,
                    ),
                  ),
                ),
              ],
            ),
            subtitle: Text(
              [
                'Stok: ${CurrencyFormatter.formatNumber(log.stokSebelum)} → ${CurrencyFormatter.formatNumber(log.stokSesudah)} ${log.satuan}',
                if (log.catatan.isNotEmpty) log.catatan,
                DateFormatter.dateTime(log.createdAt),
              ].join(' • '),
            ),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                deltaStr,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
            ),
            ),
            ),
          );
      },
      ),
    );
  }
}
