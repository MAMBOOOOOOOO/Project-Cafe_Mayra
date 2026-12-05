import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/inventory_item.dart';
import '../models/menu_item.dart';
import '../utils/relation_guards.dart';

class InventoryRepository {
  InventoryRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _ref =>
      _firestore.collection('inventory');

  CollectionReference<Map<String, dynamic>> get _logsRef =>
      _firestore.collection('stock_logs');

  Stream<List<InventoryItem>> watchInventory() {
    return _ref.orderBy('nama_bahan').snapshots().map(
          (snap) => snap.docs
              .map((d) => InventoryItem.fromMap(d.data(), id: d.id))
              .toList(),
        );
  }

  Stream<List<StockMutationLog>> watchStockLogs({int limit = 80}) {
    return _logsRef
        .orderBy('created_at', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => StockMutationLog.fromMap(d.data(), id: d.id))
              .toList(),
        );
  }

  Future<void> upsertItem(InventoryItem item) async {
    final docRef = item.itemId.isEmpty ? _ref.doc() : _ref.doc(item.itemId);
    final sanitizedBrandPrice =
        item.hargaBeliPerBrand < 0 ? 0.0 : item.hargaBeliPerBrand;
    final sanitizedBrandQty = item.isiPerBrand < 0 ? 0.0 : item.isiPerBrand;
    final sanitizedCost = item.hargaPerSatuan > 0
        ? item.hargaPerSatuan
        : InventoryItem.calculateUnitCost(
            brandPrice: sanitizedBrandPrice,
            brandQuantity: sanitizedBrandQty,
          );
    final toSave = InventoryItem(
      itemId: docRef.id,
      namaBahan: item.namaBahan,
      namaBrand: item.namaBrand.trim(),
      kategori: item.kategori,
      stokSaatIni: item.stokSaatIni < 0 ? 0.0 : item.stokSaatIni,
      satuan: item.satuan,
      batasMinimum: item.batasMinimum < 0 ? 0.0 : item.batasMinimum,
      hargaBeliPerBrand: sanitizedBrandPrice,
      isiPerBrand: sanitizedBrandQty,
      hargaPerSatuan: sanitizedCost < 0 ? 0.0 : sanitizedCost,
      branchId: item.branchId.trim(),
      updatedAt: DateTime.now(),
    );
    await docRef.set(toSave.toMap());
  }

  Future<void> adjustStock(
    String itemId,
    double delta, {
    String? tipe,
    String catatan = '',
  }) async {
    if (delta == 0) return;
    await _firestore.runTransaction((tx) async {
      final docRef = _ref.doc(itemId);
      final snap = await tx.get(docRef);
      if (!snap.exists || snap.data() == null) return;
      final data = snap.data()!;
      final current = ((data['stok_saat_ini'] as num?) ?? 0).toDouble();
      final next = (current + delta).clamp(0, double.infinity).toDouble();
      final now = DateTime.now();
      tx.update(docRef, {
        'stok_saat_ini': next,
        'updated_at': Timestamp.fromDate(now),
      });

      final logDoc = _logsRef.doc();
      final resolvedTipe = tipe ?? (delta > 0 ? 'restock' : 'koreksi');
      final log = StockMutationLog(
        logId: logDoc.id,
        inventoryItemId: itemId,
        namaBahan: (data['nama_bahan'] as String?) ?? '',
        satuan: (data['satuan'] as String?) ?? 'pcs',
        delta: next - current,
        stokSebelum: current,
        stokSesudah: next,
        tipe: resolvedTipe,
        catatan: catatan.trim(),
        branchId: ((data['branch_id'] as String?) ?? '').trim(),
        createdAt: now,
      );
      tx.set(logDoc, log.toMap());
    });
  }

  Future<void> deleteItem(String itemId) async {
    final menuSnap = await _firestore.collection('menus').get();
    final menus = menuSnap.docs
        .map((d) => MenuItemModel.fromMap(d.data(), id: d.id))
        .toList();
    final check = RelationGuards.checkInventoryDelete(
      itemId: itemId,
      menus: menus,
    );
    if (check.hasRelations) {
      throw StateError(check.message);
    }
    await _ref.doc(itemId).delete();
  }

  Future<void> seedDefaultInventoryIfEmpty() async {
    final existing = await _ref.limit(1).get();
    if (existing.docs.isNotEmpty) return;

    final now = DateTime.now();
    final defaults = [
      InventoryItem(
        itemId: 'inv_biji_kopi',
        namaBahan: 'Biji Kopi Espresso',
        stokSaatIni: 2500,
        satuan: 'gram',
        batasMinimum: 500,
        hargaPerSatuan: 260,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_susu_uht',
        namaBahan: 'Susu Segar UHT',
        stokSaatIni: 12000,
        satuan: 'ml',
        batasMinimum: 2500,
        hargaPerSatuan: 22,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_gula_aren',
        namaBahan: 'Sirup Gula Aren & Butterscotch',
        stokSaatIni: 2000,
        satuan: 'ml',
        batasMinimum: 400,
        hargaPerSatuan: 38,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_matcha',
        namaBahan: 'Bubuk Matcha',
        stokSaatIni: 600,
        satuan: 'gram',
        batasMinimum: 150,
        hargaPerSatuan: 480,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_croissant',
        namaBahan: 'Croissant Frozen Bake',
        stokSaatIni: 24,
        satuan: 'pcs',
        batasMinimum: 6,
        hargaPerSatuan: 9500,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_cup_plastik',
        namaBahan: 'Cup Plastik 16oz + Lid',
        kategori: InventoryCategory.kemasan,
        stokSaatIni: 150,
        satuan: 'pcs',
        batasMinimum: 30,
        hargaPerSatuan: 1200,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_cokelat',
        namaBahan: 'Bubuk Cokelat Belgia',
        stokSaatIni: 1000,
        satuan: 'gram',
        batasMinimum: 200,
        hargaPerSatuan: 210,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_teh_lemon',
        namaBahan: 'Teh Hitam & Sirup Lemon',
        stokSaatIni: 3000,
        satuan: 'ml',
        batasMinimum: 500,
        hargaPerSatuan: 18,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_sirup_buah',
        namaBahan: 'Sirup Lime & Mint Segar',
        stokSaatIni: 1800,
        satuan: 'ml',
        batasMinimum: 350,
        hargaPerSatuan: 32,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_brownies',
        namaBahan: 'Fudgy Choco Brownies',
        stokSaatIni: 20,
        satuan: 'pcs',
        batasMinimum: 5,
        hargaPerSatuan: 8500,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_chicken_katsu',
        namaBahan: 'Paket Nasi & Chicken Katsu',
        stokSaatIni: 25,
        satuan: 'porsi',
        batasMinimum: 5,
        hargaPerSatuan: 15500,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_pasta_carbonara',
        namaBahan: 'Paket Pasta & Beef Carbonara',
        stokSaatIni: 20,
        satuan: 'porsi',
        batasMinimum: 5,
        hargaPerSatuan: 16500,
        updatedAt: now,
      ),
    ];

    final batch = _firestore.batch();
    for (final item in defaults) {
      batch.set(_ref.doc(item.itemId), item.toMap());
    }
    await batch.commit();
  }
}
