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
    this.dineInPackagingInventoryItemId = '',
    this.dineInPackagingNamaBahan = '',
    this.dineInPackagingQty = 1,
    this.takeawayPackagingInventoryItemId = '',
    this.takeawayPackagingNamaBahan = '',
    this.takeawayPackagingQty = 1,
    this.diskonTipe = PromoType.persen,
    this.diskonNilai = 0,
  });

  final String nama;
  final double harga;
  final String inventoryItemId;
  final String namaBahan;
  final double jumlahPakai;
  final String dineInPackagingInventoryItemId;
  final String dineInPackagingNamaBahan;
  final double dineInPackagingQty;
  final String takeawayPackagingInventoryItemId;
  final String takeawayPackagingNamaBahan;
  final double takeawayPackagingQty;
  final PromoType diskonTipe;
  final double diskonNilai;

  bool get hasOptionDiscount => diskonNilai > 0;

  double discountAmountFor(double totalBasePrice) {
    if (diskonNilai <= 0 || totalBasePrice <= 0) return 0;
    if (diskonTipe == PromoType.nominal) {
      return diskonNilai.clamp(0, totalBasePrice).toDouble();
    }
    return (totalBasePrice * (diskonNilai / 100))
        .roundToDouble()
        .clamp(0, totalBasePrice)
        .toDouble();
  }

  double discountedPriceFor(double totalBasePrice) =>
      (totalBasePrice - discountAmountFor(totalBasePrice))
          .clamp(0, totalBasePrice)
          .toDouble();

  String discountBadgeLabelFor(double totalBasePrice) {
    final amt = discountAmountFor(totalBasePrice);
    if (amt <= 0) return '';
    if (diskonTipe == PromoType.persen) {
      return '-${CurrencyFormatter.formatNumber(diskonNilai)}%';
    }
    return '-${CurrencyFormatter.formatIdr(amt)}';
  }

  bool get hasInventoryLink =>
      inventoryItemId.trim().isNotEmpty && jumlahPakai > 0;

  ({String inventoryItemId, String namaBahan, double qty})? packagingForService(
    ServiceType serviceType,
  ) {
    if (serviceType == ServiceType.dineIn) {
      final id = dineInPackagingInventoryItemId.trim();
      if (id.isEmpty) return null;
      return (
        inventoryItemId: id,
        namaBahan: dineInPackagingNamaBahan.trim(),
        qty: dineInPackagingQty > 0 ? dineInPackagingQty : 1,
      );
    }
    final id = takeawayPackagingInventoryItemId.trim();
    if (id.isEmpty) return null;
    return (
      inventoryItemId: id,
      namaBahan: takeawayPackagingNamaBahan.trim(),
      qty: takeawayPackagingQty > 0 ? takeawayPackagingQty : 1,
    );
  }

  List<String> get referencedInventoryIds => [
        if (hasInventoryLink) inventoryItemId.trim(),
        if (dineInPackagingInventoryItemId.trim().isNotEmpty)
          dineInPackagingInventoryItemId.trim(),
        if (takeawayPackagingInventoryItemId.trim().isNotEmpty)
          takeawayPackagingInventoryItemId.trim(),
      ];

  String get formattedPriceLabel =>
      harga <= 0 ? 'Gratis' : '+${CurrencyFormatter.formatIdr(harga)}';

  bool isAvailableWithInventory(
    List<InventoryItem> inventory, {
    Map<String, InventoryItem>? inventoryById,
    ServiceType? serviceType,
  }) {
    if (hasInventoryLink) {
      final inv = InventoryItem.findMatch(
        inventory,
        inventoryItemId,
        lookupMap: inventoryById,
        namaBahan: namaBahan,
      );
      if (inv == null || inv.stokSaatIni < jumlahPakai) return false;
    }
    if (serviceType != null) {
      final pack = packagingForService(serviceType);
      if (pack != null) {
        final packInv = InventoryItem.findMatch(
          inventory,
          pack.inventoryItemId,
          lookupMap: inventoryById,
          namaBahan: pack.namaBahan,
        );
        if (packInv == null || packInv.stokSaatIni < pack.qty) return false;
      }
    }
    return true;
  }

  MenuAddonOption copyWith({
    String? nama,
    double? harga,
    String? inventoryItemId,
    String? namaBahan,
    double? jumlahPakai,
    String? dineInPackagingInventoryItemId,
    String? dineInPackagingNamaBahan,
    double? dineInPackagingQty,
    String? takeawayPackagingInventoryItemId,
    String? takeawayPackagingNamaBahan,
    double? takeawayPackagingQty,
    PromoType? diskonTipe,
    double? diskonNilai,
  }) {
    return MenuAddonOption(
      nama: nama ?? this.nama,
      harga: harga ?? this.harga,
      inventoryItemId: inventoryItemId ?? this.inventoryItemId,
      namaBahan: namaBahan ?? this.namaBahan,
      jumlahPakai: jumlahPakai ?? this.jumlahPakai,
      dineInPackagingInventoryItemId:
          dineInPackagingInventoryItemId ?? this.dineInPackagingInventoryItemId,
      dineInPackagingNamaBahan:
          dineInPackagingNamaBahan ?? this.dineInPackagingNamaBahan,
      dineInPackagingQty: dineInPackagingQty ?? this.dineInPackagingQty,
      takeawayPackagingInventoryItemId: takeawayPackagingInventoryItemId ??
          this.takeawayPackagingInventoryItemId,
      takeawayPackagingNamaBahan:
          takeawayPackagingNamaBahan ?? this.takeawayPackagingNamaBahan,
      takeawayPackagingQty: takeawayPackagingQty ?? this.takeawayPackagingQty,
      diskonTipe: diskonTipe ?? this.diskonTipe,
      diskonNilai: diskonNilai ?? this.diskonNilai,
    );
  }

  /// No automatic hardcoded add-ons by default; managers define reusable
  /// add-on templates linked to real inventory items (e.g. Gula, Es Batu).
  static const List<MenuAddonOption> defaultDrinkAddons = [];

  static const List<MenuAddonOption> defaultFoodAddons = [];

  factory MenuAddonOption.fromMap(Map<String, dynamic> map) {
    final dineQty =
        ((map['dine_in_packaging_qty'] as num?) ?? 1).toDouble();
    final takeQty =
        ((map['takeaway_packaging_qty'] as num?) ?? 1).toDouble();
    final rawDiskonNilai = ((map['diskon_nilai'] as num?) ?? 0).toDouble();
    return MenuAddonOption(
      nama: ((map['nama'] as String?) ?? '').trim(),
      harga: ((map['harga'] as num?) ?? 0).toDouble(),
      inventoryItemId: ((map['inventory_item_id'] as String?) ?? '').trim(),
      namaBahan: ((map['nama_bahan'] as String?) ?? '').trim(),
      jumlahPakai: ((map['jumlah_pakai'] as num?) ?? 0).toDouble(),
      dineInPackagingInventoryItemId:
          ((map['dine_in_packaging_inventory_item_id'] as String?) ?? '')
              .trim(),
      dineInPackagingNamaBahan:
          ((map['dine_in_packaging_nama_bahan'] as String?) ?? '').trim(),
      dineInPackagingQty: dineQty > 0 ? dineQty : 1,
      takeawayPackagingInventoryItemId:
          ((map['takeaway_packaging_inventory_item_id'] as String?) ?? '')
              .trim(),
      takeawayPackagingNamaBahan:
          ((map['takeaway_packaging_nama_bahan'] as String?) ?? '').trim(),
      takeawayPackagingQty: takeQty > 0 ? takeQty : 1,
      diskonTipe: PromoType.fromValue(map['diskon_tipe'] as String?),
      diskonNilai: rawDiskonNilai > 0 ? rawDiskonNilai : 0,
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
      if (diskonNilai > 0) ...{
        'diskon_tipe': diskonTipe.value,
        'diskon_nilai': diskonNilai,
      },
      if (dineInPackagingInventoryItemId.trim().isNotEmpty) ...{
        'dine_in_packaging_inventory_item_id':
            dineInPackagingInventoryItemId.trim(),
        if (dineInPackagingNamaBahan.trim().isNotEmpty)
          'dine_in_packaging_nama_bahan': dineInPackagingNamaBahan.trim(),
        'dine_in_packaging_qty':
            dineInPackagingQty > 0 ? dineInPackagingQty : 1,
      },
      if (takeawayPackagingInventoryItemId.trim().isNotEmpty) ...{
        'takeaway_packaging_inventory_item_id':
            takeawayPackagingInventoryItemId.trim(),
        if (takeawayPackagingNamaBahan.trim().isNotEmpty)
          'takeaway_packaging_nama_bahan': takeawayPackagingNamaBahan.trim(),
        'takeaway_packaging_qty':
            takeawayPackagingQty > 0 ? takeawayPackagingQty : 1,
      },
    };
  }
}

