import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/formatters.dart';
import 'app_user.dart';
import 'enums.dart';
import 'inventory_item.dart';

class RecipeIngredient {
  const RecipeIngredient({
    required this.inventoryItemId,
    required this.namaBahan,
    required this.jumlahPakai,
  });

  final String inventoryItemId;
  final String namaBahan;
  final double jumlahPakai;

  factory RecipeIngredient.fromMap(Map<String, dynamic> map) {
    return RecipeIngredient(
      inventoryItemId: (map['inventory_item_id'] as String?) ?? '',
      namaBahan: (map['nama_bahan'] as String?) ?? '',
      jumlahPakai: ((map['jumlah_pakai'] as num?) ?? 0).toDouble(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'inventory_item_id': inventoryItemId,
      'nama_bahan': namaBahan,
      'jumlah_pakai': jumlahPakai,
    };
  }
}

class MenuAddonOption {
  const MenuAddonOption({
    required this.nama,
    required this.harga,
    this.inventoryItemId = '',
    this.namaBahan = '',
    this.jumlahPakai = 0,
  });

  final String nama;
  final double harga;
  final String inventoryItemId;
  final String namaBahan;
  final double jumlahPakai;

  bool get hasInventoryLink =>
      inventoryItemId.trim().isNotEmpty && jumlahPakai > 0;

  bool isAvailableWithInventory(
    List<InventoryItem> inventory, {
    Map<String, InventoryItem>? inventoryById,
  }) {
    if (!hasInventoryLink) return true;
    final inv = inventoryById != null
        ? inventoryById[inventoryItemId]
        : inventory.cast<InventoryItem?>().firstWhere(
              (i) => i?.itemId == inventoryItemId,
              orElse: () => null,
            );
    return inv != null && inv.stokSaatIni >= jumlahPakai;
  }

  MenuAddonOption copyWith({
    String? nama,
    double? harga,
    String? inventoryItemId,
    String? namaBahan,
    double? jumlahPakai,
  }) {
    return MenuAddonOption(
      nama: nama ?? this.nama,
      harga: harga ?? this.harga,
      inventoryItemId: inventoryItemId ?? this.inventoryItemId,
      namaBahan: namaBahan ?? this.namaBahan,
      jumlahPakai: jumlahPakai ?? this.jumlahPakai,
    );
  }

  static const List<MenuAddonOption> defaultDrinkAddons = [
    MenuAddonOption(nama: 'Extra Espresso Shot', harga: 5000),
    MenuAddonOption(nama: 'Oat Milk', harga: 7000),
    MenuAddonOption(nama: 'Cheese Foam', harga: 4000),
    MenuAddonOption(nama: 'Caramel Drizzle', harga: 4000),
  ];

  static const List<MenuAddonOption> defaultFoodAddons = [
    MenuAddonOption(nama: 'Telur Mata Sapi', harga: 5000),
    MenuAddonOption(nama: 'Extra Keju / Saus', harga: 4000),
  ];

  factory MenuAddonOption.fromMap(Map<String, dynamic> map) {
    return MenuAddonOption(
      nama: ((map['nama'] as String?) ?? '').trim(),
      harga: ((map['harga'] as num?) ?? 0).toDouble(),
      inventoryItemId: ((map['inventory_item_id'] as String?) ?? '').trim(),
      namaBahan: ((map['nama_bahan'] as String?) ?? '').trim(),
      jumlahPakai: ((map['jumlah_pakai'] as num?) ?? 0).toDouble(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'nama': nama,
      'harga': harga,
      if (inventoryItemId.trim().isNotEmpty)
        'inventory_item_id': inventoryItemId.trim(),
      if (namaBahan.trim().isNotEmpty) 'nama_bahan': namaBahan.trim(),
      if (jumlahPakai > 0) 'jumlah_pakai': jumlahPakai,
    };
  }
}

class MenuVariantOption {
  const MenuVariantOption({
    required this.nama,
    required this.harga,
    this.packagingInventoryItemId = '',
    this.packagingNamaBahan = '',
    this.packagingQty = 1,
    this.dineInPackagingInventoryItemId = '',
    this.dineInPackagingNamaBahan = '',
    this.dineInPackagingQty = 1,
    this.takeawayPackagingInventoryItemId = '',
    this.takeawayPackagingNamaBahan = '',
    this.takeawayPackagingQty = 1,
  });

