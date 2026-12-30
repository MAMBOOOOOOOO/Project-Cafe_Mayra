import 'package:flutter/material.dart';
import 'enums.dart';
import 'menu_item.dart';

/// Canonical keys for configurable Employees POS modules/features per role.
class PosFeatureKey {
  const PosFeatureKey._();

  static const String posCashier = 'pos_cashier';
  static const String baristaQueue = 'barista_queue';
  static const String menuCatalog = 'menu_catalog';
  static const String addonTemplates = 'addon_templates';
  static const String inventory = 'inventory';
  static const String mediaGallery = 'media_gallery';
  static const String transactions = 'transactions';
  static const String reports = 'reports';
  static const String aiAssistant = 'ai_assistant';
  static const String staff = 'staff';
  static const String customers = 'customers';
  static const String customerAppConfig = 'customer_app_config';
  static const String secondDisplayConfig = 'second_display_config';
  static const String settings = 'settings';

  static const List<String> all = [
    posCashier,
    baristaQueue,
    menuCatalog,
    addonTemplates,
    inventory,
    mediaGallery,
    transactions,
    reports,
    aiAssistant,
    staff,
    customers,
    customerAppConfig,
    secondDisplayConfig,
    settings,
  ];

  static const List<String> baristaDefaults = [
    posCashier,
    baristaQueue,
    transactions,
    customers,
  ];

  static const List<String> managerDefaults = all;
}

class PosFeatureDefinition {
  const PosFeatureDefinition({
    required this.key,
    required this.group,
    required this.label,
    required this.description,
    required this.icon,
  });

  final String key;
  final String group;
  final String label;
  final String description;
  final IconData icon;

  static const List<PosFeatureDefinition> catalog = [
    PosFeatureDefinition(
      key: PosFeatureKey.posCashier,
      group: 'Operasional',
      label: 'Kasir POS',
      description: 'Input pesanan walk-in, pembayaran, dan cetak struk kasir.',
      icon: Icons.point_of_sale_outlined,
    ),
    PosFeatureDefinition(
      key: PosFeatureKey.baristaQueue,
      group: 'Operasional',
      label: 'Antrean Customer',
      description: 'Pantau antrean minuman FIFO, checklist item, dan status selesai.',
      icon: Icons.format_list_numbered_rounded,
    ),
    PosFeatureDefinition(
      key: PosFeatureKey.menuCatalog,
      group: 'Menu & Stok',
      label: 'Katalog Menu',
      description: 'Kelola daftar produk, resep, varian, kemasan, dan diskon.',
      icon: Icons.menu_book_outlined,
    ),
    PosFeatureDefinition(
      key: PosFeatureKey.addonTemplates,
      group: 'Menu & Stok',
      label: 'Add-On',
      description: 'Atur grup add-on dan topping berulang untuk produk.',
      icon: Icons.tune_rounded,
    ),
    PosFeatureDefinition(
      key: PosFeatureKey.inventory,
      group: 'Menu & Stok',
      label: 'Stok',
      description: 'Kelola bahan baku, kemasan, restock, dan riwayat mutasi stok.',
      icon: Icons.inventory_2_outlined,
    ),
    PosFeatureDefinition(
      key: PosFeatureKey.mediaGallery,
      group: 'Menu & Stok',
      label: 'Lihat Foto',
      description: 'Upload dan kelola galeri foto produk di database server.',
      icon: Icons.photo_library_outlined,
    ),
    PosFeatureDefinition(
      key: PosFeatureKey.transactions,
      group: 'Keuangan',
      label: 'Riwayat Transaksi',
      description: 'Lihat riwayat pesanan harian, cetak ulang nota, dan PDF struk.',
      icon: Icons.receipt_long_outlined,
    ),
    PosFeatureDefinition(
      key: PosFeatureKey.reports,
      group: 'Keuangan',
      label: 'Laporan & HPP',
      description: 'Lihat omzet, HPP, laba kotor, grafik tren, dan export PDF/Excel.',
      icon: Icons.bar_chart_rounded,
    ),
    PosFeatureDefinition(
      key: PosFeatureKey.aiAssistant,
      group: 'Keuangan',
      label: 'Asisten AI',
      description: 'Chat AI Manager (Firebase AI Logic) untuk analisis omzet, HPP, stok & strategi kafe.',
      icon: Icons.auto_awesome_outlined,
    ),
    PosFeatureDefinition(
      key: PosFeatureKey.staff,
      group: 'Akun',
      label: 'Staff & Hak Akses',
      description: 'Lihat daftar akun staf serta kelola pendaftaran dan peran.',
      icon: Icons.manage_accounts_outlined,
    ),
    PosFeatureDefinition(
      key: PosFeatureKey.customers,
      group: 'Akun',
      label: 'Customer',
      description: 'Lihat daftar pelanggan terdaftar, total belanja, dan riwayatnya.',
      icon: Icons.people_outline_rounded,
    ),
    PosFeatureDefinition(
      key: PosFeatureKey.customerAppConfig,
      group: 'Pengaturan',
      label: 'Aplikasi Customer',
      description: 'Atur banner promo, rak Beranda, dan daftar cabang aplikasi.',
      icon: Icons.phone_iphone_rounded,
    ),
    PosFeatureDefinition(
      key: PosFeatureKey.secondDisplayConfig,
      group: 'Pengaturan',
      label: 'Layar ke-2 Kasir',
      description: 'Konfigurasi tampilan monitor pelanggan dan slide showcase.',
      icon: Icons.monitor_outlined,
    ),
    PosFeatureDefinition(
      key: PosFeatureKey.settings,
      group: 'Pengaturan',
      label: 'Pengaturan Kafe',
      description: 'Profil toko, pajak, metode pembayaran, custom struk, & printer.',
      icon: Icons.tune_outlined,
    ),
  ];
}

class CatalogCategoryIconOption {
  const CatalogCategoryIconOption({
    required this.key,
    required this.label,
    required this.icon,
  });

  final String key;
  final String label;
  final IconData icon;
}

class CatalogCategoryConfig {
  const CatalogCategoryConfig({
    required this.nama,
    this.useDrinkOptions = true,
    this.iconKey = defaultIconKey,
    this.colorValue = defaultColorValue,
  });

  static const String defaultIconKey = 'coffee';
  static const int defaultColorValue = 0xFFB8733B;

  static const List<CatalogCategoryIconOption> iconOptions = [
    CatalogCategoryIconOption(
      key: 'coffee',
      label: 'Kopi / Espresso',
      icon: Icons.coffee_outlined,
    ),
    CatalogCategoryIconOption(
      key: 'cup',
      label: 'Gelas Kafe / Es Kopi',
      icon: Icons.local_cafe_outlined,
    ),
    CatalogCategoryIconOption(
      key: 'tea',
      label: 'Teh & Matcha',
      icon: Icons.emoji_food_beverage_outlined,
    ),
    CatalogCategoryIconOption(
      key: 'bottle',
      label: 'Botol / Cold Brew',
      icon: Icons.local_drink_outlined,
    ),
    CatalogCategoryIconOption(
      key: 'bowl',
      label: 'Makanan',
      icon: Icons.ramen_dining_outlined,
    ),
    CatalogCategoryIconOption(
      key: 'bento',
      label: 'Box / Mentai',
      icon: Icons.lunch_dining_outlined,
    ),
    CatalogCategoryIconOption(
      key: 'cake',
      label: 'Cake & Pastry',
      icon: Icons.cake_outlined,
    ),
  ];

  static const List<int> colorPalette = [
    0xFFD45D79, // Rose Pink
    0xFF4F8A47, // Sage Green
    0xFFB8733B, // Caramel Brown
    0xFFD19A0A, // Mustard Gold
    0xFF3E8E85, // Teal
    0xFFC66C2D, // Warm Orange
    0xFF8362B8, // Soft Purple
    0xFF4F6FA8, // Slate Blue
  ];

  final String nama;
  final bool useDrinkOptions;
  final String iconKey;
  final int colorValue;

