import 'package:cloud_firestore/cloud_firestore.dart';
import 'app_user.dart';

class InventoryItem {
  const InventoryItem({
    required this.itemId,
    required this.namaBahan,
    required this.stokSaatIni,
    required this.satuan,
    required this.batasMinimum,
    this.hargaPerSatuan = 0,
    required this.updatedAt,
  });

  final String itemId;
  final String namaBahan;
  final double stokSaatIni;
  final String satuan;
  final double batasMinimum;
  final double hargaPerSatuan;
  final DateTime updatedAt;

  bool get isLowStock => stokSaatIni <= batasMinimum;

  double get nilaiTotalStok => stokSaatIni * hargaPerSatuan;

  factory InventoryItem.fromMap(Map<String, dynamic> map, {String? id}) {
    return InventoryItem(
      itemId: (map['item_id'] as String?) ?? id ?? '',
      namaBahan: (map['nama_bahan'] as String?) ?? '',
      stokSaatIni: ((map['stok_saat_ini'] as num?) ?? 0).toDouble(),
      satuan: (map['satuan'] as String?) ?? 'pcs',
      batasMinimum: ((map['batas_minimum'] as num?) ?? 0).toDouble(),
      hargaPerSatuan: ((map['harga_per_satuan'] as num?) ?? 0).toDouble(),
      updatedAt: parseFirestoreDate(map['updated_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'item_id': itemId,
      'nama_bahan': namaBahan,
      'stok_saat_ini': stokSaatIni,
      'satuan': satuan,
      'batas_minimum': batasMinimum,
      'harga_per_satuan': hargaPerSatuan,
      'updated_at': Timestamp.fromDate(updatedAt),
    };
  }

  InventoryItem copyWith({
    String? namaBahan,
    double? stokSaatIni,
    String? satuan,
    double? batasMinimum,
    double? hargaPerSatuan,
    DateTime? updatedAt,
  }) {
    return InventoryItem(
      itemId: itemId,
      namaBahan: namaBahan ?? this.namaBahan,
      stokSaatIni: stokSaatIni ?? this.stokSaatIni,
      satuan: satuan ?? this.satuan,
      batasMinimum: batasMinimum ?? this.batasMinimum,
      hargaPerSatuan: hargaPerSatuan ?? this.hargaPerSatuan,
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
  final DateTime createdAt;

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
      'created_at': Timestamp.fromDate(createdAt),
    };
  }
}