  final String nama;
  final double harga;
  final String packagingInventoryItemId;
  final String packagingNamaBahan;
  final double packagingQty;
  final String dineInPackagingInventoryItemId;
  final String dineInPackagingNamaBahan;
  final double dineInPackagingQty;
  final String takeawayPackagingInventoryItemId;
  final String takeawayPackagingNamaBahan;
  final double takeawayPackagingQty;

  bool get _hasExplicitServicePackaging =>
      dineInPackagingInventoryItemId.trim().isNotEmpty ||
      takeawayPackagingInventoryItemId.trim().isNotEmpty;

  String get effectiveDineInPackagingId {
    final explicit = dineInPackagingInventoryItemId.trim();
    if (explicit.isNotEmpty) return explicit;
    if (!_hasExplicitServicePackaging) {
      return packagingInventoryItemId.trim();
    }
    return '';
  }

  String get effectiveDineInPackagingName {
    final explicit = dineInPackagingInventoryItemId.trim();
    if (explicit.isNotEmpty) return dineInPackagingNamaBahan.trim();
    if (!_hasExplicitServicePackaging &&
        packagingInventoryItemId.trim().isNotEmpty) {
      return packagingNamaBahan.trim();
    }
    return '';
  }

  double get effectiveDineInPackagingQty {
    if (dineInPackagingInventoryItemId.trim().isNotEmpty) {
      return dineInPackagingQty > 0 ? dineInPackagingQty : 1;
    }
    if (!_hasExplicitServicePackaging &&
        packagingInventoryItemId.trim().isNotEmpty) {
      return packagingQty > 0 ? packagingQty : 1;
    }
    return 1;
  }

  String get effectiveTakeawayPackagingId {
    final explicit = takeawayPackagingInventoryItemId.trim();
    if (explicit.isNotEmpty) return explicit;
    if (!_hasExplicitServicePackaging) {
      return packagingInventoryItemId.trim();
    }
    return '';
  }

  String get effectiveTakeawayPackagingName {
    final explicit = takeawayPackagingInventoryItemId.trim();
    if (explicit.isNotEmpty) return takeawayPackagingNamaBahan.trim();
    if (!_hasExplicitServicePackaging &&
        packagingInventoryItemId.trim().isNotEmpty) {
      return packagingNamaBahan.trim();
    }
    return '';
  }

  double get effectiveTakeawayPackagingQty {
    if (takeawayPackagingInventoryItemId.trim().isNotEmpty) {
      return takeawayPackagingQty > 0 ? takeawayPackagingQty : 1;
    }
    if (!_hasExplicitServicePackaging &&
        packagingInventoryItemId.trim().isNotEmpty) {
      return packagingQty > 0 ? packagingQty : 1;
    }
    return 1;
  }

  List<String> get referencedInventoryIds {
    final ids = <String>{
      if (packagingInventoryItemId.trim().isNotEmpty)
        packagingInventoryItemId.trim(),
      if (dineInPackagingInventoryItemId.trim().isNotEmpty)
        dineInPackagingInventoryItemId.trim(),
      if (takeawayPackagingInventoryItemId.trim().isNotEmpty)
        takeawayPackagingInventoryItemId.trim(),
    };
    return ids.toList();
  }

  ({String inventoryItemId, String namaBahan, double qty})? packagingForService(
    ServiceType serviceType,
  ) {
    if (serviceType == ServiceType.dineIn) {
      final id = effectiveDineInPackagingId;
      if (id.isEmpty) return null;
      return (
        inventoryItemId: id,
        namaBahan: effectiveDineInPackagingName,
        qty: effectiveDineInPackagingQty,
      );
    }
    final id = effectiveTakeawayPackagingId;
    if (id.isEmpty) return null;
    return (
      inventoryItemId: id,
      namaBahan: effectiveTakeawayPackagingName,
      qty: effectiveTakeawayPackagingQty,
    );
  }