  static IconData resolveIcon(String key) {
    if (key == 'milk') return Icons.liquor_outlined;
    for (final option in iconOptions) {
      if (option.key == key) return option.icon;
    }
    return Icons.coffee_outlined;
  }

  static IconData fallbackIconForName(String kategori) {
    final lower = kategori.toLowerCase();
    if (lower.contains('makan') || lower.contains('rice')) {
      return Icons.ramen_dining_outlined;
    }
    if (lower.contains('mentai') || lower.contains('box')) {
      return Icons.lunch_dining_outlined;
    }
    if (lower.contains('snack') ||
        lower.contains('pastry') ||
        lower.contains('cake')) {
      return Icons.cake_outlined;
    }
    if (lower.contains('tea') ||
        lower.contains('matcha') ||
        lower.contains('refresh')) {
      return Icons.emoji_food_beverage_outlined;
    }
    if (lower.contains('botol') || lower.contains('cold')) {
      return Icons.local_drink_outlined;
    }
    return Icons.coffee_outlined;
  }

  IconData get iconData => resolveIcon(iconKey);
  Color get color => Color(colorValue);

  static const List<CatalogCategoryConfig> defaults = [
    CatalogCategoryConfig(
      nama: 'Signature Mayra',
      useDrinkOptions: true,
      iconKey: 'cup',
      colorValue: 0xFFB8733B,
    ),
    CatalogCategoryConfig(
      nama: 'Kopi Klasik',
      useDrinkOptions: true,
      iconKey: 'coffee',
      colorValue: 0xFFC66C2D,
    ),
    CatalogCategoryConfig(
      nama: 'Non-Kopi & Matcha',
      useDrinkOptions: true,
      iconKey: 'tea',
      colorValue: 0xFF4F8A47,
    ),
    CatalogCategoryConfig(
      nama: 'Tea & Refresher',
      useDrinkOptions: true,
      iconKey: 'bottle',
      colorValue: 0xFF3E8E85,
    ),
    CatalogCategoryConfig(
      nama: 'Makanan Berat',
      useDrinkOptions: false,
      iconKey: 'bowl',
      colorValue: 0xFFD45D79,
    ),
    CatalogCategoryConfig(
      nama: 'Snack & Pastry',
      useDrinkOptions: false,
      iconKey: 'cake',
      colorValue: 0xFFD19A0A,
    ),
  ];

  factory CatalogCategoryConfig.fromMap(Map<String, dynamic> map) {
    final rawIcon = ((map['icon_key'] as String?) ?? '').trim();
    final rawColor = map['color_value'];
    return CatalogCategoryConfig(
      nama: ((map['nama'] as String?) ?? '').trim(),
      useDrinkOptions: (map['use_drink_options'] as bool?) ?? true,
      iconKey: rawIcon.isEmpty ? defaultIconKey : rawIcon,
      colorValue: rawColor is num ? rawColor.toInt() : defaultColorValue,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'nama': nama,
      'use_drink_options': useDrinkOptions,
      'icon_key': iconKey,
      'color_value': colorValue,
    };
  }

  CatalogCategoryConfig copyWith({
    String? nama,
    bool? useDrinkOptions,
    String? iconKey,
    int? colorValue,
  }) {
    return CatalogCategoryConfig(
      nama: nama ?? this.nama,
      useDrinkOptions: useDrinkOptions ?? this.useDrinkOptions,
      iconKey: iconKey ?? this.iconKey,
      colorValue: colorValue ?? this.colorValue,
    );
  }
}

class DisplayCustomSlide {
  const DisplayCustomSlide({
    required this.id,
    this.badge = 'SPESIAL',
    required this.title,
    this.subtitle = '',
    required this.imageUrl,
    this.isActive = true,
  });

  final String id;
  final String badge;
  final String title;
  final String subtitle;
  final String imageUrl;
  final bool isActive;

  factory DisplayCustomSlide.fromMap(Map<String, dynamic> map) {
    return DisplayCustomSlide(
      id: (map['id'] as String?) ?? '',
      badge: (map['badge'] as String?) ?? 'SPESIAL',
      title: (map['title'] as String?) ?? '',
      subtitle: (map['subtitle'] as String?) ?? '',
      imageUrl: (map['image_url'] as String?) ?? '',
      isActive: (map['is_active'] as bool?) ?? true,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'badge': badge,
      'title': title,
      'subtitle': subtitle,
      'image_url': imageUrl,
      'is_active': isActive,
    };
  }

  DisplayCustomSlide copyWith({
    String? id,
    String? badge,
    String? title,
    String? subtitle,
    String? imageUrl,
    bool? isActive,
  }) {
    return DisplayCustomSlide(
      id: id ?? this.id,
      badge: badge ?? this.badge,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      imageUrl: imageUrl ?? this.imageUrl,
      isActive: isActive ?? this.isActive,
    );
  }
}

class TransferBankAccount {
  const TransferBankAccount({
    required this.bankName,
    required this.accountNumber,
    required this.accountHolder,
  });

  final String bankName;
  final String accountNumber;
  final String accountHolder;

