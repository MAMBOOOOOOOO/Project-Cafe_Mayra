import '../models/cafe_settings.dart';
import '../models/enums.dart';
import '../models/inventory_item.dart';
import '../models/menu_item.dart';
import '../models/order_model.dart';

/// Hasil validasi relasi sebelum penghapusan data dilakukan.
class RelationCheckResult {
  const RelationCheckResult({
    this.reasons = const [],
  });

  final List<String> reasons;

  bool get hasRelations => reasons.isNotEmpty;

  String get message => reasons.join('\n');
}

/// Kumpulan penjaga integritas relasi agar data yang masih dipakai
/// oleh entitas lain tidak dapat dihapus secara tidak sengaja.
class RelationGuards {
  const RelationGuards._();

  static String _formatPreview(List<String> items, {int limit = 4}) {
    if (items.isEmpty) return '';
    if (items.length <= limit) return items.join(', ');
    final head = items.take(limit).join(', ');
    return '$head, dan ${items.length - limit} lainnya';
  }

  /// Mengecek apakah bahan baku (`inventoryItemId`) masih dipakai oleh resep
  /// menu, kemasan varian cup, kemasan takeaway (bowl), atau add-on.
  static RelationCheckResult checkInventoryDelete({
    required String itemId,
    String sourceItemId = '',
    String branchId = '',
    String itemName = '',
    required List<MenuItemModel> menus,
    CafeSettings settings = const CafeSettings(),
  }) {
    if (itemId.trim().isEmpty) return const RelationCheckResult();

    final matchIds = <String>{
      itemId.trim(),
      if (sourceItemId.trim().isNotEmpty) sourceItemId.trim(),
    };

    final usedByMenus = menus.where((menu) {
      if (branchId.trim().isNotEmpty && !menu.isAvailableInBranch(branchId)) {
        return false;
      }
      final inRecipe = menu.resep.any(
        (ing) => matchIds.contains(ing.inventoryItemId.trim()),
      );
      final inVariant = (menu.variants ?? const []).any(
        (v) => v.referencedInventoryIds.any(matchIds.contains),
      );
      final inTakeaway =
          matchIds.contains(menu.takeawayPackagingInventoryItemId.trim());
      final inCustomAddon = (menu.customAddons ?? const []).any(
        (a) => matchIds.contains(a.inventoryItemId.trim()),
      );
      return inRecipe || inVariant || inTakeaway || inCustomAddon;
    }).toList();

    final usedByTemplateAddons = <String>[];
    for (final group in settings.addonGroups) {
      for (final opt in group.options) {
        if (matchIds.contains(opt.inventoryItemId.trim())) {
          usedByTemplateAddons.add('${group.judul}: ${opt.nama}');
        }
      }
    }
    for (final a in settings.allAddonTemplates) {
      if (matchIds.contains(a.inventoryItemId.trim())) {
        usedByTemplateAddons.add(a.nama);
      }
    }

    if (usedByMenus.isEmpty && usedByTemplateAddons.isEmpty) {
      return const RelationCheckResult();
    }

    final reasons = <String>[];
    final label = itemName.trim().isNotEmpty ? '"$itemName"' : 'ini';
    if (usedByMenus.isNotEmpty) {
      final menuNames = usedByMenus.map((m) => m.nama).toList();
      reasons.add(
        'Bahan baku $label masih dipakai di resep/kemasan/add-on ${usedByMenus.length} menu (${_formatPreview(menuNames)}). Hapus relasi dari menu terkait terlebih dahulu.',
      );
    }
    if (usedByTemplateAddons.isNotEmpty) {
      reasons.add(
        'Bahan baku $label masih dipakai di Template Add-On (${_formatPreview(usedByTemplateAddons)}). Lepas dari menu Add-On terlebih dahulu.',
      );
    }
    return RelationCheckResult(reasons: reasons);
  }

  /// Mengecek apakah produk menu (`menuId`) masih direferensikan oleh
  /// rak Beranda Customer atau pesanan/transaksi.
  static RelationCheckResult checkMenuDelete({
    required String menuId,
    String menuName = '',
    CafeSettings settings = const CafeSettings(),
    List<OrderModel> orders = const [],
  }) {
    if (menuId.trim().isEmpty) return const RelationCheckResult();

    final reasons = <String>[];
    final label = menuName.trim().isNotEmpty ? '"$menuName"' : 'ini';

    final linkedShelfNames = <String>[];
    final seenShelves = <String>{};
    void addShelf(String title) {
      final clean = title.trim().isEmpty ? 'Rak Beranda' : title.trim();
      if (seenShelves.add(clean.toLowerCase())) {
        linkedShelfNames.add(clean);
      }
    }

    for (final shelf in settings.resolveCustomerHomeShelves()) {
      if (shelf.menuIds.contains(menuId)) {
        addShelf(shelf.title);
      }
    }
    if (settings.customerSpecialMenuIds.contains(menuId)) {
      addShelf(settings.customerSpecialTitle);
    }
    if (settings.customerNewMenuIds.contains(menuId)) {
      addShelf(settings.customerNewTitle);
    }
    if (linkedShelfNames.isNotEmpty) {
      reasons.add(
        '• Masih terpasang di rak Beranda Customer: ${_formatPreview(linkedShelfNames)}.',
      );
    }

    final linkedOrders = orders
        .where((o) => o.items.any((item) => item.menuId == menuId))
        .toList();
    if (linkedOrders.isNotEmpty) {
      final activeCount = linkedOrders
          .where(
            (o) =>
                o.statusBayar != PaymentStatus.voided &&
                (o.statusPesanan == OrderStatus.menunggu ||
                    o.statusPesanan == OrderStatus.diproses),
          )
          .length;
      final orderLabels = linkedOrders
          .map(
            (o) => o.orderNumber.trim().isNotEmpty
                ? '#${o.orderNumber}'
                : o.orderId,
          )
          .toList();
      final detailActive = activeCount > 0 ? ' ($activeCount masih aktif diproses)' : '';
      reasons.add(
        '• Masih terhubung dengan ${linkedOrders.length} pesanan/transaksi$detailActive (${_formatPreview(orderLabels)}).',
      );
    }

    if (reasons.isEmpty) return const RelationCheckResult();
    return RelationCheckResult(
      reasons: [
        'Menu $label sedang memiliki relasi aktif dan tidak dapat dihapus:',
        ...reasons,
      ],
    );
  }