  bool get hasPackaging =>
      effectiveDineInPackagingId.isNotEmpty ||
      effectiveTakeawayPackagingId.isNotEmpty;

  bool hasPackagingForService(ServiceType? serviceType) {
    if (serviceType == null) return hasPackaging;
    return packagingForService(serviceType) != null;
  }

  int? maxServingsFromInventory(
    List<InventoryItem> inventory, {
    Map<String, InventoryItem>? inventoryById,
    ServiceType? serviceType,
  }) {
    final specs = <({String id, double qty})>[];
    if (serviceType != null) {
      final p = packagingForService(serviceType);
      if (p != null) specs.add((id: p.inventoryItemId, qty: p.qty));
    } else {
      final dine = packagingForService(ServiceType.dineIn);
      if (dine != null) specs.add((id: dine.inventoryItemId, qty: dine.qty));
      final take = packagingForService(ServiceType.takeaway);
      if (take != null && take.inventoryItemId != dine?.inventoryItemId) {
        specs.add((id: take.inventoryItemId, qty: take.qty));
      }
    }
    if (specs.isEmpty) return null;

    int? minPossible;
    for (final spec in specs) {
      final inv = inventoryById != null
          ? inventoryById[spec.id]
          : inventory.cast<InventoryItem?>().firstWhere(
                (i) => i?.itemId == spec.id,
                orElse: () => null,
              );
      if (inv == null) return 0;
      final possible =
          (inv.stokSaatIni / spec.qty).floor().clamp(0, 999999);
      if (minPossible == null || possible < minPossible) {
        minPossible = possible;
      }
    }
    return minPossible;
  }

  bool isAvailableWithInventory(
    List<InventoryItem> inventory, {
    Map<String, InventoryItem>? inventoryById,
    ServiceType? serviceType,
  }) {
    final servings = maxServingsFromInventory(
      inventory,
      inventoryById: inventoryById,
      serviceType: serviceType,
    );
    return servings == null || servings > 0;
  }

  MenuVariantOption copyWith({
    String? nama,
    double? harga,
    String? packagingInventoryItemId,
    String? packagingNamaBahan,
    double? packagingQty,
    String? dineInPackagingInventoryItemId,
    String? dineInPackagingNamaBahan,
    double? dineInPackagingQty,
    String? takeawayPackagingInventoryItemId,
    String? takeawayPackagingNamaBahan,
    double? takeawayPackagingQty,
  }) {
    return MenuVariantOption(
      nama: nama ?? this.nama,
      harga: harga ?? this.harga,
      packagingInventoryItemId:
          packagingInventoryItemId ?? this.packagingInventoryItemId,
      packagingNamaBahan: packagingNamaBahan ?? this.packagingNamaBahan,
      packagingQty: packagingQty ?? this.packagingQty,
      dineInPackagingInventoryItemId:
          dineInPackagingInventoryItemId ?? this.dineInPackagingInventoryItemId,
      dineInPackagingNamaBahan:
          dineInPackagingNamaBahan ?? this.dineInPackagingNamaBahan,
      dineInPackagingQty: dineInPackagingQty ?? this.dineInPackagingQty,
      takeawayPackagingInventoryItemId:
          takeawayPackagingInventoryItemId ??
              this.takeawayPackagingInventoryItemId,
      takeawayPackagingNamaBahan:
          takeawayPackagingNamaBahan ?? this.takeawayPackagingNamaBahan,
      takeawayPackagingQty: takeawayPackagingQty ?? this.takeawayPackagingQty,
    );
  }

