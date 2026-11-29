import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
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
      expect(UserRole.customer.canManageStaffAndSettings, isFalse);
    });

    test('barista operates both POS cashier and barista queue without manager privileges', () {
      expect(UserRole.barista.isStaff, isTrue);
      expect(UserRole.barista.canOperatePos, isTrue);
      expect(UserRole.barista.canOperateBarista, isTrue);
      expect(UserRole.barista.canManageCatalogAndStock, isFalse);
      expect(UserRole.barista.canViewReports, isFalse);
      expect(UserRole.barista.canManageStaffAndSettings, isFalse);
      expect(UserRole.fromValue('kasir'), UserRole.barista);
    });

    test('manager can manage menu/stock/reports', () {
      expect(UserRole.manager.canManageCatalogAndStock, isTrue);
      expect(UserRole.manager.canViewReports, isTrue);
      expect(UserRole.manager.canManageStaffAndSettings, isFalse);
    });

    test('admin has full permissions', () {
      expect(UserRole.admin.canOperatePos, isTrue);
      expect(UserRole.admin.canOperateBarista, isTrue);
      expect(UserRole.admin.canManageCatalogAndStock, isTrue);
      expect(UserRole.admin.canViewReports, isTrue);
      expect(UserRole.admin.canManageStaffAndSettings, isTrue);
    });
  });

  group('InventoryItem & ShiftModel', () {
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
    });

    test('computes expected drawer cash for shift', () {
      final shift = ShiftModel(
        shiftId: 's1',
        kasirId: 'k1',
        kasirNama: 'Rani',
        waktuBuka: DateTime(2026),
        kasAwal: 200000,
        totalTunai: 350000,
        totalNonTunai: 120000,
        statusShift: ShiftStatus.open,
      );
      expect(shift.kasSeharusnya, 550000);
      expect(shift.totalPenjualan, 470000);
    });
  });

  group('PromoModel', () {
    test('calculates percentage promo with minimum spend and max cap', () {
      const promo = PromoModel(
        promoId: 'p1',
        nama: 'Promo Pagi 15%',
        kode: 'MAYRA15',
        tipe: PromoType.persen,
        nilai: 15,
        minBelanja: 30000,
        maksDiskon: 10000,
      );

      expect(promo.calculateDiscount(25000), 0);
      expect(promo.calculateDiscount(40000), 6000);
      expect(promo.calculateDiscount(100000), 10000);
    });

    test('calculates nominal promo and respects active flag', () {
      const promo = PromoModel(
        promoId: 'p2',
        nama: 'Hemat 5K',
        kode: 'HEMAT5K',
        tipe: PromoType.nominal,
        nilai: 5000,
        minBelanja: 20000,
      );
      expect(promo.calculateDiscount(25000), 5000);
      expect(promo.copyWith(isActive: false).calculateDiscount(25000), 0);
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
        deletedShifts: 1,
        deletedUsers: 12,
        resetDisplay: true,
        resetInventory: true,
      );
      expect(
        res.toSummaryText(),
        'Reset debug berhasil: 4 pesanan dihapus, 1 shift dihapus, 12 data user dihapus, layar ke-2 direset, stok dihapus.',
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
            u.photoUrl.isNotEmpty),
        isTrue,
      );
      expect(customers.map((u) => u.email).toSet().length, 100);

      final inventory = DebugResetService.buildSampleInventory();
      expect(inventory.length, greaterThanOrEqualTo(20));
      expect(
        inventory.every(
          (i) => i.namaBahan.isNotEmpty && i.stokSaatIni > 0 && i.hargaPerSatuan > 0,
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
        menus.every((m) => m.calculateHpp(inventory) > 0),
        isTrue,
      );

      final promos = DebugResetService.buildSamplePromos();
      expect(promos.length, greaterThanOrEqualTo(4));
      expect(
        promos.every((p) => p.nama.isNotEmpty && p.kode.isNotEmpty && p.nilai > 0),
        isTrue,
      );
      expect(promos.map((p) => p.kode).toSet().length, promos.length);
    });
  });

  group('CafeSettings second display fields', () {
    test('round-trips second display configuration via toMap and fromMap', () {
      const original = CafeSettings(
        displayTitle: 'Menu Spesial Minggu Ini',
        displayWelcomeMessage: 'Silakan scan QRIS di kasir.',
        displayShowShowcase: false,
        displayShowPromos: false,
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
      expect(parsed.displayTitle, 'Menu Spesial Minggu Ini');
      expect(parsed.displayWelcomeMessage, 'Silakan scan QRIS di kasir.');
      expect(parsed.displayShowShowcase, isFalse);
      expect(parsed.displayShowPromos, isFalse);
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

    test('round-trips theme, printer, transfer accounts, and order channels',
        () {
      const original = CafeSettings(
        themeId: 'aimaccha',
        slogan: 'Manisnya matcha setiap hari',
        printMode: 'bluetooth',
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
        activeOrderChannels: ['Direct', 'GoFood', 'Kurir Pak Budi'],
        customOrderChannels: ['Kurir Pak Budi'],
      );

      final parsed = CafeSettings.fromMap(original.toMap());
      expect(parsed.themeId, 'aimaccha');
      expect(parsed.slogan, 'Manisnya matcha setiap hari');
      expect(parsed.printMode, 'bluetooth');
      expect(parsed.selectedPrinterName, 'RPP02N Bluetooth Printer');
      expect(parsed.printLogo, isFalse);
      expect(parsed.autoPrintReceipt, isFalse);
      expect(parsed.kreditEnabled, isFalse);
      expect(parsed.transferAccounts.length, 1);
      expect(parsed.transferAccounts.first.bankName, 'Mandiri');
      expect(parsed.activeOrderChannels, ['Direct', 'GoFood', 'Kurir Pak Budi']);
      expect(parsed.customOrderChannels, ['Kurir Pak Budi']);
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
          'Paket Bundling',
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

  group('AppUser random photo profile', () {
    test('provides random/deterministic photoUrl and round-trips photo_url', () {
      final urlA = AppUser.pickRandomPhotoUrl('uid_alpha');
      final urlB = AppUser.pickRandomPhotoUrl('uid_beta');
      expect(urlA, startsWith('https://randomuser.me/api/portraits/med/'));
      expect(urlB, startsWith('https://randomuser.me/api/portraits/med/'));
      expect(urlA, equals(AppUser.pickRandomPhotoUrl('uid_alpha')));

      final user = AppUser(
        uid: 'u_photo_1',
        nama: 'Rina Marlina',
        email: 'rina@example.com',
        role: UserRole.customer,
        createdAt: DateTime(2026, 11, 29),
      );
      expect(user.effectivePhotoUrl, isNotEmpty);

      final parsed = AppUser.fromMap(user.toMap(), id: user.uid);
      expect(parsed.photoUrl, user.effectivePhotoUrl);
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
    });
  });
}
