import 'package:cloud_firestore/cloud_firestore.dart';
import 'app_user.dart';

enum InventoryCategory {
  bahanBaku('bahan_baku', 'Bahan Baku'),
  kemasan('kemasan', 'Kemasan');

  const InventoryCategory(this.value, this.label);
  final String value;
  final String label;

  static InventoryCategory fromValue(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final cat in InventoryCategory.values) {
      if (cat.value == normalized) return cat;
    }
    return InventoryCategory.bahanBaku;
  }

  /// Infers packaging category from legacy inventory names that lack a stored `kategori`.
  static InventoryCategory inferFromName(String name) {
    final lower = name.toLowerCase();
    const keywords = [
      'cup',
      'bowl',
      'bento',
      'kemasan',
      'kotak',
      'kantong',
      'lid',
      'sleeve',
      'sedotan',
      'straw',
      'plastik',
      'paper bag',
      'packaging',
    ];
    for (final key in keywords) {
      if (lower.contains(key)) return InventoryCategory.kemasan;
    }
    return InventoryCategory.bahanBaku;
  }
}

class InventoryItem {
  const InventoryItem({
    required this.itemId,
    required this.namaBahan,
    this.namaBrand = '',
    this.kategori = InventoryCategory.bahanBaku,
    required this.stokSaatIni,
    required this.satuan,
    required this.batasMinimum,
    this.hargaBeliPerBrand = 0,
    this.isiPerBrand = 0,
    this.hargaPerSatuan = 0,
    this.branchId = '',
    this.sourceItemId = '',
    required this.updatedAt,
  });

  final String itemId;
  final String namaBahan;
  final String namaBrand;
  final InventoryCategory kategori;
  final double stokSaatIni;
  final String satuan;
  final double batasMinimum;
  final double hargaBeliPerBrand;
  final double isiPerBrand;
  final double hargaPerSatuan;
  final String branchId;
  /// Canonical template item ID when this row is a branch-level copy created
  /// for global menus (e.g. copied from Cafe 1 to Cafe 2 with initial qty 0).
  final String sourceItemId;
  final DateTime updatedAt;

  /// Canonical inventory ID shared by a template item and its branch copies.
  String get canonicalId =>
      sourceItemId.trim().isNotEmpty ? sourceItemId.trim() : itemId.trim();

  /// Deterministic document ID for a branch copy of [sourceId] in [targetBranchId].
  static String branchCopyId(String sourceId, String targetBranchId) {
    return '${sourceId.trim()}__br__${targetBranchId.trim()}';
  }

  /// Builds a lookup map indexed by exact [itemId] AND (when present)
  /// [sourceItemId], so global menu recipes resolve seamlessly to a branch's
  /// own copied inventory rows.
  static Map<String, InventoryItem> buildLookupMap(
    Iterable<InventoryItem> inventory,
  ) {
    final map = <String, InventoryItem>{};
    for (final item in inventory) {
      map[item.itemId] = item;
    }
    for (final item in inventory) {
      final src = item.sourceItemId.trim();
      if (src.isNotEmpty) {
        map.putIfAbsent(src, () => item);
      }
    }
    return map;
  }

  /// Resolves [targetItemId] in [inventory], matching exact [itemId] first,
  /// then [sourceItemId] (branch clone), and finally case-insensitive
  /// [namaBahan] if provided.
  static InventoryItem? findMatch(
    Iterable<InventoryItem> inventory,
    String targetItemId, {
    Map<String, InventoryItem>? lookupMap,
    String namaBahan = '',
  }) {
    final cleanId = targetItemId.trim();
    if (cleanId.isNotEmpty) {
      final direct = lookupMap?[cleanId];
      if (direct != null) return direct;
      for (final item in inventory) {
        if (item.itemId == cleanId) return item;
      }
      for (final item in inventory) {
        if (item.sourceItemId.trim() == cleanId) return item;
      }
    }
    final cleanName = namaBahan.trim().toLowerCase();
    if (cleanName.isNotEmpty) {
      for (final item in inventory) {
        if (item.namaBahan.trim().toLowerCase() == cleanName) return item;
      }
    }
    return null;
  }