  factory MenuVariantOption.fromMap(Map<String, dynamic> map) {
    final qty = ((map['packaging_qty'] as num?) ?? 1).toDouble();
    final dineQty = ((map['dine_in_packaging_qty'] as num?) ?? 1).toDouble();
    final takeQty = ((map['takeaway_packaging_qty'] as num?) ?? 1).toDouble();
    final legacyId =
        ((map['packaging_inventory_item_id'] as String?) ?? '').trim();
    final legacyName = ((map['packaging_nama_bahan'] as String?) ?? '').trim();
    final dineId =
        ((map['dine_in_packaging_inventory_item_id'] as String?) ?? '').trim();
    final dineName =
        ((map['dine_in_packaging_nama_bahan'] as String?) ?? '').trim();
    final takeId =
        ((map['takeaway_packaging_inventory_item_id'] as String?) ?? '').trim();
    final takeName =
        ((map['takeaway_packaging_nama_bahan'] as String?) ?? '').trim();
    return MenuVariantOption(
      nama: ((map['nama'] as String?) ?? '').trim(),
      harga: ((map['harga'] as num?) ?? 0).toDouble(),
      packagingInventoryItemId: legacyId,
      packagingNamaBahan: legacyName,
      packagingQty: qty > 0 ? qty : 1,
      dineInPackagingInventoryItemId: dineId,
      dineInPackagingNamaBahan: dineName,
      dineInPackagingQty: dineQty > 0 ? dineQty : 1,
      takeawayPackagingInventoryItemId: takeId,
      takeawayPackagingNamaBahan: takeName,
      takeawayPackagingQty: takeQty > 0 ? takeQty : 1,
    );
  }

  Map<String, dynamic> toMap() {
    final cleanDineId = dineInPackagingInventoryItemId.trim();
    final cleanTakeId = takeawayPackagingInventoryItemId.trim();
    final cleanLegacyId = packagingInventoryItemId.trim();
    return {
      'nama': nama,
      'harga': harga,
      if (cleanLegacyId.isNotEmpty) ...{
        'packaging_inventory_item_id': cleanLegacyId,
        if (packagingNamaBahan.trim().isNotEmpty)
          'packaging_nama_bahan': packagingNamaBahan.trim(),
        'packaging_qty': packagingQty > 0 ? packagingQty : 1,
      },
      if (cleanDineId.isNotEmpty) ...{
        'dine_in_packaging_inventory_item_id': cleanDineId,
        if (dineInPackagingNamaBahan.trim().isNotEmpty)
          'dine_in_packaging_nama_bahan': dineInPackagingNamaBahan.trim(),
        'dine_in_packaging_qty':
            dineInPackagingQty > 0 ? dineInPackagingQty : 1,
      },
      if (cleanTakeId.isNotEmpty) ...{
        'takeaway_packaging_inventory_item_id': cleanTakeId,
        if (takeawayPackagingNamaBahan.trim().isNotEmpty)
          'takeaway_packaging_nama_bahan': takeawayPackagingNamaBahan.trim(),
        'takeaway_packaging_qty':
            takeawayPackagingQty > 0 ? takeawayPackagingQty : 1,
      },
    };
  }
}

class MenuItemModel {
  const MenuItemModel({
    required this.menuId,
    required this.nama,
    required this.kategori,
    this.kategoriList = const [],
    required this.harga,
    this.diskonTipe = PromoType.persen,
    this.diskonNilai = 0,
    this.labelVisual = '',
    this.hasSizeOption,
    this.largeUpcharge = 5000,
    this.variants,
    this.customAddons,
    required this.deskripsi,
    required this.gambarUrl,
    required this.isAvailable,
    this.resep = const [],
    this.takeawayPackagingInventoryItemId = '',
    this.takeawayPackagingNamaBahan = '',
    this.takeawayPackagingQty = 1,
    this.branchId = '',
    this.updatedAt,
  });

  final String menuId;
  final String nama;
  final String kategori;
  final List<String> kategoriList;
  final double harga;
  final PromoType diskonTipe;
  final double diskonNilai;
  final String labelVisual;
  final bool? hasSizeOption;
  final double largeUpcharge;
  final List<MenuVariantOption>? variants;
  final List<MenuAddonOption>? customAddons;
  final String deskripsi;
  final String gambarUrl;
  final bool isAvailable;
  final List<RecipeIngredient> resep;
  final String takeawayPackagingInventoryItemId;
  final String takeawayPackagingNamaBahan;
  final double takeawayPackagingQty;
  final String branchId;
  final DateTime? updatedAt;