/// Reusable Add-On Group Template (e.g. "Level Gula", "Es / Suhu",
/// "Topping Minuman") containing selectable [MenuAddonOption] choices.
class AddonGroupTemplate {
  const AddonGroupTemplate({
    required this.groupId,
    required this.judul,
    this.allowMultiple = false,
    this.isRequired = true,
    this.showAtTop = false,
    this.options = const [],
  });

  final String groupId;
  final String judul;
  /// `false` = single-select ("Pilih 1"), `true` = multi-select ("Opsional").
  final bool allowMultiple;
  /// When single-select and required, the first available option is selected by default.
  final bool isRequired;
  /// When `true`, renders this group at the very top (above `Ukuran`) in
  /// Customer App & POS Cashier (e.g. `Varian`: Iced / Hot).
  final bool showAtTop;
  final List<MenuAddonOption> options;

  bool get isTopGroup {
    if (showAtTop) return true;
    final lower = judul.trim().toLowerCase();
    return lower == 'varian' || lower.startsWith('varian ');
  }

  String get ruleBadgeLabel {
    if (allowMultiple) return 'Opsional';
    return isRequired ? 'Pilih 1' : 'Pilih 1 • Opsional';
  }

  /// Canonical stored label in `OrderItem.selectedAddons` so options with the
  /// same name across different groups (e.g. `Normal` in `Level Gula` and
  /// `Es / Suhu`) never collide and stay readable on receipts & barista tickets.
  String selectionLabelFor(MenuAddonOption option) =>
      '${judul.trim()}: ${option.nama.trim()}';

  AddonGroupTemplate copyWith({
    String? groupId,
    String? judul,
    bool? allowMultiple,
    bool? isRequired,
    bool? showAtTop,
    List<MenuAddonOption>? options,
  }) {
    return AddonGroupTemplate(
      groupId: groupId ?? this.groupId,
      judul: judul ?? this.judul,
      allowMultiple: allowMultiple ?? this.allowMultiple,
      isRequired: isRequired ?? this.isRequired,
      showAtTop: showAtTop ?? this.showAtTop,
      options: options ?? this.options,
    );
  }

