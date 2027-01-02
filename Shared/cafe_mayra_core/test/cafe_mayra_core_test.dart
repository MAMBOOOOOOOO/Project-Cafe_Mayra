import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('OrderCalculator', () {
    test('calculates subtotal, discount, tax, service, and change accurately', () {
      const settings = CafeSettings(pajakPersen: 10, servicePersen: 5);
      const items = [
        OrderItem(
          menuId: 'm1',
          namaMenu: 'Es Kopi Susu Mayra',
          hargaSatuan: 22000,
          qty: 2,
        ),
        OrderItem(
          menuId: 'm2',
          namaMenu: 'Butter Croissant',
          hargaSatuan: 24000,
          qty: 1,
        ),
      ];

      final totals = OrderCalculator.calculateTotals(
        items: items,
        settings: settings,
        diskon: 8000,
      );

      expect(totals.subtotal, 68000);
      expect(totals.diskon, 8000);
      expect(totals.pajak, 6000);
      expect(totals.biayaLayanan, 3000);
      expect(totals.totalHarga, 69000);
      expect(
        OrderCalculator.calculateChange(
          totalHarga: totals.totalHarga,
          uangDiterima: 100000,
        ),
        31000,
      );
      expect(
        OrderCalculator.calculateChange(
          totalHarga: totals.totalHarga,
          uangDiterima: 50000,
        ),
        0,
      );
    });

    test('rounds cash change UP to next Rp 500 multiple', () {
      expect(
        OrderCalculator.calculateRawChange(
          totalHarga: 27750,
          uangDiterima: 30000,
        ),
        2250,
      );
      expect(
        OrderCalculator.calculateChange(
          totalHarga: 27750,
          uangDiterima: 30000,
        ),
        2500,
      );
      expect(
        OrderCalculator.calculateChange(
          totalHarga: 27900,
          uangDiterima: 30000,
        ),
        2500,
      );
      expect(
        OrderCalculator.calculateChange(
          totalHarga: 27800,
          uangDiterima: 28000,
        ),
        500,
      );
      expect(
        OrderCalculator.calculateChange(
          totalHarga: 27500,
          uangDiterima: 30000,
        ),
        2500,
      );
      expect(
        OrderCalculator.calculateChange(
          totalHarga: 27750,
          uangDiterima: 30000,
          roundTo500: false,
        ),
        2250,
      );
    });

    test('formats order number as TRX-Tanggal-Tahun-AntrianHarian', () {
      final dt = DateTime(2026, 11, 29, 1, 5);
      expect(OrderCalculator.generateOrderNumber(dt, 1), 'TRX-2911-2026-001');
      expect(OrderCalculator.generateOrderNumber(dt, 12), 'TRX-2911-2026-012');
      expect(
        OrderCalculator.generateOrderNumber(dt, 105),
        'TRX-2911-2026-105',
      );
    });

    test('rounds cash totals to nearest Rp 500 and suggests valid denominations', () {
      expect(OrderCalculator.roundCashTotal(66600), 66500);
      expect(OrderCalculator.roundCashTotal(66800), 67000);
      expect(OrderCalculator.roundCashTotal(22000), 22000);
      expect(OrderCalculator.roundCashTotal(200), 500);
      expect(OrderCalculator.roundCashTotal(0), 0);

      expect(
        OrderCalculator.smartCashSuggestions(66500),
        [66500, 67000, 70000, 100000, 200000],
      );
      expect(
        OrderCalculator.smartCashSuggestions(18000),
        [18000, 20000, 50000, 100000, 200000],
      );
      expect(
        OrderCalculator.smartCashSuggestions(50000),
        [50000, 100000, 200000, 500000],
      );
    });
  });

  group('RBAC UserRole permissions', () {
    test('customer cannot access staff operations', () {
      expect(UserRole.customer.isStaff, isFalse);
      expect(UserRole.customer.canOperatePos, isFalse);
      expect(UserRole.customer.canOperateBarista, isFalse);
      expect(UserRole.customer.canManageCatalogAndStock, isFalse);
      expect(UserRole.customer.canViewReports, isFalse);
      expect(UserRole.customer.canViewAndRegisterStaff, isFalse);
      expect(UserRole.customer.canManageCafeSettings, isFalse);
      expect(UserRole.customer.canManageStaffAndSettings, isFalse);
    });

    test('barista operates both POS cashier and barista queue without manager privileges', () {
      expect(UserRole.barista.isStaff, isTrue);
      expect(UserRole.barista.canOperatePos, isTrue);
      expect(UserRole.barista.canOperateBarista, isTrue);
      expect(UserRole.barista.canManageCatalogAndStock, isFalse);
      expect(UserRole.barista.canViewReports, isFalse);
      expect(UserRole.barista.canViewAndRegisterStaff, isFalse);
      expect(UserRole.barista.canManageCafeSettings, isFalse);
      expect(UserRole.barista.canManageStaffAndSettings, isFalse);
      expect(UserRole.fromValue('kasir'), UserRole.barista);
    });

    test('manager has near-admin access across settings, ops, and barista staff',
        () {
      expect(UserRole.manager.canManageCatalogAndStock, isTrue);
      expect(UserRole.manager.canViewReports, isTrue);
      expect(UserRole.manager.canViewAndRegisterStaff, isTrue);
      expect(UserRole.manager.canManageCafeSettings, isTrue);
      expect(UserRole.manager.canManageStaffAndSettings, isFalse);
    });

    test('admin has full permissions', () {
      expect(UserRole.admin.canOperatePos, isTrue);
      expect(UserRole.admin.canOperateBarista, isTrue);
      expect(UserRole.admin.canManageCatalogAndStock, isTrue);
      expect(UserRole.admin.canViewReports, isTrue);
      expect(UserRole.admin.canViewAndRegisterStaff, isTrue);
      expect(UserRole.admin.canManageCafeSettings, isTrue);
      expect(UserRole.admin.canManageStaffAndSettings, isTrue);
    });
  });

  group('InventoryItem', () {
    test('detects low stock at or below minimum threshold', () {
      final low = InventoryItem(
        itemId: 'i1',
        namaBahan: 'Biji Kopi',
        stokSaatIni: 500,
        satuan: 'gram',
        batasMinimum: 500,
        updatedAt: DateTime(2026),
      );
      final safe = low.copyWith(stokSaatIni: 501);
      expect(low.isLowStock, isTrue);
      expect(safe.isLowStock, isFalse);

      final negativeSanitized = InventoryItem.fromMap({
        'item_id': 'i_neg',
        'nama_bahan': 'Susu UHT',
        'nama_brand': 'Greenfields',
        'stok_saat_ini': -1,
        'satuan': 'ml',
        'batas_minimum': -10,
        'harga_beli_per_brand': -22000,
        'isi_per_brand': -1000,
        'harga_per_satuan': -5,
      });
      expect(negativeSanitized.stokSaatIni, 0);
      expect(negativeSanitized.batasMinimum, 0);
      expect(negativeSanitized.hargaBeliPerBrand, 0);
      expect(negativeSanitized.isiPerBrand, 0);
      expect(negativeSanitized.hargaPerSatuan, 0);
      expect(negativeSanitized.namaBrand, 'Greenfields');

      final fromBrand = InventoryItem.fromMap({
        'item_id': 'i_brand',
        'nama_bahan': 'Susu UHT',
        'nama_brand': 'Greenfields',
        'stok_saat_ini': 2000,
        'satuan': 'ml',
        'batas_minimum': 500,
        'harga_beli_per_brand': 22000,
        'isi_per_brand': 1000,
      });
      expect(fromBrand.hargaPerSatuan, 22);
      expect(fromBrand.nilaiTotalStok, 44000);
      final roundTrip = InventoryItem.fromMap(fromBrand.toMap());
      expect(roundTrip.namaBrand, 'Greenfields');
      expect(roundTrip.hargaBeliPerBrand, 22000);
      expect(roundTrip.isiPerBrand, 1000);
      expect(roundTrip.hargaPerSatuan, 22);
    });
  });

  group('OrderModel item checklist progress', () {
    test('calculates 0%, 50%, and 100% completion across multiple products and qty', () {
      final base = OrderModel(
        orderId: 'o1',
        orderNumber: 'CM-261128-9001',
        customerId: 'c1',
        customerName: 'Budi',
        kasirId: 'k1',
        shiftId: 's1',
        tipeOrder: OrderType.posWeb,
        tipeLayanan: ServiceType.dineIn,
        items: const [
          OrderItem(
            menuId: 'm1',
            namaMenu: 'Es Kopi Susu Mayra',
            hargaSatuan: 22000,
            qty: 1,
          ),
          OrderItem(
            menuId: 'm2',
            namaMenu: 'Matcha Cream Latte',
            hargaSatuan: 25000,
            qty: 1,
          ),
        ],
        subtotal: 47000,
        diskon: 0,
        pajak: 4700,
        biayaLayanan: 0,
        totalHarga: 51700,
        metodeBayar: PaymentMethod.tunai,
        uangDiterima: 60000,
        kembalian: 8500,
        statusBayar: PaymentStatus.lunas,
        statusPesanan: OrderStatus.diproses,
        createdAt: DateTime(2026),
      );

      expect(base.totalItemsCount, 2);
      expect(base.completedUnitsCount, 0);
      expect(base.remainingUnitsCount, 2);
      expect(base.completionPercentage, 0);
      expect(base.isAllItemsPrepared, isFalse);

      final half = base.copyWith(
        items: [
          base.items[0].copyWith(doneQty: 1),
          base.items[1],
        ],
      );
      expect(half.completedUnitsCount, 1);
      expect(half.remainingUnitsCount, 1);
      expect(half.completionPercentage, 50);
      expect(half.isAllItemsPrepared, isFalse);

      final full = base.copyWith(
        items: [
          base.items[0].copyWith(doneQty: 1),
          base.items[1].copyWith(doneQty: 1),
        ],
      );
      expect(full.completedUnitsCount, 2);
      expect(full.remainingUnitsCount, 0);
      expect(full.completionPercentage, 100);
      expect(full.isAllItemsPrepared, isTrue);

      const nonDrink = OrderItem(
        menuId: 'm_food',
        namaMenu: 'Butter Croissant',
        hargaSatuan: 22000,
        qty: 1,
        cupSize: '-',
        sugarLevel: '-',
        iceLevel: '-',
        catatan: 'Hangatkan',
      );
      expect(nonDrink.customizationSummary, 'Hangatkan');

      final parsed = OrderItem.fromMap({
        'menu_id': 'm3',
        'nama_menu': 'Iced Americano',
        'harga_satuan': 18000,
        'qty': 3,
        'done_qty': 2,
      });
      expect(parsed.clampedDoneQty, 2);
      expect(parsed.remainingQty, 1);
      expect(parsed.toMap()['done_qty'], 2);
    });
  });

  group('DebugResetResult', () {
    test('formats clean summary text for reset operations', () {
      const empty = DebugResetResult();
      expect(empty.toSummaryText(), 'Reset debug selesai (data sudah bersih).');

      const res = DebugResetResult(
        deletedOrders: 4,
        deletedUsers: 12,
        resetDisplay: true,
        resetInventory: true,
      );
      expect(
        res.toSummaryText(),
        'Reset debug berhasil: 4 pesanan dihapus, 12 data user dihapus, layar ke-2 direset, stok dihapus.',
      );

      expect(
        DebugResetService.isDeletableCustomerUserDoc(
          'cust_1',
          {'role': 'customer'},
          keepUid: 'admin_1',
        ),
        isTrue,
      );
      expect(
        DebugResetService.isDeletableCustomerUserDoc(
          'admin_1',
          {'role': 'admin'},
          keepUid: 'admin_1',
        ),
        isFalse,
      );
      expect(
        DebugResetService.isDeletableCustomerUserDoc(
          'barista_1',
          {'role': 'barista'},
          keepUid: 'admin_1',
        ),
        isFalse,
      );
      expect(
        DebugResetService.isDeletableCustomerUserDoc(
          'manager_1',
          {'role': 'manager'},
          keepUid: 'admin_1',
        ),
        isFalse,
      );
    });

    test('buildSampleOrders creates 100 paid completed orders with valid totals', () {
      final regCust = AppUser(
        uid: 'cust_real_1',
        nama: 'Raja Customer',
        email: 'raja@example.com',
        role: UserRole.customer,
        createdAt: DateTime(2026, 11, 29),
      );
      final samples = DebugResetService.buildSampleOrders(
        count: 100,
        menus: const [],
        customers: [regCust],
      );
      expect(samples.length, 100);
      expect(
        samples.every((o) =>
            o.statusBayar == PaymentStatus.lunas &&
            o.statusPesanan == OrderStatus.selesai &&
            o.items.isNotEmpty &&
            o.totalHarga > 0),
        isTrue,
      );
      expect(
        samples.any(
          (o) => o.customerId.isEmpty && o.customerName.endsWith('(Guest)'),
        ),
        isTrue,
      );
      expect(
        samples.any(
          (o) =>
              o.customerId == 'cust_real_1' &&
              o.customerName == 'Raja Customer',
        ),
        isTrue,
      );
    });

    test('buildSampleCustomers, buildSampleInventory, and buildSampleMenus generate valid QA fixtures', () {
      final customers = DebugResetService.buildSampleCustomers(count: 100);
      expect(customers.length, 100);
      expect(
        customers.every((u) =>
            u.role == UserRole.customer &&
            !u.isGuest &&
            u.whatsapp.startsWith('08') &&
            u.photoUrl.isEmpty),
        isTrue,
      );
      expect(customers.map((u) => u.email).toSet().length, 100);

      final inventory = DebugResetService.buildSampleInventory();
      expect(inventory.length, greaterThanOrEqualTo(20));
      expect(
        inventory.every(
          (i) =>
              i.namaBahan.isNotEmpty &&
              i.namaBrand.isNotEmpty &&
              i.stokSaatIni > 0 &&
              i.isiPerBrand > 0 &&
              i.hargaBeliPerBrand > 0 &&
              i.hargaPerSatuan > 0,
        ),
        isTrue,
      );

      final menus = DebugResetService.buildSampleMenus(inventory: inventory);
      expect(menus.length, greaterThanOrEqualTo(15));
      expect(
        menus.every((m) => m.nama.isNotEmpty && m.harga > 0 && m.resep.isNotEmpty),
        isTrue,
      );
      expect(
        menus.any((m) => m.resolvedCategories.length > 1),
        isTrue,
      );
      expect(
        inventory.any(
          (i) =>
              i.namaBahan.contains('Air') &&
              i.satuan == 'ml' &&
              i.isiPerBrand == 19000 &&
              i.hargaPerSatuan == 1,
        ),
        isTrue,
      );
      expect(
        menus.every((m) => m.calculateHpp(inventory) > 0),
        isTrue,
      );

      final integrated =
          DebugResetService.buildIntegratedStockAndMenuBundle(
        branchId: 'cabang_utama',
      );
      expect(integrated.inventory.length, greaterThanOrEqualTo(20));
      expect(integrated.menus.length, greaterThanOrEqualTo(16));
      expect(
        integrated.inventory.every((i) => i.branchId == 'cabang_utama'),
        isTrue,
      );
      expect(
        integrated.menus.every((m) => m.branchId == 'cabang_utama'),
        isTrue,
      );
      // Debug catalog includes beverages (with Kopi Kenangan-style cup assets) and food/pastry items
      expect(
        integrated.menus.every(
          (m) => m.gambarUrl.startsWith('asset:assets/debug_menus/'),
        ),
        isTrue,
      );
      expect(
        integrated.menus.any((m) => m.hasCategory('Makanan Berat')),
        isTrue,
      );
      expect(
        integrated.menus.any((m) => m.hasCategory('Snack & Pastry')),
        isTrue,
      );
      // Food items carry takeaway packaging (Paper Bowl / Paper Box) and no drink Ukuran/Temperatur
      final foodMenus = integrated.menus.where(
        (m) => m.hasCategory('Makanan Berat') || m.hasCategory('Snack & Pastry'),
      );
      expect(foodMenus.length, 6);
      expect(
        foodMenus.every(
          (m) =>
              (m.requiredGroups == null || m.requiredGroups!.isEmpty) &&
              m.hasTakeawayPackaging &&
              m.resep.isNotEmpty,
        ),
        isTrue,
      );
      // Includes ready menus, out-of-stock ingredient menus, manual Habis, and no-recipe menus
      expect(
        integrated.menus.any((m) => m.isOrderableWithInventory(integrated.inventory)),
        isTrue,
      );
      expect(
        integrated.menus.any(
          (m) => m.isAvailable && m.hasRecipe && m.isOutOfIngredients(integrated.inventory),
        ),
        isTrue,
      );
      expect(
        integrated.menus.any((m) => !m.isAvailable),
        isTrue,
      );
      expect(
        integrated.menus.any((m) => m.isAvailable && !m.hasRecipe),
        isTrue,
      );
    });
  });

  group('CafeSettings second display fields', () {
    test('round-trips second display configuration via toMap and fromMap', () {
      const original = CafeSettings(
        enableSecondDisplay: false,
        displayTitle: 'Menu Spesial Minggu Ini',
        displayWelcomeMessage: 'Silakan scan QRIS di kasir.',
        displayShowShowcase: false,
        displayShowMenus: true,
        displayShowQrisConfirmButton: false,
        carouselTransition: 'fade',
        carouselIntervalSeconds: 8,
        displayCustomSlides: [
          DisplayCustomSlide(
            id: 'cs1',
            badge: 'INFO',
            title: 'Gratis WiFi',
            subtitle: 'Password: cafemayra',
            imageUrl: 'https://example.com/wifi.jpg',
          ),
        ],
      );

      final parsed = CafeSettings.fromMap(original.toMap());
      expect(parsed.enableSecondDisplay, isFalse);
      expect(parsed.displayTitle, 'Menu Spesial Minggu Ini');
      expect(parsed.displayWelcomeMessage, 'Silakan scan QRIS di kasir.');
      expect(parsed.displayShowShowcase, isFalse);
      expect(parsed.displayShowMenus, isTrue);
      expect(parsed.displayShowQrisConfirmButton, isFalse);
      expect(parsed.carouselTransition, 'fade');
      expect(parsed.carouselIntervalSeconds, 8);
      expect(parsed.displayCustomSlides.length, 1);
      expect(parsed.displayCustomSlides.first.title, 'Gratis WiFi');
      expect(parsed.displayCustomSlides.first.badge, 'INFO');
    });

    test('resolves custom catalog categories and drink options accurately', () {
      const settings = CafeSettings(
        catalogCategories: [
          CatalogCategoryConfig(
            nama: 'Signature Coffee',
            useDrinkOptions: true,
            iconKey: 'bento',
            colorValue: 0xFF4F8A47,
          ),
          CatalogCategoryConfig(nama: 'Rice Bowl', useDrinkOptions: false),
        ],
      );

      final parsed = CafeSettings.fromMap(settings.toMap());
      expect(parsed.catalogCategories.length, 2);
      expect(parsed.catalogCategories.first.nama, 'Signature Coffee');
      expect(parsed.catalogCategories.first.iconKey, 'bento');
      expect(parsed.catalogCategories.first.colorValue, 0xFF4F8A47);
      expect(parsed.configForCategory('signature coffee')?.iconKey, 'bento');
      expect(parsed.catalogCategories.last.useDrinkOptions, isFalse);

      final resolved = parsed.resolveCatalogCategories([
        'Rice Bowl',
        'Bundling Promo',
      ]);
      expect(resolved, ['Signature Coffee', 'Rice Bowl', 'Bundling Promo']);

      expect(parsed.categoryUsesDrinkOptions('Signature Coffee'), isTrue);
      expect(parsed.categoryUsesDrinkOptions('rice bowl'), isFalse);
      expect(parsed.categoryUsesDrinkOptions('Snack Box'), isFalse);
      expect(
        CatalogCategoryConfig.iconOptions.any((o) => o.key == 'coffee'),
        isTrue,
      );
      expect(parsed.iconForCategory('Kopi Susu'), Icons.coffee_outlined);
    });

    test('round-trips printer, baud rate, transfer accounts, and inventory units',
        () {
      const original = CafeSettings(
        slogan: 'Manisnya matcha setiap hari',
        printMode: 'cable',
        serialBaudRate: 115200,
        selectedPrinterName: 'RPP02N Bluetooth Printer',
        printLogo: false,
        autoPrintReceipt: false,
        kreditEnabled: false,
        transferAccounts: [
          TransferBankAccount(
            bankName: 'Mandiri',
            accountNumber: '1234567890',
            accountHolder: 'PT Cafe Mayra',
          ),
        ],
        inventoryUnits: ['gram', 'galon'],
      );

      final parsed = CafeSettings.fromMap(original.toMap());
      expect(parsed.slogan, 'Manisnya matcha setiap hari');
      expect(parsed.printMode, 'cable');
      expect(parsed.serialBaudRate, 115200);
      expect(parsed.selectedPrinterName, 'RPP02N Bluetooth Printer');
      expect(parsed.printLogo, isFalse);
      expect(parsed.autoPrintReceipt, isFalse);
      expect(parsed.kreditEnabled, isFalse);
      expect(parsed.transferAccounts.length, 1);
      expect(parsed.transferAccounts.first.bankName, 'Mandiri');
      expect(parsed.inventoryUnits, ['gram', 'galon']);
      expect(
        const CafeSettings().inventoryUnits,
        CafeSettings.defaultInventoryUnits,
      );
    });

    test('resolves 1 default branch when branches empty and round-trips branches',
        () {
      const defaults = CafeSettings();
      final resolvedDefault = defaults.resolveBranches();
      expect(resolvedDefault.length, 1);
      expect(resolvedDefault.first.branchId, 'cabang_utama');
      expect(resolvedDefault.first.nama, 'Cafe Mayra');

      const custom = CafeSettings(
        branches: [
          CafeBranch(
            branchId: 'cabang_bekasi',
            nama: 'Cafe Mayra Bekasi',
            alamat: 'Jl. Ahmad Yani No. 8',
            telepon: '0811-2233-4455',
            jamOperasional: '09.00 - 23.00 WIB',
            isOpen: true,
          ),
        ],
      );
      final roundTrip = CafeSettings.fromMap(custom.toMap());
      expect(roundTrip.branches.length, 1);
      expect(roundTrip.branches.first.nama, 'Cafe Mayra Bekasi');
      expect(roundTrip.branches.first.jamOperasional, '09.00 - 23.00 WIB');
    });

    test(
        'round-trips customer Beranda shelf titles and resolves custom vs automatic items',
        () {
      const catalog = [
        MenuItemModel(
          menuId: 'm1',
          nama: 'Es Kopi Susu Mayra',
          kategori: 'Kopi',
          harga: 22000,
          labelVisual: 'Best Seller',
          deskripsi: '',
          gambarUrl: '',
          isAvailable: true,
        ),
        MenuItemModel(
          menuId: 'm2',
          nama: 'Matcha Cream Latte',
          kategori: 'Matcha',
          harga: 26000,
          labelVisual: 'Baru',
          deskripsi: '',
          gambarUrl: '',
          isAvailable: true,
        ),
        MenuItemModel(
          menuId: 'm3',
          nama: 'Almond Butter Croissant',
          kategori: 'Pastry',
          harga: 25000,
          deskripsi: '',
          gambarUrl: '',
          isAvailable: true,
        ),
      ];

      const autoSettings = CafeSettings();
      final autoSpecials = autoSettings.resolveCustomerSpecialMenus(catalog);
      expect(autoSpecials.map((m) => m.menuId), ['m1']);
      final autoNew = autoSettings.resolveCustomerNewMenus(catalog, autoSpecials);
      expect(autoNew.map((m) => m.menuId), ['m2', 'm3']);

      const curated = CafeSettings(
        customerSpecialTitle: 'Pilihan Chef',
        customerSpecialMenuIds: ['m3', 'm1'],
        customerNewTitle: 'Menu Segar',
        customerNewMenuIds: ['m2'],
      );
      final parsed = CafeSettings.fromMap(curated.toMap());
      expect(parsed.customerSpecialTitle, 'Pilihan Chef');
      expect(parsed.customerSpecialMenuIds, ['m3', 'm1']);
      expect(parsed.customerNewTitle, 'Menu Segar');
      expect(parsed.customerNewMenuIds, ['m2']);
      final customSpecials = parsed.resolveCustomerSpecialMenus(catalog);
      expect(customSpecials.map((m) => m.menuId), ['m3', 'm1']);
      final customNew = parsed.resolveCustomerNewMenus(catalog, customSpecials);
      expect(customNew.map((m) => m.menuId), ['m2']);
    });

    test(
        'resolves dynamic customerHomeShelves with custom shelves and 0-shelf empty override',
        () {
      const catalog = [
        MenuItemModel(
          menuId: 'm1',
          nama: 'Es Kopi Susu Mayra',
          kategori: 'Kopi',
          harga: 22000,
          labelVisual: 'Best Seller',
          deskripsi: '',
          gambarUrl: '',
          isAvailable: true,
        ),
        MenuItemModel(
          menuId: 'm2',
          nama: 'Matcha Cream Latte',
          kategori: 'Matcha',
          harga: 26000,
          labelVisual: 'Baru',
          deskripsi: '',
          gambarUrl: '',
          isAvailable: true,
        ),
        MenuItemModel(
          menuId: 'm3',
          nama: 'Almond Butter Croissant',
          kategori: 'Pastry',
          harga: 25000,
          deskripsi: '',
          gambarUrl: '',
          isAvailable: true,
        ),
      ];

      const defaultSettings = CafeSettings();
      final defaultShelves = defaultSettings.resolveCustomerHomeShelves();
      expect(defaultShelves.length, 2);
      expect(defaultShelves[0].title, 'Spesial Hari Ini');
      expect(defaultShelves[1].title, 'Baru!');

      const threeShelves = CafeSettings(
        customerHomeShelvesCustomized: true,
        customerHomeShelves: [
          CustomerHomeShelf(
            shelfId: 's1',
            title: 'Andalan Pagi',
            autoRule: CustomerHomeShelf.ruleSpecial,
          ),
          CustomerHomeShelf(
            shelfId: 's2',
            title: 'Rilisan Terbaru',
            autoRule: CustomerHomeShelf.ruleNew,
          ),
          CustomerHomeShelf(
            shelfId: 's3',
            title: 'Pilihan Pastry',
            autoRule: CustomerHomeShelf.ruleManual,
            menuIds: ['m3'],
          ),
        ],
      );
      final parsedThree = CafeSettings.fromMap(threeShelves.toMap());
      expect(parsedThree.customerHomeShelvesCustomized, isTrue);
      final resolvedThree = parsedThree.resolveCustomerHomeShelves();
      expect(resolvedThree.length, 3);
      expect(resolvedThree[2].title, 'Pilihan Pastry');
      final s1Items = parsedThree.resolveItemsForShelf(resolvedThree[0], catalog);
      expect(s1Items.map((m) => m.menuId), ['m1']);
      final s2Items = parsedThree.resolveItemsForShelf(
        resolvedThree[1],
        catalog,
        priorItems: s1Items,
      );
      expect(s2Items.map((m) => m.menuId), ['m2', 'm3']);
      final s3Items = parsedThree.resolveItemsForShelf(resolvedThree[2], catalog);
      expect(s3Items.map((m) => m.menuId), ['m3']);

      const deletedAll = CafeSettings(
        customerHomeShelvesCustomized: true,
        customerHomeShelves: [],
      );
      final parsedEmpty = CafeSettings.fromMap(deletedAll.toMap());
      expect(parsedEmpty.customerHomeShelvesCustomized, isTrue);
      expect(parsedEmpty.resolveCustomerHomeShelves(), isEmpty);

      const toggledOff = CafeSettings(
        customerHomeShelvesCustomized: true,
        customerHomeShelves: [
          CustomerHomeShelf(
            shelfId: 's_off',
            title: 'Rak Nonaktif',
            autoRule: CustomerHomeShelf.ruleManual,
            menuIds: ['m1'],
            isActive: false,
          ),
        ],
      );
      final parsedOff = CafeSettings.fromMap(toggledOff.toMap());
      expect(parsedOff.customerHomeShelves.first.isActive, isFalse);
      expect(
        parsedOff.resolveItemsForShelf(
          parsedOff.customerHomeShelves.first,
          catalog,
        ),
        isEmpty,
      );
    });

    test(
        'round-trips addon templates and never attaches automatic add-ons',
        () {
      const custom = CafeSettings(
        addonTemplates: [
          MenuAddonOption(
            nama: 'Gula',
            harga: 0,
            inventoryItemId: 'inv_gula',
            namaBahan: 'Sirup Gula',
            jumlahPakai: 15,
          ),
          MenuAddonOption(
            nama: 'Vanilla Syrup',
            harga: 6000,
            inventoryItemId: 'inv_vanilla',
            namaBahan: 'Sirup Vanilla',
            jumlahPakai: 20,
          ),
        ],
        quickNotePresets: ['Extra Panas'],
      );
      final parsed = CafeSettings.fromMap(custom.toMap());
      expect(parsed.addonTemplates.map((a) => a.nama), ['Gula', 'Vanilla Syrup']);
      expect(parsed.addonTemplates.first.formattedPriceLabel, 'Gratis');
      expect(parsed.addonTemplates.last.formattedPriceLabel, '+Rp 6.000');
      expect(parsed.quickNotePresets, ['Extra Panas']);

      const coffeeWithoutAddons = MenuItemModel(
        menuId: 'm_c',
        nama: 'Latte',
        kategori: 'Kopi Klasik',
        harga: 25000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
      );
      const coffeeWithAddons = MenuItemModel(
        menuId: 'm_c2',
        nama: 'Sweet Latte',
        kategori: 'Kopi Klasik',
        harga: 25000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
        customAddons: [
          MenuAddonOption(
            nama: 'Gula',
            harga: 0,
            inventoryItemId: 'inv_gula',
            namaBahan: 'Sirup Gula',
            jumlahPakai: 15,
          ),
        ],
      );
      // No automatic category add-ons are attached when customAddons is unset.
      expect(parsed.resolveAddonsForMenu(coffeeWithoutAddons), isEmpty);
      expect(parsed.resolveAddonsForMenu(coffeeWithAddons).map((a) => a.nama), [
        'Gula',
      ]);
    });
  });

  group('MenuItemModel catalog discount', () {
    test('calculates percentage and nominal catalog discounts and serializes', () {
      const pctItem = MenuItemModel(
        menuId: 'm_pct',
        nama: 'Es Kopi Susu Mayra',
        kategori: 'Kopi',
        harga: 25000,
        diskonTipe: PromoType.persen,
        diskonNilai: 20,
        deskripsi: 'Signature',
        gambarUrl: '',
        isAvailable: true,
      );

      expect(pctItem.hasDiscount, isTrue);
      expect(pctItem.nominalDiskon, 5000);
      expect(pctItem.hargaSetelahDiskon, 20000);
      expect(pctItem.diskonPersenEfektif, 20);
      expect(pctItem.discountBadgeLabel, '-20%');

      final parsedPct = MenuItemModel.fromMap(pctItem.toMap());
      expect(parsedPct.diskonTipe, PromoType.persen);
      expect(parsedPct.diskonNilai, 20);
      expect(parsedPct.hargaSetelahDiskon, 20000);

      const nomItem = MenuItemModel(
        menuId: 'm_nom',
        nama: 'Butter Croissant',
        kategori: 'Snack & Pastry',
        harga: 24000,
        diskonTipe: PromoType.nominal,
        diskonNilai: 4000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
      );

      expect(nomItem.hasDiscount, isTrue);
      expect(nomItem.nominalDiskon, 4000);
      expect(nomItem.hargaSetelahDiskon, 20000);
      expect(nomItem.discountBadgeLabel, '-Rp 4.000');

      const noDiscount = MenuItemModel(
        menuId: 'm_plain',
        nama: 'Americano',
        kategori: 'Kopi',
        harga: 18000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
      );
      expect(noDiscount.hasDiscount, isFalse);
      expect(noDiscount.hargaSetelahDiskon, 18000);
    });

    test('computes remaining servings from recipe inventory bottlenecks', () {
      final now = DateTime.now();
      const latte = MenuItemModel(
        menuId: 'm_latte',
        nama: 'Es Kopi Susu Mayra',
        kategori: 'Kopi',
        harga: 22000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_kopi',
            namaBahan: 'Biji Kopi',
            jumlahPakai: 18,
          ),
          RecipeIngredient(
            inventoryItemId: 'inv_susu',
            namaBahan: 'Susu UHT',
            jumlahPakai: 150,
          ),
        ],
      );

      final stock = [
        InventoryItem(
          itemId: 'inv_kopi',
          namaBahan: 'Biji Kopi',
          stokSaatIni: 180, // 10 servings
          satuan: 'gram',
          batasMinimum: 50,
          updatedAt: now,
        ),
        InventoryItem(
          itemId: 'inv_susu',
          namaBahan: 'Susu UHT',
          stokSaatIni: 310, // 2 servings bottleneck
          satuan: 'ml',
          batasMinimum: 500,
          updatedAt: now,
        ),
      ];

      expect(latte.maxServingsFromInventory(stock), 2);
      expect(latte.isOutOfIngredients(stock), isFalse);

      final emptyMilk = [
        stock[0],
        InventoryItem(
          itemId: 'inv_susu',
          namaBahan: 'Susu UHT',
          stokSaatIni: 100, // < 150ml required
          satuan: 'ml',
          batasMinimum: 500,
          updatedAt: now,
        ),
      ];
      expect(latte.maxServingsFromInventory(emptyMilk), 0);
      expect(latte.isOutOfIngredients(emptyMilk), isTrue);
    });

    test('supports paid modifiers, visual labels, HPP calculation, and ideal categories', () {
      expect(
        CatalogCategoryConfig.defaults.map((c) => c.nama).toList(),
        [
          'Signature Mayra',
          'Kopi Klasik',
          'Non-Kopi & Matcha',
          'Tea & Refresher',
          'Makanan Berat',
          'Snack & Pastry',
        ],
      );

      final now = DateTime(2026, 11, 29);
      final inventory = [
        InventoryItem(
          itemId: 'inv_kopi',
          namaBahan: 'Biji Kopi',
          stokSaatIni: 1000,
          satuan: 'gram',
          batasMinimum: 200,
          hargaPerSatuan: 260,
          updatedAt: now,
        ),
        InventoryItem(
          itemId: 'inv_susu',
          namaBahan: 'Susu UHT',
          stokSaatIni: 2000,
          satuan: 'ml',
          batasMinimum: 500,
          hargaPerSatuan: 22,
          updatedAt: now,
        ),
      ];
      expect(inventory.first.nilaiTotalStok, 260000);

      const menu = MenuItemModel(
        menuId: 'm_sig',
        nama: 'Butterscotch Sea Salt Latte',
        kategori: 'Signature Mayra',
        harga: 28000,
        labelVisual: 'Best Seller',
        hasSizeOption: true,
        largeUpcharge: 5000,
        customAddons: [
          MenuAddonOption(nama: 'Extra Espresso Shot', harga: 5000),
          MenuAddonOption(nama: 'Oat Milk', harga: 7000),
        ],
        deskripsi: 'Signature',
        gambarUrl: '',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_kopi',
            namaBahan: 'Biji Kopi',
            jumlahPakai: 18, // 18 * 260 = 4680
          ),
          RecipeIngredient(
            inventoryItemId: 'inv_susu',
            namaBahan: 'Susu UHT',
            jumlahPakai: 150, // 150 * 22 = 3300
          ),
        ],
      );

      expect(menu.calculateHpp(inventory), 7980);
      final roundTripMenu = MenuItemModel.fromMap(menu.toMap());
      expect(roundTripMenu.labelVisual, 'Best Seller');
      expect(roundTripMenu.supportsCupSize(isDrink: true), isTrue);
      expect(roundTripMenu.largeUpcharge, 5000);
      expect(roundTripMenu.effectiveAddons(isDrink: true).length, 2);

      const itemA = OrderItem(
        menuId: 'm_sig',
        namaMenu: 'Butterscotch Sea Salt Latte',
        hargaSatuan: 38000,
        qty: 1,
        cupSize: 'Large',
        sugarLevel: 'Less Sugar',
        iceLevel: 'Normal',
        selectedAddons: ['Extra Espresso Shot'],
      );
      const itemSame = OrderItem(
        menuId: 'm_sig',
        namaMenu: 'Butterscotch Sea Salt Latte',
        hargaSatuan: 38000,
        qty: 2,
        cupSize: 'Large',
        sugarLevel: 'Less Sugar',
        iceLevel: 'Normal',
        selectedAddons: ['Extra Espresso Shot'],
      );
      const itemDiffSize = OrderItem(
        menuId: 'm_sig',
        namaMenu: 'Butterscotch Sea Salt Latte',
        hargaSatuan: 33000,
        qty: 1,
        cupSize: 'Regular',
        sugarLevel: 'Less Sugar',
        iceLevel: 'Normal',
        selectedAddons: ['Extra Espresso Shot'],
      );

      expect(itemA.hasSameCustomization(itemSame), isTrue);
      expect(itemA.hasSameCustomization(itemDiffSize), isFalse);
      expect(
        itemA.customizationSummary,
        'Ukuran: Large • Gula: Less Sugar • Es: Normal • + Extra Espresso Shot',
      );

      final parsedItem = OrderItem.fromMap(itemA.toMap());
      expect(parsedItem.cupSize, 'Large');
      expect(parsedItem.selectedAddons, ['Extra Espresso Shot']);

      final log = StockMutationLog(
        logId: 'l1',
        inventoryItemId: 'inv_kopi',
        namaBahan: 'Biji Kopi',
        satuan: 'gram',
        delta: -36,
        stokSebelum: 1000,
        stokSesudah: 964,
        tipe: 'penjualan',
        catatan: 'Order TRX-2911-2026-001',
        createdAt: now,
      );
      final parsedLog = StockMutationLog.fromMap(log.toMap());
      expect(parsedLog.tipeLabel, 'Penjualan POS/App');
      expect(parsedLog.delta, -36);
      expect(parsedLog.stokSesudah, 964);

      const multiVarMenu = MenuItemModel(
        menuId: 'm_var',
        nama: 'Es Kopi Susu',
        kategori: 'Signature Mayra',
        harga: 20000,
        diskonTipe: PromoType.persen,
        diskonNilai: 10,
        variants: [
          MenuVariantOption(nama: 'Small', harga: 18000),
          MenuVariantOption(nama: 'Medium', harga: 22000),
          MenuVariantOption(nama: 'Large', harga: 26000),
          MenuVariantOption(nama: '1 Liter', harga: 70000),
        ],
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
      );
      final parsedMultiVar = MenuItemModel.fromMap(multiVarMenu.toMap());
      expect(parsedMultiVar.effectiveVariants(isDrink: true).length, 4);
      expect(parsedMultiVar.effectiveVariants(isDrink: true).last.nama, '1 Liter');
      expect(parsedMultiVar.discountedPriceFor(70000), 63000);
    });
  });

  group('AppUser photo profile', () {
    test('strips legacy randomuser URLs and round-trips custom photo_url', () {
      final bareUser = AppUser(
        uid: 'u_photo_1',
        nama: 'Rina Marlina',
        email: 'rina@example.com',
        role: UserRole.customer,
        createdAt: DateTime(2026, 11, 29),
      );
      expect(bareUser.effectivePhotoUrl, isEmpty);

      final legacyParsed = AppUser.fromMap({
        'uid': 'u_legacy',
        'nama': 'Budi',
        'email': 'budi@example.com',
        'role': 'customer',
        'photo_url': 'https://randomuser.me/api/portraits/med/men/12.jpg',
        'created_at': DateTime(2026, 11, 29),
      });
      expect(legacyParsed.photoUrl, isEmpty);
      expect(legacyParsed.effectivePhotoUrl, isEmpty);

      final customUser = AppUser(
        uid: 'u_photo_2',
        nama: 'Sari',
        email: 'sari@example.com',
        role: UserRole.customer,
        photoUrl: 'https://rajaantawijaya.my.id/project/cafe_mayra/demo/images/sari.jpg',
        createdAt: DateTime(2026, 11, 29),
      );
      final parsed = AppUser.fromMap(customUser.toMap(), id: customUser.uid);
      expect(parsed.photoUrl, customUser.effectivePhotoUrl);
    });
  });

  group('Customer contact uniqueness', () {
    test('allows duplicate names but rejects duplicate phone or email', () {
      final now = DateTime(2026, 11, 30);
      final existing = [
        AppUser(
          uid: 'cust_1',
          nama: 'Raja',
          email: 'raja@example.com',
          whatsapp: '081317215190',
          role: UserRole.customer,
          createdAt: now,
        ),
        AppUser(
          uid: 'cust_guest',
          nama: 'Tamu',
          email: 'guest@guest.local',
          whatsapp: '081317215190',
          role: UserRole.customer,
          isGuest: true,
          createdAt: now,
        ),
      ];

      // Same name with unique phone/email is valid
      expect(
        AuthService.validateCustomerContactUniqueness(
          existingUsers: existing,
          whatsapp: '081200009999',
          email: 'raja.kedua@example.com',
        ),
        isNull,
      );

      // Duplicate phone (including +62 format) is rejected
      expect(
        AuthService.validateCustomerContactUniqueness(
          existingUsers: existing,
          whatsapp: '+62 813-1721-5190',
          email: 'unik@example.com',
        ),
        contains('No. telpon sudah digunakan'),
      );

      // Duplicate email (case-insensitive) is rejected
      expect(
        AuthService.validateCustomerContactUniqueness(
          existingUsers: existing,
          whatsapp: '081200009999',
          email: 'RAJA@example.com',
        ),
        contains('Email sudah digunakan'),
      );

      // Updating own record preserves self phone/email
      expect(
        AuthService.validateCustomerContactUniqueness(
          existingUsers: existing,
          whatsapp: '081317215190',
          email: 'raja@example.com',
          excludeUid: 'cust_1',
        ),
        isNull,
      );

      // Indexed lookup variants cover formatted, local, and +62/62 forms
      expect(
        AuthService.buildPhoneLookupVariants('+62 813-1721-5190'),
        containsAll([
          '+62 813-1721-5190',
          '081317215190',
          '6281317215190',
          '+6281317215190',
        ]),
      );
      expect(
        AuthService.buildEmailLookupVariants(' RAJA@Example.com '),
        equals(['RAJA@Example.com', 'raja@example.com']),
      );

      // Phone-alias helpers support phone-only registration & email/phone login
      expect(
        AuthService.phoneToAuthAlias('+62 812-3456-7890'),
        '081234567890@phone.cafemayra.local',
      );
      expect(
        AuthService.isSyntheticPhoneAuthEmail(
          '081234567890@phone.cafemayra.local',
        ),
        isTrue,
      );
      expect(
        AuthService.isSyntheticPhoneAuthEmail('customer@cafemayra.com'),
        isFalse,
      );
      expect(
        AuthService.phoneFromAuthAlias('081234567890@phone.cafemayra.local'),
        '081234567890',
      );
      expect(
        AuthService.resolveLoginAuthEmail('+62 812-3456-7890'),
        '081234567890@phone.cafemayra.local',
      );
      expect(
        AuthService.resolveLoginAuthEmail('customer@cafemayra.com'),
        'customer@cafemayra.com',
      );
    });
  });

  group('OrderModel & MenuItemModel regressions', () {
    test('OrderModel toMap preserves orderChannel and void metadata on round-trip', () {
      final order = OrderModel(
        orderId: 'o_void_1',
        orderNumber: 'TRX-0312-2026-007',
        customerId: 'cust_1',
        customerName: 'Raja',
        kasirId: 'k1',
        shiftId: 's1',
        tipeOrder: OrderType.appAndroid,
        orderChannel: 'WhatsApp',
        tipeLayanan: ServiceType.takeaway,
        items: const [
          OrderItem(
            menuId: 'm1',
            namaMenu: 'Americano',
            hargaSatuan: 18000,
            qty: 1,
          ),
        ],
        subtotal: 18000,
        diskon: 0,
        pajak: 0,
        biayaLayanan: 0,
        totalHarga: 18000,
        metodeBayar: PaymentMethod.qris,
        uangDiterima: 18000,
        kembalian: 0,
        statusBayar: PaymentStatus.voided,
        statusPesanan: OrderStatus.menunggu,
        voidReason: 'Salah varian',
        voidAuthorizedBy: 'mgr_1',
        createdAt: DateTime(2026, 12, 3, 10, 0),
      );

      final roundTrip = OrderModel.fromMap(order.toMap(), id: order.orderId);
      expect(roundTrip.orderChannel, 'WhatsApp');
      expect(roundTrip.voidReason, 'Salah varian');
      expect(roundTrip.voidAuthorizedBy, 'mgr_1');
    });

    test('MenuItemModel.isOutOfIngredients accepts precomputed inventoryById', () {
      final now = DateTime(2026, 12, 3);
      final stocked = InventoryItem(
        itemId: 'inv_beans',
        namaBahan: 'Biji Kopi',
        stokSaatIni: 36,
        satuan: 'gram',
        batasMinimum: 50,
        updatedAt: now,
      );
      final depleted = InventoryItem(
        itemId: 'inv_beans',
        namaBahan: 'Biji Kopi',
        stokSaatIni: 0,
        satuan: 'gram',
        batasMinimum: 50,
        updatedAt: now,
      );
      const menu = MenuItemModel(
        menuId: 'm_espresso',
        nama: 'Espresso',
        kategori: 'Kopi',
        harga: 16000,
        deskripsi: 'Espresso shot',
        gambarUrl: '',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_beans',
            namaBahan: 'Biji Kopi',
            jumlahPakai: 18,
          ),
        ],
      );

      expect(
        menu.isOutOfIngredients(const [], inventoryById: {'inv_beans': stocked}),
        isFalse,
      );
      expect(
        menu.isOutOfIngredients(const [], inventoryById: {'inv_beans': depleted}),
        isTrue,
      );
    });

    test('MenuItemModel multi-category round-trip, hasCategory, and resolveAddonsForMenu', () {
      const multi = MenuItemModel(
        menuId: 'm_multi',
        nama: 'Matcha Croissant Combo',
        kategori: 'Snack & Pastry',
        kategoriList: ['Snack & Pastry', 'Signature Mayra'],
        harga: 35000,
        deskripsi: 'Paket combo croissant dan matcha',
        gambarUrl: '',
        isAvailable: true,
      );

      final roundTrip = MenuItemModel.fromMap(multi.toMap(), id: multi.menuId);
      expect(roundTrip.resolvedCategories, ['Snack & Pastry', 'Signature Mayra']);
      expect(roundTrip.hasCategory('snack & pastry'), isTrue);
      expect(roundTrip.hasCategory('signature mayra'), isTrue);
      expect(roundTrip.categoriesLabel, 'Snack & Pastry • Signature Mayra');

      const settings = CafeSettings();
      // Food/Pastry tagged with Signature Mayra must NOT get drink options or drink add-ons.
      expect(settings.menuUsesDrinkOptions(roundTrip), isFalse);
      expect(settings.resolveAddonsForMenu(roundTrip), isEmpty);

      const sigFood = MenuItemModel(
        menuId: 'm_sig_food',
        nama: 'Signature Beef Donburi',
        kategori: 'Makanan Berat',
        kategoriList: ['Makanan Berat', 'Signature Mayra'],
        harga: 42000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
      );
      expect(settings.menuUsesDrinkOptions(sigFood), isFalse);
      expect(
        settings.resolveAddonsForMenu(sigFood).map((a) => a.nama).toList(),
        MenuAddonOption.defaultFoodAddons.map((a) => a.nama).toList(),
      );

      const sigDrink = MenuItemModel(
        menuId: 'm_sig_drink',
        nama: 'Signature Butterscotch Latte',
        kategori: 'Kopi Klasik',
        kategoriList: ['Kopi Klasik', 'Signature Mayra'],
        harga: 28000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
      );
      expect(settings.menuUsesDrinkOptions(sigDrink), isTrue);
      expect(
        settings.resolveAddonsForMenu(sigDrink).map((a) => a.nama).toList(),
        MenuAddonOption.defaultDrinkAddons.map((a) => a.nama).toList(),
      );
    });

    test('RelationGuards blocks delete when inventory, menu, order, or promo has active relations', () {
      const menuWithRecipe = MenuItemModel(
        menuId: 'm_latte',
        nama: 'Caffe Latte',
        kategori: 'Kopi',
        harga: 25000,
        deskripsi: 'Espresso + milk',
        gambarUrl: '',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_kopi',
            namaBahan: 'Biji Kopi',
            jumlahPakai: 18,
          ),
        ],
      );

      final invBlocked = RelationGuards.checkInventoryDelete(
        itemId: 'inv_kopi',
        itemName: 'Biji Kopi',
        menus: const [menuWithRecipe],
      );
      expect(invBlocked.hasRelations, isTrue);
      expect(invBlocked.message, contains('Caffe Latte'));

      final invAllowed = RelationGuards.checkInventoryDelete(
        itemId: 'inv_unused',
        itemName: 'Gula Cair',
        menus: const [menuWithRecipe],
      );
      expect(invAllowed.hasRelations, isFalse);

      final activeOrder = OrderModel(
        orderId: 'o_1',
        orderNumber: 'TRX-0312-2026-001',
        customerId: 'c1',
        customerName: 'Budi',
        kasirId: 'k1',
        shiftId: 's_open',
        tipeOrder: OrderType.posWeb,
        tipeLayanan: ServiceType.dineIn,
        items: const [
          OrderItem(
            menuId: 'm_latte',
            namaMenu: 'Caffe Latte',
            hargaSatuan: 25000,
            qty: 1,
          ),
        ],
        subtotal: 25000,
        diskon: 5000,
        pajak: 2000,
        biayaLayanan: 0,
        totalHarga: 22000,
        metodeBayar: PaymentMethod.qris,
        uangDiterima: 22000,
        kembalian: 0,
        statusBayar: PaymentStatus.lunas,
        statusPesanan: OrderStatus.diproses,
        promoId: 'promo_1',
        createdAt: DateTime(2026, 12, 3),
      );

      const shelfSettings = CafeSettings(
        customerHomeShelvesCustomized: true,
        customerHomeShelves: [
          CustomerHomeShelf(
            shelfId: 's1',
            title: 'Favorit Cafe',
            menuIds: ['m_latte'],
          ),
        ],
      );

      final menuBlocked = RelationGuards.checkMenuDelete(
        menuId: 'm_latte',
        menuName: 'Caffe Latte',
        settings: shelfSettings,
        orders: [activeOrder],
      );
      expect(menuBlocked.hasRelations, isTrue);
      expect(menuBlocked.message, contains('Favorit Cafe'));
      expect(menuBlocked.message, contains('#TRX-0312-2026-001'));

      final menuAllowed = RelationGuards.checkMenuDelete(
        menuId: 'm_unused',
        menuName: 'Teh Tawar',
        settings: shelfSettings,
        orders: [activeOrder],
      );
      expect(menuAllowed.hasRelations, isFalse);

      final orderBlocked = RelationGuards.checkOrderDelete(
        order: activeOrder,
      );
      expect(orderBlocked.hasRelations, isTrue);
      expect(orderBlocked.message, contains('antrean barista'));

      final completedOrder = activeOrder.copyWith(statusPesanan: OrderStatus.selesai);
      expect(
        RelationGuards.checkOrderDelete(order: completedOrder).hasRelations,
        isFalse,
      );

      final branchInventory = InventoryItem(
        itemId: 'inv_jkt',
        namaBahan: 'Susu Segar',
        stokSaatIni: 1000,
        satuan: 'ml',
        batasMinimum: 200,
        branchId: 'cabang_jkt',
        updatedAt: DateTime(2026, 12, 3),
      );
      expect(branchInventory.belongsToBranch('cabang_jkt'), isTrue);
      expect(branchInventory.belongsToBranch('cabang_utama'), isFalse);

      const branchList = [
        CafeBranch(branchId: 'cabang_utama', nama: 'Pusat'),
        CafeBranch(branchId: 'cabang_jkt', nama: 'Jakarta'),
        CafeBranch(branchId: 'cabang_bdg', nama: 'Bandung'),
      ];
      final branchBlocked = RelationGuards.checkBranchDelete(
        branchId: 'cabang_jkt',
        branchName: 'Jakarta',
        branches: branchList,
        inventory: [branchInventory],
      );
      expect(branchBlocked.hasRelations, isTrue);
      expect(branchBlocked.message, contains('stok bahan baku'));

      final branchAllowed = RelationGuards.checkBranchDelete(
        branchId: 'cabang_bdg',
        branchName: 'Bandung',
        branches: branchList,
        inventory: [branchInventory],
      );
      expect(branchAllowed.hasRelations, isFalse);

      const mediaSettings = CafeSettings(
        mediaBaseUrl: 'https://rajaantawijaya.my.id/project/cafe_mayra/images/',
      );
      expect(
        mediaSettings.resolveMediaImageUrl('kopi-susu.jpg'),
        'https://rajaantawijaya.my.id/project/cafe_mayra/images/kopi-susu.jpg',
      );
      expect(
        mediaSettings.resolveMediaImageUrl('https://cdn.example.com/a.jpg'),
        'https://cdn.example.com/a.jpg',
      );

      final mediaItem = MediaImageItem(
        imageId: 'img_1',
        nama: 'Kopi Susu',
        url: 'https://rajaantawijaya.my.id/project/cafe_mayra/images/kopi-susu.jpg',
        createdAt: DateTime(2026, 12, 4),
      );
      final roundTripMedia = MediaImageItem.fromMap(
        mediaItem.toMap(),
        id: mediaItem.imageId,
      );
      expect(roundTripMedia.nama, 'Kopi Susu');
      expect(roundTripMedia.url, mediaItem.url);

      final mediaBlocked = RelationGuards.checkMediaDelete(
        imageUrl: mediaItem.url,
        imageName: mediaItem.nama,
        menus: [
          MenuItemModel(
            menuId: 'm_media',
            nama: 'Es Kopi Susu',
            kategori: 'Kopi',
            harga: 22000,
            deskripsi: '',
            gambarUrl: mediaItem.url,
            isAvailable: true,
          ),
        ],
      );
      expect(mediaBlocked.hasRelations, isTrue);
      expect(mediaBlocked.message, contains('Es Kopi Susu'));
    });

    test(
        'MenuItemModel blocks ordering when recipe is missing or inventory is insufficient',
        () {
      final now = DateTime(2026, 12, 5);
      final stock = [
        InventoryItem(
          itemId: 'inv_kopi',
          namaBahan: 'Biji Kopi',
          stokSaatIni: 36,
          satuan: 'gram',
          batasMinimum: 10,
          updatedAt: now,
        ),
      ];
      final noRecipeMenu = MenuItemModel(
        menuId: 'm_no_recipe',
        nama: 'Menu Baru',
        kategori: 'Kopi',
        harga: 20000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
      );
      final missingInvMenu = MenuItemModel(
        menuId: 'm_missing_inv',
        nama: 'Kopi Susu',
        kategori: 'Kopi',
        harga: 25000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
        resep: const [
          RecipeIngredient(
            inventoryItemId: 'inv_kopi',
            namaBahan: 'Biji Kopi',
            jumlahPakai: 18,
          ),
          RecipeIngredient(
            inventoryItemId: 'inv_susu',
            namaBahan: 'Susu UHT',
            jumlahPakai: 150,
          ),
        ],
      );
      final readyMenu = MenuItemModel(
        menuId: 'm_ready',
        nama: 'Espresso',
        kategori: 'Kopi',
        harga: 18000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
        resep: const [
          RecipeIngredient(
            inventoryItemId: 'inv_kopi',
            namaBahan: 'Biji Kopi',
            jumlahPakai: 18,
          ),
        ],
      );
      final disabledMenu = readyMenu.copyWith(isAvailable: false);

      expect(noRecipeMenu.hasRecipe, isFalse);
      expect(noRecipeMenu.isOrderableWithInventory(stock), isFalse);
      expect(noRecipeMenu.unavailableBadgeLabel(stock), 'Belum Ada Resep');
      expect(
        noRecipeMenu.unavailableBadgeLabel(stock, uppercase: true),
        'BELUM ADA RESEP',
      );

      expect(missingInvMenu.hasRecipe, isTrue);
      expect(missingInvMenu.maxServingsFromInventory(stock), 0);
      expect(missingInvMenu.isOutOfIngredients(stock), isTrue);
      expect(missingInvMenu.isOrderableWithInventory(stock), isFalse);
      expect(missingInvMenu.unavailableBadgeLabel(stock), 'Bahan Habis');

      expect(readyMenu.isOrderableWithInventory(stock), isTrue);
      expect(readyMenu.maxServingsFromInventory(stock), 2);
      expect(readyMenu.unavailableBadgeLabel(stock), isNull);

      expect(disabledMenu.isOrderableWithInventory(stock), isFalse);
      expect(disabledMenu.unavailableBadgeLabel(stock), 'Habis');
    });
  });

  group('Packaging, Cup Variants & Add-On Raw Materials', () {
    test('checks add-on stock availability and respects unlinked add-ons', () {
      final inv = [
        InventoryItem(
          itemId: 'inv_oat',
          namaBahan: 'Oat Milk',
          stokSaatIni: 0,
          satuan: 'ml',
          batasMinimum: 200,
          updatedAt: DateTime(2026, 12, 5),
        ),
        InventoryItem(
          itemId: 'inv_kopi',
          namaBahan: 'Biji Kopi',
          stokSaatIni: 100,
          satuan: 'gram',
          batasMinimum: 50,
          updatedAt: DateTime(2026, 12, 5),
        ),
      ];

      const linkedReady = MenuAddonOption(
        nama: 'Extra Shot',
        harga: 5000,
        inventoryItemId: 'inv_kopi',
        namaBahan: 'Biji Kopi',
        jumlahPakai: 18,
      );
      const linkedEmpty = MenuAddonOption(
        nama: 'Oat Milk',
        harga: 7000,
        inventoryItemId: 'inv_oat',
        namaBahan: 'Oat Milk',
        jumlahPakai: 60,
      );
      const unlinked = MenuAddonOption(nama: 'Catatan Khusus', harga: 0);

      expect(linkedReady.hasInventoryLink, isTrue);
      expect(linkedReady.isAvailableWithInventory(inv), isTrue);
      expect(linkedEmpty.isAvailableWithInventory(inv), isFalse);
      expect(unlinked.hasInventoryLink, isFalse);
      expect(unlinked.isAvailableWithInventory(inv), isTrue);
    });

    test('enforces cup variants on all services and bowl packaging on takeaway only', () {
      final stock = [
        InventoryItem(
          itemId: 'inv_kopi',
          namaBahan: 'Biji Kopi',
          stokSaatIni: 500,
          satuan: 'gram',
          batasMinimum: 50,
          updatedAt: DateTime(2026, 12, 5),
        ),
        InventoryItem(
          itemId: 'inv_cup_16',
          namaBahan: 'Cup Iced PET 16oz + Lid',
          stokSaatIni: 2,
          satuan: 'pcs',
          batasMinimum: 10,
          updatedAt: DateTime(2026, 12, 5),
        ),
        InventoryItem(
          itemId: 'inv_cup_hot',
          namaBahan: 'Cup Hot Paper 12oz + Sleeve',
          stokSaatIni: 0,
          satuan: 'pcs',
          batasMinimum: 10,
          updatedAt: DateTime(2026, 12, 5),
        ),
        InventoryItem(
          itemId: 'inv_beras',
          namaBahan: 'Beras Jepang',
          stokSaatIni: 1000,
          satuan: 'gram',
          batasMinimum: 200,
          updatedAt: DateTime(2026, 12, 5),
        ),
        InventoryItem(
          itemId: 'inv_bowl',
          namaBahan: 'Paper Bowl 650ml + Lid',
          stokSaatIni: 0,
          satuan: 'pcs',
          batasMinimum: 10,
          updatedAt: DateTime(2026, 12, 5),
        ),
      ];

      final drink = MenuItemModel(
        menuId: 'm_latte',
        nama: 'Cafe Latte',
        kategori: 'Kopi',
        harga: 25000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
        variants: const [
          MenuVariantOption(
            nama: 'Regular',
            harga: 25000,
            packagingInventoryItemId: 'inv_cup_16',
            packagingNamaBahan: 'Cup Iced PET 16oz + Lid',
            packagingQty: 1,
          ),
          MenuVariantOption(
            nama: 'Hot 12oz',
            harga: 24000,
            packagingInventoryItemId: 'inv_cup_hot',
            packagingNamaBahan: 'Cup Hot Paper 12oz + Sleeve',
            packagingQty: 1,
          ),
        ],
        resep: const [
          RecipeIngredient(
            inventoryItemId: 'inv_kopi',
            namaBahan: 'Biji Kopi',
            jumlahPakai: 18,
          ),
        ],
      );

      expect(
        drink.variants![0].isAvailableWithInventory(stock),
        isTrue,
      );
      expect(
        drink.variants![1].isAvailableWithInventory(stock),
        isFalse,
      );
      expect(
        drink.isOrderableWithInventory(stock, serviceType: ServiceType.dineIn),
        isTrue,
      );
      expect(
        drink.isOrderableWithInventory(
          stock,
          serviceType: ServiceType.dineIn,
          variantName: 'Hot 12oz',
        ),
        isFalse,
      );
      expect(
        drink.maxServingsFromInventory(
          stock,
          serviceType: ServiceType.takeaway,
          variantName: 'Regular',
        ),
        2,
      );

      final foodBowl = MenuItemModel(
        menuId: 'm_bowl',
        nama: 'Teriyaki Bowl',
        kategori: 'Makanan Berat',
        harga: 38000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
        takeawayPackagingInventoryItemId: 'inv_bowl',
        takeawayPackagingNamaBahan: 'Paper Bowl 650ml + Lid',
        takeawayPackagingQty: 1,
        resep: const [
          RecipeIngredient(
            inventoryItemId: 'inv_beras',
            namaBahan: 'Beras Jepang',
            jumlahPakai: 200,
          ),
        ],
      );

      // Dine-in ignores takeaway-only bowl stock; takeaway requires it.
      expect(
        foodBowl.isOrderableWithInventory(stock, serviceType: ServiceType.dineIn),
        isTrue,
      );
      expect(
        foodBowl.maxServingsFromInventory(
          stock,
          serviceType: ServiceType.dineIn,
        ),
        5,
      );
      expect(
        foodBowl.isOrderableWithInventory(
          stock,
          serviceType: ServiceType.takeaway,
        ),
        isFalse,
      );
      expect(
        foodBowl.unavailableBadgeLabel(
          stock,
          serviceType: ServiceType.takeaway,
        ),
        'Bahan Habis',
      );
    });

    test('OrderRepository.computeInventoryUsage deducts cup, takeaway-only bowl, and add-ons', () {
      const settings = CafeSettings(
        addonTemplates: [
          MenuAddonOption(
            nama: 'Gula',
            harga: 0,
            inventoryItemId: 'inv_gula',
            namaBahan: 'Sirup Gula',
            jumlahPakai: 15,
          ),
          MenuAddonOption(
            nama: 'Extra Espresso Shot',
            harga: 5000,
            inventoryItemId: 'inv_kopi',
            namaBahan: 'Biji Kopi',
            jumlahPakai: 18,
          ),
        ],
      );

      const drink = MenuItemModel(
        menuId: 'm_latte',
        nama: 'Cafe Latte',
        kategori: 'Kopi',
        harga: 25000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
        variants: [
          MenuVariantOption(
            nama: 'Hot 12oz',
            harga: 24000,
            packagingInventoryItemId: 'inv_cup_hot',
            packagingNamaBahan: 'Cup Hot Paper 12oz + Sleeve',
            packagingQty: 1,
          ),
        ],
        customAddons: [
          MenuAddonOption(
            nama: 'Gula',
            harga: 0,
            inventoryItemId: 'inv_gula',
            namaBahan: 'Sirup Gula',
            jumlahPakai: 15,
          ),
          MenuAddonOption(
            nama: 'Extra Espresso Shot',
            harga: 5000,
            inventoryItemId: 'inv_kopi',
            namaBahan: 'Biji Kopi',
            jumlahPakai: 18,
          ),
        ],
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_kopi',
            namaBahan: 'Biji Kopi',
            jumlahPakai: 18,
          ),
        ],
      );

      const bowlMenu = MenuItemModel(
        menuId: 'm_bowl',
        nama: 'Teriyaki Bowl',
        kategori: 'Makanan Berat',
        harga: 38000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
        takeawayPackagingInventoryItemId: 'inv_bowl',
        takeawayPackagingNamaBahan: 'Paper Bowl 650ml + Lid',
        takeawayPackagingQty: 1,
        customAddons: [
          MenuAddonOption(
            nama: 'Telur Mata Sapi',
            harga: 5000,
            inventoryItemId: 'inv_telur',
            namaBahan: 'Telur Ayam',
            jumlahPakai: 1,
          ),
        ],
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_beras',
            namaBahan: 'Beras',
            jumlahPakai: 200,
          ),
        ],
      );

      final items = [
        const OrderItem(
          menuId: 'm_latte',
          namaMenu: 'Cafe Latte',
          cupSize: 'Hot 12oz',
          selectedAddons: ['Gula', 'Extra Espresso Shot'],
          hargaSatuan: 29000,
          qty: 2,
        ),
        const OrderItem(
          menuId: 'm_bowl',
          namaMenu: 'Teriyaki Bowl',
          selectedAddons: ['Telur Mata Sapi'],
          hargaSatuan: 43000,
          qty: 3,
        ),
      ];

      final dineInOrder = OrderModel(
        orderId: 'o_dine',
        orderNumber: 'TRX-0512-2026-001',
        customerId: 'c1',
        customerName: 'Tamu',
        kasirId: 'k1',
        tipeOrder: OrderType.posWeb,
        tipeLayanan: ServiceType.dineIn,
        items: items,
        subtotal: 187000,
        diskon: 0,
        pajak: 0,
        biayaLayanan: 0,
        totalHarga: 187000,
        metodeBayar: PaymentMethod.qris,
        uangDiterima: 187000,
        kembalian: 0,
        statusBayar: PaymentStatus.lunas,
        statusPesanan: OrderStatus.selesai,
        createdAt: DateTime(2026, 12, 5),
      );
      final dineInUsage = OrderRepository.computeInventoryUsage(
        dineInOrder,
        const [drink, bowlMenu],
        settings: settings,
      );
      // Coffee: 2 * 18 (base) + 2 * 18 (extra shot) = 72
      expect(dineInUsage['inv_kopi'], 72);
      // Gula free add-on: 2 * 15 = 30
      expect(dineInUsage['inv_gula'], 30);
      // Hot cup deducted even on Dine-In
      expect(dineInUsage['inv_cup_hot'], 2);
      // Bowl NOT deducted on Dine-In
      expect(dineInUsage.containsKey('inv_bowl'), isFalse);
      expect(dineInUsage['inv_telur'], 3);
      expect(dineInUsage['inv_beras'], 600);

      final takeawayOrder = OrderModel(
        orderId: 'o_take',
        orderNumber: 'TRX-0512-2026-002',
        customerId: 'c2',
        customerName: 'Tamu 2',
        kasirId: 'k1',
        tipeOrder: OrderType.appAndroid,
        tipeLayanan: ServiceType.takeaway,
        items: items,
        subtotal: 187000,
        diskon: 0,
        pajak: 0,
        biayaLayanan: 0,
        totalHarga: 187000,
        metodeBayar: PaymentMethod.qris,
        uangDiterima: 187000,
        kembalian: 0,
        statusBayar: PaymentStatus.lunas,
        statusPesanan: OrderStatus.selesai,
        createdAt: DateTime(2026, 12, 5),
      );
      final takeawayUsage = OrderRepository.computeInventoryUsage(
        takeawayOrder,
        const [drink, bowlMenu],
        settings: settings,
      );
      expect(takeawayUsage['inv_cup_hot'], 2);
      expect(takeawayUsage['inv_bowl'], 3);
    });

    test('RelationGuards blocks deleting cup, bowl, and add-on inventory items', () {
      const menus = [
        MenuItemModel(
          menuId: 'm1',
          nama: 'Latte',
          kategori: 'Kopi',
          harga: 25000,
          deskripsi: '',
          gambarUrl: '',
          isAvailable: true,
          variants: [
            MenuVariantOption(
              nama: 'Hot 12oz',
              harga: 24000,
              packagingInventoryItemId: 'inv_cup_hot',
              packagingNamaBahan: 'Cup Hot 12oz',
              packagingQty: 1,
            ),
          ],
          takeawayPackagingInventoryItemId: 'inv_bowl',
          takeawayPackagingNamaBahan: 'Paper Bowl',
          customAddons: [
            MenuAddonOption(
              nama: 'Caramel',
              harga: 4000,
              inventoryItemId: 'inv_caramel',
              namaBahan: 'Sirup Caramel',
              jumlahPakai: 15,
            ),
          ],
        ),
      ];
      const settings = CafeSettings(
        presetDrinkAddons: [
          MenuAddonOption(
            nama: 'Oat Milk',
            harga: 7000,
            inventoryItemId: 'inv_oat',
            namaBahan: 'Oat Milk',
            jumlahPakai: 60,
          ),
        ],
      );

      expect(
        RelationGuards.checkInventoryDelete(
          itemId: 'inv_cup_hot',
          menus: menus,
          settings: settings,
        ).hasRelations,
        isTrue,
      );
      expect(
        RelationGuards.checkInventoryDelete(
          itemId: 'inv_bowl',
          menus: menus,
          settings: settings,
        ).hasRelations,
        isTrue,
      );
      expect(
        RelationGuards.checkInventoryDelete(
          itemId: 'inv_caramel',
          menus: menus,
          settings: settings,
        ).hasRelations,
        isTrue,
      );
      expect(
        RelationGuards.checkInventoryDelete(
          itemId: 'inv_oat',
          menus: menus,
          settings: settings,
        ).hasRelations,
        isTrue,
      );
      expect(
        RelationGuards.checkInventoryDelete(
          itemId: 'inv_unused',
          menus: menus,
          settings: settings,
        ).hasRelations,
        isFalse,
      );
    });

    test('buildIntegratedStockAndMenuBundle unifies Ukuran and Temperatur in requiredGroups with cup rules', () {
      final bundle = DebugResetService.buildIntegratedStockAndMenuBundle(
        branchId: 'branch_utama',
        nowOverride: DateTime(2026, 12, 5),
      );

      final latte = bundle.menus.firstWhere(
        (m) =>
            !m.nama.toLowerCase().contains('hot') &&
            (m.requiredGroups?.length ?? 0) >= 2,
      );
      // Unified: Ukuran + Temperatur live together in requiredGroups (no split legacy variants)
      expect(latte.variants, isEmpty);
      final reqGroups = latte.requiredGroups ?? const [];
      expect(reqGroups.map((g) => g.judul).toList(), ['Ukuran', 'Temperatur']);
      final ukuranGroup = reqGroups.first;
      final tempGroup = reqGroups[1];
      expect(
        ukuranGroup.options.map((o) => o.nama).toList(),
        ['Regular', 'Medium', 'Large'],
      );
      expect(
        tempGroup.options.map((o) => o.nama).toList(),
        ['Ice', 'Hot'],
      );
      // Medium & Large carry additive primary ingredient usage
      final mediumOpt =
          ukuranGroup.options.firstWhere((o) => o.nama == 'Medium');
      final largeOpt = ukuranGroup.options.firstWhere((o) => o.nama == 'Large');
      expect(mediumOpt.hasInventoryLink, isTrue);
      expect(largeOpt.hasInventoryLink, isTrue);
      expect(largeOpt.jumlahPakai, greaterThan(mediumOpt.jumlahPakai));

      // Combination packaging rules map Ukuran x Temperatur -> exact Iced/Hot cups
      final medIceRule = latte.matchRequiredCombinationRule({
        'req_ukuran': 'Medium',
        'req_temperatur': 'Ice',
      });
      final largeIceRule = latte.matchRequiredCombinationRule({
        'req_ukuran': 'Large',
        'req_temperatur': 'Ice',
      });
      final regHotRule = latte.matchRequiredCombinationRule({
        'req_ukuran': 'Regular',
        'req_temperatur': 'Hot',
      });
      expect(
        medIceRule?.takeawayPackagingNamaBahan.toLowerCase(),
        contains('18oz'),
      );
      expect(
        largeIceRule?.takeawayPackagingNamaBahan.toLowerCase(),
        contains('22oz'),
      );
      expect(
        regHotRule?.takeawayPackagingNamaBahan.toLowerCase(),
        contains('hot'),
      );
      // Cup should NOT be duplicated in base recipe when combination rules carry packaging.
      expect(
        latte.resep.any((r) => r.namaBahan.toLowerCase().contains('cup')),
        isFalse,
      );
      final seededSettings = CafeSettings(
        addonGroups:
            DebugResetService.buildLinkedAddonGroups(bundle.inventory),
      );
      expect(
        seededSettings.addonGroups.any((g) => g.groupId == 'grp_varian'),
        isFalse,
      );
      final latteGroups = seededSettings.resolveAddonGroupsForMenu(latte);
      expect(
        latteGroups.map((g) => g.judul).toList(),
        ['Ukuran', 'Temperatur', 'Level Gula', 'Topping Minuman'],
      );
      expect(latteGroups.first.isTopGroup, isTrue);
      final latteGroupOptions =
          latteGroups.expand((g) => g.options).toList();
      expect(
        latteGroupOptions.any(
          (a) =>
              a.nama == 'Oat Milk' &&
              a.hasInventoryLink &&
              !a.isAvailableWithInventory(bundle.inventory),
        ),
        isTrue,
      );

      // Debug bundle includes both beverages and food/pastry items with local debug assets
      expect(
        bundle.menus.any((m) => m.hasCategory('Makanan Berat')),
        isTrue,
      );
      expect(
        bundle.menus.any((m) => m.hasCategory('Snack & Pastry')),
        isTrue,
      );
      expect(
        bundle.menus.every(
          (m) => m.gambarUrl.startsWith('asset:assets/debug_menus/'),
        ),
        isTrue,
      );

      // Verify food menu deducts base recipe + food add-on + Takeaway Paper Bowl (and NOT on Dine-In)
      final katsu = bundle.menus.firstWhere(
        (m) => m.nama.contains('Chicken Katsu Mentai'),
      );
      final katsuTakeawayOrder = OrderModel(
        orderId: 'ord_katsu_ta',
        orderNumber: 'TRX-3012-2026-888',
        customerId: 'c1',
        customerName: 'Tester',
        kasirId: 'k1',
        tipeOrder: OrderType.posWeb,
        tipeLayanan: ServiceType.takeaway,
        items: [
          OrderItem(
            menuId: katsu.menuId,
            namaMenu: katsu.nama,
            hargaSatuan: katsu.harga,
            qty: 1,
            selectedAddons: const ['Level Pedas: Pedas', 'Topping Makanan: Extra Keju Leleh'],
          ),
        ],
        subtotal: katsu.harga,
        diskon: 0,
        pajak: 0,
        biayaLayanan: 0,
        totalHarga: katsu.harga,
        metodeBayar: PaymentMethod.qris,
        uangDiterima: katsu.harga,
        kembalian: 0,
        statusBayar: PaymentStatus.lunas,
        statusPesanan: OrderStatus.menunggu,
        createdAt: DateTime(2026, 12, 30),
      );
      final katsuTakeawayUsage = OrderRepository.computeInventoryUsage(
        katsuTakeawayOrder,
        bundle.menus,
        settings: seededSettings,
      );
      final katsuDineInOrder = OrderModel(
        orderId: 'ord_katsu_di',
        orderNumber: 'TRX-3012-2026-889',
        customerId: 'c1',
        customerName: 'Tester',
        kasirId: 'k1',
        tipeOrder: OrderType.posWeb,
        tipeLayanan: ServiceType.dineIn,
        items: katsuTakeawayOrder.items,
        subtotal: katsu.harga,
        diskon: 0,
        pajak: 0,
        biayaLayanan: 0,
        totalHarga: katsu.harga,
        metodeBayar: PaymentMethod.qris,
        uangDiterima: katsu.harga,
        kembalian: 0,
        statusBayar: PaymentStatus.lunas,
        statusPesanan: OrderStatus.menunggu,
        createdAt: DateTime(2026, 12, 30),
      );
      final katsuDineInUsage = OrderRepository.computeInventoryUsage(
        katsuDineInOrder,
        bundle.menus,
        settings: seededSettings,
      );
      expect(katsuTakeawayUsage[katsu.takeawayPackagingInventoryItemId], 1);
      expect(katsuDineInUsage[katsu.takeawayPackagingInventoryItemId], isNull);

      // Verify full stock deduction on a debug drink (base recipe + Medium extra + cup + Ice + Level Gula + Topping)
      final kopiSusu = bundle.menus.firstWhere(
        (m) => m.nama.contains('Gula Aren'),
      );
      final beansInv = bundle.inventory.firstWhere(
        (i) => i.namaBahan.toLowerCase().startsWith('beans espresso'),
      );
      final esBatuInv = bundle.inventory.firstWhere(
        (i) => i.namaBahan.toLowerCase().contains('es batu'),
      );
      final gulaCairInv = bundle.inventory.firstWhere(
        (i) => i.namaBahan.toLowerCase().contains('gula cair'),
      );
      final cup18Inv = bundle.inventory.firstWhere(
        (i) => i.namaBahan.toLowerCase().contains('18oz'),
      );
      final sampleOrder = OrderModel(
        orderId: 'ord_dbg_deduct',
        orderNumber: 'TRX-2912-2026-001',
        customerId: '',
        customerName: 'Guest',
        kasirId: 'staff_1',
        tipeOrder: OrderType.posWeb,
        tipeLayanan: ServiceType.takeaway,
        items: [
          OrderItem(
            menuId: kopiSusu.menuId,
            namaMenu: kopiSusu.nama,
            hargaSatuan: 31000,
            qty: 1,
            cupSize: 'Medium',
            selectedAddons: const [
              'Ukuran: Medium',
              'Temperatur: Ice',
              'Level Gula: Normal',
              'Topping Minuman: Extra Espresso Shot',
            ],
          ),
        ],
        subtotal: 31000,
        diskon: 0,
        pajak: 0,
        biayaLayanan: 0,
        totalHarga: 31000,
        metodeBayar: PaymentMethod.qris,
        uangDiterima: 31000,
        kembalian: 0,
        statusBayar: PaymentStatus.lunas,
        statusPesanan: OrderStatus.menunggu,
        createdAt: DateTime(2026, 12, 29),
      );
      final usage = OrderRepository.computeInventoryUsage(
        sampleOrder,
        bundle.menus,
        settings: seededSettings,
      );
      // 18g base + 5g medium extra + 18g extra espresso shot = 41g beans
      expect(usage[beansInv.itemId], 41);
      expect(usage[esBatuInv.itemId], 100);
      expect(usage[gulaCairInv.itemId], 15);
      expect(usage[cup18Inv.itemId], 1);

      // Bundling menus are removed from the integrated seeder.
      expect(
        bundle.menus.any((m) => m.hasCategory('Paket Bundling')),
        isFalse,
      );

      // Multi-branch buildSampleOrders distributes across branches & uses grouped add-ons.
      final multiBranchSettings = seededSettings.copyWith(
        branches: const [
          CafeBranch(branchId: 'cabang_utama', nama: 'Cafe Mayra Utama'),
          CafeBranch(branchId: 'cabang_2', nama: 'Cafe Mayra Cabang 2'),
        ],
      );
      final sampleOrders = DebugResetService.buildSampleOrders(
        count: 40,
        menus: bundle.menus,
        settings: multiBranchSettings,
      );
      expect(
        sampleOrders.any((o) => o.branchId == 'cabang_utama'),
        isTrue,
      );
      expect(
        sampleOrders.any((o) => o.branchId == 'cabang_2'),
        isTrue,
      );
      expect(
        sampleOrders.every(
          (o) => o.items.every((it) => it.sugarLevel == '-' && it.iceLevel == '-'),
        ),
        isTrue,
      );
      expect(
        sampleOrders.any(
          (o) => o.items.any(
            (it) => it.selectedAddons.any((a) => a.startsWith('Level Gula:')),
          ),
        ),
        isTrue,
      );
    });

    test('InventoryItem supports kategori serialization, legacy inference, and sample split', () {
      final now = DateTime(2026, 12, 5);
      final explicitPackaging = InventoryItem(
        itemId: 'p1',
        namaBahan: 'Botol Kaca 250ml',
        kategori: InventoryCategory.kemasan,
        stokSaatIni: 50,
        satuan: 'pcs',
        batasMinimum: 10,
        updatedAt: now,
      );
      final roundTrip = InventoryItem.fromMap(
        explicitPackaging.toMap(),
        id: 'p1',
      );
      expect(roundTrip.kategori, InventoryCategory.kemasan);

      // Legacy Firestore map without explicit `kategori` infers packaging by name.
      final legacyCup = InventoryItem.fromMap(
        {
          'nama_bahan': 'Cup Iced PET 16oz + Lid',
          'stok_saat_ini': 100,
          'satuan': 'pcs',
          'batas_minimum': 20,
        },
        id: 'legacy_cup',
      );
      final legacyCoffee = InventoryItem.fromMap(
        {
          'nama_bahan': 'Biji Kopi Arabica',
          'stok_saat_ini': 500,
          'satuan': 'gram',
          'batas_minimum': 100,
        },
        id: 'legacy_coffee',
      );
      expect(legacyCup.kategori, InventoryCategory.kemasan);
      expect(legacyCoffee.kategori, InventoryCategory.bahanBaku);

      final samples = DebugResetService.buildSampleInventory(nowOverride: now);
      expect(
        samples.where((i) => i.kategori == InventoryCategory.kemasan).length,
        7,
      );
      expect(
        samples.where((i) => i.kategori == InventoryCategory.bahanBaku).length,
        greaterThan(25),
      );
    });

    test('MenuVariantOption supports distinct Dine-In vs Takeaway packaging and round-trips', () {
      final now = DateTime(2026, 12, 6);
      final stock = [
        InventoryItem(
          itemId: 'inv_kopi',
          namaBahan: 'Biji Kopi',
          stokSaatIni: 500,
          satuan: 'gram',
          batasMinimum: 50,
          updatedAt: now,
        ),
        InventoryItem(
          itemId: 'inv_dine_cup',
          namaBahan: 'Cup Gelas Dine-In',
          kategori: InventoryCategory.kemasan,
          stokSaatIni: 0,
          satuan: 'pcs',
          batasMinimum: 10,
          updatedAt: now,
        ),
        InventoryItem(
          itemId: 'inv_take_cup',
          namaBahan: 'Cup PET Takeaway',
          kategori: InventoryCategory.kemasan,
          stokSaatIni: 25,
          satuan: 'pcs',
          batasMinimum: 10,
          updatedAt: now,
        ),
      ];

      const variant = MenuVariantOption(
        nama: 'Regular',
        harga: 25000,
        dineInPackagingInventoryItemId: 'inv_dine_cup',
        dineInPackagingNamaBahan: 'Cup Gelas Dine-In',
        dineInPackagingQty: 1,
        takeawayPackagingInventoryItemId: 'inv_take_cup',
        takeawayPackagingNamaBahan: 'Cup PET Takeaway',
        takeawayPackagingQty: 1,
      );

      final mapRoundTrip = MenuVariantOption.fromMap(variant.toMap());
      expect(mapRoundTrip.effectiveDineInPackagingId, 'inv_dine_cup');
      expect(mapRoundTrip.effectiveTakeawayPackagingId, 'inv_take_cup');

      final menu = MenuItemModel(
        menuId: 'm_split_pack',
        nama: 'Latte Dual Cup',
        kategori: 'Kopi',
        harga: 25000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
        variants: [mapRoundTrip],
        resep: const [
          RecipeIngredient(
            inventoryItemId: 'inv_kopi',
            namaBahan: 'Biji Kopi',
            jumlahPakai: 18,
          ),
        ],
      );

      // Dine-In packaging stock is 0 -> unavailable for Dine-In, available for Takeaway!
      expect(
        mapRoundTrip.isAvailableWithInventory(
          stock,
          serviceType: ServiceType.dineIn,
        ),
        isFalse,
      );
      expect(
        mapRoundTrip.isAvailableWithInventory(
          stock,
          serviceType: ServiceType.takeaway,
        ),
        isTrue,
      );
      expect(
        menu.isOrderableWithInventory(stock, serviceType: ServiceType.dineIn),
        isFalse,
      );
      expect(
        menu.isOrderableWithInventory(stock, serviceType: ServiceType.takeaway),
        isTrue,
      );

      final orderDine = OrderModel(
        orderId: 'o_d',
        orderNumber: 'TRX-0612-2026-001',
        customerId: 'c1',
        customerName: 'Tamu',
        kasirId: 'k1',
        tipeOrder: OrderType.posWeb,
        tipeLayanan: ServiceType.dineIn,
        items: const [
          OrderItem(
            menuId: 'm_split_pack',
            namaMenu: 'Latte Dual Cup',
            cupSize: 'Regular',
            hargaSatuan: 25000,
            qty: 2,
          ),
        ],
        subtotal: 50000,
        diskon: 0,
        pajak: 0,
        biayaLayanan: 0,
        totalHarga: 50000,
        metodeBayar: PaymentMethod.qris,
        uangDiterima: 50000,
        kembalian: 0,
        statusBayar: PaymentStatus.lunas,
        statusPesanan: OrderStatus.selesai,
        createdAt: now,
      );
      final usageDine = OrderRepository.computeInventoryUsage(orderDine, [menu]);
      expect(usageDine['inv_dine_cup'], 2);
      expect(usageDine.containsKey('inv_take_cup'), isFalse);

      final orderTake = OrderModel(
        orderId: 'o_t',
        orderNumber: 'TRX-0612-2026-002',
        customerId: 'c1',
        customerName: 'Tamu',
        kasirId: 'k1',
        tipeOrder: OrderType.appAndroid,
        tipeLayanan: ServiceType.takeaway,
        items: orderDine.items,
        subtotal: 50000,
        diskon: 0,
        pajak: 0,
        biayaLayanan: 0,
        totalHarga: 50000,
        metodeBayar: PaymentMethod.qris,
        uangDiterima: 50000,
        kembalian: 0,
        statusBayar: PaymentStatus.lunas,
        statusPesanan: OrderStatus.selesai,
        createdAt: now,
      );
      final usageTake = OrderRepository.computeInventoryUsage(orderTake, [menu]);
      expect(usageTake['inv_take_cup'], 2);
      expect(usageTake.containsKey('inv_dine_cup'), isFalse);

      expect(
        RelationGuards.checkInventoryDelete(
          itemId: 'inv_dine_cup',
          menus: [menu],
        ).hasRelations,
        isTrue,
      );
      expect(
        RelationGuards.checkInventoryDelete(
          itemId: 'inv_take_cup',
          menus: [menu],
        ).hasRelations,
        isTrue,
      );
    });

    test('CafeSettings customerShowBanner and customerBanners round-trip and block media deletion', () {
      const settings = CafeSettings(
        customerShowBanner: false,
        displayCustomSlides: [
          DisplayCustomSlide(
            id: 'legacy_1',
            badge: 'LAMA',
            title: 'Banner Layar Kasir',
            imageUrl: 'https://example.com/legacy.jpg',
          ),
        ],
        customerBanners: [
          DisplayCustomSlide(
            id: 'cust_1',
            badge: 'PROMO',
            title: 'Bundling Kopi Hemat',
            subtitle: 'Diskon 20% pagi hari',
            imageUrl: 'https://example.com/banner1.jpg',
            isActive: true,
          ),
          DisplayCustomSlide(
            id: 'cust_2',
            badge: 'OFF',
            title: 'Banner Nonaktif',
            imageUrl: 'https://example.com/banner2.jpg',
            isActive: false,
          ),
        ],
      );

      final roundTrip = CafeSettings.fromMap(settings.toMap());
      expect(roundTrip.customerShowBanner, isFalse);
      expect(roundTrip.customerBanners.length, 2);
      expect(roundTrip.customerBanners.first.title, 'Bundling Kopi Hemat');

      final activeOnly = roundTrip.resolveCustomerBanners();
      expect(activeOnly.length, 1);
      expect(activeOnly.first.id, 'cust_1');

      // Fallback to displayCustomSlides when customerBanners is empty.
      final legacyFallback = roundTrip.copyWith(customerBanners: const []);
      expect(legacyFallback.resolveCustomerBanners().length, 1);
      expect(legacyFallback.resolveCustomerBanners().first.id, 'legacy_1');

      // RelationGuards blocks deleting images used by customerBanners.
      expect(
        RelationGuards.checkMediaDelete(
          imageUrl: 'https://example.com/banner1.jpg',
          settings: roundTrip,
        ).hasRelations,
        isTrue,
      );
    });

    test('CafeSettings custom receipt options round-trip via toMap and fromMap', () {
      const settings = CafeSettings(
        headerStruk: 'Halo Pelanggan Setia',
        footerStruk: 'Sampai jumpa lagi!',
        printLogo: true,
        receiptLogoBase64: 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAAB',
        receiptShowSlogan: false,
        receiptShowBranch: false,
        receiptShowPhone: false,
        receiptShowCustomizations: false,
        receiptShowWifi: true,
        receiptWifiName: 'CafeMayra_5G',
        receiptWifiPassword: 'kopienak123',
        receiptPromoText: 'Tunjukkan struk ini untuk diskon 10% besok!',
      );

      final rt = CafeSettings.fromMap(settings.toMap());
      expect(rt.headerStruk, 'Halo Pelanggan Setia');
      expect(rt.footerStruk, 'Sampai jumpa lagi!');
      expect(rt.printLogo, isTrue);
      expect(rt.receiptLogoBase64, 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAAB');
      expect(rt.receiptShowSlogan, isFalse);
      expect(rt.receiptShowBranch, isFalse);
      expect(rt.receiptShowPhone, isFalse);
      expect(rt.receiptShowCustomizations, isFalse);
      expect(rt.receiptShowWifi, isTrue);
      expect(rt.receiptWifiName, 'CafeMayra_5G');
      expect(rt.receiptWifiPassword, 'kopienak123');
      expect(
        rt.receiptPromoText,
        'Tunjukkan struk ini untuk diskon 10% besok!',
      );
    });

    test(
        'MenuVariantOption extraResep merges with base recipe for stock, HPP, order usage, and RelationGuards',
        () {
      final now = DateTime(2026, 12, 15);
      final inventory = [
        InventoryItem(
          itemId: 'inv_kopi',
          namaBahan: 'Biji Kopi Arabica',
          kategori: InventoryCategory.bahanBaku,
          stokSaatIni: 16, // enough for Regular (14g) but NOT Medium (18g)
          satuan: 'gram',
          batasMinimum: 5,
          hargaPerSatuan: 300,
          updatedAt: now,
        ),
        InventoryItem(
          itemId: 'inv_sirup',
          namaBahan: 'Sirup Vanilla',
          kategori: InventoryCategory.bahanBaku,
          stokSaatIni: 200,
          satuan: 'ml',
          batasMinimum: 20,
          hargaPerSatuan: 50,
          updatedAt: now,
        ),
      ];

      const americano = MenuItemModel(
        menuId: 'm_ame',
        nama: 'Americano',
        kategori: 'Kopi',
        harga: 22000,
        deskripsi: 'Espresso + air',
        gambarUrl: '',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_kopi',
            namaBahan: 'Biji Kopi Arabica',
            jumlahPakai: 14,
          ),
        ],
        variants: [
          MenuVariantOption(nama: 'Regular', harga: 22000),
          MenuVariantOption(
            nama: 'Medium',
            harga: 26000,
            extraResep: [
              RecipeIngredient(
                inventoryItemId: 'inv_kopi',
                namaBahan: 'Biji Kopi Arabica',
                jumlahPakai: 4,
              ),
              RecipeIngredient(
                inventoryItemId: 'inv_sirup',
                namaBahan: 'Sirup Vanilla',
                jumlahPakai: 10,
              ),
            ],
          ),
        ],
      );

      final roundTrip = MenuItemModel.fromMap(americano.toMap(), id: 'm_ame');
      expect(roundTrip.variants![1].extraResep.length, 2);

      final mediumRecipe = roundTrip.effectiveRecipeForVariant('Medium');
      expect(mediumRecipe.length, 2);
      expect(mediumRecipe[0].jumlahPakai, 18); // 14 + 4
      expect(mediumRecipe[1].jumlahPakai, 10);

      // HPP reflects base (14*300 = 4200) vs Medium (18*300 + 10*50 = 5900).
      expect(roundTrip.calculateHpp(inventory, variantName: 'Regular'), 4200);
      expect(roundTrip.calculateHpp(inventory, variantName: 'Medium'), 5900);

      // With 16g stock: Regular (14g) has 1 serving; Medium (18g) is 0 (Habis).
      expect(
        roundTrip.maxServingsFromInventory(inventory, variantName: 'Regular'),
        1,
      );
      expect(
        roundTrip.maxServingsFromInventory(inventory, variantName: 'Medium'),
        0,
      );
      expect(
        roundTrip.variants![1].isAvailableWithInventory(
          inventory,
          baseResep: roundTrip.resep,
        ),
        isFalse,
      );
      // Overall menu still shows 1 serving because Regular is still orderable.
      expect(roundTrip.maxServingsFromInventory(inventory), 1);

      // Order deduction uses 18g Biji Kopi + 10ml Sirup Vanilla for Medium.
      final mediumOrder = OrderModel(
        orderId: 'o_med',
        orderNumber: 'TRX-1512-2026-001',
        customerId: 'c1',
        customerName: 'Budi',
        kasirId: 'k1',
        tipeOrder: OrderType.posWeb,
        tipeLayanan: ServiceType.dineIn,
        items: const [
          OrderItem(
            menuId: 'm_ame',
            namaMenu: 'Americano',
            hargaSatuan: 26000,
            qty: 2,
            cupSize: 'Medium',
          ),
        ],
        subtotal: 52000,
        diskon: 0,
        pajak: 0,
        biayaLayanan: 0,
        totalHarga: 52000,
        metodeBayar: PaymentMethod.tunai,
        uangDiterima: 60000,
        kembalian: 8000,
        statusBayar: PaymentStatus.lunas,
        statusPesanan: OrderStatus.menunggu,
        createdAt: now,
      );
      final usage = OrderRepository.computeInventoryUsage(
        mediumOrder,
        [roundTrip],
      );
      expect(usage['inv_kopi'], 36); // (14 + 4) * 2
      expect(usage['inv_sirup'], 20); // 10 * 2

      // RelationGuards blocks deleting Sirup Vanilla used only in Medium extraResep.
      expect(
        RelationGuards.checkInventoryDelete(
          itemId: 'inv_sirup',
          menus: [roundTrip],
        ).hasRelations,
        isTrue,
      );
    });
  });

  group('InputValidators strict validation & formatters', () {
    test('parses Indonesian decimals & Rupiah integers while rejecting NaN/symbols', () {
      expect(InputValidators.parseDecimal('0,15'), closeTo(0.15, 0.0001));
      expect(InputValidators.parseDecimal('12.5'), closeTo(12.5, 0.0001));
      expect(InputValidators.parseDecimal('NaN'), isNull);
      expect(InputValidators.parseDecimal('Infinity'), isNull);
      expect(InputValidators.parseDecimal('12.3.4'), isNull);

      expect(InputValidators.parseRupiah('25000'), 25000);
      expect(InputValidators.parseRupiah('25.000'), isNull);
      expect(InputValidators.parseRupiah('-5000'), isNull);
      expect(InputValidators.parseRupiah('abc'), isNull);
    });

    test('validates email, phone, text bounds, percent, and URLs strictly', () {
      expect(InputValidators.validateEmail('user@example.com', required: true), isNull);
      expect(InputValidators.validateEmail('a@b', required: true), isNotNull);
      expect(InputValidators.validateEmail('user@@mail.com', required: true), isNotNull);
      expect(InputValidators.validateEmail('', required: false), isNull);

      expect(InputValidators.validatePhone('0812-3456-7890', required: true), isNull);
      expect(InputValidators.validatePhone('+62 812 3456 7890', required: true), isNull);
      expect(InputValidators.validatePhone('12345', required: true), isNotNull);
      expect(InputValidators.validatePhone('0812abc999', required: true), isNotNull);
      expect(InputValidators.validatePhone('', required: false), isNull);

      expect(
        InputValidators.validateText('A', label: 'Nama', minLength: 2, maxLength: 80),
        isNotNull,
      );
      expect(
        InputValidators.validateText('Kopi', label: 'Nama', minLength: 2, maxLength: 80),
        isNull,
      );

      expect(InputValidators.validatePercent('10.5', label: 'Pajak'), isNull);
      expect(InputValidators.validatePercent('10,5', label: 'Pajak'), isNull);
      expect(InputValidators.validatePercent('150', label: 'Pajak'), isNotNull);
      expect(InputValidators.validatePercent('-1', label: 'Pajak'), isNotNull);

      expect(
        InputValidators.validateUrl(
          'https://rajaantawijaya.my.id/demo/',
          label: 'URL',
          required: true,
        ),
        isNull,
      );
      expect(
        InputValidators.validateUrl(
          'ftp://invalid.example',
          label: 'URL',
          required: true,
        ),
        isNotNull,
      );
      expect(
        InputValidators.validateUrl('', label: 'URL', required: false),
        isNull,
      );
    });
  });

  group('Global menu multi-branch inventory auto-copy (qty 0)', () {
    test('copies missing global menu ingredients/packaging to Cafe 2 with qty 0 and links stock checks & HPP', () {
      final now = DateTime(2026, 12, 15);
      const settings = CafeSettings(
        branches: [
          CafeBranch(branchId: 'cabang_utama', nama: 'Cafe 1'),
          CafeBranch(branchId: 'cabang_2', nama: 'Cafe 2'),
        ],
      );

      final cafe1Inventory = [
        InventoryItem(
          itemId: 'inv_kopi',
          namaBahan: 'Biji Kopi Arabica',
          namaBrand: 'Otten',
          kategori: InventoryCategory.bahanBaku,
          stokSaatIni: 1000,
          satuan: 'gram',
          batasMinimum: 200,
          hargaBeliPerBrand: 260000,
          isiPerBrand: 1000,
          hargaPerSatuan: 260,
          branchId: 'cabang_utama',
          updatedAt: now,
        ),
        InventoryItem(
          itemId: 'inv_cup_16',
          namaBahan: 'Cup Iced 16oz',
          namaBrand: 'StarSide',
          kategori: InventoryCategory.kemasan,
          stokSaatIni: 100,
          satuan: 'pcs',
          batasMinimum: 20,
          hargaPerSatuan: 750,
          branchId: 'cabang_utama',
          updatedAt: now,
        ),
        InventoryItem(
          itemId: 'inv_khusus_c1',
          namaBahan: 'Sirup Khusus Cafe 1',
          kategori: InventoryCategory.bahanBaku,
          stokSaatIni: 500,
          satuan: 'ml',
          batasMinimum: 50,
          hargaPerSatuan: 40,
          branchId: 'cabang_utama',
          updatedAt: now,
        ),
      ];

      const globalAmericano = MenuItemModel(
        menuId: 'm_global_ame',
        nama: 'Americano Global',
        kategori: 'Kopi Klasik',
        harga: 20000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
        branchId: '', // Global menu
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_kopi',
            namaBahan: 'Biji Kopi Arabica',
            jumlahPakai: 14,
          ),
        ],
        variants: [
          MenuVariantOption(
            nama: 'Regular',
            harga: 20000,
            dineInPackagingInventoryItemId: 'inv_cup_16',
            dineInPackagingNamaBahan: 'Cup Iced 16oz',
            takeawayPackagingInventoryItemId: 'inv_cup_16',
            takeawayPackagingNamaBahan: 'Cup Iced 16oz',
          ),
        ],
      );

      const cafe1OnlyMenu = MenuItemModel(
        menuId: 'm_c1_only',
        nama: 'Menu Khusus Cafe 1',
        kategori: 'Signature Mayra',
        harga: 28000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
        branchId: 'cabang_utama',
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_khusus_c1',
            namaBahan: 'Sirup Khusus Cafe 1',
            jumlahPakai: 20,
          ),
        ],
      );

      final copies = InventoryRepository.buildMissingGlobalBranchCopies(
        menus: const [globalAmericano, cafe1OnlyMenu],
        inventory: cafe1Inventory,
        settings: settings,
        now: now,
      );

      // Only global menu ingredients (inv_kopi & inv_cup_16) copied to Cafe 2 with qty 0.
      expect(copies.length, 2);
      expect(copies.every((c) => c.branchId == 'cabang_2'), isTrue);
      expect(copies.every((c) => c.stokSaatIni == 0), isTrue);
      expect(
        copies.map((c) => c.sourceItemId).toSet(),
        {'inv_kopi', 'inv_cup_16'},
      );
      expect(
        copies.any((c) => c.sourceItemId == 'inv_khusus_c1'),
        isFalse,
      );

      // Round-trip preserves source_item_id.
      final roundTripCopy = InventoryItem.fromMap(copies.first.toMap());
      expect(roundTripCopy.sourceItemId, copies.first.sourceItemId);
      expect(roundTripCopy.stokSaatIni, 0);

      // Re-running planner after copies exist produces 0 duplicates.
      final combinedInventory = [...cafe1Inventory, ...copies];
      final secondPass = InventoryRepository.buildMissingGlobalBranchCopies(
        menus: const [globalAmericano, cafe1OnlyMenu],
        inventory: combinedInventory,
        settings: settings,
        now: now,
      );
      expect(secondPass, isEmpty);

      // In Cafe 2 with qty 0: Global Americano shows Bahan Habis (0 servings) and still computes HPP.
      expect(
        globalAmericano.isOrderableWithInventory(
          copies,
          serviceType: ServiceType.dineIn,
        ),
        isFalse,
      );
      expect(
        globalAmericano.unavailableBadgeLabel(
          copies,
          serviceType: ServiceType.dineIn,
        ),
        'Bahan Habis',
      );
      expect(globalAmericano.calculateHpp(copies), 14 * 260);

      // After Cafe 2 restocks its copied items: Global Americano becomes orderable in Cafe 2!
      final restockedCafe2 = copies
          .map(
            (c) => c.copyWith(
              stokSaatIni: c.sourceItemId == 'inv_kopi' ? 140 : 10,
            ),
          )
          .toList();
      expect(
        globalAmericano.maxServingsFromInventory(
          restockedCafe2,
          serviceType: ServiceType.dineIn,
        ),
        10,
      );
      expect(
        globalAmericano.isOrderableWithInventory(
          restockedCafe2,
          serviceType: ServiceType.dineIn,
        ),
        isTrue,
      );

      // RelationGuards blocks deleting Cafe 2's cloned item while used by Global Americano.
      final delCheck = RelationGuards.checkInventoryDelete(
        itemId: restockedCafe2.first.itemId,
        sourceItemId: restockedCafe2.first.sourceItemId,
        branchId: 'cabang_2',
        menus: const [globalAmericano],
      );
      expect(delCheck.hasRelations, isTrue);
    });

    test(
        'AddonGroupTemplate round-trips, avoids option name collisions, deducts stock, and guards deletion',
        () {
      const gulaGroup = AddonGroupTemplate(
        groupId: 'grp_gula',
        judul: 'Level Gula',
        allowMultiple: false,
        isRequired: true,
        options: [
          MenuAddonOption(
            nama: 'Normal',
            harga: 0,
            inventoryItemId: 'inv_gula',
            namaBahan: 'Sirup Gula',
            jumlahPakai: 15,
          ),
          MenuAddonOption(nama: 'No Sugar', harga: 0),
        ],
      );
      const esGroup = AddonGroupTemplate(
        groupId: 'grp_es',
        judul: 'Es / Suhu',
        allowMultiple: false,
        isRequired: true,
        options: [
          MenuAddonOption(
            nama: 'Normal',
            harga: 0,
            inventoryItemId: 'inv_es',
            namaBahan: 'Es Batu',
            jumlahPakai: 100,
          ),
          MenuAddonOption(nama: 'Hot', harga: 0),
        ],
      );

      final parsed = CafeSettings.fromMap(
        const CafeSettings(addonGroups: [gulaGroup, esGroup]).toMap(),
      );
      expect(parsed.addonGroups.length, 2);
      expect(parsed.addonGroups.first.ruleBadgeLabel, 'Pilih 1');

      const kopi = MenuItemModel(
        menuId: 'm_kopi',
        nama: 'Americano',
        kategori: 'Kopi Klasik',
        harga: 20000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
        addonGroupIds: ['grp_gula', 'grp_es'],
      );
      expect(
        parsed.resolveAddonGroupsForMenu(kopi).map((g) => g.judul).toList(),
        ['Level Gula', 'Es / Suhu'],
      );

      final order = OrderModel(
        orderId: 'o_grp',
        orderNumber: 'TRX-1612-2026-001',
        customerId: 'c1',
        customerName: 'Tamu',
        kasirId: 'k1',
        tipeOrder: OrderType.posWeb,
        tipeLayanan: ServiceType.dineIn,
        items: const [
          OrderItem(
            menuId: 'm_kopi',
            namaMenu: 'Americano',
            hargaSatuan: 20000,
            qty: 2,
            selectedAddons: ['Level Gula: Normal', 'Es / Suhu: Normal'],
          ),
        ],
        subtotal: 40000,
        diskon: 0,
        pajak: 0,
        biayaLayanan: 0,
        totalHarga: 40000,
        metodeBayar: PaymentMethod.qris,
        uangDiterima: 40000,
        kembalian: 0,
        statusBayar: PaymentStatus.lunas,
        statusPesanan: OrderStatus.selesai,
        createdAt: DateTime(2026, 12, 16),
      );
      final usage = OrderRepository.computeInventoryUsage(
        order,
        const [kopi],
        settings: parsed,
      );
      expect(usage['inv_gula'], 30);
      expect(usage['inv_es'], 200);

      final guard = RelationGuards.checkInventoryDelete(
        itemId: 'inv_gula',
        menus: const [],
        settings: parsed,
      );
      expect(guard.hasRelations, isTrue);
      expect(guard.message, contains('Level Gula: Normal'));
    });

    test(
        'InventoryRepository.buildPrimaryBranchClonePlan clones primary inventory (qty 0) and branch-exclusive menus without duplicating global menus',
        () {
      final now = DateTime(2026, 12, 16);
      const settings = CafeSettings(
        branches: [
          CafeBranch(branchId: 'cabang_utama', nama: 'Cabang Utama'),
          CafeBranch(branchId: 'cabang_baru', nama: 'Cabang Kemang'),
        ],
      );
      final inventory = [
        InventoryItem(
          itemId: 'inv_kopi',
          namaBahan: 'Biji Kopi',
          kategori: InventoryCategory.bahanBaku,
          stokSaatIni: 1500,
          satuan: 'gram',
          batasMinimum: 200,
          hargaPerSatuan: 250,
          branchId: 'cabang_utama',
          updatedAt: now,
        ),
        InventoryItem(
          itemId: 'inv_cup',
          namaBahan: 'Cup 16oz',
          kategori: InventoryCategory.kemasan,
          stokSaatIni: 200,
          satuan: 'pcs',
          batasMinimum: 30,
          hargaPerSatuan: 600,
          branchId: 'cabang_utama',
          updatedAt: now,
        ),
      ];
      const menus = [
        MenuItemModel(
          menuId: 'm_global',
          nama: 'Americano Global',
          kategori: 'Kopi Klasik',
          harga: 20000,
          deskripsi: '',
          gambarUrl: '',
          isAvailable: true,
          branchId: '',
        ),
        MenuItemModel(
          menuId: 'm_primary_only',
          nama: 'Signature Khusus Utama',
          kategori: 'Signature Mayra',
          harga: 28000,
          deskripsi: '',
          gambarUrl: '',
          isAvailable: true,
          branchId: 'cabang_utama',
          resep: [
            RecipeIngredient(
              inventoryItemId: 'inv_kopi',
              namaBahan: 'Biji Kopi',
              jumlahPakai: 18,
            ),
          ],
          variants: [
            MenuVariantOption(
              nama: 'Regular',
              harga: 28000,
              dineInPackagingInventoryItemId: 'inv_cup',
              dineInPackagingNamaBahan: 'Cup 16oz',
            ),
          ],
        ),
      ];

      final plan = InventoryRepository.buildPrimaryBranchClonePlan(
        targetBranchId: 'cabang_baru',
        inventory: inventory,
        menus: menus,
        settings: settings,
        now: now,
      );

      expect(plan.inventoryCopies.length, 2);
      expect(plan.inventoryCopies.every((i) => i.stokSaatIni == 0), isTrue);
      expect(
        plan.inventoryCopies.every((i) => i.branchId == 'cabang_baru'),
        isTrue,
      );
      expect(plan.menuCopies.length, 1);
      final clonedMenu = plan.menuCopies.first;
      expect(clonedMenu.nama, 'Signature Khusus Utama');
      expect(clonedMenu.branchId, 'cabang_baru');
      expect(
        clonedMenu.resep.first.inventoryItemId,
        InventoryItem.branchCopyId('inv_kopi', 'cabang_baru'),
      );
      expect(
        clonedMenu.variants!.first.effectiveDineInPackagingId,
        InventoryItem.branchCopyId('inv_cup', 'cabang_baru'),
      );
    });

    test(
        'RequiredCombinationPackagingRule round-trips, enforces stock/availability, and deducts ICE vs HOT cups',
        () {
      final now = DateTime(2026, 12, 17);
      final inventory = [
        InventoryItem(
          itemId: 'inv_ice_cup_20',
          namaBahan: 'ICE CUP (20 Oz)',
          kategori: InventoryCategory.kemasan,
          stokSaatIni: 10,
          satuan: 'pcs',
          batasMinimum: 2,
          updatedAt: now,
        ),
        InventoryItem(
          itemId: 'inv_hot_cup_15',
          namaBahan: 'HOT CUP (15 Oz)',
          kategori: InventoryCategory.kemasan,
          stokSaatIni: 0,
          satuan: 'pcs',
          batasMinimum: 2,
          updatedAt: now,
        ),
      ];

      const tempGroup = AddonGroupTemplate(
        groupId: 'req_temp',
        judul: 'Temperatur',
        options: [
          MenuAddonOption(nama: 'ICE', harga: 0),
          MenuAddonOption(nama: 'HOT', harga: 0),
        ],
      );
      const sizeGroup = AddonGroupTemplate(
        groupId: 'req_size',
        judul: 'SIZE',
        options: [
          MenuAddonOption(nama: 'NORMAL', harga: 0),
          MenuAddonOption(nama: 'JUMBO', harga: 5000),
        ],
      );

      final menu = MenuItemModel(
        menuId: 'm_combo',
        nama: 'Americano Custom',
        kategori: 'Coffee',
        harga: 20000,
        deskripsi: 'Custom coffee',
        gambarUrl: '',
        isAvailable: true,
        requiredGroups: const [tempGroup, sizeGroup],
        requiredCombinationRules: const [
          RequiredCombinationPackagingRule(
            selections: {'req_temp': 'ICE', 'req_size': 'NORMAL'},
            dineInPackagingInventoryItemId: 'inv_ice_cup_20',
            dineInPackagingNamaBahan: 'ICE CUP (20 Oz)',
            takeawayPackagingInventoryItemId: 'inv_ice_cup_20',
            takeawayPackagingNamaBahan: 'ICE CUP (20 Oz)',
          ),
          RequiredCombinationPackagingRule(
            selections: {'req_temp': 'HOT', 'req_size': 'NORMAL'},
            dineInPackagingInventoryItemId: 'inv_hot_cup_15',
            dineInPackagingNamaBahan: 'HOT CUP (15 Oz)',
            takeawayPackagingInventoryItemId: 'inv_hot_cup_15',
            takeawayPackagingNamaBahan: 'HOT CUP (15 Oz)',
          ),
          RequiredCombinationPackagingRule(
            selections: {'req_temp': 'HOT', 'req_size': 'JUMBO'},
            isAvailable: false,
          ),
        ],
      );

      final decoded = MenuItemModel.fromMap(menu.toMap());
      expect(decoded.requiredCombinationRules.length, 3);
      expect(
        decoded.referencedInventoryIds,
        containsAll(['inv_ice_cup_20', 'inv_hot_cup_15']),
      );

      // ICE + NORMAL is available (10 pcs ICE CUP 20oz)
      final iceNormalCheck = decoded.checkRequiredOptionAvailability(
        group: sizeGroup,
        option: sizeGroup.options[0],
        currentSelectionsByGroupId: const {'req_temp': 'ICE'},
        inventory: inventory,
        serviceType: ServiceType.dineIn,
      );
      expect(iceNormalCheck.available, isTrue);

      // HOT + NORMAL is Habis (0 pcs HOT CUP 15oz)
      final hotNormalCheck = decoded.checkRequiredOptionAvailability(
        group: sizeGroup,
        option: sizeGroup.options[0],
        currentSelectionsByGroupId: const {'req_temp': 'HOT'},
        inventory: inventory,
        serviceType: ServiceType.dineIn,
      );
      expect(hotNormalCheck.available, isFalse);
      expect(hotNormalCheck.unavailableLabel, 'Habis');

      // HOT + JUMBO is Tidak Tersedia
      final hotJumboCheck = decoded.checkRequiredOptionAvailability(
        group: sizeGroup,
        option: sizeGroup.options[1],
        currentSelectionsByGroupId: const {'req_temp': 'HOT'},
        inventory: inventory,
        serviceType: ServiceType.dineIn,
      );
      expect(hotJumboCheck.available, isFalse);
      expect(hotJumboCheck.unavailableLabel, 'Tidak Tersedia');

      // Order usage deducts ICE CUP (20 Oz) for ICE + NORMAL
      final usage = OrderRepository.computeInventoryUsage(
        OrderModel(
          orderId: 'o1',
          orderNumber: 'TRX-1',
          customerId: 'c1',
          customerName: 'Budi',
          kasirId: 'k1',
          tipeOrder: OrderType.posWeb,
          tipeLayanan: ServiceType.takeaway,
          items: const [
            OrderItem(
              menuId: 'm_combo',
              namaMenu: 'Americano Custom',
              hargaSatuan: 20000,
              qty: 3,
              selectedAddons: ['Temperatur: ICE', 'SIZE: NORMAL'],
            ),
          ],
          subtotal: 60000,
          diskon: 0,
          pajak: 0,
          biayaLayanan: 0,
          totalHarga: 60000,
          metodeBayar: PaymentMethod.tunai,
          uangDiterima: 60000,
          kembalian: 0,
          statusBayar: PaymentStatus.lunas,
          statusPesanan: OrderStatus.menunggu,
          createdAt: now,
        ),
        [decoded],
      );
      expect(usage['inv_ice_cup_20'], 3);
      expect(usage['inv_hot_cup_15'], isNull);

      // Customer selection stock cap enforces Cup packaging stock too:
      // 1000g beans / 18g = 55 servings, but ICE CUP 20oz only has 10 pcs -> cap is 10!
      expect(
        decoded.maxServingsForSelection(
          inventory: inventory,
          serviceType: ServiceType.dineIn,
          selectedAddons: const ['Temperatur: ICE', 'SIZE: NORMAL'],
        ),
        10,
      );
      // HOT + NORMAL has 0 pcs HOT CUP 15oz -> cap is 0!
      expect(
        decoded.maxServingsForSelection(
          inventory: inventory,
          serviceType: ServiceType.dineIn,
          selectedAddons: const ['Temperatur: HOT', 'SIZE: NORMAL'],
        ),
        0,
      );
    });

    test('OrderModel tracks inventoryDeducted cleanly for new Customer vs legacy orders', () {
      final now = DateTime(2026, 12, 22, 14, 0);
      final customerQris = OrderModel(
        orderId: 'ord_cust_1',
        orderNumber: 'TRX-2212-2026-001',
        customerId: 'cust_1',
        customerName: 'Rina',
        kasirId: '',
        branchId: 'cabang_utama',
        tipeOrder: OrderType.appAndroid,
        tipeLayanan: ServiceType.dineIn,
        items: const [],
        subtotal: 22000,
        diskon: 0,
        pajak: 0,
        biayaLayanan: 0,
        totalHarga: 22000,
        metodeBayar: PaymentMethod.qris,
        uangDiterima: 22000,
        kembalian: 0,
        statusBayar: PaymentStatus.lunas,
        statusPesanan: OrderStatus.menunggu,
        inventoryDeducted: false,
        createdAt: now,
      );
      final map = customerQris.toMap();
      expect(map['inventory_deducted'], isFalse);
      final parsed = OrderModel.fromMap(map, id: 'ord_cust_1');
      expect(parsed.inventoryDeducted, isFalse);

      // Legacy Firestore documents without `inventory_deducted` default to true
      // so historical orders are never accidentally re-deducted.
      final legacyMap = Map<String, dynamic>.from(map)..remove('inventory_deducted');
      final parsedLegacy = OrderModel.fromMap(legacyMap, id: 'ord_legacy');
      expect(parsedLegacy.inventoryDeducted, isTrue);
    });

    test('MenuItemModel supports per-size discounts on variants and requiredGroups with round-trip', () {
      const variantMenu = MenuItemModel(
        menuId: 'm_size_disc',
        nama: 'Es Kopi Susu',
        kategori: 'Signature Mayra',
        harga: 20000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
        variants: [
          MenuVariantOption(nama: 'Regular', harga: 20000),
          MenuVariantOption(
            nama: 'Medium',
            harga: 24000,
            diskonTipe: PromoType.persen,
            diskonNilai: 10,
          ),
          MenuVariantOption(
            nama: 'Large',
            harga: 28000,
            diskonTipe: PromoType.nominal,
            diskonNilai: 5000,
          ),
        ],
      );

      final rtVariant =
          MenuItemModel.fromMap(variantMenu.toMap(), id: 'm_size_disc');
      expect(rtVariant.hasDiscount, isFalse);
      expect(rtVariant.hasSizeSpecificDiscount, isTrue);
      expect(rtVariant.hasAnyDiscount, isTrue);
      expect(rtVariant.effectiveDiscountBadgeLabel, 's/d -10%');

      final reg = rtVariant.variants![0];
      final med = rtVariant.variants![1];
      final lrg = rtVariant.variants![2];
      expect(rtVariant.discountedPriceForVariant(reg), 20000);
      expect(rtVariant.discountedPriceForVariant(med), 21600);
      expect(rtVariant.discountBadgeForVariant(med), '-10%');
      expect(rtVariant.discountedPriceForVariant(lrg), 23000);
      expect(rtVariant.discountBadgeForVariant(lrg), '-Rp 5.000');

      const customSizeMenu = MenuItemModel(
        menuId: 'm_req_disc',
        nama: 'Matcha Latte',
        kategori: 'Non-Kopi & Matcha',
        harga: 25000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
        requiredGroups: [
          AddonGroupTemplate(
            groupId: 'req_ukuran',
            judul: 'Ukuran',
            allowMultiple: false,
            isRequired: true,
            showAtTop: true,
            options: [
              MenuAddonOption(nama: 'Regular', harga: 0),
              MenuAddonOption(
                nama: 'Large',
                harga: 5000,
                diskonTipe: PromoType.persen,
                diskonNilai: 20,
              ),
            ],
          ),
        ],
      );

      final rtCustom =
          MenuItemModel.fromMap(customSizeMenu.toMap(), id: 'm_req_disc');
      expect(rtCustom.hasSizeSpecificDiscount, isTrue);
      expect(rtCustom.effectiveDiscountBadgeLabel, '-20%');
      final largeOpt = rtCustom.requiredGroups!.first.options[1];
      final pricing = rtCustom.computeSelectionBasePricing(
        selectedRequiredOptions: [largeOpt],
      );
      expect(pricing.originalBase, 30000);
      expect(pricing.discountedBase, 24000);
      expect(pricing.discountBadge, '-20%');
    });

    test('CafeSettings roleFeaturePermissions round-trips and enforces Admin full access', () {
      const defaults = CafeSettings();
      // Barista defaults include transactions but NOT reports
      expect(
        defaults.roleCanAccessFeature(
          UserRole.barista,
          PosFeatureKey.transactions,
        ),
        isTrue,
      );
      expect(
        defaults.roleCanAccessFeature(UserRole.barista, PosFeatureKey.reports),
        isFalse,
      );
      // Manager & Admin defaults include both
      expect(
        defaults.roleCanAccessFeature(UserRole.manager, PosFeatureKey.reports),
        isTrue,
      );
      expect(
        defaults.roleCanAccessFeature(UserRole.admin, PosFeatureKey.reports),
        isTrue,
      );

      final customized = defaults
          .withRoleFeatures(UserRole.barista, [
            PosFeatureKey.posCashier,
            PosFeatureKey.inventory,
            PosFeatureKey.transactions,
          ])
          .withRoleFeatures(UserRole.manager, [
            PosFeatureKey.reports,
            PosFeatureKey.transactions,
          ]);
      final restored = CafeSettings.fromMap(customized.toMap());
      expect(
        restored.roleCanAccessFeature(
          UserRole.barista,
          PosFeatureKey.inventory,
        ),
        isTrue,
      );
      expect(
        restored.roleCanAccessFeature(
          UserRole.barista,
          PosFeatureKey.baristaQueue,
        ),
        isFalse,
      );
      expect(
        restored.roleCanAccessFeature(
          UserRole.manager,
          PosFeatureKey.settings,
        ),
        isFalse,
      );
      // Admin cannot be restricted
      final adminAttempt = restored.withRoleFeatures(UserRole.admin, const []);
      expect(
        adminAttempt.allowedFeaturesForRole(UserRole.admin).length,
        PosFeatureKey.all.length,
      );

      final resetBarista = restored.resetRoleFeatures(UserRole.barista);
      expect(resetBarista.hasCustomRoleFeatures(UserRole.barista), isFalse);
      expect(
        resetBarista.roleCanAccessFeature(
          UserRole.barista,
          PosFeatureKey.inventory,
        ),
        isFalse,
      );
    });

    test(
        'Americano Espresso deducts exact raw materials, add-ons, and cup packaging across all 12 size/temp/service combinations',
        () {
      final bundle = DebugResetService.buildIntegratedStockAndMenuBundle(
        branchId: 'cabang_utama',
      );
      final addonGroups =
          DebugResetService.buildLinkedAddonGroups(bundle.inventory);
      final settings = CafeSettings(addonGroups: addonGroups);
      final americano = bundle.menus.firstWhere(
        (m) => m.nama == 'Americano Espresso',
      );

      String invIdOf(String keyword) => bundle.inventory
          .firstWhere(
            (i) => i.namaBahan.toLowerCase().contains(keyword.toLowerCase()),
          )
          .itemId;

      final beansId = invIdOf('Beans Espresso Arabica');
      final airId = invIdOf('Air Mineral');
      final esId = invIdOf('Es Batu');
      final gulaId = invIdOf('Sirup Gula Cair');
      final caramelId = invIdOf('Saus Caramel');
      final cupIced16 = invIdOf('Cup Iced PET 16oz');
      final cupIced18 = invIdOf('Cup Iced PET 18oz');
      final cupIced22 = invIdOf('Cup Iced PET 22oz');
      final cupHot12 = invIdOf('Cup Hot Paper 12oz');
      final cupHot16 = invIdOf('Cup Hot Paper 16oz');

      final expectedMatrix = <(
        String size,
        String temp,
        double beansQty,
        double airQty,
        double esQty,
        String expectedCupId,
      )>[
        ('Regular', 'Ice', 16, 150, 100, cupIced16),
        ('Regular', 'Hot', 16, 200, 0, cupHot12),
        ('Medium', 'Ice', 20, 150, 100, cupIced18),
        ('Medium', 'Hot', 20, 200, 0, cupHot12),
        ('Large', 'Ice', 24, 150, 100, cupIced22),
        ('Large', 'Hot', 24, 200, 0, cupHot16),
      ];

      for (final service in [ServiceType.dineIn, ServiceType.takeaway]) {
        for (final row in expectedMatrix) {
          final order = OrderModel(
            orderId: 'ord_${row.$1}_${row.$2}_${service.value}',
            orderNumber: 'TRX-TEST',
            customerId: 'u_cust',
            customerName: 'Raja',
            kasirId: '',
            branchId: 'cabang_utama',
            tipeOrder: OrderType.appAndroid,
            tipeLayanan: service,
            items: [
              OrderItem(
                menuId: americano.menuId,
                namaMenu: americano.nama,
                hargaSatuan: americano.harga,
                qty: 2,
                selectedAddons: [
                  'Ukuran: ${row.$1}',
                  'Temperatur: ${row.$2}',
                  'Level Gula: Normal',
                  'Topping Minuman: Extra Espresso Shot',
                  'Topping Minuman: Caramel Drizzle',
                ],
              ),
            ],
            subtotal: americano.harga * 2,
            diskon: 0,
            pajak: 0,
            biayaLayanan: 0,
            totalHarga: americano.harga * 2,
            metodeBayar: PaymentMethod.qris,
            uangDiterima: americano.harga * 2,
            kembalian: 0,
            statusBayar: PaymentStatus.lunas,
            statusPesanan: OrderStatus.menunggu,
            createdAt: DateTime(2026, 12, 29, 14, 0),
          );

          final usage = OrderRepository.computeInventoryUsage(
            order,
            bundle.menus,
            settings: settings,
          );

          // Base + size extra + Extra Espresso Shot (18g) * qty 2
          expect(
            usage[beansId],
            (row.$3 + 18) * 2,
            reason: 'Beans mismatch for ${row.$1} ${row.$2} ${service.label}',
          );
          expect(
            usage[airId],
            row.$4 * 2,
            reason: 'Air mismatch for ${row.$1} ${row.$2} ${service.label}',
          );
          expect(
            usage[esId] ?? 0,
            row.$5 * 2,
            reason: 'Es Batu mismatch for ${row.$1} ${row.$2} ${service.label}',
          );
          expect(
            usage[gulaId],
            15 * 2,
            reason: 'Gula mismatch for ${row.$1} ${row.$2} ${service.label}',
          );
          expect(
            usage[caramelId],
            20 * 2,
            reason: 'Caramel mismatch for ${row.$1} ${row.$2} ${service.label}',
          );
          // Exact cup packaging deducted (2 pcs for qty 2)
          expect(
            usage[row.$6],
            2,
            reason: 'Cup mismatch for ${row.$1} ${row.$2} ${service.label}',
          );
        }
      }
    });

    test('AppUser round-trips birthDate and enforces 30-day nickname cooldown', () {
      final base = AppUser(
        uid: 'uid_bday_1',
        nama: 'Raja',
        email: 'raja@cafemayra.com',
        role: UserRole.customer,
        createdAt: DateTime(2026, 12, 1),
        birthDate: DateTime(2002, 5, 14),
        nicknameUpdatedAt: DateTime(2026, 12, 10, 9, 0),
      );
      final restored = AppUser.fromMap(base.toMap());
      expect(restored.birthDate, DateTime(2002, 5, 14));
      expect(restored.nicknameUpdatedAt, DateTime(2026, 12, 10, 9, 0));

      // Within 30 days -> locked
      final day15 = DateTime(2026, 12, 25, 9, 0);
      expect(restored.canChangeNickname(day15), isFalse);
      expect(restored.nicknameCooldownDaysRemaining(day15), 15);

      // Exactly 30 days later -> unlocked
      final day30 = DateTime(2027, 1, 9, 9, 0);
      expect(restored.canChangeNickname(day30), isTrue);
      expect(restored.nicknameCooldownDaysRemaining(day30), 0);

      // Never changed before -> unlocked
      final fresh = AppUser(
        uid: 'uid_fresh',
        nama: 'Baru',
        email: '',
        role: UserRole.customer,
        createdAt: DateTime(2026, 12, 29),
      );
      expect(fresh.canChangeNickname(day15), isTrue);
      expect(fresh.nicknameCooldownDaysRemaining(day15), 0);
    });

    test(
        'enforces valid temperature on Iced/Hot named menus, computes displayCardPricing, and maps chocolate icon accurately',
        () {
      const tempGroup = AddonGroupTemplate(
        groupId: 'req_temperatur',
        judul: 'Temperatur',
        isRequired: true,
        options: [
          MenuAddonOption(nama: 'Ice', harga: 0),
          MenuAddonOption(nama: 'Hot', harga: 0),
        ],
      );
      const icedChoco = MenuItemModel(
        menuId: 'm_choco',
        nama: 'Belgian Dark Chocolate Iced',
        kategori: 'Non-Kopi & Matcha',
        harga: 26000,
        diskonTipe: PromoType.persen,
        diskonNilai: 10,
        deskripsi: 'Cokelat Belgian dingin',
        gambarUrl: '',
        isAvailable: true,
        requiredGroups: [tempGroup],
      );
      const hotLatte = MenuItemModel(
        menuId: 'm_hot_latte',
        nama: 'Hot Caffe Latte',
        kategori: 'Kopi Klasik',
        harga: 24000,
        deskripsi: 'Latte panas',
        gambarUrl: '',
        isAvailable: true,
        requiredGroups: [tempGroup],
      );
      const americano = MenuItemModel(
        menuId: 'm_amer',
        nama: 'Americano Espresso',
        kategori: 'Kopi Klasik',
        harga: 19000,
        deskripsi: 'Americano segar',
        gambarUrl: '',
        isAvailable: true,
        requiredGroups: [
          AddonGroupTemplate(
            groupId: 'req_ukuran',
            judul: 'Ukuran',
            isRequired: true,
            options: [
              MenuAddonOption(
                nama: 'Regular',
                harga: 0,
                diskonTipe: PromoType.persen,
                diskonNilai: 15,
              ),
              MenuAddonOption(nama: 'Medium', harga: 2000),
            ],
          ),
          tempGroup,
        ],
      );

      const settings = CafeSettings();
      // Belgian Dark Chocolate Iced locks temperature to Ice only (never Hot)
      expect(icedChoco.enforcedTemperature, 'ice');
      final chocoGroups = settings.resolveAddonGroupsForMenu(icedChoco);
      expect(chocoGroups.single.options.map((o) => o.nama).toList(), ['Ice']);

      // Hot Caffe Latte locks temperature to Hot only (never Ice)
      expect(hotLatte.enforcedTemperature, 'hot');
      final hotGroups = settings.resolveAddonGroupsForMenu(hotLatte);
      expect(hotGroups.single.options.map((o) => o.nama).toList(), ['Hot']);

      // Americano Espresso allows both Ice & Hot and computes Regular -15% card price
      expect(americano.enforcedTemperature, isNull);
      final amerPricing = americano.displayCardPricing;
      expect(amerPricing.hasDiscount, isTrue);
      expect(amerPricing.originalPrice, 19000);
      expect(amerPricing.effectivePrice, 16150);

      // Chocolate menu uses local_cafe_outlined (not tea bag emoji_food_beverage_outlined)
      expect(settings.iconForMenu(icedChoco), Icons.local_cafe_outlined);
    });

    test('OrderRepository.evaluateCashAtCashierEligibility enforces 1 active unpaid limit & post-cancel cooldown', () {
      final now = DateTime(2026, 12, 30, 14, 0, 0);

      OrderModel makeMobileOrder({
        required String id,
        required PaymentStatus statusBayar,
        required DateTime createdAt,
        DateTime? updatedAt,
        double uangDiterima = 0,
      }) =>
          OrderModel(
            orderId: id,
            orderNumber: 'TRX-3012-2026-$id',
            customerId: 'cust_1',
            customerName: 'Test',
            kasirId: '',
            tipeOrder: OrderType.appAndroid,
            tipeLayanan: ServiceType.takeaway,
            items: const [
              OrderItem(
                menuId: 'm1',
                namaMenu: 'Iced Americano',
                hargaSatuan: 19000,
                qty: 1,
              ),
            ],
            subtotal: 19000,
            diskon: 0,
            pajak: 1900,
            biayaLayanan: 0,
            totalHarga: 20900,
            metodeBayar: PaymentMethod.tunai,
            uangDiterima: uangDiterima,
            kembalian: 0,
            statusBayar: statusBayar,
            statusPesanan: OrderStatus.menunggu,
            createdAt: createdAt,
            updatedAt: updatedAt,
          );

      // 1) Clean history -> allowed
      final clean = OrderRepository.evaluateCashAtCashierEligibility(
        [
          makeMobileOrder(
            id: '001',
            statusBayar: PaymentStatus.lunas,
            uangDiterima: 20900,
            createdAt: now.subtract(const Duration(minutes: 5)),
          ),
        ],
        now: now,
      );
      expect(clean.isAllowed, isTrue);

      // 2) Active unpaid Bayar di Kasir -> blocked
      final withUnpaid = OrderRepository.evaluateCashAtCashierEligibility(
        [
          makeMobileOrder(
            id: '002',
            statusBayar: PaymentStatus.belumBayar,
            createdAt: now.subtract(const Duration(minutes: 1)),
          ),
        ],
        now: now,
      );
      expect(withUnpaid.isAllowed, isFalse);
      expect(withUnpaid.activeUnpaidOrder?.orderId, '002');

      // 3) Recently canceled/voided unpaid order (90s ago) -> cooldown remaining ~90s
      final recentVoid = OrderRepository.evaluateCashAtCashierEligibility(
        [
          makeMobileOrder(
            id: '003',
            statusBayar: PaymentStatus.voided,
            createdAt: now.subtract(const Duration(minutes: 5)),
            updatedAt: now.subtract(const Duration(seconds: 90)),
          ),
        ],
        now: now,
      );
      expect(recentVoid.isAllowed, isFalse);
      expect(recentVoid.activeUnpaidOrder, isNull);
      expect(recentVoid.cooldownSecondsRemaining, 90);

      // 4) Older canceled unpaid order (4 min ago > 3 min cooldown) -> allowed again
      final oldVoid = OrderRepository.evaluateCashAtCashierEligibility(
        [
          makeMobileOrder(
            id: '004',
            statusBayar: PaymentStatus.voided,
            createdAt: now.subtract(const Duration(minutes: 10)),
            updatedAt: now.subtract(const Duration(minutes: 4)),
          ),
        ],
        now: now,
      );
      expect(oldVoid.isAllowed, isTrue);

      // 5) Normal cancel ("Salah pesan" without cashTimeoutUntil) -> NO timeout, allowed immediately
      final normalCancel = OrderRepository.evaluateCashAtCashierEligibility(
        [
          OrderModel(
            orderId: '005',
            orderNumber: 'TRX-3012-2026-005',
            customerId: 'cust_1',
            customerName: 'Test',
            kasirId: '',
            tipeOrder: OrderType.appAndroid,
            tipeLayanan: ServiceType.takeaway,
            items: const [
              OrderItem(
                menuId: 'm1',
                namaMenu: 'Iced Americano',
                hargaSatuan: 19000,
                qty: 1,
              ),
            ],
            subtotal: 19000,
            diskon: 0,
            pajak: 1900,
            biayaLayanan: 0,
            totalHarga: 20900,
            metodeBayar: PaymentMethod.tunai,
            uangDiterima: 0,
            kembalian: 0,
            statusBayar: PaymentStatus.voided,
            statusPesanan: OrderStatus.menunggu,
            voidReason: 'Salah pesan / ingin ganti menu',
            createdAt: now.subtract(const Duration(minutes: 1)),
            updatedAt: now.subtract(const Duration(seconds: 10)),
          ),
        ],
        now: now,
      );
      expect(normalCancel.isAllowed, isTrue);

      // 6) Explicit spam timeout (cashTimeoutUntil 30m ahead) -> blocked with 30 menit label
      final spamTimeout = OrderRepository.evaluateCashAtCashierEligibility(
        [
          makeMobileOrder(
            id: '006',
            statusBayar: PaymentStatus.voided,
            createdAt: now.subtract(const Duration(minutes: 2)),
            updatedAt: now,
          ).copyWith(cashTimeoutUntil: now.add(const Duration(minutes: 30))),
        ],
        now: now,
      );
      expect(spamTimeout.isAllowed, isFalse);
      expect(spamTimeout.cooldownSecondsRemaining, 1800);
      expect(spamTimeout.formatRemainingDuration(), '30 menit');

      // 7) Role-tiered timeout options: Barista 15-30m, Manager/Admin 15m-24h
      expect(
        OrderRepository.allowedCashTimeoutOptionsForRole(UserRole.barista),
        const [Duration(minutes: 15), Duration(minutes: 30)],
      );
      expect(
        OrderRepository.allowedCashTimeoutOptionsForRole(UserRole.manager),
        const [
          Duration(minutes: 15),
          Duration(minutes: 30),
          Duration(hours: 1),
          Duration(hours: 24),
        ],
      );
      expect(
        OrderRepository.allowedCashTimeoutOptionsForRole(UserRole.admin),
        hasLength(4),
      );
    });
  });

  group('InputValidators global no-emoji, trim & login rules', () {
    test('detects and strips emoticons/emojis and trims string values', () {
      expect(InputValidators.containsEmoji('Halo ☕'), isTrue);
      expect(InputValidators.containsEmoji('Admin 😀'), isTrue);
      expect(InputValidators.containsEmoji('barista@cafemayra.com'), isFalse);
      expect(InputValidators.sanitizeText('  Kopi Susu ☕🔥  '), 'Kopi Susu');

      final formatted = InputValidators.noEmojiFormatter.formatEditUpdate(
        const TextEditingValue(text: 'Halo'),
        const TextEditingValue(text: 'Halo 😀🔥'),
      );
      expect(formatted.text, 'Halo ');
    });

    test('validates Staff Login Email (max 50, trim, @ & domain.ext, no emoji)', () {
      expect(
        InputValidators.validateEmail('  admin@cafemayra.com  ', maxLength: 50),
        isNull,
      );
      expect(
        InputValidators.validateEmail('admincafemayra.com', maxLength: 50),
        isNotNull,
      );
      expect(
        InputValidators.validateEmail('admin@cafemayra', maxLength: 50),
        isNotNull,
      );
      expect(
        InputValidators.validateEmail('admin..1@cafemayra.com', maxLength: 50),
        isNotNull,
      );
      expect(
        InputValidators.validateEmail('admin😀@cafemayra.com', maxLength: 50),
        contains('emoji'),
      );
      final over50 = '${'a' * 40}@cafemayra.com';
      expect(over50.length, greaterThan(50));
      expect(
        InputValidators.validateEmail(over50, maxLength: 50),
        contains('50'),
      );
    });

    test('validates Password (trim, max 255, min 6, no emoji)', () {
      expect(InputValidators.validatePassword('  mayra123  '), isNull);
      expect(InputValidators.validatePassword('   123   '), isNotNull);
      expect(
        InputValidators.validatePassword('mayra123😀'),
        contains('emoji'),
      );
      expect(InputValidators.validatePassword('a' * 255), isNull);
      expect(
        InputValidators.validatePassword('a' * 256),
        contains('255'),
      );
    });

    test('preserves IME composing region and never blocks backspacing to empty', () {
      TextEditingValue runAll(
        List<TextInputFormatter> formatters,
        TextEditingValue oldVal,
        TextEditingValue newVal,
      ) {
        var cur = newVal;
        for (final f in formatters) {
          cur = f.formatEditUpdate(oldVal, cur);
        }
        return cur;
      }

      final textFormatters = InputValidators.maxLength(80);
      const oldPu = TextEditingValue(
        text: 'pu',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 2),
      );
      const newP = TextEditingValue(
        text: 'p',
        selection: TextSelection.collapsed(offset: 1),
        composing: TextRange(start: 0, end: 1),
      );
      final afterFirstBackspace = runAll(textFormatters, oldPu, newP);
      expect(afterFirstBackspace.text, 'p');
      expect(afterFirstBackspace.composing, TextRange.empty);

      const emptyVal = TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
      final afterSecondBackspace = runAll(textFormatters, newP, emptyVal);
      expect(afterSecondBackspace.text, isEmpty);
      expect(afterSecondBackspace.composing, TextRange.empty);

      // Numeric formatters also allow deleting down to 1 digit and empty cleanly
      final intFormatters = InputValidators.integerOnly(maxDigits: 10);
      const oldNum = TextEditingValue(
        text: '12',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 2),
      );
      const newNum = TextEditingValue(
        text: '1',
        selection: TextSelection.collapsed(offset: 1),
        composing: TextRange(start: 0, end: 1),
      );
      expect(runAll(intFormatters, oldNum, newNum).text, '1');
      expect(runAll(intFormatters, newNum, emptyVal).text, isEmpty);

      // Search formatter strips ALL symbols & emojis, allowing only letters/digits/spaces
      final searchFmt = InputValidators.searchQuery().first;
      final cleanSearch = searchFmt.formatEditUpdate(
        const TextEditingValue(),
        const TextEditingValue(text: '@Americano #1! - Iced☕'),
      );
      expect(cleanSearch.text, 'Americano 1  Iced');

      // Debug sample customers use real person names only (no # / org placeholders)
      final sampleCustomers = DebugResetService.buildSampleCustomers(count: 20);
      expect(sampleCustomers.every((c) => !c.nama.contains('#')), isTrue);
      expect(
        sampleCustomers.every((c) => !c.nama.startsWith('PT ') && !c.nama.startsWith('Kantor')),
        isTrue,
      );
    });

    test('enforces personName, QRIS, anti-XSS, normalizeSpaces, phone & percent rules', () {
      expect(InputValidators.validatePersonName('Budi Santoso'), isNull);
      expect(InputValidators.validatePersonName("O'Connor-Jr."), isNull);
      expect(InputValidators.validatePersonName('<script>alert(1)</script>'), isNotNull);
      expect(InputValidators.validatePersonName('Budi 😀'), isNotNull);

      expect(InputValidators.containsUnsafeMarkup('<b>halo</b>'), isTrue);
      expect(InputValidators.normalizeSpaces('  Kopi   Susu   Aren  '), 'Kopi Susu Aren');
      expect(InputValidators.sanitizeText('  <b>Kopi   Susu ☕</b>  '), 'bKopi Susu /b');

      expect(InputValidators.validatePhone('0000000000'), isNotNull);
      expect(InputValidators.validatePhone('081234567890'), isNull);

      expect(InputValidators.validatePercent('10.25', label: 'Pajak'), isNull);
      expect(InputValidators.validatePercent('10.255', label: 'Pajak'), isNotNull);

      expect(
        InputValidators.validateUrl('https://rajaantawijaya.my.id/img', label: 'URL'),
        isNull,
      );
      expect(
        InputValidators.validateUrl('https://rajaantawijaya.my.id/my img', label: 'URL'),
        isNotNull,
      );

      final qrisClean = InputValidators.qrisMerchantId().first.formatEditUpdate(
        const TextEditingValue(),
        const TextEditingValue(text: 'ID.CO.MAYRA 123😀'),
      );
      expect(qrisClean.text, 'ID.CO.MAYRA123');

      // Login forms allow ONLY letters, digits, @ and .
      expect(InputValidators.validateLoginEmail('admin@cafemayra.com'), isNull);
      expect(InputValidators.validateLoginEmail('raja.1@mail.co.id'), isNull);
      expect(InputValidators.validateLoginEmail('raja_1@mail.com'), isNotNull);
      expect(InputValidators.validateLoginEmail('raja-1@mail.com'), isNotNull);
      expect(InputValidators.validateLoginEmail('raja+1@mail.com'), isNotNull);

      expect(InputValidators.validateLoginPassword('mayra.123@'), isNull);
      expect(InputValidators.validateLoginPassword('mayra_123!'), isNotNull);
      expect(InputValidators.validateLoginPassword('mayra 123'), isNotNull);

      final loginEmailFmt = InputValidators.loginEmail().first;
      final strippedLogin = loginEmailFmt.formatEditUpdate(
        const TextEditingValue(),
        const TextEditingValue(text: 'raja_!#\$@mayra-cafe.com😀'),
      );
      expect(strippedLogin.text, 'raja@mayracafe.com');

      // Clears detached/stale IME composing underline (e.g. "aw" stuck at 0..2 while cursor at 15)
      const stuckUnderline = TextEditingValue(
        text: 'awdawdawdawdawd',
        selection: TextSelection.collapsed(offset: 15),
        composing: TextRange(start: 0, end: 2),
      );
      final cleanedComposing = loginEmailFmt.formatEditUpdate(
        const TextEditingValue(text: 'awdawdawdawdaw'),
        stuckUnderline,
      );
      expect(cleanedComposing.text, 'awdawdawdawdawd');
      expect(cleanedComposing.composing, TextRange.empty);
    });
  });
}