  bool get hasTakeawayPackaging =>
      takeawayPackagingInventoryItemId.trim().isNotEmpty &&
      takeawayPackagingQty > 0;

  bool isAvailableInBranch(String targetBranchId) {
    final scope = branchId.trim();
    final target = targetBranchId.trim();
    return scope.isEmpty || target.isEmpty || scope == target;
  }

  static const List<String> visualLabelPresets = [
    '',
    'Best Seller',
    'Baru',
    'Rekomendasi Barista',
    'Favorit',
  ];

  static List<String> normalizeCategoryList(
    Iterable<String> rawCategories, {
    String fallback = '',
  }) {
    final result = <String>[];
    final seenLower = <String>{};
    void addIfValid(String raw) {
      final clean = raw.trim();
      if (clean.isEmpty) return;
      if (seenLower.add(clean.toLowerCase())) {
        result.add(clean);
      }
    }

    for (final cat in rawCategories) {
      addIfValid(cat);
    }
    if (result.isEmpty && fallback.trim().isNotEmpty) {
      addIfValid(fallback);
    }
    return result;
  }

  /// Effective list of categories for this menu item. Preserves backwards
  /// compatibility with single-string [kategori] records.
  List<String> get resolvedCategories =>
      normalizeCategoryList(kategoriList, fallback: kategori);

  bool hasCategory(String categoryName) {
    final target = categoryName.trim().toLowerCase();
    if (target.isEmpty) return false;
    return resolvedCategories.any((c) => c.trim().toLowerCase() == target);
  }

  String get categoriesLabel {
    final cats = resolvedCategories;
    if (cats.isEmpty) return kategori;
    return cats.join(' • ');
  }

  double get nominalDiskon {
    if (diskonNilai <= 0 || harga <= 0) return 0;
    if (diskonTipe == PromoType.nominal) {
      return diskonNilai.clamp(0, harga).toDouble();
    }
    return (harga * (diskonNilai / 100)).roundToDouble().clamp(0, harga).toDouble();
  }

  double get hargaSetelahDiskon =>
      (harga - nominalDiskon).clamp(0, harga).toDouble();

  bool get hasDiscount => nominalDiskon > 0 && hargaSetelahDiskon < harga;

  int get diskonPersenEfektif {
    if (!hasDiscount || harga <= 0) return 0;
    if (diskonTipe == PromoType.persen) {
      return diskonNilai.round().clamp(1, 100);
    }
    return ((nominalDiskon / harga) * 100).round().clamp(1, 99);
  }

  String get discountBadgeLabel {
    if (!hasDiscount) return '';
    if (diskonTipe == PromoType.persen) {
      return '-${CurrencyFormatter.formatNumber(diskonNilai)}%';
    }
    return '-${CurrencyFormatter.formatIdr(nominalDiskon)}';
  }

  bool supportsCupSize({required bool isDrink}) {
    if (variants != null) return variants!.length > 1;
    return hasSizeOption ?? isDrink;
  }

  List<MenuVariantOption> effectiveVariants({required bool isDrink}) {
    if (variants != null) return variants!;
    if (supportsCupSize(isDrink: isDrink)) {
      return [
        MenuVariantOption(nama: 'Regular', harga: harga),
        MenuVariantOption(nama: 'Large', harga: harga + largeUpcharge),
      ];
    }
    return const [];
  }

  double discountedPriceFor(double basePrice) {
    if (diskonNilai <= 0 || basePrice <= 0) return basePrice;
    if (diskonTipe == PromoType.nominal) {
      return (basePrice - diskonNilai).clamp(0, basePrice).toDouble();
    }
    return (basePrice * (1 - (diskonNilai / 100)))
        .roundToDouble()
        .clamp(0, basePrice)
        .toDouble();
  }

  List<MenuAddonOption> effectiveAddons({required bool isDrink}) {
    if (customAddons != null) return customAddons!;
    if (isDrink) return MenuAddonOption.defaultDrinkAddons;
    final lower = kategori.toLowerCase();
    if (lower.contains('makan') || lower.contains('bowl')) {
      return MenuAddonOption.defaultFoodAddons;
    }
    return const [];
  }