  factory TransferBankAccount.fromMap(Map<String, dynamic> map) {
    return TransferBankAccount(
      bankName: ((map['bank_name'] as String?) ?? '').trim(),
      accountNumber: ((map['account_number'] as String?) ?? '').trim(),
      accountHolder: ((map['account_holder'] as String?) ?? '').trim(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'bank_name': bankName,
      'account_number': accountNumber,
      'account_holder': accountHolder,
    };
  }

  TransferBankAccount copyWith({
    String? bankName,
    String? accountNumber,
    String? accountHolder,
  }) {
    return TransferBankAccount(
      bankName: bankName ?? this.bankName,
      accountNumber: accountNumber ?? this.accountNumber,
      accountHolder: accountHolder ?? this.accountHolder,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is TransferBankAccount &&
        other.bankName == bankName &&
        other.accountNumber == accountNumber &&
        other.accountHolder == accountHolder;
  }

  @override
  int get hashCode => Object.hash(bankName, accountNumber, accountHolder);
}

class CafeBranch {
  const CafeBranch({
    required this.branchId,
    required this.nama,
    this.alamat = '',
    this.telepon = '',
    this.jamOperasional = '08.00 - 22.00 WIB',
    this.isOpen = true,
  });

  final String branchId;
  final String nama;
  final String alamat;
  final String telepon;
  final String jamOperasional;
  final bool isOpen;

  factory CafeBranch.fromMap(Map<String, dynamic> map) {
    return CafeBranch(
      branchId: (map['branch_id'] as String?) ?? '',
      nama: (map['nama'] as String?) ?? '',
      alamat: (map['alamat'] as String?) ?? '',
      telepon: (map['telepon'] as String?) ?? '',
      jamOperasional:
          (map['jam_operasional'] as String?) ?? '08.00 - 22.00 WIB',
      isOpen: (map['is_open'] as bool?) ?? true,
    );
  }

  Map<String, dynamic> toMap() => {
        'branch_id': branchId,
        'nama': nama,
        'alamat': alamat,
        'telepon': telepon,
        'jam_operasional': jamOperasional,
        'is_open': isOpen,
      };
}

class CustomerHomeShelf {
  static const String ruleManual = 'manual';
  static const String ruleSpecial = 'special';
  static const String ruleNew = 'new';

  const CustomerHomeShelf({
    required this.shelfId,
    required this.title,
    this.autoRule = ruleManual,
    this.menuIds = const [],
    this.isActive = true,
  });

  final String shelfId;
  final String title;
  final String autoRule;
  final List<String> menuIds;
  final bool isActive;

  factory CustomerHomeShelf.fromMap(Map<String, dynamic> map) {
    final rawRule =
        (map['auto_rule'] as String?)?.trim().toLowerCase() ?? ruleManual;
    final normalizedRule =
        rawRule == ruleSpecial || rawRule == ruleNew ? rawRule : ruleManual;
    return CustomerHomeShelf(
      shelfId: (map['shelf_id'] as String?)?.trim() ?? '',
      title: (map['title'] as String?)?.trim() ?? '',
      autoRule: normalizedRule,
      menuIds: (map['menu_ids'] as List<dynamic>?)
              ?.whereType<String>()
              .where((e) => e.trim().isNotEmpty)
              .toList() ??
          const <String>[],
      isActive: (map['is_active'] as bool?) ?? true,
    );
  }

  Map<String, dynamic> toMap() => {
        'shelf_id': shelfId,
        'title': title,
        'auto_rule': autoRule,
        'menu_ids': menuIds,
        'is_active': isActive,
      };

  CustomerHomeShelf copyWith({
    String? shelfId,
    String? title,
    String? autoRule,
    List<String>? menuIds,
    bool? isActive,
  }) {
    return CustomerHomeShelf(
      shelfId: shelfId ?? this.shelfId,
      title: title ?? this.title,
      autoRule: autoRule ?? this.autoRule,
      menuIds: menuIds ?? this.menuIds,
      isActive: isActive ?? this.isActive,
    );
  }
}

class CafeSettings {
  static const List<TransferBankAccount> defaultTransferAccounts = [
    TransferBankAccount(
      bankName: 'BCA',
      accountNumber: '000-000-000',
      accountHolder: 'Cafe Mayra',
    ),
  ];

  static const List<String> defaultSugarLevels = [
    'Normal',
    'Less Sugar',
    'No Sugar',
  ];

  static const List<String> defaultIceLevels = [
    'Normal',
    'Less Ice',
    'No Ice',
    'Hot',
  ];

  static const List<String> defaultQuickNotes = [
    'Tanpa Sedotan',
    'Pisah Es',
    'Hangat',
    'Kemasan Terpisah',
  ];

  static const List<String> defaultInventoryUnits = [
    'gram',
    'kg',
    'ml',
    'liter',
    'pcs',
    'pack',
    'botol',
    'sachet',
  ];

  const CafeSettings({
    this.namaKafe = 'Cafe Mayra',
    this.slogan = 'Ngopi santai, cerita panjang',
    this.alamat = 'Jl. Raya Cafe Mayra No. 12',
    this.telepon = '0812-3456-7890',
    this.headerStruk = 'Selamat Datang di Cafe Mayra',
    this.footerStruk = 'Terima kasih telah berkunjung!\nFollow IG @cafemayra',
    this.pajakPersen = 10.0,
    this.servicePersen = 0.0,
    this.tunaiEnabled = true,
    this.qrisEnabled = true,
    this.debitEnabled = true,
    this.kreditEnabled = true,
    this.qrisMerchantId = 'ID.CO.CAFEMAYRA.QRIS.001',
    this.qrisImageBase64 = '',
    this.transferAccounts = defaultTransferAccounts,
    this.paperSizeMm = 58,
    this.printMode = 'window',
    this.serialBaudRate = 9600,
    this.selectedPrinterName = '',
    this.printLogo = true,
    this.receiptLogoBase64 = '',
    this.receiptShowSlogan = true,
    this.receiptShowBranch = true,
    this.receiptShowPhone = true,
    this.receiptShowCustomizations = true,
    this.receiptShowWifi = false,
    this.receiptWifiName = '',
    this.receiptWifiPassword = '',
    this.receiptPromoText = '',
    this.autoPrintReceipt = true,
    this.enableSecondDisplay = true,
    this.managerVoidPin = '123456',
    this.carouselTransition = 'slide',
    this.carouselIntervalSeconds = 4,
    this.carouselTransitionDurationMs = 450,
    this.carouselAutoPlay = true,
    this.displayTitle = 'Produk Unggulan Hari Ini',
    this.displayWelcomeMessage =
        'Rincian pesanan & QRIS pembayaran akan muncul otomatis di layar ini saat kasir menginput pesanan.',
    this.displayShowShowcase = true,
    this.displayShowMenus = true,
    this.displayShowQrisConfirmButton = true,
    this.displayPromoteApp = true,
    this.displayCustomSlides = const [],
    this.customerShowBanner = true,
    this.customerBanners = const [],
    this.catalogCategories = CatalogCategoryConfig.defaults,
    this.branches = const [],
    this.customerSpecialTitle = 'Spesial Hari Ini',
    this.customerSpecialMenuIds = const [],
    this.customerNewTitle = 'Baru!',
    this.customerNewMenuIds = const [],
    this.customerHomeShelves = const [],
    this.customerHomeShelvesCustomized = false,
    this.addonGroups = const [],
    this.addonTemplates = const [],
    this.presetDrinkAddons = const [],
    this.presetFoodAddons = const [],
    this.sugarLevelOptions = defaultSugarLevels,
    this.iceLevelOptions = defaultIceLevels,
    this.quickNotePresets = defaultQuickNotes,
    this.inventoryUnits = defaultInventoryUnits,
    this.mediaBaseUrl = defaultMediaBaseUrl,
    this.mediaUploadUrl = defaultMediaUploadUrl,
    this.roleFeaturePermissions = const {},
  });

  static const String defaultMediaBaseUrl =
      'https://rajaantawijaya.my.id/project/cafe_mayra/demo/images/';
  static const String defaultMediaUploadUrl =
      'https://rajaantawijaya.my.id/project/cafe_mayra/demo/api/upload';

  final String namaKafe;
  final String slogan;
  final String alamat;
  final String telepon;
  final String headerStruk;
  final String footerStruk;
  final double pajakPersen;
  final double servicePersen;
  final bool tunaiEnabled;
  final bool qrisEnabled;
  final bool debitEnabled;
  final bool kreditEnabled;
  final String qrisMerchantId;
  final String qrisImageBase64;
  final List<TransferBankAccount> transferAccounts;
  final int paperSizeMm;
  final String printMode;
  final int serialBaudRate;
  final String selectedPrinterName;
  final bool printLogo;
  final String receiptLogoBase64;
  final bool receiptShowSlogan;
  final bool receiptShowBranch;
  final bool receiptShowPhone;
  final bool receiptShowCustomizations;
  final bool receiptShowWifi;
  final String receiptWifiName;
  final String receiptWifiPassword;
  final String receiptPromoText;
  final bool autoPrintReceipt;
  final bool enableSecondDisplay;
  final String managerVoidPin;
  final String carouselTransition;
  final int carouselIntervalSeconds;
  final int carouselTransitionDurationMs;
  final bool carouselAutoPlay;
  final String displayTitle;
  final String displayWelcomeMessage;
  final bool displayShowShowcase;
  final bool displayShowMenus;
  final bool displayShowQrisConfirmButton;
  final bool displayPromoteApp;
  final List<DisplayCustomSlide> displayCustomSlides;
  final bool customerShowBanner;
  final List<DisplayCustomSlide> customerBanners;
  final List<CatalogCategoryConfig> catalogCategories;
  final List<CafeBranch> branches;
  final String customerSpecialTitle;
  final List<String> customerSpecialMenuIds;
  final String customerNewTitle;
  final List<String> customerNewMenuIds;
  final List<CustomerHomeShelf> customerHomeShelves;
  final bool customerHomeShelvesCustomized;
  final List<AddonGroupTemplate> addonGroups;
  final List<MenuAddonOption> addonTemplates;
  final List<MenuAddonOption> presetDrinkAddons;
  final List<MenuAddonOption> presetFoodAddons;
  final List<String> sugarLevelOptions;
  final List<String> iceLevelOptions;
  final List<String> quickNotePresets;
  final List<String> inventoryUnits;
  final String mediaBaseUrl;
  final String mediaUploadUrl;

  /// Optional per-role feature allowlist keyed by `UserRole.value`
  /// (`'barista'`, `'manager'`). Admin always retains full access.
  final Map<String, List<String>> roleFeaturePermissions;

  static Set<String> defaultFeaturesForRole(UserRole role) {
    switch (role) {
      case UserRole.admin:
        return Set<String>.from(PosFeatureKey.all);
      case UserRole.manager:
        return Set<String>.from(PosFeatureKey.managerDefaults);
      case UserRole.barista:
        return Set<String>.from(PosFeatureKey.baristaDefaults);
      case UserRole.customer:
        return const <String>{};
    }
  }

  /// Resolves the active set of POS feature keys that [role] may access.
  Set<String> allowedFeaturesForRole(UserRole role) {
    if (role == UserRole.admin) return Set<String>.from(PosFeatureKey.all);
    if (role == UserRole.customer) return const <String>{};
    final override = roleFeaturePermissions[role.value];
    if (override == null) return defaultFeaturesForRole(role);
    return override.where(PosFeatureKey.all.contains).toSet();
  }

  bool roleCanAccessFeature(UserRole role, String featureKey) {
    return allowedFeaturesForRole(role).contains(featureKey);
  }

  bool hasCustomRoleFeatures(UserRole role) {
    if (role == UserRole.admin || role == UserRole.customer) return false;
    return roleFeaturePermissions.containsKey(role.value);
  }

  CafeSettings withRoleFeatures(UserRole role, Iterable<String> featureKeys) {
    if (role == UserRole.admin || role == UserRole.customer) return this;
    final clean = PosFeatureKey.all
        .where((k) => featureKeys.contains(k))
        .toList(growable: false);
    final next = Map<String, List<String>>.from(roleFeaturePermissions);
    next[role.value] = clean;
    return copyWith(roleFeaturePermissions: next);
  }

  CafeSettings resetRoleFeatures(UserRole role) {
    if (!roleFeaturePermissions.containsKey(role.value)) return this;
    final next = Map<String, List<String>>.from(roleFeaturePermissions)
      ..remove(role.value);
    return copyWith(roleFeaturePermissions: next);
  }

  String resolveMediaImageUrl(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return '';
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('data:image/') ||
        lower.startsWith('asset:')) {
      return trimmed;
    }
    final rawBase = mediaBaseUrl.trim().isNotEmpty
        ? mediaBaseUrl.trim()
        : defaultMediaBaseUrl;
    final normalizedBase = rawBase.endsWith('/') ? rawBase : '$rawBase/';
    final cleanFile = trimmed.replaceFirst(RegExp(r'^/+'), '');
    return '$normalizedBase$cleanFile';
  }

  /// Daftar lengkap Template Add-On kafe (unik berdasarkan nama) yang dapat
  /// dinyalakan/dimatikan pada setiap produk.
  List<MenuAddonOption> get allAddonTemplates {
    final result = <MenuAddonOption>[];
    final seen = <String>{};
    for (final addon in [
      ...addonTemplates,
      ...presetDrinkAddons,
      ...presetFoodAddons,
    ]) {
      final key = addon.nama.trim().toLowerCase();
      if (key.isEmpty) continue;
      if (seen.add(key)) {
        result.add(addon);
      }
    }
    return result;
  }

  /// Mengembalikan `true` jika [menu] boleh menampilkan opsi khusus minuman
  /// (terutama fallback ukuran Cup untuk data menu lama).
  bool menuUsesDrinkOptions(MenuItemModel menu) {
    if (menu.useDrinkOptions != null) return menu.useDrinkOptions!;
    final cats = menu.resolvedCategories;
    if (cats.isEmpty) return true;
    if (cats.any((c) => !categoryUsesDrinkOptions(c))) {
      return false;
    }
    return cats.any(categoryUsesDrinkOptions);
  }

  /// Mengembalikan daftar Grup Add-On aktif untuk [menu] sesuai `addonGroupIds`
  /// yang dinyalakan pada produk, menjaga urutan dari [addonGroups] dan
  /// mengunci opsi temperatur jika nama menu secara eksplisit `Iced` atau `Hot`.
  List<AddonGroupTemplate> resolveAddonGroupsForMenu(MenuItemModel menu) {
    final resolved = <AddonGroupTemplate>[];
    for (final group in menu.requiredGroups ?? const <AddonGroupTemplate>[]) {
      final validOptions = menu.filterOptionsForTemperature(group);
      if (group.judul.trim().isNotEmpty && validOptions.isNotEmpty) {
        resolved.add(
          group.copyWith(
            allowMultiple: false,
            isRequired: true,
            showAtTop: true,
            options: validOptions,
          ),
        );
      }
    }
    if (menu.addonGroupIds.isNotEmpty && addonGroups.isNotEmpty) {
      final enabled = menu.addonGroupIds
          .map((id) => id.trim())
          .where((id) => id.isNotEmpty)
          .toSet();
      if (enabled.isNotEmpty) {
        for (final g in addonGroups) {
          if (!enabled.contains(g.groupId.trim())) continue;
          final validOptions = menu.filterOptionsForTemperature(g);
          if (validOptions.isNotEmpty) {
            resolved.add(g.copyWith(options: validOptions));
          }
        }
      }
    }
    return resolved;
  }

  /// Mengembalikan daftar Add-On lepas (non-grup) efektif untuk [menu].
  /// Tidak ada add-on otomatis berdasarkan kategori; hanya add-on yang
  /// diaktifkan atau ditambahkan secara eksplisit pada produk.
  List<MenuAddonOption> resolveAddonsForMenu(MenuItemModel menu) {
    return menu.customAddons ?? const [];
  }

  /// Mencocokkan label add-on terpilih (baik format grup `"Judul: Opsi"` maupun
  /// nama opsi polos untuk add-on lepas/lama) ke [MenuAddonOption] pada [menu].
  MenuAddonOption? matchSelectedAddonOption(
    MenuItemModel menu,
    String selectedLabel,
  ) {
    final lower = selectedLabel.trim().toLowerCase();
    if (lower.isEmpty) return null;

    // 1) Exact match against active add-on groups ("Judul: Nama Opsi")
    final groups = resolveAddonGroupsForMenu(menu);
    for (final g in groups) {
      for (final opt in g.options) {
        if (g.selectionLabelFor(opt).toLowerCase() == lower) {
          return opt;
        }
      }
    }

    // 2) Match against standalone custom add-ons on the menu
    for (final opt in resolveAddonsForMenu(menu)) {
      if (opt.nama.trim().toLowerCase() == lower) {
        return opt;
      }
    }

    // 3) Fallback: plain option name inside active groups (legacy orders)
    for (final g in groups) {
      for (final opt in g.options) {
        if (opt.nama.trim().toLowerCase() == lower) {
          return opt;
        }
      }
    }

    return null;
  }

  /// Mengembalikan susunan rak Beranda Aplikasi Customer secara dinamis.
  /// Jika manager belum mengkustomisasi daftar rak (`!customerHomeShelvesCustomized`),
  /// fallback otomatis memakai 2 rak bawaan (`customerSpecialTitle` & `customerNewTitle`).
  List<CustomerHomeShelf> resolveCustomerHomeShelves() {
    if (customerHomeShelvesCustomized || customerHomeShelves.isNotEmpty) {
      return customerHomeShelves;
    }
    return [
      CustomerHomeShelf(
        shelfId: 'shelf_special',
        title: customerSpecialTitle,
        autoRule: customerSpecialMenuIds.isNotEmpty
            ? CustomerHomeShelf.ruleManual
            : CustomerHomeShelf.ruleSpecial,
        menuIds: customerSpecialMenuIds,
      ),
      CustomerHomeShelf(
        shelfId: 'shelf_new',
        title: customerNewTitle,
        autoRule: customerNewMenuIds.isNotEmpty
            ? CustomerHomeShelf.ruleManual
            : CustomerHomeShelf.ruleNew,
        menuIds: customerNewMenuIds,
      ),
    ];
  }

  /// Mengembalikan daftar menu untuk satu [CustomerHomeShelf] tertentu.
  List<MenuItemModel> resolveItemsForShelf(
    CustomerHomeShelf shelf,
    List<MenuItemModel> all, {
    List<MenuItemModel> priorItems = const [],
  }) {
    if (!shelf.isActive || all.isEmpty) return const [];
    if (shelf.menuIds.isNotEmpty) {
      final byId = {for (final m in all) m.menuId: m};
      final picked = <MenuItemModel>[];
      for (final id in shelf.menuIds) {
        final item = byId[id];
        if (item != null) picked.add(item);
      }
      if (picked.isNotEmpty) return picked.take(12).toList();
    }
    final available = all.where((m) => m.isAvailable).toList();
    final source = available.isNotEmpty ? available : all;
    if (shelf.autoRule == CustomerHomeShelf.ruleSpecial) {
      final highlighted = source
          .where((m) =>
              m.hasAnyDiscount ||
              (m.labelVisual.isNotEmpty &&
                  !m.labelVisual.toLowerCase().contains('baru')))
          .toList();
      if (highlighted.isNotEmpty) {
        return highlighted.take(8).toList();
      }
      return source.take((source.length / 2).ceil().clamp(1, 6)).toList();
    }
    if (shelf.autoRule == CustomerHomeShelf.ruleNew) {
      final priorIds = priorItems.map((m) => m.menuId).toSet();
      final taggedNew = source
          .where((m) => m.labelVisual.toLowerCase().contains('baru'))
          .toList();
      final rest = source.where((m) => !priorIds.contains(m.menuId)).toList();
      final combined = <MenuItemModel>[
        ...taggedNew,
        ...rest.where((m) => !taggedNew.any((n) => n.menuId == m.menuId)),
      ];
      return combined.take(8).toList();
    }
    return const [];
  }

  /// Mengembalikan daftar menu untuk rak pertama Beranda Aplikasi Customer.
  List<MenuItemModel> resolveCustomerSpecialMenus(List<MenuItemModel> all) {
    if (all.isEmpty) return const [];
    if (customerSpecialMenuIds.isNotEmpty) {
      final byId = {for (final m in all) m.menuId: m};
      final picked = <MenuItemModel>[];
      for (final id in customerSpecialMenuIds) {
        final item = byId[id];
        if (item != null) picked.add(item);
      }
      if (picked.isNotEmpty) return picked.take(12).toList();
    }
    final available = all.where((m) => m.isAvailable).toList();
    final source = available.isNotEmpty ? available : all;
    final highlighted = source
        .where((m) =>
            m.hasAnyDiscount ||
            (m.labelVisual.isNotEmpty &&
                !m.labelVisual.toLowerCase().contains('baru')))
        .toList();
    if (highlighted.isNotEmpty) {
      return highlighted.take(8).toList();
    }
    return source.take((source.length / 2).ceil().clamp(1, 6)).toList();
  }

  /// Mengembalikan daftar menu untuk rak kedua Beranda Aplikasi Customer.
  List<MenuItemModel> resolveCustomerNewMenus(
    List<MenuItemModel> all,
    List<MenuItemModel> specials,
  ) {
    if (all.isEmpty) return const [];
    if (customerNewMenuIds.isNotEmpty) {
      final byId = {for (final m in all) m.menuId: m};
      final picked = <MenuItemModel>[];
      for (final id in customerNewMenuIds) {
        final item = byId[id];
        if (item != null) picked.add(item);
      }
      if (picked.isNotEmpty) return picked.take(12).toList();
    }
    final available = all.where((m) => m.isAvailable).toList();
    final source = available.isNotEmpty ? available : all;
    final specialIds = specials.map((m) => m.menuId).toSet();
    final taggedNew = source
        .where((m) => m.labelVisual.toLowerCase().contains('baru'))
        .toList();
    final rest = source.where((m) => !specialIds.contains(m.menuId)).toList();
    final combined = <MenuItemModel>[
      ...taggedNew,
      ...rest.where((m) => !taggedNew.any((n) => n.menuId == m.menuId)),
    ];
    return combined.take(8).toList();
  }

  /// Mengembalikan daftar banner aktif untuk Beranda Aplikasi Customer.
  /// Menggunakan [customerBanners] jika diatur, atau fallback ke [displayCustomSlides].
  List<DisplayCustomSlide> resolveCustomerBanners({bool activeOnly = true}) {
    final source =
        customerBanners.isNotEmpty ? customerBanners : displayCustomSlides;
    if (!activeOnly) return source;
    return source
        .where(
          (s) =>
              s.isActive &&
              (s.title.trim().isNotEmpty || s.imageUrl.trim().isNotEmpty),
        )
        .toList();
  }

  /// Mengembalikan daftar cabang aktif perusahaan. Secara default berawal dari 1 cabang utama.
  List<CafeBranch> resolveBranches() {
    if (branches.isNotEmpty) return branches;
    return [
      CafeBranch(
        branchId: 'cabang_utama',
        nama: namaKafe.trim().isNotEmpty ? namaKafe.trim() : 'Cafe Mayra',
        alamat: alamat.trim(),
        telepon: telepon.trim(),
      ),
    ];
  }

  String get primaryBranchId => resolveBranches().first.branchId;

  CafeBranch resolveBranchById(String? branchId) {
    final all = resolveBranches();
    final clean = (branchId ?? '').trim();
    if (clean.isNotEmpty) {
      for (final b in all) {
        if (b.branchId == clean) return b;
      }
    }
    return all.first;
  }

  List<String> resolveCatalogCategories([
    Iterable<String> existingMenuCategories = const [],
  ]) {
    final result = <String>[];
    final seenLower = <String>{};

    void addCategory(String raw) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return;
      final key = trimmed.toLowerCase();
      if (seenLower.add(key)) {
        result.add(trimmed);
      }
    }

    for (final cat in catalogCategories) {
      addCategory(cat.nama);
    }
    for (final cat in existingMenuCategories) {
      addCategory(cat);
    }
    if (result.isEmpty) {
      for (final cat in CatalogCategoryConfig.defaults) {
        addCategory(cat.nama);
      }
    }
    return result;
  }