  bool belongsToBranch(
    String targetBranchId, {
    String defaultBranchId = 'cabang_utama',
  }) {
    final target = targetBranchId.trim();
    if (target.isEmpty) return true;
    final current = branchId.trim();
    if (current.isEmpty) return target == defaultBranchId;
    return current == target;
  }

  static double calculateUnitCost({
    required double brandPrice,
    required double brandQuantity,
  }) {
    if (brandPrice <= 0 || brandQuantity <= 0) return 0;
    return brandPrice / brandQuantity;
  }

  bool get isLowStock => stokSaatIni <= batasMinimum;

  double get nilaiTotalStok => stokSaatIni * hargaPerSatuan;

  factory InventoryItem.fromMap(Map<String, dynamic> map, {String? id}) {
    final rawStock = ((map['stok_saat_ini'] as num?) ?? 0).toDouble();
    final rawMin = ((map['batas_minimum'] as num?) ?? 0).toDouble();
    final rawBrandPrice =
        ((map['harga_beli_per_brand'] as num?) ?? 0).toDouble();
    final rawBrandQty = ((map['isi_per_brand'] as num?) ?? 0).toDouble();
    final rawCost = ((map['harga_per_satuan'] as num?) ?? 0).toDouble();
    final sanitizedBrandPrice = rawBrandPrice < 0 ? 0.0 : rawBrandPrice;
    final sanitizedBrandQty = rawBrandQty < 0 ? 0.0 : rawBrandQty;
    final sanitizedCost = rawCost > 0
        ? rawCost
        : calculateUnitCost(
            brandPrice: sanitizedBrandPrice,
            brandQuantity: sanitizedBrandQty,
          );
    final namaBahan = (map['nama_bahan'] as String?) ?? '';
    final rawKategori = ((map['kategori'] as String?) ?? '').trim();
    final kategori = rawKategori.isNotEmpty
        ? InventoryCategory.fromValue(rawKategori)
        : InventoryCategory.inferFromName(namaBahan);
    return InventoryItem(
      itemId: (map['item_id'] as String?) ?? id ?? '',
      namaBahan: namaBahan,
      namaBrand: ((map['nama_brand'] as String?) ?? '').trim(),
      kategori: kategori,
      stokSaatIni: rawStock < 0 ? 0 : rawStock,
      satuan: (map['satuan'] as String?) ?? 'pcs',
      batasMinimum: rawMin < 0 ? 0 : rawMin,
      hargaBeliPerBrand: sanitizedBrandPrice,
      isiPerBrand: sanitizedBrandQty,
      hargaPerSatuan: sanitizedCost < 0 ? 0 : sanitizedCost,
      branchId: ((map['branch_id'] as String?) ?? '').trim(),
      sourceItemId: ((map['source_item_id'] as String?) ?? '').trim(),
      updatedAt: parseFirestoreDate(map['updated_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'item_id': itemId,
      'nama_bahan': namaBahan,
      'nama_brand': namaBrand.trim(),
      'kategori': kategori.value,
      'stok_saat_ini': stokSaatIni < 0 ? 0.0 : stokSaatIni,
      'satuan': satuan,
      'batas_minimum': batasMinimum < 0 ? 0.0 : batasMinimum,
      'harga_beli_per_brand': hargaBeliPerBrand < 0 ? 0.0 : hargaBeliPerBrand,
      'isi_per_brand': isiPerBrand < 0 ? 0.0 : isiPerBrand,
      'harga_per_satuan': hargaPerSatuan < 0 ? 0.0 : hargaPerSatuan,
      if (branchId.trim().isNotEmpty) 'branch_id': branchId.trim(),
      if (sourceItemId.trim().isNotEmpty)
        'source_item_id': sourceItemId.trim(),
      'updated_at': Timestamp.fromDate(updatedAt),
    };
  }

  InventoryItem copyWith({
    String? namaBahan,
    String? namaBrand,
    InventoryCategory? kategori,
    double? stokSaatIni,
    String? satuan,
    double? batasMinimum,
    double? hargaBeliPerBrand,
    double? isiPerBrand,
    double? hargaPerSatuan,
    String? branchId,
    String? sourceItemId,
    DateTime? updatedAt,
  }) {
    return InventoryItem(
      itemId: itemId,
      namaBahan: namaBahan ?? this.namaBahan,
      namaBrand: namaBrand ?? this.namaBrand,
      kategori: kategori ?? this.kategori,
      stokSaatIni: stokSaatIni ?? this.stokSaatIni,
      satuan: satuan ?? this.satuan,
      batasMinimum: batasMinimum ?? this.batasMinimum,
      hargaBeliPerBrand: hargaBeliPerBrand ?? this.hargaBeliPerBrand,
      isiPerBrand: isiPerBrand ?? this.isiPerBrand,
      hargaPerSatuan: hargaPerSatuan ?? this.hargaPerSatuan,
      branchId: branchId ?? this.branchId,
      sourceItemId: sourceItemId ?? this.sourceItemId,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class StockMutationLog {
  const StockMutationLog({
    required this.logId,
    required this.inventoryItemId,
    required this.namaBahan,
    required this.satuan,
    required this.delta,
    required this.stokSebelum,
    required this.stokSesudah,
    required this.tipe,
    this.catatan = '',
    this.branchId = '',
    required this.createdAt,
  });

  final String logId;
  final String inventoryItemId;
  final String namaBahan;
  final String satuan;
  final double delta;
  final double stokSebelum;
  final double stokSesudah;
  final String tipe; // restock, penjualan, koreksi, waste, void_restore
  final String catatan;
  final String branchId;
  final DateTime createdAt;

  bool belongsToBranch(
    String targetBranchId, {
    String defaultBranchId = 'cabang_utama',
  }) {
    final target = targetBranchId.trim();
    if (target.isEmpty) return true;
    final current = branchId.trim();
    if (current.isEmpty) return target == defaultBranchId;
    return current == target;
  }

  String get tipeLabel => switch (tipe) {
        'restock' => 'Restock Masuk',
        'penjualan' => 'Penjualan POS/App',
        'void_restore' => 'Pengembalian Void',
        'waste' => 'Waste / Rusak',
        _ => 'Koreksi Opname',
      };

  factory StockMutationLog.fromMap(Map<String, dynamic> map, {String? id}) {
    return StockMutationLog(
      logId: (map['log_id'] as String?) ?? id ?? '',
      inventoryItemId: (map['inventory_item_id'] as String?) ?? '',
      namaBahan: (map['nama_bahan'] as String?) ?? '',
      satuan: (map['satuan'] as String?) ?? 'pcs',
      delta: ((map['delta'] as num?) ?? 0).toDouble(),
      stokSebelum: ((map['stok_sebelum'] as num?) ?? 0).toDouble(),
      stokSesudah: ((map['stok_sesudah'] as num?) ?? 0).toDouble(),
      tipe: (map['tipe'] as String?) ?? 'koreksi',
      catatan: (map['catatan'] as String?) ?? '',
      branchId: ((map['branch_id'] as String?) ?? '').trim(),
      createdAt: parseFirestoreDate(map['created_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'log_id': logId,
      'inventory_item_id': inventoryItemId,
      'nama_bahan': namaBahan,
      'satuan': satuan,
      'delta': delta,
      'stok_sebelum': stokSebelum,
      'stok_sesudah': stokSesudah,
      'tipe': tipe,
      'catatan': catatan,
      if (branchId.trim().isNotEmpty) 'branch_id': branchId.trim(),
      'created_at': Timestamp.fromDate(createdAt),
    };
  }
}