  factory AddonGroupTemplate.fromMap(Map<String, dynamic> map) {
    final rawOptions = map['options'] as List<dynamic>? ?? const [];
    final judul = ((map['judul'] as String?) ?? '').trim();
    final rawId = ((map['group_id'] as String?) ?? '').trim();
    return AddonGroupTemplate(
      groupId: rawId.isNotEmpty
          ? rawId
          : 'grp_${judul.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}',
      judul: judul,
      allowMultiple: (map['allow_multiple'] as bool?) ?? false,
      isRequired: (map['is_required'] as bool?) ?? true,
      showAtTop: (map['show_at_top'] as bool?) ?? false,
      options: rawOptions
          .whereType<Map<String, dynamic>>()
          .map(MenuAddonOption.fromMap)
          .where((o) => o.nama.isNotEmpty)
          .toList(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'group_id': groupId,
      'judul': judul,
      'allow_multiple': allowMultiple,
      'is_required': isRequired,
      if (showAtTop) 'show_at_top': showAtTop,
      'options': options.map((o) => o.toMap()).toList(),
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
    this.extraResep = const [],
    this.diskonTipe = PromoType.persen,
    this.diskonNilai = 0,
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
  /// Additional ingredients added ON TOP OF the menu's base/normal recipe when
  /// this variant is ordered (e.g. +4 gram Biji Kopi for Medium Americano).
  final List<RecipeIngredient> extraResep;
  /// Optional per-size discount type & value overriding product-level discount.
  final PromoType diskonTipe;
  final double diskonNilai;

  bool get hasVariantDiscount => diskonNilai > 0 && harga > 0;

  double get variantDiscountAmount {
    if (!hasVariantDiscount) return 0;
    if (diskonTipe == PromoType.nominal) {
      return diskonNilai.clamp(0, harga).toDouble();
    }
    return (harga * (diskonNilai / 100))
        .roundToDouble()
        .clamp(0, harga)
        .toDouble();
  }

  double get discountedVariantPrice =>
      (harga - variantDiscountAmount).clamp(0, harga).toDouble();

  String get variantDiscountBadgeLabel {
    if (!hasVariantDiscount || variantDiscountAmount <= 0) return '';
    if (diskonTipe == PromoType.persen) {
      return '-${CurrencyFormatter.formatNumber(diskonNilai)}%';
    }
    return '-${CurrencyFormatter.formatIdr(variantDiscountAmount)}';
  }

  bool get hasExtraResep => extraResep.any(
        (ing) => ing.inventoryItemId.trim().isNotEmpty && ing.jumlahPakai > 0,
      );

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
      for (final ing in extraResep)
        if (ing.inventoryItemId.trim().isNotEmpty && ing.jumlahPakai > 0)
          ing.inventoryItemId.trim(),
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

  int? maxServingsFromInventory(
    List<InventoryItem> inventory, {
    Map<String, InventoryItem>? inventoryById,
    ServiceType? serviceType,
    List<RecipeIngredient> baseResep = const [],
  }) {
    final requiredById = <String, double>{};
    void addReq(String id, double qty) {
      final clean = id.trim();
      if (clean.isEmpty || qty <= 0) return;
      requiredById[clean] = (requiredById[clean] ?? 0) + qty;
    }

    if (serviceType != null) {
      final p = packagingForService(serviceType);
      if (p != null) addReq(p.inventoryItemId, p.qty);
    } else {
      final dine = packagingForService(ServiceType.dineIn);
      if (dine != null) addReq(dine.inventoryItemId, dine.qty);
      final take = packagingForService(ServiceType.takeaway);
      if (take != null && take.inventoryItemId != dine?.inventoryItemId) {
        addReq(take.inventoryItemId, take.qty);
      }
    }

    if (hasExtraResep) {
      for (final ing in baseResep) {
        addReq(ing.inventoryItemId, ing.jumlahPakai);
      }
      for (final ing in extraResep) {
        addReq(ing.inventoryItemId, ing.jumlahPakai);
      }
    }

    if (requiredById.isEmpty) return null;

    int? minPossible;
    for (final entry in requiredById.entries) {
      final inv = InventoryItem.findMatch(
        inventory,
        entry.key,
        lookupMap: inventoryById,
      );
      if (inv == null) return 0;
      final possible =
          (inv.stokSaatIni / entry.value).floor().clamp(0, 999999);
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
    List<RecipeIngredient> baseResep = const [],
  }) {
    final servings = maxServingsFromInventory(
      inventory,
      inventoryById: inventoryById,
      serviceType: serviceType,
      baseResep: baseResep,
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
    List<RecipeIngredient>? extraResep,
    PromoType? diskonTipe,
    double? diskonNilai,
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
      extraResep: extraResep ?? this.extraResep,
      diskonTipe: diskonTipe ?? this.diskonTipe,
      diskonNilai: diskonNilai ?? this.diskonNilai,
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
    final rawExtraResep = map['extra_resep'] as List<dynamic>? ?? const [];
    final rawDiskonNilai = ((map['diskon_nilai'] as num?) ?? 0).toDouble();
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
      extraResep: rawExtraResep
          .whereType<Map<String, dynamic>>()
          .map(RecipeIngredient.fromMap)
          .where((ing) =>
              ing.inventoryItemId.trim().isNotEmpty && ing.jumlahPakai > 0)
          .toList(),
      diskonTipe: PromoType.fromValue(map['diskon_tipe'] as String?),
      diskonNilai: rawDiskonNilai > 0 ? rawDiskonNilai : 0,
    );
  }

  Map<String, dynamic> toMap() {
    final cleanDineId = dineInPackagingInventoryItemId.trim();
    final cleanTakeId = takeawayPackagingInventoryItemId.trim();
    final cleanLegacyId = packagingInventoryItemId.trim();
    final cleanExtraResep = extraResep
        .where((ing) =>
            ing.inventoryItemId.trim().isNotEmpty && ing.jumlahPakai > 0)
        .toList();
    return {
      'nama': nama,
      'harga': harga,
      if (diskonNilai > 0) ...{
        'diskon_tipe': diskonTipe.value,
        'diskon_nilai': diskonNilai,
      },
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
      if (cleanExtraResep.isNotEmpty)
        'extra_resep': cleanExtraResep.map((r) => r.toMap()).toList(),
    };
  }
}

/// Optional combination-based packaging & availability rule for a menu product
/// with multiple `Pilihan Wajib Customer` groups (e.g. `Temperatur: ICE` +
/// `SIZE: NORMAL` -> `ICE CUP 20oz`, `Temperatur: HOT` + `SIZE: NORMAL` ->
/// `HOT CUP 15oz`).
class RequiredCombinationPackagingRule {
  const RequiredCombinationPackagingRule({
    this.selections = const {},
    this.isAvailable = true,
    this.dineInPackagingInventoryItemId = '',
    this.dineInPackagingNamaBahan = '',
    this.dineInPackagingQty = 1,
    this.takeawayPackagingInventoryItemId = '',
    this.takeawayPackagingNamaBahan = '',
    this.takeawayPackagingQty = 1,
  });

  /// Map of `groupId -> optionName` that activates this rule.
  final Map<String, String> selections;
  final bool isAvailable;
  final String dineInPackagingInventoryItemId;
  final String dineInPackagingNamaBahan;
  final double dineInPackagingQty;
  final String takeawayPackagingInventoryItemId;
  final String takeawayPackagingNamaBahan;
  final double takeawayPackagingQty;

  ({String inventoryItemId, String namaBahan, double qty})? packagingForService(
    ServiceType serviceType,
  ) {
    if (serviceType == ServiceType.dineIn) {
      final id = dineInPackagingInventoryItemId.trim();
      if (id.isEmpty) return null;
      return (
        inventoryItemId: id,
        namaBahan: dineInPackagingNamaBahan.trim(),
        qty: dineInPackagingQty > 0 ? dineInPackagingQty : 1,
      );
    }
    final id = takeawayPackagingInventoryItemId.trim();
    if (id.isEmpty) return null;
    return (
      inventoryItemId: id,
      namaBahan: takeawayPackagingNamaBahan.trim(),
      qty: takeawayPackagingQty > 0 ? takeawayPackagingQty : 1,
    );
  }

  List<String> get referencedInventoryIds => [
        if (dineInPackagingInventoryItemId.trim().isNotEmpty)
          dineInPackagingInventoryItemId.trim(),
        if (takeawayPackagingInventoryItemId.trim().isNotEmpty)
          takeawayPackagingInventoryItemId.trim(),
      ];

  bool matchesSelections(Map<String, String> chosenByGroupId) {
    if (selections.isEmpty) return false;
    final normalizedChosen = <String, String>{
      for (final entry in chosenByGroupId.entries)
        entry.key.trim().toLowerCase(): entry.value.trim().toLowerCase(),
    };
    for (final req in selections.entries) {
      final key = req.key.trim().toLowerCase();
      final val = req.value.trim().toLowerCase();
      if (key.isEmpty || val.isEmpty) return false;
      if (normalizedChosen[key] != val) return false;
    }
    return true;
  }

  RequiredCombinationPackagingRule copyWith({
    Map<String, String>? selections,
    bool? isAvailable,
    String? dineInPackagingInventoryItemId,
    String? dineInPackagingNamaBahan,
    double? dineInPackagingQty,
    String? takeawayPackagingInventoryItemId,
    String? takeawayPackagingNamaBahan,
    double? takeawayPackagingQty,
  }) {
    return RequiredCombinationPackagingRule(
      selections: selections ?? this.selections,
      isAvailable: isAvailable ?? this.isAvailable,
      dineInPackagingInventoryItemId:
          dineInPackagingInventoryItemId ?? this.dineInPackagingInventoryItemId,
      dineInPackagingNamaBahan:
          dineInPackagingNamaBahan ?? this.dineInPackagingNamaBahan,
      dineInPackagingQty: dineInPackagingQty ?? this.dineInPackagingQty,
      takeawayPackagingInventoryItemId: takeawayPackagingInventoryItemId ??
          this.takeawayPackagingInventoryItemId,
      takeawayPackagingNamaBahan:
          takeawayPackagingNamaBahan ?? this.takeawayPackagingNamaBahan,
      takeawayPackagingQty: takeawayPackagingQty ?? this.takeawayPackagingQty,
    );
  }

  factory RequiredCombinationPackagingRule.fromMap(Map<String, dynamic> map) {
    final rawSelections = map['selections'] as Map<dynamic, dynamic>? ?? const {};
    final parsedSelections = <String, String>{};
    for (final entry in rawSelections.entries) {
      final k = entry.key.toString().trim();
      final v = (entry.value ?? '').toString().trim();
      if (k.isNotEmpty && v.isNotEmpty) {
        parsedSelections[k] = v;
      }
    }
    final dineQty = ((map['dine_in_packaging_qty'] as num?) ?? 1).toDouble();
    final takeQty = ((map['takeaway_packaging_qty'] as num?) ?? 1).toDouble();
    return RequiredCombinationPackagingRule(
      selections: parsedSelections,
      isAvailable: (map['is_available'] as bool?) ?? true,
      dineInPackagingInventoryItemId:
          ((map['dine_in_packaging_inventory_item_id'] as String?) ?? '')
              .trim(),
      dineInPackagingNamaBahan:
          ((map['dine_in_packaging_nama_bahan'] as String?) ?? '').trim(),
      dineInPackagingQty: dineQty > 0 ? dineQty : 1,
      takeawayPackagingInventoryItemId:
          ((map['takeaway_packaging_inventory_item_id'] as String?) ?? '')
              .trim(),
      takeawayPackagingNamaBahan:
          ((map['takeaway_packaging_nama_bahan'] as String?) ?? '').trim(),
      takeawayPackagingQty: takeQty > 0 ? takeQty : 1,
    );
  }

  Map<String, dynamic> toMap() {
    final cleanDineId = dineInPackagingInventoryItemId.trim();
    final cleanTakeId = takeawayPackagingInventoryItemId.trim();
    return {
      'selections': selections,
      'is_available': isAvailable,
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
    this.useDrinkOptions,
    this.largeUpcharge = 5000,
    this.variants,
    this.requiredGroups,
    this.requiredCombinationRules = const [],
    this.addonGroupIds = const [],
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
  /// Per-product override for showing Sugar & Ice/Temp drink options.
  /// `null` falls back to category rules.
  final bool? useDrinkOptions;
  final double largeUpcharge;
  final List<MenuVariantOption>? variants;
  /// Per-product required single-select customer choices ("Pilihan Wajib Customer",
  /// e.g. `Temperatur`, `Ukuran`, `Beans`, `Level Gula`) configured directly on
  /// the menu item rather than via shared add-on templates.
  final List<AddonGroupTemplate>? requiredGroups;
  /// Optional combination-based packaging & availability overrides across
  /// multiple [requiredGroups] (e.g. `Temperatur` + `SIZE`).
  final List<RequiredCombinationPackagingRule> requiredCombinationRules;
  /// IDs of [AddonGroupTemplate]s enabled for this menu product.
  final List<String> addonGroupIds;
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

  bool get isGlobal => branchId.trim().isEmpty;

  /// All inventory item IDs referenced by this menu's base recipe, variant
  /// extra recipes, variant packaging (Dine-In/Takeaway), takeaway bowl
  /// packaging, and custom add-ons.
  Set<String> get referencedInventoryIds {
    final ids = <String>{};
    for (final ing in resep) {
      if (ing.inventoryItemId.trim().isNotEmpty && ing.jumlahPakai > 0) {
        ids.add(ing.inventoryItemId.trim());
      }
    }
    for (final v in variants ?? const <MenuVariantOption>[]) {
      ids.addAll(v.referencedInventoryIds);
    }
    for (final group in requiredGroups ?? const <AddonGroupTemplate>[]) {
      for (final opt in group.options) {
        ids.addAll(opt.referencedInventoryIds);
      }
    }
    for (final rule in requiredCombinationRules) {
      ids.addAll(rule.referencedInventoryIds);
    }
    if (hasTakeawayPackaging) {
      ids.add(takeawayPackagingInventoryItemId.trim());
    }
    for (final addon in customAddons ?? const <MenuAddonOption>[]) {
      if (addon.hasInventoryLink) {
        ids.add(addon.inventoryItemId.trim());
      }
    }
    return ids;
  }

  RequiredCombinationPackagingRule? matchRequiredCombinationRule(
    Map<String, String> chosenByGroupId,
  ) {
    if (requiredCombinationRules.isEmpty || chosenByGroupId.isEmpty) {
      return null;
    }
    RequiredCombinationPackagingRule? best;
    for (final rule in requiredCombinationRules) {
      if (rule.matchesSelections(chosenByGroupId)) {
        if (best == null || rule.selections.length >= best.selections.length) {
          best = rule;
        }
      }
    }
    return best;
  }

  Map<String, String> extractRequiredSelectionsFromAddons(
    List<String> selectedAddons,
  ) {
    final groups = requiredGroups ?? const <AddonGroupTemplate>[];
    if (groups.isEmpty || selectedAddons.isEmpty) return const {};
    final out = <String, String>{};
    for (final raw in selectedAddons) {
      final clean = raw.trim();
      final colonIdx = clean.indexOf(':');
      if (colonIdx <= 0) continue;
      final judulLower = clean.substring(0, colonIdx).trim().toLowerCase();
      final optName = clean.substring(colonIdx + 1).trim();
      if (optName.isEmpty) continue;
      for (final g in groups) {
        if (g.judul.trim().toLowerCase() == judulLower) {
          out[g.groupId] = optName;
          break;
        }
      }
    }
    return out;
  }

  ({bool available, String? unavailableLabel}) checkRequiredOptionAvailability({
    required AddonGroupTemplate group,
    required MenuAddonOption option,
    required Map<String, String> currentSelectionsByGroupId,
    required List<InventoryItem> inventory,
    Map<String, InventoryItem>? inventoryById,
    ServiceType? serviceType,
  }) {
    if (!option.isAvailableWithInventory(
      inventory,
      inventoryById: inventoryById,
      serviceType: serviceType,
    )) {
      return (available: false, unavailableLabel: 'Habis');
    }
    if (requiredCombinationRules.isNotEmpty) {
      final candidate = <String, String>{
        ...currentSelectionsByGroupId,
        group.groupId: option.nama,
      };
      final matched = matchRequiredCombinationRule(candidate);
      if (matched != null) {
        if (!matched.isAvailable) {
          return (available: false, unavailableLabel: 'Tidak Tersedia');
        }
        if (serviceType != null) {
          final pack = matched.packagingForService(serviceType);
          if (pack != null) {
            final packInv = InventoryItem.findMatch(
              inventory,
              pack.inventoryItemId,
              lookupMap: inventoryById,
              namaBahan: pack.namaBahan,
            );
            if (packInv == null || packInv.stokSaatIni < pack.qty) {
              return (available: false, unavailableLabel: 'Habis');
            }
          }
        }
      }
    }
    return (available: true, unavailableLabel: null);
  }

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
    if (requiredGroups != null && requiredGroups!.isNotEmpty) return false;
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

  /// Computes the final discounted price for a specific [MenuVariantOption]
  /// (size). If that size has its own discount (`diskonNilai > 0`), it
  /// overrides the product-level discount; otherwise falls back to
  /// [discountedPriceFor].
  double discountedPriceForVariant(MenuVariantOption variant) {
    if (variant.hasVariantDiscount) {
      return variant.discountedVariantPrice;
    }
    return discountedPriceFor(variant.harga);
  }

  String discountBadgeForVariant(MenuVariantOption variant) {
    if (variant.hasVariantDiscount) {
      return variant.variantDiscountBadgeLabel;
    }
    if (hasDiscount) return discountBadgeLabel;
    return '';
  }

  /// True when any size (`variants`) or `requiredGroups` option defines a
  /// size-specific discount.
  bool get hasSizeSpecificDiscount {
    if ((variants ?? const <MenuVariantOption>[])
        .any((v) => v.hasVariantDiscount)) {
      return true;
    }
    for (final g in requiredGroups ?? const <AddonGroupTemplate>[]) {
      if (g.options.any((o) => o.hasOptionDiscount)) return true;
    }
    return false;
  }

  static final RegExp _icedNamePattern = RegExp(
    r'\b(iced|ice|es|cold\s*brew|frappe|blended)\b',
    caseSensitive: false,
  );
  static final RegExp _hotNamePattern = RegExp(
    r'\b(hot|panas|hangat)\b',
    caseSensitive: false,
  );

  /// Jika nama menu secara eksplisit menyatakan minuman dingin (`Iced`, `Es`,
  /// `Cold Brew`, dll.) atau panas (`Hot`, `Panas`, `Hangat`), mengembalikan
  /// `'ice'` atau `'hot'` agar opsi temperatur dikunci ke nilai yang valid.
  String? get enforcedTemperature {
    final hasIced = _icedNamePattern.hasMatch(nama);
    final hasHot = _hotNamePattern.hasMatch(nama);
    if (hasIced && !hasHot) return 'ice';
    if (hasHot && !hasIced) return 'hot';
    return null;
  }

  static bool isTemperatureGroup(AddonGroupTemplate group) {
    final id = group.groupId.trim().toLowerCase();
    final title = group.judul.trim().toLowerCase();
    return id == 'req_temperatur' ||
        id.contains('temp') ||
        id.contains('suhu') ||
        title.contains('temperatur') ||
        title.contains('suhu');
  }

  static bool optionMatchesTemperature(String optionName, String requiredTemp) {
    final lower = optionName.trim().toLowerCase();
    if (requiredTemp == 'ice') {
      return lower.contains('ice') ||
          lower.contains('es') ||
          lower.contains('dingin') ||
          lower.contains('cold');
    }
    if (requiredTemp == 'hot') {
      return lower.contains('hot') ||
          lower.contains('panas') ||
          lower.contains('hangat');
    }
    return true;
  }

  /// Menyaring opsi pada [group] agar selalu konsisten dengan [enforcedTemperature].
  List<MenuAddonOption> filterOptionsForTemperature(AddonGroupTemplate group) {
    final validOptions =
        group.options.where((o) => o.nama.trim().isNotEmpty).toList();
    final forced = enforcedTemperature;
    if (forced == null || !isTemperatureGroup(group)) return validOptions;
    final matched = validOptions
        .where((o) => optionMatchesTemperature(o.nama, forced))
        .toList();
    return matched.isNotEmpty ? matched : validOptions;
  }

  /// Memastikan setidaknya satu kombinasi `requiredCombinationRules` untuk
  /// [enforcedTemperature] tersedia secara stok & status.
  bool _hasOrderableEnforcedTempCombination(
    List<InventoryItem> inventory, {
    Map<String, InventoryItem>? inventoryById,
    ServiceType? serviceType,
  }) {
    final forced = enforcedTemperature;
    final rules = requiredCombinationRules;
    if (forced == null || rules.isEmpty) return true;
    final groups = requiredGroups ?? const <AddonGroupTemplate>[];
    final tempGroupIds = groups
        .where(isTemperatureGroup)
        .map((g) => g.groupId.trim().toLowerCase())
        .toSet();
    if (tempGroupIds.isEmpty) return true;

    final matchingRules = rules.where((rule) {
      for (final entry in rule.selections.entries) {
        if (tempGroupIds.contains(entry.key.trim().toLowerCase())) {
          return optionMatchesTemperature(entry.value, forced);
        }
      }
      return false;
    }).toList();
    if (matchingRules.isEmpty) return true;

    final invById = inventoryById ?? InventoryItem.buildLookupMap(inventory);
    for (final rule in matchingRules) {
      if (!rule.isAvailable) continue;
      if (serviceType != null && inventory.isNotEmpty) {
        final pack = rule.packagingForService(serviceType);
        if (pack != null) {
          final inv = InventoryItem.findMatch(
            inventory,
            pack.inventoryItemId,
            lookupMap: invById,
            namaBahan: pack.namaBahan,
          );
          if (inv == null || inv.stokSaatIni < pack.qty) continue;
        }
      }
      return true;
    }
    return false;
  }

  bool get hasAnyDiscount => hasDiscount || hasSizeSpecificDiscount;

  /// Mengembalikan pasangan harga untuk tampilan kartu katalog (`originalPrice`,
  /// `effectivePrice`, `hasDiscount`), mendukung diskon produk langsung maupun
  /// diskon per ukuran pada `variants` / `requiredGroups`.
  ({double originalPrice, double effectivePrice, bool hasDiscount})
      get displayCardPricing {
    if (hasDiscount) {
      return (
        originalPrice: harga,
        effectivePrice: hargaSetelahDiskon,
        hasDiscount: true,
      );
    }
    if (!hasSizeSpecificDiscount) {
      return (
        originalPrice: harga,
        effectivePrice: harga,
        hasDiscount: false,
      );
    }
    double? bestEffective;
    double? bestOriginal;
    for (final v in variants ?? const <MenuVariantOption>[]) {
      if (!v.hasVariantDiscount) continue;
      final eff = v.discountedVariantPrice;
      if (bestEffective == null || eff < bestEffective) {
        bestEffective = eff;
        bestOriginal = v.harga;
      }
    }
    for (final g in requiredGroups ?? const <AddonGroupTemplate>[]) {
      for (final o in g.options) {
        if (!o.hasOptionDiscount) continue;
        final orig = harga + o.harga;
        final eff = o.discountedPriceFor(orig);
        if (bestEffective == null || eff < bestEffective) {
          bestEffective = eff;
          bestOriginal = orig;
        }
      }
    }
    if (bestEffective != null &&
        bestOriginal != null &&
        bestEffective < bestOriginal) {
      return (
        originalPrice: bestOriginal,
        effectivePrice: bestEffective,
        hasDiscount: true,
      );
    }
    return (
      originalPrice: harga,
      effectivePrice: harga,
      hasDiscount: false,
    );
  }

  /// Badge text shown on catalog cards when either product-level or per-size
  /// discount is active (e.g. `-10%`, `s/d -20%`, or `-Rp 5.000`).
  String get effectiveDiscountBadgeLabel {
    if (hasDiscount) return discountBadgeLabel;
    if (!hasSizeSpecificDiscount) return '';
    double maxPercent = 0;
    double maxNominal = 0;
    int discountedCount = 0;
    for (final v in variants ?? const <MenuVariantOption>[]) {
      if (!v.hasVariantDiscount) continue;
      discountedCount++;
      if (v.diskonTipe == PromoType.persen) {
        if (v.diskonNilai > maxPercent) maxPercent = v.diskonNilai;
      } else {
        final amt = v.variantDiscountAmount;
        if (amt > maxNominal) maxNominal = amt;
      }
    }
    for (final g in requiredGroups ?? const <AddonGroupTemplate>[]) {
      for (final o in g.options) {
        if (!o.hasOptionDiscount) continue;
        discountedCount++;
        if (o.diskonTipe == PromoType.persen) {
          if (o.diskonNilai > maxPercent) maxPercent = o.diskonNilai;
        } else {
          final amt = o.discountAmountFor(harga + o.harga);
          if (amt > maxNominal) maxNominal = amt;
        }
      }
    }
    final prefix = discountedCount > 1 ? 's/d ' : '';
    if (maxPercent > 0) {
      return '$prefix-${CurrencyFormatter.formatNumber(maxPercent)}%';
    }
    if (maxNominal > 0) {
      return '$prefix-${CurrencyFormatter.formatIdr(maxNominal)}';
    }
    return 'Promo';
  }

  /// Computes unit price for a customized selection (variant + chosen options
  /// from [requiredGroups] / add-on groups + standalone add-ons), honoring
  /// per-size discounts on either [MenuVariantOption] or [MenuAddonOption].
  ({double originalBase, double discountedBase, String discountBadge})
      computeSelectionBasePricing({
    MenuVariantOption? selectedVariant,
    Iterable<MenuAddonOption> selectedRequiredOptions = const [],
  }) {
    MenuAddonOption? discountedOption;
    for (final opt in selectedRequiredOptions) {
      if (opt.hasOptionDiscount) {
        discountedOption = opt;
        break;
      }
    }
    if (selectedVariant != null) {
      final orig = selectedVariant.harga;
      final disc = discountedPriceForVariant(selectedVariant);
      final badge = discountBadgeForVariant(selectedVariant);
      return (originalBase: orig, discountedBase: disc, discountBadge: badge);
    }
    if (discountedOption != null) {
      final orig = harga + discountedOption.harga;
      final disc = discountedOption.discountedPriceFor(orig);
      final badge = discountedOption.discountBadgeLabelFor(orig);
      return (originalBase: orig, discountedBase: disc, discountBadge: badge);
    }
    return (
      originalBase: harga,
      discountedBase: hargaSetelahDiskon,
      discountBadge: discountBadgeLabel,
    );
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

  MenuVariantOption? resolveVariantByName(String? variantName) {
    final configuredVariants = variants ?? const <MenuVariantOption>[];
    if (configuredVariants.isEmpty) return null;
    final clean = variantName?.trim().toLowerCase() ?? '';
    if (clean.isEmpty) return null;
    for (final v in configuredVariants) {
      if (v.nama.trim().toLowerCase() == clean) return v;
    }
    return null;
  }

  /// Returns the combined recipe for [variantName] by merging base [resep]
  /// with that variant's additive [MenuVariantOption.extraResep].
  List<RecipeIngredient> effectiveRecipeForVariant(String? variantName) {
    final matched = resolveVariantByName(variantName);
    if (matched == null || !matched.hasExtraResep) {
      return resep;
    }
    final merged = <String, RecipeIngredient>{};
    final order = <String>[];
    void addIng(RecipeIngredient ing) {
      final id = ing.inventoryItemId.trim();
      if (id.isEmpty || ing.jumlahPakai <= 0) return;
      final existing = merged[id];
      if (existing == null) {
        order.add(id);
        merged[id] = RecipeIngredient(
          inventoryItemId: id,
          namaBahan: ing.namaBahan,
          jumlahPakai: ing.jumlahPakai,
        );
      } else {
        merged[id] = RecipeIngredient(
          inventoryItemId: id,
          namaBahan: existing.namaBahan.isNotEmpty
              ? existing.namaBahan
              : ing.namaBahan,
          jumlahPakai: existing.jumlahPakai + ing.jumlahPakai,
        );
      }
    }

    for (final ing in resep) {
      addIng(ing);
    }
    for (final ing in matched.extraResep) {
      addIng(ing);
    }
    return order.map((id) => merged[id]!).toList();
  }

  /// Returns the combined recipe for an ordered item by merging base [resep]
  /// (plus any legacy variant `extraResep`) with any ingredients linked on
  /// selected `Pilihan Wajib Customer` ([requiredGroups]), [addonGroups], and
  /// [customAddons] in [selectedAddons].
  List<RecipeIngredient> effectiveRecipeForSelection({
    String? variantName,
    List<String> selectedAddons = const [],
    List<AddonGroupTemplate> addonGroups = const [],
  }) {
    final base = effectiveRecipeForVariant(variantName);
    if (selectedAddons.isEmpty) return base;

    final merged = <String, RecipeIngredient>{};
    final order = <String>[];
    void addIng(RecipeIngredient ing) {
      final id = ing.inventoryItemId.trim();
      if (id.isEmpty || ing.jumlahPakai <= 0) return;
      final key = id;
      final existing = merged[key];
      if (existing == null) {
        order.add(key);
        merged[key] = RecipeIngredient(
          inventoryItemId: id,
          namaBahan: ing.namaBahan,
          jumlahPakai: ing.jumlahPakai,
        );
      } else {
        merged[key] = RecipeIngredient(
          inventoryItemId: existing.inventoryItemId,
          namaBahan: existing.namaBahan.isNotEmpty
              ? existing.namaBahan
              : ing.namaBahan,
          jumlahPakai: existing.jumlahPakai + ing.jumlahPakai,
        );
      }
    }

    for (final ing in base) {
      addIng(ing);
    }

    final enabledGroupIds = addonGroupIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();
    final activeGroups = <AddonGroupTemplate>[
      ...(requiredGroups ?? const <AddonGroupTemplate>[]),
      for (final g in addonGroups)
        if (enabledGroupIds.contains(g.groupId.trim())) g,
    ];

    MenuAddonOption? matchOption(String rawLabel) {
      final lower = rawLabel.trim().toLowerCase();
      if (lower.isEmpty) return null;
      for (final g in activeGroups) {
        for (final opt in g.options) {
          if (g.selectionLabelFor(opt).toLowerCase() == lower) {
            return opt;
          }
        }
      }
      for (final opt in customAddons ?? const <MenuAddonOption>[]) {
        if (opt.nama.trim().toLowerCase() == lower) return opt;
      }
      for (final g in activeGroups) {
        for (final opt in g.options) {
          if (opt.nama.trim().toLowerCase() == lower) return opt;
        }
      }
      return null;
    }

    for (final chosen in selectedAddons) {
      final opt = matchOption(chosen);
      if (opt != null && opt.hasInventoryLink) {
        addIng(
          RecipeIngredient(
            inventoryItemId: opt.inventoryItemId,
            namaBahan: opt.namaBahan,
            jumlahPakai: opt.jumlahPakai,
          ),
        );
      }
    }

    return order.map((k) => merged[k]!).toList();
  }

  /// Calculates estimated HPP (COGS) per single serving from [resep] (plus any
  /// variant [MenuVariantOption.extraResep] when [variantName] is given) and
  /// [inventory] unit purchase prices.
  double calculateHpp(
    List<InventoryItem> inventory, {
    Map<String, InventoryItem>? inventoryById,
    String? variantName,
  }) {
    final effectiveRecipe = effectiveRecipeForVariant(variantName);
    if (effectiveRecipe.isEmpty ||
        (inventory.isEmpty && inventoryById == null)) {
      return 0;
    }
    final invById = inventoryById ?? InventoryItem.buildLookupMap(inventory);
    double cost = 0;
    for (final ing in effectiveRecipe) {
      final inv = InventoryItem.findMatch(
        inventory,
        ing.inventoryItemId,
        lookupMap: invById,
        namaBahan: ing.namaBahan,
      );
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
  /// based on [resep], variant additive [MenuVariantOption.extraResep],
  /// variant Cup packaging, and [takeawayPackagingInventoryItemId] (checked
  /// only when [serviceType] is [ServiceType.takeaway]).
  int? maxServingsFromInventory(
    List<InventoryItem> inventory, {
    Map<String, InventoryItem>? inventoryById,
    ServiceType? serviceType,
    String? variantName,
  }) {
    if (!hasRecipe) {
      return null;
    }
    final invById = inventoryById ?? InventoryItem.buildLookupMap(inventory);

    int computeForCombo(
      List<RecipeIngredient> recipe,
      MenuVariantOption? variant,
    ) {
      final requiredById = <String, double>{};
      final nameById = <String, String>{};
      void addReq(String id, double qty, [String name = '']) {
        final clean = id.trim();
        if (clean.isEmpty || qty <= 0) return;
        requiredById[clean] = (requiredById[clean] ?? 0) + qty;
        if (name.trim().isNotEmpty) {
          nameById.putIfAbsent(clean, () => name.trim());
        }
      }

      for (final ing in recipe) {
        addReq(ing.inventoryItemId, ing.jumlahPakai, ing.namaBahan);
      }

      if (variant != null) {
        if (serviceType != null) {
          final p = variant.packagingForService(serviceType);
          if (p != null) addReq(p.inventoryItemId, p.qty, p.namaBahan);
        } else {
          final dine = variant.packagingForService(ServiceType.dineIn);
          if (dine != null) {
            addReq(dine.inventoryItemId, dine.qty, dine.namaBahan);
          }
          final take = variant.packagingForService(ServiceType.takeaway);
          if (take != null && take.inventoryItemId != dine?.inventoryItemId) {
            addReq(take.inventoryItemId, take.qty, take.namaBahan);
          }
        }
      }

      if (serviceType == ServiceType.takeaway && hasTakeawayPackaging) {
        addReq(
          takeawayPackagingInventoryItemId,
          takeawayPackagingQty,
          takeawayPackagingNamaBahan,
        );
      }

      if (requiredById.isEmpty) return 0;
      int? minServings;
      for (final entry in requiredById.entries) {
        final inv = InventoryItem.findMatch(
          inventory,
          entry.key,
          lookupMap: invById,
          namaBahan: nameById[entry.key] ?? '',
        );
        if (inv == null) return 0;
        final possible =
            (inv.stokSaatIni / entry.value).floor().clamp(0, 999999);
        if (minServings == null || possible < minServings) {
          minServings = possible;
        }
      }
      return minServings ?? 0;
    }

    final configuredVariants = variants ?? const <MenuVariantOption>[];
    final cleanVariant = variantName?.trim() ?? '';
    if (cleanVariant.isNotEmpty) {
      final matched = resolveVariantByName(cleanVariant);
      return computeForCombo(effectiveRecipeForVariant(cleanVariant), matched);
    }

    if (configuredVariants.isNotEmpty) {
      int best = 0;
      for (final v in configuredVariants) {
        final s = computeForCombo(effectiveRecipeForVariant(v.nama), v);
        if (s > best) best = s;
      }
      return best;
    }

    return computeForCombo(resep, null);
  }

  /// Calculates maximum servings orderable for a specific selection
  /// ([variantName], [selectedAddons], [serviceType]), checking:
  /// - base recipe + variant extra recipe & variant/takeaway packaging,
  /// - selected add-on ingredients (`Pilihan Wajib`, `addonGroups`, `customAddons`),
  /// - packaging on `Pilihan Wajib` options & `requiredCombinationRules`
  ///   (returns `0` when a matched combination rule is marked unavailable).
  int? maxServingsForSelection({
    required List<InventoryItem> inventory,
    Map<String, InventoryItem>? inventoryById,
    ServiceType? serviceType,
    String? variantName,
    List<String> selectedAddons = const [],
    List<AddonGroupTemplate> addonGroups = const [],
  }) {
    if (inventory.isEmpty) return null;
    final invById = inventoryById ?? InventoryItem.buildLookupMap(inventory);
    int? limit = maxServingsFromInventory(
      inventory,
      inventoryById: invById,
      serviceType: serviceType,
      variantName: variantName,
    );
    if (selectedAddons.isEmpty) return limit;

    final reqById = <String, double>{};
    final nameById = <String, String>{};
    void addExtra(String id, double qty, [String name = '']) {
      final clean = id.trim();
      if (clean.isEmpty || qty <= 0) return;
      reqById[clean] = (reqById[clean] ?? 0) + qty;
      if (name.trim().isNotEmpty) {
        nameById.putIfAbsent(clean, () => name.trim());
      }
    }

    final reqSelections = extractRequiredSelectionsFromAddons(selectedAddons);
    final matchedCombo = matchRequiredCombinationRule(reqSelections);
    if (matchedCombo != null && !matchedCombo.isAvailable) {
      return 0;
    }
    final comboPack = serviceType != null
        ? matchedCombo?.packagingForService(serviceType)
        : null;
    if (comboPack != null) {
      addExtra(comboPack.inventoryItemId, comboPack.qty, comboPack.namaBahan);
    }
    final comboGroupTitles = <String>{
      if (matchedCombo != null && comboPack != null)
        for (final g in requiredGroups ?? const <AddonGroupTemplate>[])
          if (matchedCombo.selections.keys.any(
            (k) => k.trim().toLowerCase() == g.groupId.trim().toLowerCase(),
          ))
            g.judul.trim().toLowerCase(),
    };

    final enabledGroupIds = addonGroupIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();
    final activeGroups = <AddonGroupTemplate>[
      ...(requiredGroups ?? const <AddonGroupTemplate>[]),
      for (final g in addonGroups)
        if (enabledGroupIds.contains(g.groupId.trim())) g,
    ];

    MenuAddonOption? matchOption(String rawLabel) {
      final lower = rawLabel.trim().toLowerCase();
      if (lower.isEmpty) return null;
      for (final g in activeGroups) {
        for (final opt in g.options) {
          if (g.selectionLabelFor(opt).toLowerCase() == lower) {
            return opt;
          }
        }
      }
      for (final opt in customAddons ?? const <MenuAddonOption>[]) {
        if (opt.nama.trim().toLowerCase() == lower) return opt;
      }
      for (final g in activeGroups) {
        for (final opt in g.options) {
          if (opt.nama.trim().toLowerCase() == lower) return opt;
        }
      }
      return null;
    }

    for (final chosen in selectedAddons) {
      final opt = matchOption(chosen);
      if (opt == null) continue;
      if (opt.hasInventoryLink) {
        addExtra(opt.inventoryItemId, opt.jumlahPakai, opt.namaBahan);
      }
      if (serviceType != null) {
        final colonIdx = chosen.indexOf(':');
        final groupTitle = colonIdx > 0
            ? chosen.substring(0, colonIdx).trim().toLowerCase()
            : '';
        if (comboPack == null || !comboGroupTitles.contains(groupTitle)) {
          final pack = opt.packagingForService(serviceType);
          if (pack != null) {
            addExtra(pack.inventoryItemId, pack.qty, pack.namaBahan);
          }
        }
      }
    }

    if (reqById.isEmpty) return limit;

    // Combine with base recipe & variant packaging so shared ingredients
    // (e.g. Beans in base recipe + Beans in Medium option) are summed cleanly.
    final totalById = Map<String, double>.from(reqById);
    final configuredVariants = variants ?? const <MenuVariantOption>[];
    final cleanVariant = variantName?.trim() ?? '';
    final matchedVariant = cleanVariant.isNotEmpty
        ? resolveVariantByName(cleanVariant)
        : (configuredVariants.isNotEmpty ? configuredVariants.first : null);
    for (final ing in effectiveRecipeForVariant(matchedVariant?.nama)) {
      final id = ing.inventoryItemId.trim();
      if (id.isEmpty || ing.jumlahPakai <= 0) continue;
      totalById[id] = (totalById[id] ?? 0) + ing.jumlahPakai;
      if (ing.namaBahan.trim().isNotEmpty) {
        nameById.putIfAbsent(id, () => ing.namaBahan.trim());
      }
    }
    if (matchedVariant != null && serviceType != null) {
      final vPack = matchedVariant.packagingForService(serviceType);
      if (vPack != null) {
        totalById[vPack.inventoryItemId] =
            (totalById[vPack.inventoryItemId] ?? 0) + vPack.qty;
        if (vPack.namaBahan.trim().isNotEmpty) {
          nameById.putIfAbsent(vPack.inventoryItemId, () => vPack.namaBahan);
        }
      }
    }
    if (serviceType == ServiceType.takeaway && hasTakeawayPackaging) {
      final id = takeawayPackagingInventoryItemId.trim();
      totalById[id] = (totalById[id] ?? 0) + takeawayPackagingQty;
      if (takeawayPackagingNamaBahan.trim().isNotEmpty) {
        nameById.putIfAbsent(id, () => takeawayPackagingNamaBahan.trim());
      }
    }

    for (final entry in totalById.entries) {
      final inv = InventoryItem.findMatch(
        inventory,
        entry.key,
        lookupMap: invById,
        namaBahan: nameById[entry.key] ?? '',
      );
      final cap = inv == null || entry.value <= 0
          ? 0
          : (inv.stokSaatIni / entry.value).floor();
      if (limit == null || cap < limit) {
        limit = cap;
      }
    }
    return limit;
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
    if (servings == null || servings <= 0) return false;
    return _hasOrderableEnforcedTempCombination(
      inventory,
      inventoryById: inventoryById,
      serviceType: serviceType,
    );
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
    final hasReqGroupsKey = map.containsKey('required_groups');
    final rawReqGroups = map['required_groups'] as List<dynamic>?;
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
      useDrinkOptions: map['use_drink_options'] as bool?,
      largeUpcharge: ((map['large_upcharge'] as num?) ?? 5000).toDouble(),
      variants: hasVariantsKey && rawVariants != null
          ? rawVariants
              .whereType<Map<String, dynamic>>()
              .map(MenuVariantOption.fromMap)
              .where((v) => v.nama.isNotEmpty)
              .toList()
          : null,
      requiredGroups: hasReqGroupsKey && rawReqGroups != null
          ? rawReqGroups
              .whereType<Map<String, dynamic>>()
              .map(AddonGroupTemplate.fromMap)
              .where((g) => g.judul.isNotEmpty && g.options.isNotEmpty)
              .toList()
          : null,
      requiredCombinationRules:
          (map['required_combination_rules'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(RequiredCombinationPackagingRule.fromMap)
              .where((r) => r.selections.isNotEmpty)
              .toList(),
      addonGroupIds: (map['addon_group_ids'] as List<dynamic>?)
              ?.whereType<String>()
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList() ??
          const <String>[],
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
      if (useDrinkOptions != null) 'use_drink_options': useDrinkOptions,
      'large_upcharge': largeUpcharge,
      if (variants != null)
        'variants': variants!.map((v) => v.toMap()).toList(),
      if (requiredGroups != null)
        'required_groups': requiredGroups!.map((g) => g.toMap()).toList(),
      if (requiredCombinationRules.isNotEmpty)
        'required_combination_rules':
            requiredCombinationRules.map((r) => r.toMap()).toList(),
      if (addonGroupIds.isNotEmpty) 'addon_group_ids': addonGroupIds,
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
    bool? useDrinkOptions,
    double? largeUpcharge,
    List<MenuVariantOption>? variants,
    List<AddonGroupTemplate>? requiredGroups,
    List<RequiredCombinationPackagingRule>? requiredCombinationRules,
    List<String>? addonGroupIds,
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
      useDrinkOptions: useDrinkOptions ?? this.useDrinkOptions,
      largeUpcharge: largeUpcharge ?? this.largeUpcharge,
      variants: variants ?? this.variants,
      requiredGroups: requiredGroups ?? this.requiredGroups,
      requiredCombinationRules:
          requiredCombinationRules ?? this.requiredCombinationRules,
      addonGroupIds: addonGroupIds ?? this.addonGroupIds,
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