  /// Mengecek apakah transaksi/pesanan masih terikat dengan antrean barista aktif.
  static RelationCheckResult checkOrderDelete({
    required OrderModel order,
  }) {
    final reasons = <String>[];
    final orderLabel = order.orderNumber.trim().isNotEmpty
        ? '#${order.orderNumber}'
        : order.orderId;

    final isActiveBarista =
        order.statusBayar != PaymentStatus.voided &&
        (order.statusPesanan == OrderStatus.menunggu ||
            order.statusPesanan == OrderStatus.diproses);
    if (isActiveBarista) {
      reasons.add(
        '• Pesanan $orderLabel masih aktif di antrean barista (${order.statusPesanan.label}).',
      );
    }

    if (reasons.isEmpty) return const RelationCheckResult();
    return RelationCheckResult(
      reasons: [
        'Transaksi $orderLabel tidak dapat dihapus karena masih memiliki relasi aktif:',
        ...reasons,
      ],
    );
  }

  /// Mengecek apakah cabang masih memiliki relasi data (menu khusus cabang,
  /// bahan baku, atau pesanan/transaksi) atau merupakan satu-satunya cabang aktif.
  static RelationCheckResult checkBranchDelete({
    required String branchId,
    String branchName = '',
    required List<CafeBranch> branches,
    List<MenuItemModel> menus = const [],
    List<InventoryItem> inventory = const [],
    List<OrderModel> orders = const [],
    String defaultBranchId = 'cabang_utama',
  }) {
    final cleanId = branchId.trim();
    if (cleanId.isEmpty) return const RelationCheckResult();
    final label = branchName.trim().isNotEmpty ? '"$branchName"' : cleanId;
    final reasons = <String>[];

    if (branches.length <= 1) {
      reasons.add('• Minimal harus terdapat 1 cabang aktif di perusahaan.');
    }

    final linkedMenus =
        menus.where((m) => m.branchId.trim() == cleanId).toList();
    if (linkedMenus.isNotEmpty) {
      reasons.add(
        '• Masih terdapat ${linkedMenus.length} menu khusus cabang ini (${_formatPreview(linkedMenus.map((m) => m.nama).toList())}).',
      );
    }

    final linkedInventory = inventory
        .where(
          (i) => i.belongsToBranch(cleanId, defaultBranchId: defaultBranchId),
        )
        .toList();
    if (linkedInventory.isNotEmpty) {
      reasons.add(
        '• Masih terdapat ${linkedInventory.length} item stok bahan baku pada cabang ini.',
      );
    }

    final linkedOrders = orders
        .where(
          (o) => o.belongsToBranch(cleanId, defaultBranchId: defaultBranchId),
        )
        .toList();
    if (linkedOrders.isNotEmpty) {
      reasons.add(
        '• Masih terdapat ${linkedOrders.length} pesanan/transaksi yang tercatat pada cabang ini.',
      );
    }

    if (reasons.isEmpty) return const RelationCheckResult();
    return RelationCheckResult(
      reasons: [
        'Cabang $label tidak dapat dihapus karena masih memiliki relasi aktif:',
        ...reasons,
      ],
    );
  }

  /// Mengecek apakah gambar galeri masih dipakai oleh menu atau slide Layar ke-2.
  static RelationCheckResult checkMediaDelete({
    required String imageUrl,
    String imageName = '',
    List<MenuItemModel> menus = const [],
    CafeSettings settings = const CafeSettings(),
  }) {
    final cleanUrl = imageUrl.trim();
    if (cleanUrl.isEmpty) return const RelationCheckResult();

    final reasons = <String>[];
    final linkedMenus =
        menus.where((m) => m.gambarUrl.trim() == cleanUrl).toList();
    if (linkedMenus.isNotEmpty) {
      reasons.add(
        '• Masih dipakai oleh ${linkedMenus.length} menu (${_formatPreview(linkedMenus.map((m) => m.nama).toList())}).',
      );
    }

    final linkedSlides = settings.displayCustomSlides
        .where((s) => s.imageUrl.trim() == cleanUrl)
        .toList();
    if (linkedSlides.isNotEmpty) {
      reasons.add(
        '• Masih dipakai di ${linkedSlides.length} slide Layar ke-2 (${_formatPreview(linkedSlides.map((s) => s.title).toList())}).',
      );
    }

    final linkedCustomerBanners = settings.customerBanners
        .where((s) => s.imageUrl.trim() == cleanUrl)
        .toList();
    if (linkedCustomerBanners.isNotEmpty) {
      reasons.add(
        '• Masih dipakai di ${linkedCustomerBanners.length} banner Beranda Customer (${_formatPreview(linkedCustomerBanners.map((s) => s.title.trim().isNotEmpty ? s.title : 'Banner').toList())}).',
      );
    }

    if (reasons.isEmpty) return const RelationCheckResult();
    final label = imageName.trim().isNotEmpty ? '"$imageName"' : 'ini';
    return RelationCheckResult(
      reasons: [
        'Gambar $label tidak dapat dihapus dari database karena masih digunakan:',
        ...reasons,
      ],
    );
  }
}