  CatalogCategoryConfig? configForCategory(String categoryName) {
    final target = categoryName.trim().toLowerCase();
    for (final cat in catalogCategories) {
      if (cat.nama.trim().toLowerCase() == target) {
        return cat;
      }
    }
    for (final cat in CatalogCategoryConfig.defaults) {
      if (cat.nama.trim().toLowerCase() == target) {
        return cat;
      }
    }
    return null;
  }

  IconData iconForCategory(String categoryName) {
    return configForCategory(categoryName)?.iconData ??
        CatalogCategoryConfig.fallbackIconForName(categoryName);
  }

  Color colorForCategory(String categoryName) {
    return configForCategory(categoryName)?.color ??
        const Color(CatalogCategoryConfig.defaultColorValue);
  }

  /// Menentukan ikon fallback placeholder yang akurat untuk [menu] berdasarkan
  /// nama & tipe minuman/makanan (agar minuman cokelat tidak memakai ikon teh hijau).
  IconData iconForMenu(MenuItemModel menu) {
    final lower = menu.nama.trim().toLowerCase();
    if (lower.contains('choco') ||
        lower.contains('cokelat') ||
        lower.contains('coklat') ||
        lower.contains('cocoa') ||
        lower.contains('milo')) {
      return Icons.local_cafe_outlined;
    }
    if (lower.contains('matcha') ||
        lower.contains('tea') ||
        lower.contains('teh') ||
        lower.contains('taro') ||
        lower.contains('earl grey') ||
        lower.contains('chamomile')) {
      return Icons.emoji_food_beverage_outlined;
    }
    if (lower.contains('yuzu') ||
        lower.contains('lemon') ||
        lower.contains('lychee') ||
        lower.contains('leci') ||
        lower.contains('berry') ||
        lower.contains('strawberry') ||
        lower.contains('mango') ||
        lower.contains('soda') ||
        lower.contains('squash') ||
        lower.contains('sparkling') ||
        lower.contains('juice') ||
        lower.contains('jus') ||
        lower.contains('cold brew')) {
      return Icons.local_drink_outlined;
    }
    if (lower.contains('espresso') ||
        lower.contains('americano') ||
        lower.contains('latte') ||
        lower.contains('cappuccino') ||
        lower.contains('macchiato') ||
        lower.contains('mocha') ||
        lower.contains('kopi') ||
        lower.contains('coffee') ||
        lower.contains('aren')) {
      return Icons.coffee_outlined;
    }
    return iconForCategory(menu.kategori);
  }

