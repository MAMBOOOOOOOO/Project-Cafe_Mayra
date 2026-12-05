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
  });

  final String nama;
  final double harga;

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
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'nama': nama,
      'harga': harga,
    };
  }
}

class MenuVariantOption {
  const MenuVariantOption({
    required this.nama,
    required this.harga,
  });

  final String nama;
  final double harga;

  factory MenuVariantOption.fromMap(Map<String, dynamic> map) {
    return MenuVariantOption(
      nama: ((map['nama'] as String?) ?? '').trim(),
      harga: ((map['harga'] as num?) ?? 0).toDouble(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'nama': nama,
      'harga': harga,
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
  final String branchId;
  final DateTime? updatedAt;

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
  /// based on [resep]. Returns `null` when [resep] has no valid ingredients.
  /// Returns `0` when any required ingredient is missing from [inventory] or
  /// does not have enough stock for 1 serving.
  int? maxServingsFromInventory(
    List<InventoryItem> inventory, {
    Map<String, InventoryItem>? inventoryById,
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
    return minServings;
  }

  bool isOutOfIngredients(
    List<InventoryItem> inventory, {
    Map<String, InventoryItem>? inventoryById,
  }) {
    final servings = maxServingsFromInventory(
      inventory,
      inventoryById: inventoryById,
    );
    return servings != null && servings <= 0;
  }

  /// Whether this menu is available, has a configured recipe, and has enough
  /// inventory stock for at least 1 serving.
  bool isOrderableWithInventory(
    List<InventoryItem> inventory, {
    Map<String, InventoryItem>? inventoryById,
  }) {
    if (!isAvailable || !hasRecipe) return false;
    final servings = maxServingsFromInventory(
      inventory,
      inventoryById: inventoryById,
    );
    return servings != null && servings > 0;
  }

  /// Display label when the menu cannot be ordered (`Habis`,
  /// `Belum Ada Resep`, or `Bahan Habis`), or `null` when orderable.
  String? unavailableBadgeLabel(
    List<InventoryItem> inventory, {
    Map<String, InventoryItem>? inventoryById,
    bool uppercase = false,
  }) {
    final String label;
    if (!isAvailable) {
      label = 'Habis';
    } else if (!hasRecipe) {
      label = 'Belum Ada Resep';
    } else if (isOutOfIngredients(inventory, inventoryById: inventoryById)) {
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
      branchId: branchId ?? this.branchId,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
