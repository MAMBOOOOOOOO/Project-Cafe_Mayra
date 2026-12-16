import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/cafe_settings.dart';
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
      sourceItemId: item.sourceItemId.trim(),
      updatedAt: DateTime.now(),
    );
    await docRef.set(toSave.toMap());
  }

  /// Pure planner that computes missing branch inventory copies (with
  /// `stokSaatIni = 0`) for all ingredients, packaging, and add-ons referenced
  /// by global menus (`menu.branchId.isEmpty`).
  ///
  /// Existing items in a branch (matched by `itemId`, `sourceItemId`, or
  /// same normalized `namaBahan` + `kategori`) are never overwritten.
  static List<InventoryItem> buildMissingGlobalBranchCopies({
    required List<MenuItemModel> menus,
    required List<InventoryItem> inventory,
    required CafeSettings settings,
    String? targetBranchId,
    DateTime? now,
  }) {
    final branches = settings.resolveBranches();
    if (branches.isEmpty || inventory.isEmpty) return const [];

    final globalMenus = menus.where((m) => m.isGlobal).toList();
    if (globalMenus.isEmpty) return const [];

    final referencedIds = <String>{};
    for (final menu in globalMenus) {
      referencedIds.addAll(menu.referencedInventoryIds);
      for (final group in settings.resolveAddonGroupsForMenu(menu)) {
        for (final opt in group.options) {
          if (opt.hasInventoryLink) {
            referencedIds.add(opt.inventoryItemId.trim());
          }
        }
      }
      for (final addon in settings.resolveAddonsForMenu(menu)) {
        if (addon.hasInventoryLink) {
          referencedIds.add(addon.inventoryItemId.trim());
        }
      }
    }
    if (referencedIds.isEmpty) return const [];

    // Resolve one canonical template InventoryItem per referenced ID.
    final templatesByCanonical = <String, InventoryItem>{};
    for (final refId in referencedIds) {
      InventoryItem? template;
      for (final item in inventory) {
        if (item.itemId == refId) {
          template = item;
          break;
        }
      }
      template ??= inventory.cast<InventoryItem?>().firstWhere(
            (item) => item?.sourceItemId.trim() == refId,
            orElse: () => null,
          );
      if (template == null) continue;
      final canonical = template.canonicalId;
      if (canonical.isEmpty) continue;
      templatesByCanonical.putIfAbsent(canonical, () => template!);
    }
    if (templatesByCanonical.isEmpty) return const [];

    final cleanTarget = targetBranchId?.trim() ?? '';
    final targetBranchIds = cleanTarget.isNotEmpty
        ? [cleanTarget]
        : branches.map((b) => b.branchId).toList();
    final primaryBranchId = settings.primaryBranchId;
    final stamp = now ?? DateTime.now();
    final toCreate = <InventoryItem>[];

    for (final branchId in targetBranchIds) {
      if (branchId.trim().isEmpty) continue;
      final branchItems = inventory
          .where(
            (i) => i.belongsToBranch(
              branchId,
              defaultBranchId: primaryBranchId,
            ),
          )
          .toList();

      for (final entry in templatesByCanonical.entries) {
        final canonicalId = entry.key;
        final template = entry.value;
        final tplNameLower = template.namaBahan.trim().toLowerCase();

        final alreadyExists = branchItems.any(
          (i) =>
              i.itemId == canonicalId ||
              i.sourceItemId.trim() == canonicalId ||
              (i.namaBahan.trim().toLowerCase() == tplNameLower &&
                  i.kategori == template.kategori),
        );
        if (alreadyExists) continue;

        final copyId = InventoryItem.branchCopyId(canonicalId, branchId);
        if (inventory.any((i) => i.itemId == copyId)) continue;

        final copy = InventoryItem(
          itemId: copyId,
          namaBahan: template.namaBahan,
          namaBrand: template.namaBrand,
          kategori: template.kategori,
          stokSaatIni: 0,
          satuan: template.satuan,
          batasMinimum: template.batasMinimum,
          hargaBeliPerBrand: template.hargaBeliPerBrand,
          isiPerBrand: template.isiPerBrand,
          hargaPerSatuan: template.hargaPerSatuan,
          branchId: branchId,
          sourceItemId: canonicalId,
          updatedAt: stamp,
        );
        toCreate.add(copy);
        branchItems.add(copy);
      }
    }

    return toCreate;
  }

  /// Persists all missing branch inventory copies (initial qty = 0) for global
  /// menus across configured branches (or only [targetBranchId] when specified).
  Future<List<InventoryItem>> syncGlobalMenuIngredientsToBranches({
    required List<MenuItemModel> menus,
    required List<InventoryItem> inventory,
    required CafeSettings settings,
    String? targetBranchId,
  }) async {
    final missing = buildMissingGlobalBranchCopies(
      menus: menus,
      inventory: inventory,
      settings: settings,
      targetBranchId: targetBranchId,
    );
    if (missing.isEmpty) return const [];

    // Write in chunks of 400 to stay safely below Firestore's 500-op batch limit.
    const chunkSize = 400;
    for (int i = 0; i < missing.length; i += chunkSize) {
      final chunk = missing.sublist(
        i,
        i + chunkSize > missing.length ? missing.length : i + chunkSize,
      );
      final batch = _firestore.batch();
      for (final item in chunk) {
        batch.set(_ref.doc(item.itemId), item.toMap());
      }
      await batch.commit();
    }
    return missing;
  }

  /// Pure planner that clones ALL primary-branch inventory items (bahan baku &
  /// kemasan) with `stokSaatIni = 0` plus any primary-branch-exclusive menus
  /// into [targetBranchId]. Global menus (`branchId.isEmpty`) are already
  /// visible in every branch so they are not duplicated.
  static ({
    List<InventoryItem> inventoryCopies,
    List<MenuItemModel> menuCopies,
  }) buildPrimaryBranchClonePlan({
    required String targetBranchId,
    required List<InventoryItem> inventory,
    required List<MenuItemModel> menus,
    required CafeSettings settings,
    DateTime? now,
  }) {
    final cleanTarget = targetBranchId.trim();
    final primaryBranchId = settings.primaryBranchId;
    if (cleanTarget.isEmpty || cleanTarget == primaryBranchId) {
      return (inventoryCopies: const [], menuCopies: const []);
    }

    final stamp = now ?? DateTime.now();
    final primaryInventory = inventory
        .where(
          (i) => i.belongsToBranch(
            primaryBranchId,
            defaultBranchId: primaryBranchId,
          ),
        )
        .toList();
    final targetInventory = inventory
        .where(
          (i) => i.belongsToBranch(
            cleanTarget,
            defaultBranchId: primaryBranchId,
          ),
        )
        .toList();

    final invCopies = <InventoryItem>[];
    final invIdRemap = <String, String>{};

    for (final src in primaryInventory) {
      final canonical = src.canonicalId;
      final srcNameLower = src.namaBahan.trim().toLowerCase();
      InventoryItem? existingMatch;
      for (final t in targetInventory) {
        if (t.itemId == canonical ||
            t.sourceItemId.trim() == canonical ||
            (t.namaBahan.trim().toLowerCase() == srcNameLower &&
                t.kategori == src.kategori)) {
          existingMatch = t;
          break;
        }
      }
      if (existingMatch != null) {
        invIdRemap[src.itemId] = existingMatch.itemId;
        invIdRemap[canonical] = existingMatch.itemId;
        continue;
      }

      final copyId = InventoryItem.branchCopyId(canonical, cleanTarget);
      final copy = InventoryItem(
        itemId: copyId,
        namaBahan: src.namaBahan,
        namaBrand: src.namaBrand,
        kategori: src.kategori,
        stokSaatIni: 0,
        satuan: src.satuan,
        batasMinimum: src.batasMinimum,
        hargaBeliPerBrand: src.hargaBeliPerBrand,
        isiPerBrand: src.isiPerBrand,
        hargaPerSatuan: src.hargaPerSatuan,
        branchId: cleanTarget,
        sourceItemId: canonical,
        updatedAt: stamp,
      );
      invCopies.add(copy);
      targetInventory.add(copy);
      invIdRemap[src.itemId] = copy.itemId;
      invIdRemap[canonical] = copy.itemId;
    }

    String remapInv(String rawId) {
      final clean = rawId.trim();
      if (clean.isEmpty) return '';
      return invIdRemap[clean] ?? clean;
    }

    final existingTargetMenuNames = menus
        .where((m) => m.branchId.trim() == cleanTarget)
        .map((m) => m.nama.trim().toLowerCase())
        .toSet();

    final menuCopies = <MenuItemModel>[];
    for (final m in menus) {
      if (m.branchId.trim() != primaryBranchId) continue;
      if (existingTargetMenuNames.contains(m.nama.trim().toLowerCase())) {
        continue;
      }
      final copyMenuId = '${m.menuId}__branch_$cleanTarget';
      menuCopies.add(
        m.copyWith(
          menuId: copyMenuId,
          branchId: cleanTarget,
          resep: m.resep
              .map(
                (r) => RecipeIngredient(
                  inventoryItemId: remapInv(r.inventoryItemId),
                  namaBahan: r.namaBahan,
                  jumlahPakai: r.jumlahPakai,
                ),
              )
              .toList(),
          variants: m.variants
              ?.map(
                (v) => v.copyWith(
                  packagingInventoryItemId:
                      remapInv(v.packagingInventoryItemId),
                  dineInPackagingInventoryItemId:
                      remapInv(v.dineInPackagingInventoryItemId),
                  takeawayPackagingInventoryItemId:
                      remapInv(v.takeawayPackagingInventoryItemId),
                  extraResep: v.extraResep
                      .map(
                        (r) => RecipeIngredient(
                          inventoryItemId: remapInv(r.inventoryItemId),
                          namaBahan: r.namaBahan,
                          jumlahPakai: r.jumlahPakai,
                        ),
                      )
                      .toList(),
                ),
              )
              .toList(),
          takeawayPackagingInventoryItemId:
              remapInv(m.takeawayPackagingInventoryItemId),
          customAddons: m.customAddons
              ?.map(
                (a) => a.hasInventoryLink
                    ? a.copyWith(inventoryItemId: remapInv(a.inventoryItemId))
                    : a,
              )
              .toList(),
          updatedAt: stamp,
        ),
      );
      existingTargetMenuNames.add(m.nama.trim().toLowerCase());
    }

    return (inventoryCopies: invCopies, menuCopies: menuCopies);
  }

  /// Persists cloned primary-branch inventory (qty = 0) and branch-exclusive
  /// menus into [targetBranchId].
  Future<({int inventoryCount, int menuCount})>
      clonePrimaryBranchCatalogAndStock({
    required String targetBranchId,
    required List<InventoryItem> inventory,
    required List<MenuItemModel> menus,
    required CafeSettings settings,
  }) async {
    final plan = buildPrimaryBranchClonePlan(
      targetBranchId: targetBranchId,
      inventory: inventory,
      menus: menus,
      settings: settings,
    );
    if (plan.inventoryCopies.isEmpty && plan.menuCopies.isEmpty) {
      return (inventoryCount: 0, menuCount: 0);
    }

    final menusRef = _firestore.collection('menus');
    final ops = <(DocumentReference<Map<String, dynamic>>, Map<String, dynamic>)>[
      for (final item in plan.inventoryCopies) (_ref.doc(item.itemId), item.toMap()),
      for (final menu in plan.menuCopies) (menusRef.doc(menu.menuId), menu.toMap()),
    ];

    const chunkSize = 400;
    for (int i = 0; i < ops.length; i += chunkSize) {
      final chunk = ops.sublist(
        i,
        i + chunkSize > ops.length ? ops.length : i + chunkSize,
      );
      final batch = _firestore.batch();
      for (final op in chunk) {
        batch.set(op.$1, op.$2);
      }
      await batch.commit();
    }
    return (
      inventoryCount: plan.inventoryCopies.length,
      menuCount: plan.menuCopies.length,
    );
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
    final itemSnap = await _ref.doc(itemId).get();
    final itemData = itemSnap.data();
    final sourceItemId = ((itemData?['source_item_id'] as String?) ?? '').trim();
    final itemBranchId = ((itemData?['branch_id'] as String?) ?? '').trim();
    final menuSnap = await _firestore.collection('menus').get();
    final menus = menuSnap.docs
        .map((d) => MenuItemModel.fromMap(d.data(), id: d.id))
        .toList();
    final check = RelationGuards.checkInventoryDelete(
      itemId: itemId,
      sourceItemId: sourceItemId,
      branchId: itemBranchId,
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