  /// Menentukan aksen warna fallback placeholder yang sesuai dengan tipe [menu].
  Color colorForMenu(MenuItemModel menu) {
    final lower = menu.nama.trim().toLowerCase();
    if (lower.contains('choco') ||
        lower.contains('cokelat') ||
        lower.contains('coklat') ||
        lower.contains('cocoa') ||
        lower.contains('milo')) {
      return const Color(0xFF6B3E26);
    }
    if (lower.contains('matcha')) {
      return const Color(0xFF3E7C59);
    }
    if (lower.contains('tea') || lower.contains('teh')) {
      return const Color(0xFF4B7F52);
    }
    if (lower.contains('yuzu') ||
        lower.contains('lemon') ||
        lower.contains('mango')) {
      return const Color(0xFFD47A2A);
    }
    if (lower.contains('berry') ||
        lower.contains('strawberry') ||
        lower.contains('lychee')) {
      return const Color(0xFFC2546A);
    }
    if (lower.contains('cold brew')) {
      return const Color(0xFF6E4328);
    }
    if (lower.contains('espresso') ||
        lower.contains('americano') ||
        lower.contains('latte') ||
        lower.contains('cappuccino') ||
        lower.contains('macchiato') ||
        lower.contains('mocha') ||
        lower.contains('kopi') ||
        lower.contains('coffee')) {
      return const Color(0xFFBA6E38);
    }
    return colorForCategory(menu.kategori);
  }

