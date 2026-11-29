import 'package:flutter/material.dart';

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
    CatalogCategoryIconOption(
      key: 'gift',
      label: 'Bundling / Paket',
      icon: Icons.card_giftcard_outlined,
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
    if (lower.contains('bundling') || lower.contains('paket')) {
      return Icons.card_giftcard_outlined;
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
    CatalogCategoryConfig(
      nama: 'Paket Bundling',
      useDrinkOptions: true,
      iconKey: 'gift',
      colorValue: 0xFF8362B8,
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

class OrderChannelOption {
  const OrderChannelOption({
    required this.name,
    required this.colorValue,
  });

  final String name;
  final int colorValue;
  Color get color => Color(colorValue);
}

class OrderChannelGroup {
  const OrderChannelGroup({
    required this.title,
    required this.options,
  });

  final String title;
  final List<OrderChannelOption> options;
}

class OrderChannelCatalog {
  static const List<String> defaultActive = [
    'Direct',
    'GoFood',
    'GrabFood',
    'ShopeeFood',
  ];

  static const List<OrderChannelGroup> groups = [
    OrderChannelGroup(
      title: 'LANGSUNG & CHAT',
      options: [
        OrderChannelOption(name: 'Direct', colorValue: 0xFF7B6D65),
        OrderChannelOption(name: 'WhatsApp', colorValue: 0xFF22C55E),
        OrderChannelOption(name: 'Instagram', colorValue: 0xFFDB2777),
        OrderChannelOption(name: 'Facebook', colorValue: 0xFF2563EB),
        OrderChannelOption(name: 'TikTok', colorValue: 0xFF18181B),
        OrderChannelOption(name: 'Website', colorValue: 0xFF475569),
        OrderChannelOption(name: 'Telepon', colorValue: 0xFF8B5E3C),
      ],
    ),
    OrderChannelGroup(
      title: 'OJEK ONLINE',
      options: [
        OrderChannelOption(name: 'GoFood', colorValue: 0xFF16A34A),
        OrderChannelOption(name: 'GrabFood', colorValue: 0xFF15803D),
        OrderChannelOption(name: 'ShopeeFood', colorValue: 0xFFEA580C),
        OrderChannelOption(name: 'Maxim Food', colorValue: 0xFFEAB308),
      ],
    ),
    OrderChannelGroup(
      title: 'MARKETPLACE',
      options: [
        OrderChannelOption(name: 'Shopee', colorValue: 0xFFEA580C),
        OrderChannelOption(name: 'Tokopedia', colorValue: 0xFF16A34A),
        OrderChannelOption(name: 'TikTok Shop', colorValue: 0xFF18181B),
        OrderChannelOption(name: 'Lazada', colorValue: 0xFF1E3A8A),
        OrderChannelOption(name: 'Blibli', colorValue: 0xFF0284C7),
      ],
    ),
    OrderChannelGroup(
      title: 'KURIR INSTAN',
      options: [
        OrderChannelOption(name: 'GoSend', colorValue: 0xFF16A34A),
        OrderChannelOption(name: 'GrabExpress', colorValue: 0xFF15803D),
        OrderChannelOption(name: 'Shopee Express', colorValue: 0xFFEA580C),
        OrderChannelOption(name: 'Maxim', colorValue: 0xFFEAB308),
        OrderChannelOption(name: 'Lalamove', colorValue: 0xFFF97316),
        OrderChannelOption(name: 'Paxel', colorValue: 0xFF7C3AED),
        OrderChannelOption(name: 'Kurir toko', colorValue: 0xFF7B6D65),
      ],
    ),
    OrderChannelGroup(
      title: 'EKSPEDISI',
      options: [
        OrderChannelOption(name: 'JNE', colorValue: 0xFF1D4ED8),
        OrderChannelOption(name: 'J&T Express', colorValue: 0xFFDC2626),
        OrderChannelOption(name: 'SiCepat', colorValue: 0xFFB91C1C),
        OrderChannelOption(name: 'Lion Parcel', colorValue: 0xFFE11D48),
        OrderChannelOption(name: 'AnterAja', colorValue: 0xFF7C3AED),
        OrderChannelOption(name: 'Pos Indonesia', colorValue: 0xFFEA580C),
        OrderChannelOption(name: 'Ninja Xpress', colorValue: 0xFFBE123C),
        OrderChannelOption(name: 'ID Express', colorValue: 0xFFDC2626),
        OrderChannelOption(name: 'TIKI', colorValue: 0xFF1E40AF),
        OrderChannelOption(name: 'Wahana', colorValue: 0xFF166534),
        OrderChannelOption(name: 'SAP Express', colorValue: 0xFFE11D48),
      ],
    ),
  ];

  static Color colorForName(String name) {
    final target = name.trim().toLowerCase();
    for (final g in groups) {
      for (final opt in g.options) {
        if (opt.name.toLowerCase() == target) return opt.color;
      }
    }
    return const Color(0xFFB8733B);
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
    this.selectedPrinterName = '',
    this.printLogo = true,
    this.autoPrintReceipt = true,
    this.themeId = 'kopi_senja',
    this.activeOrderChannels = OrderChannelCatalog.defaultActive,
    this.customOrderChannels = const [],
    this.managerVoidPin = '123456',
    this.carouselTransition = 'slide',
    this.carouselIntervalSeconds = 4,
    this.carouselTransitionDurationMs = 450,
    this.carouselAutoPlay = true,
    this.displayTitle = 'Produk Unggulan & Promo Hari Ini',
    this.displayWelcomeMessage =
        'Rincian pesanan & QRIS pembayaran akan muncul otomatis di layar ini saat kasir menginput pesanan.',
    this.displayShowShowcase = true,
    this.displayShowPromos = true,
    this.displayShowMenus = true,
    this.displayShowQrisConfirmButton = true,
    this.displayPromoteApp = true,
    this.displayCustomSlides = const [],
    this.catalogCategories = CatalogCategoryConfig.defaults,
  });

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
  final String selectedPrinterName;
  final bool printLogo;
  final bool autoPrintReceipt;
  final String themeId;
  final List<String> activeOrderChannels;
  final List<String> customOrderChannels;
  final String managerVoidPin;
  final String carouselTransition;
  final int carouselIntervalSeconds;
  final int carouselTransitionDurationMs;
  final bool carouselAutoPlay;
  final String displayTitle;
  final String displayWelcomeMessage;
  final bool displayShowShowcase;
  final bool displayShowPromos;
  final bool displayShowMenus;
  final bool displayShowQrisConfirmButton;
  final bool displayPromoteApp;
  final List<DisplayCustomSlide> displayCustomSlides;
  final List<CatalogCategoryConfig> catalogCategories;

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
        target.contains('food'));
  }

  factory CafeSettings.fromMap(Map<String, dynamic> map) {
    final rawSlides = map['display_custom_slides'] as List<dynamic>? ?? const [];
    final rawCategories = map['catalog_categories'] as List<dynamic>?;
    final parsedCategories = rawCategories
            ?.whereType<Map<String, dynamic>>()
            .map(CatalogCategoryConfig.fromMap)
            .where((c) => c.nama.isNotEmpty)
            .toList() ??
        const <CatalogCategoryConfig>[];
    final rawAccounts = map['transfer_accounts'] as List<dynamic>?;
    final parsedAccounts = rawAccounts
            ?.whereType<Map<String, dynamic>>()
            .map(TransferBankAccount.fromMap)
            .toList() ??
        CafeSettings.defaultTransferAccounts;
    final rawActiveChannels = map['active_order_channels'] as List<dynamic>?;
    final parsedActiveChannels = rawActiveChannels
            ?.whereType<String>()
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList() ??
        OrderChannelCatalog.defaultActive;
    final rawCustomChannels = map['custom_order_channels'] as List<dynamic>?;
    final parsedCustomChannels = rawCustomChannels
            ?.whereType<String>()
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];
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
      selectedPrinterName: (map['selected_printer_name'] as String?) ?? '',
      printLogo: (map['print_logo'] as bool?) ?? true,
      autoPrintReceipt: (map['auto_print_receipt'] as bool?) ?? true,
      themeId: (map['theme_id'] as String?) ?? 'kopi_senja',
      activeOrderChannels: parsedActiveChannels.isEmpty
          ? const ['Direct']
          : parsedActiveChannels,
      customOrderChannels: parsedCustomChannels,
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
          'Produk Unggulan & Promo Hari Ini',
      displayWelcomeMessage: (map['display_welcome_message'] as String?) ??
          'Rincian pesanan & QRIS pembayaran akan muncul otomatis di layar ini saat kasir menginput pesanan.',
      displayShowShowcase: (map['display_show_showcase'] as bool?) ?? true,
      displayShowPromos: (map['display_show_promos'] as bool?) ?? true,
      displayShowMenus: (map['display_show_menus'] as bool?) ?? true,
      displayShowQrisConfirmButton:
          (map['display_show_qris_confirm_button'] as bool?) ?? true,
      displayPromoteApp: (map['display_promote_app'] as bool?) ?? true,
      displayCustomSlides: rawSlides
          .whereType<Map<String, dynamic>>()
          .map(DisplayCustomSlide.fromMap)
          .toList(),
      catalogCategories: parsedCategories.isEmpty
          ? CatalogCategoryConfig.defaults
          : parsedCategories,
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
      'selected_printer_name': selectedPrinterName,
      'print_logo': printLogo,
      'auto_print_receipt': autoPrintReceipt,
      'theme_id': themeId,
      'active_order_channels': activeOrderChannels,
      'custom_order_channels': customOrderChannels,
      'manager_void_pin': managerVoidPin,
      'carousel_transition': carouselTransition,
      'carousel_interval_seconds': carouselIntervalSeconds,
      'carousel_transition_duration_ms': carouselTransitionDurationMs,
      'carousel_auto_play': carouselAutoPlay,
      'display_title': displayTitle,
      'display_welcome_message': displayWelcomeMessage,
      'display_show_showcase': displayShowShowcase,
      'display_show_promos': displayShowPromos,
      'display_show_menus': displayShowMenus,
      'display_show_qris_confirm_button': displayShowQrisConfirmButton,
      'display_promote_app': displayPromoteApp,
      'display_custom_slides':
          displayCustomSlides.map((s) => s.toMap()).toList(),
      'catalog_categories':
          catalogCategories.map((c) => c.toMap()).toList(),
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
    String? selectedPrinterName,
    bool? printLogo,
    bool? autoPrintReceipt,
    String? themeId,
    List<String>? activeOrderChannels,
    List<String>? customOrderChannels,
    String? managerVoidPin,
    String? carouselTransition,
    int? carouselIntervalSeconds,
    int? carouselTransitionDurationMs,
    bool? carouselAutoPlay,
    String? displayTitle,
    String? displayWelcomeMessage,
    bool? displayShowShowcase,
    bool? displayShowPromos,
    bool? displayShowMenus,
    bool? displayShowQrisConfirmButton,
    bool? displayPromoteApp,
    List<DisplayCustomSlide>? displayCustomSlides,
    List<CatalogCategoryConfig>? catalogCategories,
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
      selectedPrinterName: selectedPrinterName ?? this.selectedPrinterName,
      printLogo: printLogo ?? this.printLogo,
      autoPrintReceipt: autoPrintReceipt ?? this.autoPrintReceipt,
      themeId: themeId ?? this.themeId,
      activeOrderChannels: activeOrderChannels ?? this.activeOrderChannels,
      customOrderChannels: customOrderChannels ?? this.customOrderChannels,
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
      displayShowPromos: displayShowPromos ?? this.displayShowPromos,
      displayShowMenus: displayShowMenus ?? this.displayShowMenus,
      displayShowQrisConfirmButton:
          displayShowQrisConfirmButton ?? this.displayShowQrisConfirmButton,
      displayPromoteApp: displayPromoteApp ?? this.displayPromoteApp,
      displayCustomSlides: displayCustomSlides ?? this.displayCustomSlides,
      catalogCategories: catalogCategories ?? this.catalogCategories,
    );
  }
}
