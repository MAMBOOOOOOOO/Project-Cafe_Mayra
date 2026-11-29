import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/formatters.dart';
import 'app_user.dart';
import 'inventory_item.dart';
import 'promo_model.dart';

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
    this.updatedAt,
  });

  final String menuId;
  final String nama;
  final String kategori;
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
  final DateTime? updatedAt;

  static const List<String> visualLabelPresets = [
    '',
    'Best Seller',
    'Baru',
    'Rekomendasi Barista',
    'Favorit',
  ];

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

  /// Calculates how many servings can be prepared from current [inventory]
  /// based on [resep]. Returns `null` when [resep] or [inventory] is empty or
  /// none of the recipe ingredients match loaded inventory items.
  int? maxServingsFromInventory(
    List<InventoryItem> inventory, {
    Map<String, InventoryItem>? inventoryById,
  }) {
    if (resep.isEmpty || (inventory.isEmpty && inventoryById == null)) {
      return null;
    }
    final invById = inventoryById ?? {for (final i in inventory) i.itemId: i};
    int? minServings;
    for (final ing in resep) {
      if (ing.inventoryItemId.isEmpty || ing.jumlahPakai <= 0) continue;
      final inv = invById[ing.inventoryItemId];
      if (inv == null) continue;
      final possible =
          (inv.stokSaatIni / ing.jumlahPakai).floor().clamp(0, 999999);
      if (minServings == null || possible < minServings) {
        minServings = possible;
      }
    }
    return minServings;
  }

  bool isOutOfIngredients(List<InventoryItem> inventory) {
    final servings = maxServingsFromInventory(inventory);
    return servings != null && servings <= 0;
  }

  factory MenuItemModel.fromMap(Map<String, dynamic> map, {String? id}) {
    final rawResep = map['resep'] as List<dynamic>? ?? const [];
    final hasVariantsKey = map.containsKey('variants');
    final rawVariants = map['variants'] as List<dynamic>?;
    final hasAddonsKey = map.containsKey('addons');
    final rawAddons = map['addons'] as List<dynamic>?;
    return MenuItemModel(
      menuId: (map['menu_id'] as String?) ?? id ?? '',
      nama: (map['nama'] as String?) ?? '',
      kategori: (map['kategori'] as String?) ?? 'Signature Mayra',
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
      updatedAt: map['updated_at'] != null
          ? parseFirestoreDate(map['updated_at'])
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'menu_id': menuId,
      'nama': nama,
      'kategori': kategori,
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
      'updated_at': Timestamp.fromDate(updatedAt ?? DateTime.now()),
    };
  }

  MenuItemModel copyWith({
    String? menuId,
    String? nama,
    String? kategori,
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
    DateTime? updatedAt,
  }) {
    return MenuItemModel(
      menuId: menuId ?? this.menuId,
      nama: nama ?? this.nama,
      kategori: kategori ?? this.kategori,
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
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