  /// Calculates estimated HPP (COGS) per single serving from [resep] and
  /// [inventory] unit purchase prices.
  double calculateHpp(
    List<InventoryItem> inventory, {
    Map<String, InventoryItem>? inventoryById,
  }) {
    if (resep.isEmpty || (inventory.isEmpty && inventoryById == null)) return 0;
    final invById = inventoryById ?? {for (final i in inventory) i.itemId: i};
    double cost = 0;
    for (final ing in resep) {
      final inv = invById[ing.inventoryItemId];
      if (inv != null && ing.jumlahPakai > 0 && inv.hargaPerSatuan > 0) {
        cost += ing.jumlahPakai * inv.hargaPerSatuan;
      }
    }
    return cost;
  }

  /// Whether this menu has at least one valid recipe ingredient configured.
  bool get hasRecipe => resep.any(
        (ing) => ing.inventoryItemId.trim().isNotEmpty && ing.jumlahPakai > 0,
      );

  /// Calculates how many servings can be prepared from current [inventory]
  /// based on [resep], variant Cup packaging (always required when linked on a
  /// variant), and [takeawayPackagingInventoryItemId] (checked only when
  /// [serviceType] is [ServiceType.takeaway]).
  int? maxServingsFromInventory(
    List<InventoryItem> inventory, {
    Map<String, InventoryItem>? inventoryById,
    ServiceType? serviceType,
    String? variantName,
  }) {
    if (!hasRecipe) {
      return null;
    }
    final invById = inventoryById ?? {for (final i in inventory) i.itemId: i};
    int? minServings;
    for (final ing in resep) {
      if (ing.inventoryItemId.trim().isEmpty || ing.jumlahPakai <= 0) continue;
      final inv = invById[ing.inventoryItemId];
      if (inv == null) return 0;
      final possible =
          (inv.stokSaatIni / ing.jumlahPakai).floor().clamp(0, 999999);
      if (minServings == null || possible < minServings) {
        minServings = possible;
      }
    }

    final configuredVariants = variants ?? const <MenuVariantOption>[];
    if (configuredVariants.any((v) => v.hasPackagingForService(serviceType))) {
      int variantServings;
      final cleanVariant = variantName?.trim() ?? '';
      if (cleanVariant.isNotEmpty) {
        final matched = configuredVariants.cast<MenuVariantOption?>().firstWhere(
              (v) => v!.nama.toLowerCase() == cleanVariant.toLowerCase(),
              orElse: () => null,
            );
        if (matched != null && matched.hasPackagingForService(serviceType)) {
          variantServings = matched.maxServingsFromInventory(
                inventory,
                inventoryById: invById,
                serviceType: serviceType,
              ) ??
              0;
        } else {
          variantServings = minServings ?? 999999;
        }
      } else {
        int bestVariantServings = 0;
        for (final v in configuredVariants) {
          final vs = v.hasPackagingForService(serviceType)
              ? (v.maxServingsFromInventory(
                    inventory,
                    inventoryById: invById,
                    serviceType: serviceType,
                  ) ??
                  0)
              : (minServings ?? 999999);
          if (vs > bestVariantServings) {
            bestVariantServings = vs;
          }
        }
        variantServings = bestVariantServings;
      }
      if (minServings == null || variantServings < minServings) {
        minServings = variantServings;
      }
    }

    if (serviceType == ServiceType.takeaway && hasTakeawayPackaging) {
      final inv = invById[takeawayPackagingInventoryItemId.trim()];
      if (inv == null) return 0;
      final packServings =
          (inv.stokSaatIni / takeawayPackagingQty).floor().clamp(0, 999999);
      if (minServings == null || packServings < minServings) {
        minServings = packServings;
      }
    }

    return minServings;
  }

  bool isOutOfIngredients(
    List<InventoryItem> inventory, {
    Map<String, InventoryItem>? inventoryById,
    ServiceType? serviceType,
    String? variantName,
  }) {
    final servings = maxServingsFromInventory(
      inventory,
      inventoryById: inventoryById,
      serviceType: serviceType,
      variantName: variantName,
    );
    return servings != null && servings <= 0;
  }