  bool categoryUsesDrinkOptions(String categoryName) {
    final target = categoryName.trim().toLowerCase();
    for (final cat in catalogCategories) {
      if (cat.nama.trim().toLowerCase() == target) {
        return cat.useDrinkOptions;
      }
    }
    return !(target.contains('makan') ||
        target.contains('snack') ||
        target.contains('pastry') ||
        target.contains('roti') ||
        target.contains('kue') ||
        target.contains('food') ||
        target.contains('bowl') ||
        target.contains('bento') ||
        target.contains('mentai') ||
        target.contains('nasi') ||
        target.contains('rice') ||
        target.contains('pasta') ||
        target.contains('mie') ||
        target.contains('cemilan') ||
        target.contains('dessert') ||
        target.contains('waffle') ||
        target.contains('sandwich') ||
        target.contains('burger') ||
        target.contains('donburi') ||
        target.contains('toast') ||
        target.contains('cake') ||
        target.contains('salad') ||
        target.contains('steak'));
  }

  factory CafeSettings.fromMap(Map<String, dynamic> map) {
    final rawSlides = map['display_custom_slides'] as List<dynamic>? ?? const [];
    final rawCustomerBanners =
        map['customer_banners'] as List<dynamic>? ?? const [];
    final rawCategories = map['catalog_categories'] as List<dynamic>?;
    final parsedCategories = rawCategories
            ?.whereType<Map<String, dynamic>>()
            .map(CatalogCategoryConfig.fromMap)
            .where((c) => c.nama.isNotEmpty)
            .toList() ??
        const <CatalogCategoryConfig>[];
    final rawBranches = map['branches'] as List<dynamic>?;
    final parsedBranches = rawBranches
            ?.whereType<Map<String, dynamic>>()
            .map(CafeBranch.fromMap)
            .where((b) => b.nama.trim().isNotEmpty)
            .toList() ??
        const <CafeBranch>[];
    final hasCustomShelvesField = map.containsKey('customer_home_shelves');
    final rawShelves = map['customer_home_shelves'] as List<dynamic>?;
    final parsedShelves = rawShelves
            ?.whereType<Map<String, dynamic>>()
            .map(CustomerHomeShelf.fromMap)
            .where((s) => s.title.isNotEmpty || s.menuIds.isNotEmpty)
            .toList() ??
        const <CustomerHomeShelf>[];
    final customizedShelvesFlag =
        (map['customer_home_shelves_customized'] as bool?) ??
            (hasCustomShelvesField && parsedShelves.isNotEmpty);
    List<MenuAddonOption> parseAddonList(
      String key,
      List<MenuAddonOption> fallback,
    ) {
      if (!map.containsKey(key) || map[key] is! List<dynamic>) {
        return fallback;
      }
      return (map[key] as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(MenuAddonOption.fromMap)
          .where((a) => a.nama.isNotEmpty)
          .toList();
    }

    List<String> parseStringOptions(String key, List<String> fallback) {
      if (!map.containsKey(key) || map[key] is! List<dynamic>) {
        return fallback;
      }
      return (map[key] as List<dynamic>)
          .whereType<String>()
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    final rawAccounts = map['transfer_accounts'] as List<dynamic>?;
    final parsedAccounts = rawAccounts
            ?.whereType<Map<String, dynamic>>()
            .map(TransferBankAccount.fromMap)
            .toList() ??
        CafeSettings.defaultTransferAccounts;
    return CafeSettings(
      namaKafe: (map['nama_kafe'] as String?) ?? 'Cafe Mayra',
      slogan:
          (map['slogan'] as String?) ?? 'Ngopi santai, cerita panjang',
      alamat: (map['alamat'] as String?) ?? 'Jl. Raya Cafe Mayra No. 12',
      telepon: (map['telepon'] as String?) ?? '0812-3456-7890',
      headerStruk:
          (map['header_struk'] as String?) ?? 'Selamat Datang di Cafe Mayra',
      footerStruk: (map['footer_struk'] as String?) ??
          'Terima kasih telah berkunjung!\nFollow IG @cafemayra',
      pajakPersen: ((map['pajak_persen'] as num?) ?? 10.0).toDouble(),
      servicePersen: ((map['service_persen'] as num?) ?? 0.0).toDouble(),
      tunaiEnabled: (map['tunai_enabled'] as bool?) ?? true,
      qrisEnabled: (map['qris_enabled'] as bool?) ?? true,
      debitEnabled: (map['debit_enabled'] as bool?) ?? true,
      kreditEnabled: (map['kredit_enabled'] as bool?) ?? true,
      qrisMerchantId:
          (map['qris_merchant_id'] as String?) ?? 'ID.CO.CAFEMAYRA.QRIS.001',
      qrisImageBase64: (map['qris_image_base64'] as String?) ?? '',
      transferAccounts: parsedAccounts,
      paperSizeMm: ((map['paper_size_mm'] as num?) ?? 58).toInt(),
      printMode: (map['print_mode'] as String?) ?? 'window',
      serialBaudRate: ((map['serial_baud_rate'] as num?) ?? 9600).toInt(),
      selectedPrinterName: (map['selected_printer_name'] as String?) ?? '',
      printLogo: (map['print_logo'] as bool?) ?? true,
      receiptLogoBase64: (map['receipt_logo_base64'] as String?) ?? '',
      receiptShowSlogan: (map['receipt_show_slogan'] as bool?) ?? true,
      receiptShowBranch: (map['receipt_show_branch'] as bool?) ?? true,
      receiptShowPhone: (map['receipt_show_phone'] as bool?) ?? true,
      receiptShowCustomizations:
          (map['receipt_show_customizations'] as bool?) ?? true,
      receiptShowWifi: (map['receipt_show_wifi'] as bool?) ?? false,
      receiptWifiName: (map['receipt_wifi_name'] as String?) ?? '',
      receiptWifiPassword: (map['receipt_wifi_password'] as String?) ?? '',
      receiptPromoText: (map['receipt_promo_text'] as String?) ?? '',
      autoPrintReceipt: (map['auto_print_receipt'] as bool?) ?? true,
      enableSecondDisplay: (map['enable_second_display'] as bool?) ?? true,
      managerVoidPin: (map['manager_void_pin'] as String?) ?? '123456',
      carouselTransition:
          (map['carousel_transition'] as String?) ?? 'slide',
      carouselIntervalSeconds:
          ((map['carousel_interval_seconds'] as num?) ?? 4).toInt().clamp(2, 15),
      carouselTransitionDurationMs:
          ((map['carousel_transition_duration_ms'] as num?) ?? 450)
              .toInt()
              .clamp(200, 1200),
      carouselAutoPlay: (map['carousel_auto_play'] as bool?) ?? true,
      displayTitle: (map['display_title'] as String?) ??
          'Produk Unggulan Hari Ini',
      displayWelcomeMessage: (map['display_welcome_message'] as String?) ??
          'Rincian pesanan & QRIS pembayaran akan muncul otomatis di layar ini saat kasir menginput pesanan.',
      displayShowShowcase: (map['display_show_showcase'] as bool?) ?? true,
      displayShowMenus: (map['display_show_menus'] as bool?) ?? true,
      displayShowQrisConfirmButton:
          (map['display_show_qris_confirm_button'] as bool?) ?? true,
      displayPromoteApp: (map['display_promote_app'] as bool?) ?? true,
      displayCustomSlides: rawSlides
          .whereType<Map<String, dynamic>>()
          .map(DisplayCustomSlide.fromMap)
          .toList(),
      customerShowBanner: (map['customer_show_banner'] as bool?) ?? true,
      customerBanners: rawCustomerBanners
          .whereType<Map<String, dynamic>>()
          .map(DisplayCustomSlide.fromMap)
          .toList(),
      catalogCategories: parsedCategories.isEmpty
          ? CatalogCategoryConfig.defaults
          : parsedCategories,
      branches: parsedBranches,
      customerSpecialTitle:
          (map['customer_special_title'] as String?)?.trim().isNotEmpty == true
              ? (map['customer_special_title'] as String).trim()
              : 'Spesial Hari Ini',
      customerSpecialMenuIds:
          (map['customer_special_menu_ids'] as List<dynamic>?)
                  ?.whereType<String>()
                  .where((e) => e.trim().isNotEmpty)
                  .toList() ??
              const <String>[],
      customerNewTitle:
          (map['customer_new_title'] as String?)?.trim().isNotEmpty == true
              ? (map['customer_new_title'] as String).trim()
              : 'Baru!',
      customerNewMenuIds: (map['customer_new_menu_ids'] as List<dynamic>?)
              ?.whereType<String>()
              .where((e) => e.trim().isNotEmpty)
              .toList() ??
          const <String>[],
      customerHomeShelves: parsedShelves,
      customerHomeShelvesCustomized: customizedShelvesFlag,
      addonGroups: (map['addon_groups'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(AddonGroupTemplate.fromMap)
              .where((g) => g.judul.isNotEmpty)
              .toList() ??
          const <AddonGroupTemplate>[],
      addonTemplates: () {
        if (map.containsKey('addon_templates')) {
          return parseAddonList('addon_templates', const []);
        }
        // Graceful migration from legacy preset lists: keep only items that
        // were actually linked to an inventory item (skip unlinked defaults).
        final legacyDrink = parseAddonList('preset_drink_addons', const []);
        final legacyFood = parseAddonList('preset_food_addons', const []);
        final merged = <MenuAddonOption>[];
        final seen = <String>{};
        for (final addon in [...legacyDrink, ...legacyFood]) {
          if (!addon.hasInventoryLink) continue;
          final key = addon.nama.trim().toLowerCase();
          if (key.isNotEmpty && seen.add(key)) {
            merged.add(addon);
          }
        }
        return merged;
      }(),
      presetDrinkAddons: map.containsKey('addon_templates')
          ? const []
          : parseAddonList('preset_drink_addons', const [])
              .where((a) => a.hasInventoryLink)
              .toList(),
      presetFoodAddons: map.containsKey('addon_templates')
          ? const []
          : parseAddonList('preset_food_addons', const [])
              .where((a) => a.hasInventoryLink)
              .toList(),
      sugarLevelOptions: parseStringOptions(
        'sugar_level_options',
        defaultSugarLevels,
      ),
      iceLevelOptions: parseStringOptions(
        'ice_level_options',
        defaultIceLevels,
      ),
      quickNotePresets: parseStringOptions(
        'quick_note_presets',
        defaultQuickNotes,
      ),
      inventoryUnits: () {
        final parsed = parseStringOptions(
          'inventory_units',
          defaultInventoryUnits,
        );
        return parsed.isEmpty ? defaultInventoryUnits : parsed;
      }(),
      mediaBaseUrl: (map['media_base_url'] as String?)?.trim().isNotEmpty ==
              true
          ? (map['media_base_url'] as String).trim()
          : defaultMediaBaseUrl,
      mediaUploadUrl: (map['media_upload_url'] as String?)?.trim().isNotEmpty ==
              true
          ? (map['media_upload_url'] as String).trim()
          : defaultMediaUploadUrl,
      roleFeaturePermissions: () {
        final raw = map['role_feature_permissions'];
        if (raw is! Map) return const <String, List<String>>{};
        final parsed = <String, List<String>>{};
        raw.forEach((key, value) {
          final roleKey = key.toString().trim().toLowerCase();
          if (roleKey != UserRole.barista.value &&
              roleKey != UserRole.manager.value) {
            return;
          }
          if (value is List) {
            parsed[roleKey] = value
                .whereType<String>()
                .map((e) => e.trim())
                .where(PosFeatureKey.all.contains)
                .toSet()
                .toList();
          }
        });
        return parsed;
      }(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'nama_kafe': namaKafe,
      'slogan': slogan,
      'alamat': alamat,
      'telepon': telepon,
      'header_struk': headerStruk,
      'footer_struk': footerStruk,
      'pajak_persen': pajakPersen,
      'service_persen': servicePersen,
      'tunai_enabled': tunaiEnabled,
      'qris_enabled': qrisEnabled,
      'debit_enabled': debitEnabled,
      'kredit_enabled': kreditEnabled,
      'qris_merchant_id': qrisMerchantId,
      'qris_image_base64': qrisImageBase64,
      'transfer_accounts': transferAccounts.map((a) => a.toMap()).toList(),
      'paper_size_mm': paperSizeMm,
      'print_mode': printMode,
      'serial_baud_rate': serialBaudRate,
      'selected_printer_name': selectedPrinterName,
      'print_logo': printLogo,
      'receipt_logo_base64': receiptLogoBase64,
      'receipt_show_slogan': receiptShowSlogan,
      'receipt_show_branch': receiptShowBranch,
      'receipt_show_phone': receiptShowPhone,
      'receipt_show_customizations': receiptShowCustomizations,
      'receipt_show_wifi': receiptShowWifi,
      'receipt_wifi_name': receiptWifiName,
      'receipt_wifi_password': receiptWifiPassword,
      'receipt_promo_text': receiptPromoText,
      'auto_print_receipt': autoPrintReceipt,
      'enable_second_display': enableSecondDisplay,
      'manager_void_pin': managerVoidPin,
      'carousel_transition': carouselTransition,
      'carousel_interval_seconds': carouselIntervalSeconds,
      'carousel_transition_duration_ms': carouselTransitionDurationMs,
      'carousel_auto_play': carouselAutoPlay,
      'display_title': displayTitle,
      'display_welcome_message': displayWelcomeMessage,
      'display_show_showcase': displayShowShowcase,
      'display_show_menus': displayShowMenus,
      'display_show_qris_confirm_button': displayShowQrisConfirmButton,
      'display_promote_app': displayPromoteApp,
      'display_custom_slides':
          displayCustomSlides.map((s) => s.toMap()).toList(),
      'customer_show_banner': customerShowBanner,
      'customer_banners': customerBanners.map((s) => s.toMap()).toList(),
      'catalog_categories':
          catalogCategories.map((c) => c.toMap()).toList(),
      'branches': branches.map((b) => b.toMap()).toList(),
      'customer_special_title': customerSpecialTitle,
      'customer_special_menu_ids': customerSpecialMenuIds,
      'customer_new_title': customerNewTitle,
      'customer_new_menu_ids': customerNewMenuIds,
      'customer_home_shelves':
          customerHomeShelves.map((s) => s.toMap()).toList(),
      'customer_home_shelves_customized': customerHomeShelvesCustomized,
      'addon_groups': addonGroups.map((g) => g.toMap()).toList(),
      'addon_templates': addonTemplates.map((a) => a.toMap()).toList(),
      'preset_drink_addons': presetDrinkAddons.map((a) => a.toMap()).toList(),
      'preset_food_addons': presetFoodAddons.map((a) => a.toMap()).toList(),
      'sugar_level_options': sugarLevelOptions,
      'ice_level_options': iceLevelOptions,
      'quick_note_presets': quickNotePresets,
      'inventory_units': inventoryUnits,
      'media_base_url': mediaBaseUrl,
      'media_upload_url': mediaUploadUrl,
      'role_feature_permissions': roleFeaturePermissions,
    };
  }

  CafeSettings copyWith({
    String? namaKafe,
    String? slogan,
    String? alamat,
    String? telepon,
    String? headerStruk,
    String? footerStruk,
    double? pajakPersen,
    double? servicePersen,
    bool? tunaiEnabled,
    bool? qrisEnabled,
    bool? debitEnabled,
    bool? kreditEnabled,
    String? qrisMerchantId,
    String? qrisImageBase64,
    List<TransferBankAccount>? transferAccounts,
    int? paperSizeMm,
    String? printMode,
    int? serialBaudRate,
    String? selectedPrinterName,
    bool? printLogo,
    String? receiptLogoBase64,
    bool? receiptShowSlogan,
    bool? receiptShowBranch,
    bool? receiptShowPhone,
    bool? receiptShowCustomizations,
    bool? receiptShowWifi,
    String? receiptWifiName,
    String? receiptWifiPassword,
    String? receiptPromoText,
    bool? autoPrintReceipt,
    bool? enableSecondDisplay,
    String? managerVoidPin,
    String? carouselTransition,
    int? carouselIntervalSeconds,
    int? carouselTransitionDurationMs,
    bool? carouselAutoPlay,
    String? displayTitle,
    String? displayWelcomeMessage,
    bool? displayShowShowcase,
    bool? displayShowMenus,
    bool? displayShowQrisConfirmButton,
    bool? displayPromoteApp,
    List<DisplayCustomSlide>? displayCustomSlides,
    bool? customerShowBanner,
    List<DisplayCustomSlide>? customerBanners,
    List<CatalogCategoryConfig>? catalogCategories,
    List<CafeBranch>? branches,
    String? customerSpecialTitle,
    List<String>? customerSpecialMenuIds,
    String? customerNewTitle,
    List<String>? customerNewMenuIds,
    List<CustomerHomeShelf>? customerHomeShelves,
    bool? customerHomeShelvesCustomized,
    List<AddonGroupTemplate>? addonGroups,
    List<MenuAddonOption>? addonTemplates,
    List<MenuAddonOption>? presetDrinkAddons,
    List<MenuAddonOption>? presetFoodAddons,
    List<String>? sugarLevelOptions,
    List<String>? iceLevelOptions,
    List<String>? quickNotePresets,
    List<String>? inventoryUnits,
    String? mediaBaseUrl,
    String? mediaUploadUrl,
    Map<String, List<String>>? roleFeaturePermissions,
  }) {
    return CafeSettings(
      namaKafe: namaKafe ?? this.namaKafe,
      slogan: slogan ?? this.slogan,
      alamat: alamat ?? this.alamat,
      telepon: telepon ?? this.telepon,
      headerStruk: headerStruk ?? this.headerStruk,
      footerStruk: footerStruk ?? this.footerStruk,
      pajakPersen: pajakPersen ?? this.pajakPersen,
      servicePersen: servicePersen ?? this.servicePersen,
      tunaiEnabled: tunaiEnabled ?? this.tunaiEnabled,
      qrisEnabled: qrisEnabled ?? this.qrisEnabled,
      debitEnabled: debitEnabled ?? this.debitEnabled,
      kreditEnabled: kreditEnabled ?? this.kreditEnabled,
      qrisMerchantId: qrisMerchantId ?? this.qrisMerchantId,
      qrisImageBase64: qrisImageBase64 ?? this.qrisImageBase64,
      transferAccounts: transferAccounts ?? this.transferAccounts,
      paperSizeMm: paperSizeMm ?? this.paperSizeMm,
      printMode: printMode ?? this.printMode,
      serialBaudRate: serialBaudRate ?? this.serialBaudRate,
      selectedPrinterName: selectedPrinterName ?? this.selectedPrinterName,
      printLogo: printLogo ?? this.printLogo,
      receiptLogoBase64: receiptLogoBase64 ?? this.receiptLogoBase64,
      receiptShowSlogan: receiptShowSlogan ?? this.receiptShowSlogan,
      receiptShowBranch: receiptShowBranch ?? this.receiptShowBranch,
      receiptShowPhone: receiptShowPhone ?? this.receiptShowPhone,
      receiptShowCustomizations:
          receiptShowCustomizations ?? this.receiptShowCustomizations,
      receiptShowWifi: receiptShowWifi ?? this.receiptShowWifi,
      receiptWifiName: receiptWifiName ?? this.receiptWifiName,
      receiptWifiPassword: receiptWifiPassword ?? this.receiptWifiPassword,
      receiptPromoText: receiptPromoText ?? this.receiptPromoText,
      autoPrintReceipt: autoPrintReceipt ?? this.autoPrintReceipt,
      enableSecondDisplay: enableSecondDisplay ?? this.enableSecondDisplay,
      managerVoidPin: managerVoidPin ?? this.managerVoidPin,
      carouselTransition: carouselTransition ?? this.carouselTransition,
      carouselIntervalSeconds:
          carouselIntervalSeconds ?? this.carouselIntervalSeconds,
      carouselTransitionDurationMs:
          carouselTransitionDurationMs ?? this.carouselTransitionDurationMs,
      carouselAutoPlay: carouselAutoPlay ?? this.carouselAutoPlay,
      displayTitle: displayTitle ?? this.displayTitle,
      displayWelcomeMessage:
          displayWelcomeMessage ?? this.displayWelcomeMessage,
      displayShowShowcase: displayShowShowcase ?? this.displayShowShowcase,
      displayShowMenus: displayShowMenus ?? this.displayShowMenus,
      displayShowQrisConfirmButton:
          displayShowQrisConfirmButton ?? this.displayShowQrisConfirmButton,
      displayPromoteApp: displayPromoteApp ?? this.displayPromoteApp,
      displayCustomSlides: displayCustomSlides ?? this.displayCustomSlides,
      customerShowBanner: customerShowBanner ?? this.customerShowBanner,
      customerBanners: customerBanners ?? this.customerBanners,
      catalogCategories: catalogCategories ?? this.catalogCategories,
      branches: branches ?? this.branches,
      customerSpecialTitle: customerSpecialTitle ?? this.customerSpecialTitle,
      customerSpecialMenuIds:
          customerSpecialMenuIds ?? this.customerSpecialMenuIds,
      customerNewTitle: customerNewTitle ?? this.customerNewTitle,
      customerNewMenuIds: customerNewMenuIds ?? this.customerNewMenuIds,
      customerHomeShelves: customerHomeShelves ?? this.customerHomeShelves,
      customerHomeShelvesCustomized:
          customerHomeShelvesCustomized ?? this.customerHomeShelvesCustomized,
      addonGroups: addonGroups ?? this.addonGroups,
      addonTemplates: addonTemplates ?? this.addonTemplates,
      presetDrinkAddons: presetDrinkAddons ?? this.presetDrinkAddons,
      presetFoodAddons: presetFoodAddons ?? this.presetFoodAddons,
      sugarLevelOptions: sugarLevelOptions ?? this.sugarLevelOptions,
      iceLevelOptions: iceLevelOptions ?? this.iceLevelOptions,
      quickNotePresets: quickNotePresets ?? this.quickNotePresets,
      inventoryUnits: inventoryUnits ?? this.inventoryUnits,
      mediaBaseUrl: mediaBaseUrl ?? this.mediaBaseUrl,
      mediaUploadUrl: mediaUploadUrl ?? this.mediaUploadUrl,
      roleFeaturePermissions:
          roleFeaturePermissions ?? this.roleFeaturePermissions,
    );
  }
}