  /// Whether this menu is available, has a configured recipe, and has enough
  /// inventory stock (including Cup variant and Takeaway Bowl when applicable).
  bool isOrderableWithInventory(
    List<InventoryItem> inventory, {
    Map<String, InventoryItem>? inventoryById,
    ServiceType? serviceType,
    String? variantName,
  }) {
    if (!isAvailable || !hasRecipe) return false;
    final servings = maxServingsFromInventory(
      inventory,
      inventoryById: inventoryById,
      serviceType: serviceType,
      variantName: variantName,
    );
    return servings != null && servings > 0;
  }

  /// Display label when the menu cannot be ordered (`Habis`,
  /// `Belum Ada Resep`, or `Bahan Habis`), or `null` when orderable.
  String? unavailableBadgeLabel(
    List<InventoryItem> inventory, {
    Map<String, InventoryItem>? inventoryById,
    ServiceType? serviceType,
    String? variantName,
    bool uppercase = false,
  }) {
    final String label;
    if (!isAvailable) {
      label = 'Habis';
    } else if (!hasRecipe) {
      label = 'Belum Ada Resep';
    } else if (isOutOfIngredients(
      inventory,
      inventoryById: inventoryById,
      serviceType: serviceType,
      variantName: variantName,
    )) {
      label = 'Bahan Habis';
    } else {
      return null;
    }
    return uppercase ? label.toUpperCase() : label;
  }

  factory MenuItemModel.fromMap(Map<String, dynamic> map, {String? id}) {
    final rawResep = map['resep'] as List<dynamic>? ?? const [];
    final hasVariantsKey = map.containsKey('variants');
    final rawVariants = map['variants'] as List<dynamic>?;
    final hasAddonsKey = map.containsKey('addons');
    final rawAddons = map['addons'] as List<dynamic>?;
    final rawKategori = ((map['kategori'] as String?) ?? '').trim();
    final rawKategoriList = (map['kategori_list'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .toList();
    final normalizedCategories = normalizeCategoryList(
      rawKategoriList,
      fallback: rawKategori.isNotEmpty ? rawKategori : 'Signature Mayra',
    );
    final primaryCategory = rawKategori.isNotEmpty
        ? rawKategori
        : (normalizedCategories.isNotEmpty
            ? normalizedCategories.first
            : 'Signature Mayra');
    return MenuItemModel(
      menuId: (map['menu_id'] as String?) ?? id ?? '',
      nama: (map['nama'] as String?) ?? '',
      kategori: primaryCategory,
      kategoriList: normalizedCategories,
      harga: ((map['harga'] as num?) ?? 0).toDouble(),
      diskonTipe: PromoType.fromValue(map['diskon_tipe'] as String?),
      diskonNilai: ((map['diskon_nilai'] as num?) ?? 0).toDouble(),
      labelVisual: ((map['label_visual'] as String?) ?? '').trim(),
      hasSizeOption: map['has_size_option'] as bool?,
      largeUpcharge: ((map['large_upcharge'] as num?) ?? 5000).toDouble(),
      variants: hasVariantsKey && rawVariants != null
          ? rawVariants
              .whereType<Map<String, dynamic>>()
              .map(MenuVariantOption.fromMap)
              .where((v) => v.nama.isNotEmpty)
              .toList()
          : null,
      customAddons: hasAddonsKey && rawAddons != null
          ? rawAddons
              .whereType<Map<String, dynamic>>()
              .map(MenuAddonOption.fromMap)
              .where((a) => a.nama.isNotEmpty)
              .toList()
          : null,
      deskripsi: (map['deskripsi'] as String?) ?? '',
      gambarUrl: (map['gambar_url'] as String?) ?? '',
      isAvailable: (map['is_available'] as bool?) ?? true,
      resep: rawResep
          .whereType<Map<String, dynamic>>()
          .map(RecipeIngredient.fromMap)
          .toList(),
      takeawayPackagingInventoryItemId:
          ((map['takeaway_packaging_inventory_item_id'] as String?) ?? '')
              .trim(),
      takeawayPackagingNamaBahan:
          ((map['takeaway_packaging_nama_bahan'] as String?) ?? '').trim(),
      takeawayPackagingQty:
          ((map['takeaway_packaging_qty'] as num?) ?? 1).toDouble() > 0
              ? ((map['takeaway_packaging_qty'] as num?) ?? 1).toDouble()
              : 1,
      branchId: ((map['branch_id'] as String?) ?? '').trim(),
      updatedAt: map['updated_at'] != null
          ? parseFirestoreDate(map['updated_at'])
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    final cats = resolvedCategories;
    final primary = cats.isNotEmpty ? cats.first : kategori;
    return {
      'menu_id': menuId,
      'nama': nama,
      'kategori': primary,
      'kategori_list': cats,
      'harga': harga,
      'diskon_tipe': diskonTipe.value,
      'diskon_nilai': diskonNilai,
      'label_visual': labelVisual,
      if (hasSizeOption != null) 'has_size_option': hasSizeOption,
      'large_upcharge': largeUpcharge,
      if (variants != null)
        'variants': variants!.map((v) => v.toMap()).toList(),
      if (customAddons != null)
        'addons': customAddons!.map((a) => a.toMap()).toList(),
      'deskripsi': deskripsi,
      'gambar_url': gambarUrl,
      'is_available': isAvailable,
      'resep': resep.map((e) => e.toMap()).toList(),
      if (takeawayPackagingInventoryItemId.trim().isNotEmpty) ...{
        'takeaway_packaging_inventory_item_id':
            takeawayPackagingInventoryItemId.trim(),
        if (takeawayPackagingNamaBahan.trim().isNotEmpty)
          'takeaway_packaging_nama_bahan': takeawayPackagingNamaBahan.trim(),
        'takeaway_packaging_qty':
            takeawayPackagingQty > 0 ? takeawayPackagingQty : 1,
      },
      if (branchId.trim().isNotEmpty) 'branch_id': branchId.trim(),
      'updated_at': Timestamp.fromDate(updatedAt ?? DateTime.now()),
    };
  }

  MenuItemModel copyWith({
    String? menuId,
    String? nama,
    String? kategori,
    List<String>? kategoriList,
    double? harga,
    PromoType? diskonTipe,
    double? diskonNilai,
    String? labelVisual,
    bool? hasSizeOption,
    double? largeUpcharge,
    List<MenuVariantOption>? variants,
    List<MenuAddonOption>? customAddons,
    String? deskripsi,
    String? gambarUrl,
    bool? isAvailable,
    List<RecipeIngredient>? resep,
    String? takeawayPackagingInventoryItemId,
    String? takeawayPackagingNamaBahan,
    double? takeawayPackagingQty,
    String? branchId,
    DateTime? updatedAt,
  }) {
    return MenuItemModel(
      menuId: menuId ?? this.menuId,
      nama: nama ?? this.nama,
      kategori: kategori ?? this.kategori,
      kategoriList: kategoriList ?? this.kategoriList,
      harga: harga ?? this.harga,
      diskonTipe: diskonTipe ?? this.diskonTipe,
      diskonNilai: diskonNilai ?? this.diskonNilai,
      labelVisual: labelVisual ?? this.labelVisual,
      hasSizeOption: hasSizeOption ?? this.hasSizeOption,
      largeUpcharge: largeUpcharge ?? this.largeUpcharge,
      variants: variants ?? this.variants,
      customAddons: customAddons ?? this.customAddons,
      deskripsi: deskripsi ?? this.deskripsi,
      gambarUrl: gambarUrl ?? this.gambarUrl,
      isAvailable: isAvailable ?? this.isAvailable,
      resep: resep ?? this.resep,
      takeawayPackagingInventoryItemId: takeawayPackagingInventoryItemId ??
          this.takeawayPackagingInventoryItemId,
      takeawayPackagingNamaBahan:
          takeawayPackagingNamaBahan ?? this.takeawayPackagingNamaBahan,
      takeawayPackagingQty: takeawayPackagingQty ?? this.takeawayPackagingQty,
      branchId: branchId ?? this.branchId,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
