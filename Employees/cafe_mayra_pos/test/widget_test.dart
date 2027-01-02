import 'dart:async';
import 'dart:typed_data';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:cafe_mayra_pos/screens/addon_management_page.dart';
import 'package:cafe_mayra_pos/screens/barista_queue_page.dart';
import 'package:cafe_mayra_pos/screens/cafe_settings_page.dart';
import 'package:cafe_mayra_pos/screens/customer_accounts_page.dart';
import 'package:cafe_mayra_pos/screens/customer_app_config_page.dart';
import 'package:cafe_mayra_pos/screens/customer_display_window_page.dart';
import 'package:cafe_mayra_pos/screens/inventory_page.dart';
import 'package:cafe_mayra_pos/screens/manager_ai_chat_page.dart';
import 'package:cafe_mayra_pos/screens/media_gallery_page.dart';
import 'package:cafe_mayra_pos/screens/menu_management_page.dart';
import 'package:cafe_mayra_pos/screens/pos_cashier_page.dart';
import 'package:cafe_mayra_pos/screens/pos_shell.dart';
import 'package:cafe_mayra_pos/screens/reports_page.dart';
import 'package:cafe_mayra_pos/screens/second_display_config_page.dart';
import 'package:cafe_mayra_pos/screens/staff_auth_screen.dart';
import 'package:cafe_mayra_pos/screens/staff_management_page.dart';
import 'package:cafe_mayra_pos/screens/transactions_page.dart';
import 'package:cafe_mayra_pos/services/manager_ai_service.dart';
import 'package:cafe_mayra_pos/services/report_exporter.dart';
import 'package:cafe_mayra_pos/services/thermal_printer_service.dart';
import 'package:cafe_mayra_pos/theme/pos_theme.dart';
import 'package:cafe_mayra_pos/widgets/debug_reset_dialog.dart';
import 'package:cafe_mayra_pos/widgets/hover_data_row.dart';
import 'package:cafe_mayra_pos/widgets/media_gallery_dialog.dart';
import 'package:cafe_mayra_pos/widgets/operational_hours_field.dart';
import 'package:cafe_mayra_pos/widgets/pos_showcase_carousel.dart';
import 'package:cafe_mayra_pos/widgets/searchable_keyword_dropdown.dart';
import 'package:cafe_mayra_pos/widgets/unsaved_settings_bar.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('PosShowcaseCarousel hides left/right arrows and auto-rotates slides',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PosShowcaseCarousel(
            menus: [
              MenuItemModel(
                menuId: 'm1',
                nama: 'Es Kopi Susu Mayra',
                kategori: 'Kopi',
                harga: 22000,
                deskripsi: 'Signature gula aren',
                gambarUrl: 'https://example.com/kopi.jpg',
                isAvailable: true,
              ),
            ],
            settings: CafeSettings(
              carouselAutoPlay: true,
              carouselIntervalSeconds: 2,
              carouselTransition: 'scale',
              displayCustomSlides: [
                DisplayCustomSlide(
                  id: 'c1',
                  badge: 'SPESIAL',
                  title: 'Slide Custom Utama',
                  subtitle: 'Nikmati kopi terbaik hari ini',
                  imageUrl: '',
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.chevron_left_rounded), findsNothing);
    expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
    expect(find.text('Slide Custom Utama'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Es Kopi Susu Mayra'), findsOneWidget);
  });

  testWidgets(
      'BaristaQueuePage separates pending vs done items and updates 0% -> 50% -> 100%',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final waitingOrder = OrderModel(
      orderId: 'ord_waiting',
      orderNumber: 'CM-261128-3000',
      customerId: 'c1',
      customerName: 'Budi',
      kasirId: 'k1',
      tipeOrder: OrderType.posWeb,
      tipeLayanan: ServiceType.dineIn,
      items: const [
        OrderItem(
          menuId: 'm0',
          namaMenu: 'Iced Americano',
          hargaSatuan: 18000,
          qty: 1,
        ),
      ],
      subtotal: 18000,
      diskon: 0,
      pajak: 1800,
      biayaLayanan: 0,
      totalHarga: 19800,
      metodeBayar: PaymentMethod.qris,
      uangDiterima: 19800,
      kembalian: 0,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.menunggu,
      createdAt: DateTime.now(),
    );

    final order = OrderModel(
      orderId: 'ord_checklist',
      orderNumber: 'CM-261128-3001',
      customerId: 'c1',
      customerName: 'Siti',
      kasirId: 'k1',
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
          namaMenu: 'Caramel Macchiato',
          hargaSatuan: 26000,
          qty: 1,
        ),
      ],
      subtotal: 48000,
      diskon: 0,
      pajak: 4800,
      biayaLayanan: 0,
      totalHarga: 52800,
      metodeBayar: PaymentMethod.qris,
      uangDiterima: 52800,
      kembalian: 0,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.diproses,
      createdAt: DateTime.now(),
    );

    final completedIds = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BaristaQueuePage(
            paidOrders: [waitingOrder, order],
            settings: const CafeSettings(),
            onChecklistSave: (_, _) async {},
            onStatusChange: (o, next) async {
              if (next == OrderStatus.selesai) completedIds.add(o.orderId);
            },
          ),
        ),
      ),
    );

    // Waiting order cannot have its checklist toggled before processing
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
    await tester.tap(find.text('1x Iced Americano'));
    await tester.pumpAndSettle();
    expect(find.text('0/1 siap'), findsOneWidget);

    expect(find.text('0%'), findsNWidgets(2));
    expect(find.text('0/2 siap'), findsOneWidget);
    expect(find.text('Belum Dibuat (2)'), findsOneWidget);
    expect(find.text('Sudah Dibuat (0)'), findsNothing);
    expect(find.text('Belum Semua Siap (0%)'), findsOneWidget);

    await tester.tap(find.text('Belum Semua Siap (0%)'));
    await tester.pumpAndSettle();
    expect(completedIds, isEmpty);

    await tester.tap(find.text('1x Es Kopi Susu Mayra'));
    await tester.pumpAndSettle();

    expect(find.text('50%'), findsOneWidget);
    expect(find.text('1/2 siap'), findsOneWidget);
    expect(find.text('Belum Dibuat (1)'), findsNWidgets(2));
    expect(find.text('Sudah Dibuat (1)'), findsOneWidget);
    expect(find.text('Belum Semua Siap (50%)'), findsOneWidget);

    await tester.tap(find.text('Belum Semua Siap (50%)'));
    await tester.pumpAndSettle();
    expect(completedIds, isEmpty);

    await tester.tap(find.text('1x Caramel Macchiato'));
    await tester.pumpAndSettle();

    expect(find.text('100%'), findsOneWidget);
    expect(find.text('2/2 siap'), findsOneWidget);
    expect(find.text('Sudah Dibuat (2)'), findsOneWidget);
    expect(find.text('Konfirmasi Siap Diambil'), findsOneWidget);

    await tester.tap(find.text('Konfirmasi Siap Diambil'));
    await tester.pumpAndSettle();
    expect(completedIds, ['ord_checklist']);
  });

  test('ThermalPrinterService builds recipe lines and barista ticket PDF',
      () async {
    final now = DateTime.now();
    const menus = [
      MenuItemModel(
        menuId: 'm1',
        nama: 'Es Kopi Susu Mayra',
        kategori: 'Kopi',
        harga: 22000,
        deskripsi: 'Signature',
        gambarUrl: '',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_kopi',
            namaBahan: 'Biji Kopi Espresso',
            jumlahPakai: 18,
          ),
          RecipeIngredient(
            inventoryItemId: 'inv_susu',
            namaBahan: 'Susu Segar UHT',
            jumlahPakai: 150,
          ),
        ],
      ),
    ];
    final inventory = [
      InventoryItem(
        itemId: 'inv_kopi',
        namaBahan: 'Biji Kopi Espresso',
        stokSaatIni: 1000,
        satuan: 'gram',
        batasMinimum: 100,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_susu',
        namaBahan: 'Susu Segar UHT',
        stokSaatIni: 2000,
        satuan: 'ml',
        batasMinimum: 500,
        updatedAt: now,
      ),
    ];
    const item = OrderItem(
      menuId: 'm1',
      namaMenu: 'Es Kopi Susu Mayra',
      hargaSatuan: 22000,
      qty: 2,
    );

    final lines = ThermalPrinterService.recipeLinesForItem(
      item,
      menus: menus,
      inventory: inventory,
    );
    expect(lines, [
      'Biji Kopi Espresso: 36 gram (18x2)',
      'Susu Segar UHT: 300 ml (150x2)',
    ]);

    final order = OrderModel(
      orderId: 'o_ticket',
      orderNumber: 'CM-261128-7777',
      customerId: 'c1',
      customerName: 'Rani',
      kasirId: 'k1',
      tipeOrder: OrderType.posWeb,
      tipeLayanan: ServiceType.dineIn,
      items: const [item],
      subtotal: 44000,
      diskon: 0,
      pajak: 4400,
      biayaLayanan: 0,
      totalHarga: 48400,
      metodeBayar: PaymentMethod.tunai,
      uangDiterima: 50000,
      kembalian: 2000,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.menunggu,
      createdAt: now,
    );

    final pdfBytes = await ThermalPrinterService.buildKitchenTicketBytes(
      order,
      const CafeSettings(),
      menus: menus,
      inventory: inventory,
    );
    expect(pdfBytes, isNotEmpty);
  });

  test(
      'ThermalPrinterService merges base recipe with Pilihan Wajib Customer ingredient additions (e.g. Medium +2g beans)',
      () {
    final now = DateTime(2026, 12, 18);
    const americano = MenuItemModel(
      menuId: 'm_ame_med',
      nama: 'Americano',
      kategori: 'Coffee',
      harga: 22000,
      deskripsi: 'Espresso + air',
      gambarUrl: '',
      isAvailable: true,
      resep: [
        RecipeIngredient(
          inventoryItemId: 'inv_beans',
          namaBahan: 'Beans',
          jumlahPakai: 22,
        ),
      ],
      requiredGroups: [
        AddonGroupTemplate(
          groupId: 'req_size',
          judul: 'SIZE',
          options: [
            MenuAddonOption(nama: 'Regular', harga: 0),
            MenuAddonOption(
              nama: 'Medium',
              harga: 3000,
              inventoryItemId: 'inv_beans',
              namaBahan: 'Beans',
              jumlahPakai: 2,
            ),
          ],
        ),
      ],
    );
    final inventory = [
      InventoryItem(
        itemId: 'inv_beans',
        namaBahan: 'Beans',
        stokSaatIni: 500,
        satuan: 'gram',
        batasMinimum: 50,
        updatedAt: now,
      ),
    ];

    final lines = ThermalPrinterService.recipeLinesForItem(
      const OrderItem(
        menuId: 'm_ame_med',
        namaMenu: 'Americano',
        hargaSatuan: 25000,
        qty: 1,
        selectedAddons: ['SIZE: Medium'],
      ),
      menus: const [americano],
      inventory: inventory,
    );
    expect(lines, ['Beans: 24 gram']);
  });

  testWidgets('BaristaQueuePage sorts orders FIFO and enforces #1 start priority',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final newerOrder = OrderModel(
      orderId: 'o_new',
      orderNumber: 'CM-NEW',
      customerId: 'c2',
      customerName: 'Baru',
      kasirId: 'k1',
      tipeOrder: OrderType.posWeb,
      tipeLayanan: ServiceType.dineIn,
      items: const [
        OrderItem(
          menuId: 'm1',
          namaMenu: 'Caramel Macchiato',
          hargaSatuan: 26000,
          qty: 1,
        ),
      ],
      subtotal: 26000,
      diskon: 0,
      pajak: 0,
      biayaLayanan: 0,
      totalHarga: 26000,
      metodeBayar: PaymentMethod.qris,
      uangDiterima: 26000,
      kembalian: 0,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.menunggu,
      createdAt: DateTime(2026, 11, 28, 23, 24),
    );

    final olderOrder = OrderModel(
      orderId: 'o_old',
      orderNumber: 'CM-OLD',
      customerId: 'c1',
      customerName: 'Lama',
      kasirId: 'k1',
      tipeOrder: OrderType.appAndroid,
      tipeLayanan: ServiceType.dineIn,
      items: const [
        OrderItem(
          menuId: 'm2',
          namaMenu: 'Hazelnut Latte',
          hargaSatuan: 25000,
          qty: 1,
        ),
      ],
      subtotal: 25000,
      diskon: 0,
      pajak: 0,
      biayaLayanan: 0,
      totalHarga: 25000,
      metodeBayar: PaymentMethod.qris,
      uangDiterima: 25000,
      kembalian: 0,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.menunggu,
      createdAt: DateTime(2026, 11, 28, 22, 15),
    );

    final startedOrderIds = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BaristaQueuePage(
            // Deliberately pass newest first to verify FIFO sorting
            paidOrders: [newerOrder, olderOrder],
            settings: const CafeSettings(),
            onChecklistSave: (_, _) async {},
            onStatusChange: (o, _) async => startedOrderIds.add(o.orderId),
          ),
        ),
      ),
    );

    expect(find.text('#1 FIFO'), findsOneWidget);
    expect(find.text('#2'), findsOneWidget);
    expect(find.text('Mulai Proses'), findsOneWidget);
    expect(find.text('Antre (#2)'), findsOneWidget);

    // Older order (22:15) appears higher on screen than newer order (23:24)
    final oldY = tester.getTopLeft(find.text('CM-OLD')).dy;
    final newY = tester.getTopLeft(find.text('CM-NEW')).dy;
    expect(oldY, lessThan(newY));

    // Tapping disabled Antre (#2) does not trigger status change
    await tester.tap(find.text('Antre (#2)'));
    await tester.pumpAndSettle();
    expect(startedOrderIds, isEmpty);

    // Tapping Mulai Proses starts the oldest order (#1 FIFO)
    await tester.tap(find.text('Mulai Proses'));
    await tester.pumpAndSettle();
    expect(startedOrderIds, ['o_old']);
  });

  testWidgets('DebugResetDialog submits selected reset options and triggers debug actions',
      (tester) async {
    bool called = false;
    bool? passedClearOrders;
    bool? passedClearUsers;
    bool? passedResetInventory;
    bool? passedResetMenus;
    bool openedSecondDisplay = false;
    bool seededOrders = false;
    bool seededCustomers = false;
    bool seededInventory = false;
    bool seededMenus = false;
    bool seededAddonGroups = false;
    bool seededIntegrated = false;
    bool clearedUsersButton = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showDialog<DebugResetResult>(
                context: context,
                builder: (_) => DebugResetDialog(
                  canResetCatalog: true,
                  canResetUsers: true,
                  onOpenSecondDisplay: () => openedSecondDisplay = true,
                  onSeedSampleOrders: () async {
                    seededOrders = true;
                    return 100;
                  },
                  onSeedSampleCustomers: () async {
                    seededCustomers = true;
                    return 100;
                  },
                  onSeedSampleInventory: () async {
                    seededInventory = true;
                    return 24;
                  },
                  onSeedSampleMenus: () async {
                    seededMenus = true;
                    return 20;
                  },
                  onSeedAddonGroups: () async {
                    seededAddonGroups = true;
                    return 4;
                  },
                  onSeedIntegratedStockAndMenus: () async {
                    seededIntegrated = true;
                    return (
                      inventoryCount: 25,
                      menuCount: 22,
                      addonGroupCount: 4,
                    );
                  },
                  onClearCustomerUsers: () async {
                    clearedUsersButton = true;
                    return 15;
                  },
                  onConfirmReset: ({
                    required clearOrders,
                    required clearUsers,
                    required resetCustomerDisplay,
                    required resetInventory,
                    required resetMenus,
                    required resetSettings,
                  }) async {
                    called = true;
                    passedClearOrders = clearOrders;
                    passedClearUsers = clearUsers;
                    passedResetInventory = resetInventory;
                    passedResetMenus = resetMenus;
                    return const DebugResetResult(
                      deletedOrders: 2,
                      resetDisplay: true,
                      resetInventory: true,
                    );
                  },
                ),
              ),
              child: const Text('Buka Debug'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Buka Debug'));
    await tester.pumpAndSettle();

    expect(find.text('Debug'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.text('Tampilkan Monitor ke-2'), findsOneWidget);
    expect(find.text('Generate 100 Transaksi Contoh'), findsOneWidget);
    expect(find.text('Generate 100 Akun Customer'), findsOneWidget);
    expect(find.text('Generate Bahan Baku'), findsOneWidget);
    expect(find.text('Generate Produk / Menu'), findsOneWidget);
    expect(find.text('Generate Daftar Promo'), findsNothing);
    expect(find.text('Hapus Semua Daftar Promo'), findsNothing);
    expect(find.text('Hapus Semua Data Users (Customer)'), findsOneWidget);
    expect(find.text('Hapus Semua Data Sekaligus'), findsOneWidget);

    await tester.tap(find.text('Tampilkan Monitor ke-2'));
    await tester.pumpAndSettle();
    expect(openedSecondDisplay, isTrue);

    await tester.tap(find.text('Buka Debug'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Generate 100 Akun Customer'));
    await tester.pumpAndSettle();
    expect(seededCustomers, isTrue);

    await tester.tap(find.text('Buka Debug'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Generate 100 Transaksi Contoh'));
    await tester.pumpAndSettle();
    expect(seededOrders, isTrue);

    await tester.tap(find.text('Buka Debug'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Generate Bahan Baku'));
    await tester.pumpAndSettle();
    expect(seededInventory, isTrue);

    await tester.tap(find.text('Buka Debug'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Generate Produk / Menu'));
    await tester.pumpAndSettle();
    expect(seededMenus, isTrue);

    await tester.tap(find.text('Buka Debug'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.text('Generate Paket Lengkap (Stok, Kemasan, Add-On & Produk)'),
    );
    await tester.pumpAndSettle();
    expect(seededIntegrated, isTrue);

    await tester.tap(find.text('Buka Debug'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.text('Generate Template Add-On (Gula, Es, Topping)'),
    );
    await tester.pumpAndSettle();
    expect(seededAddonGroups, isTrue);

    await tester.tap(find.text('Buka Debug'));
    await tester.pumpAndSettle();
    final clearUsersBtn = find.text('Hapus Semua Data Users (Customer)');
    await tester.ensureVisible(clearUsersBtn);
    await tester.tap(clearUsersBtn);
    await tester.pumpAndSettle();
    expect(clearedUsersButton, isTrue);

    await tester.tap(find.text('Buka Debug'));
    await tester.pumpAndSettle();
    final resetAllBtn = find.text('Hapus Semua Data Sekaligus');
    await tester.ensureVisible(resetAllBtn);
    await tester.tap(resetAllBtn);
    await tester.pumpAndSettle();

    expect(called, isTrue);
    expect(passedClearOrders, isTrue);
    expect(passedClearUsers, isTrue);
    expect(passedResetInventory, isTrue);
    expect(passedResetMenus, isTrue);
  });

  testWidgets('SecondDisplayConfigPage updates preview and saves settings',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    CafeSettings? savedSettings;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SecondDisplayConfigPage(
            settings: const CafeSettings(),
            menus: const [],
            onSaveSettings: (updated) async => savedSettings = updated,
          ),
        ),
      ),
    );

    expect(find.text('Konfigurasi Layar ke-2 (Customer Display)'),
        findsOneWidget);
    expect(find.text('Tombol Konfirmasi QRIS: Tampil'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Subjudul Showcase'),
      'Menu Favorit Kasir',
    );
    await tester.pumpAndSettle();

    final listScrollable = find.byType(Scrollable).first;
    Future<void> scrollToClear(Finder finder, {double delta = 150}) async {
      await tester.scrollUntilVisible(
        finder,
        delta,
        scrollable: listScrollable,
      );
      await Scrollable.ensureVisible(
        tester.element(finder),
        alignment: 0.3,
      );
      await tester.pumpAndSettle();
    }

    final qrisToggle =
        find.text('Tampilkan Tombol Konfirmasi Pembayaran QRIS');
    await scrollToClear(qrisToggle);
    await tester.tap(qrisToggle);
    await tester.pumpAndSettle();

    final addSlideBtn = find.text('Tambah Slide');
    await scrollToClear(addSlideBtn);
    await tester.tap(addSlideBtn);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Judul Tulisan di Layar'),
      'Diskon Member App',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Subjudul / Deskripsi Tulisan'),
      'Download Cafe Mayra App sekarang',
    );
    await tester.tap(find.text('Simpan Slide'));
    await tester.pumpAndSettle();

    expect(find.text('Simpan Konfigurasi Layar ke-2'), findsNothing);

    final saveBtn = find.text('Simpan pengaturan ini');
    expect(saveBtn, findsOneWidget);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();

    expect(savedSettings, isNotNull);
    expect(savedSettings!.displayTitle, 'Menu Favorit Kasir');
    expect(savedSettings!.displayShowQrisConfirmButton, isFalse);
    expect(savedSettings!.displayCustomSlides.length, 1);
    expect(savedSettings!.displayCustomSlides.first.title, 'Diskon Member App');

    await tester.scrollUntilVisible(
      find.text('Tombol Konfirmasi QRIS: Tersembunyi'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Tombol Konfirmasi QRIS: Tersembunyi'), findsOneWidget);
  });

  testWidgets(
      'CustomerAppConfigPage adds, edits, deletes Beranda shelves and saves branches',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    CafeSettings? savedSettings;
    const menus = [
      MenuItemModel(
        menuId: 'm1',
        nama: 'Es Kopi Susu Mayra',
        kategori: 'Kopi',
        harga: 22000,
        deskripsi: 'Signature',
        gambarUrl: '',
        isAvailable: true,
        labelVisual: 'Best Seller',
      ),
      MenuItemModel(
        menuId: 'm2',
        nama: 'Croissant Butter',
        kategori: 'Pastry',
        harga: 25000,
        deskripsi: 'Hangat',
        gambarUrl: '',
        isAvailable: true,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerAppConfigPage(
            settings: const CafeSettings(),
            menus: menus,
            onSaveSettings: (updated) async {
              savedSettings = updated;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PENGATURAN APLIKASI CUSTOMER'), findsOneWidget);
    expect(find.text('Pratinjau Susunan Beranda Customer'), findsOneWidget);
    expect(find.text('Daftar Cabang Perusahaan'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Judul Rak 1 di Beranda Customer'),
      'Rekomendasi Manager',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pilih Menu Manual').first);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Croissant Butter'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terapkan (1)'));
    await tester.pumpAndSettle();

    // Tambah rak ke-3
    await tester.tap(find.text('Tambah Rak'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.widgetWithText(TextField, 'Judul Rak 3 di Beranda Customer'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Judul Rak 3 di Beranda Customer'),
      'Best Seller Paket',
    );
    await tester.pumpAndSettle();

    // Pick menu on shelf 3 (the remaining "Pilih Menu Manual" for shelf 3)
    await tester.ensureVisible(find.text('Pilih Menu Manual').last);
    await tester.tap(find.text('Pilih Menu Manual').last);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Es Kopi Susu Mayra'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terapkan (1)'));
    await tester.pumpAndSettle();

    // Delete shelf 2 ("Baru!")
    final deleteShelf2 = find.byTooltip('Hapus rak').at(1);
    await tester.ensureVisible(deleteShelf2);
    await tester.tap(deleteShelf2);
    await tester.pumpAndSettle();

    // Toggle off shelf 1 ("Rekomendasi Manager")
    final toggleShelf1 = find.byTooltip('Nonaktifkan rak').first;
    await tester.ensureVisible(toggleShelf1);
    await tester.tap(toggleShelf1);
    await tester.pumpAndSettle();
    expect(find.text('Nonaktif'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.textContaining('1 Rak Aktif • 1 Cabang'),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('1 Rak Aktif • 1 Cabang'), findsOneWidget);

    final saveBtn = find.text('Simpan pengaturan ini');
    expect(saveBtn, findsOneWidget);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();

    expect(savedSettings, isNotNull);
    expect(savedSettings!.customerHomeShelvesCustomized, isTrue);
    expect(savedSettings!.customerHomeShelves.length, 2);
    expect(
      savedSettings!.customerHomeShelves.map((s) => s.title).toList(),
      ['Rekomendasi Manager', 'Best Seller Paket'],
    );
    expect(savedSettings!.customerHomeShelves[0].isActive, isFalse);
    expect(savedSettings!.customerHomeShelves[1].isActive, isTrue);
    expect(savedSettings!.customerHomeShelves[0].menuIds, ['m2']);
    expect(savedSettings!.customerHomeShelves[1].menuIds, ['m1']);
  });

  test(
      'posNavGroupLabelsForRole orders sidebar as Operasional > Menu & Stok > Keuangan > Akun > Pengaturan',
      () {
    const expected = [
      'Operasional',
      'Menu & Stok',
      'Keuangan',
      'Akun',
      'Pengaturan',
    ];
    expect(posNavGroupLabelsForRole(UserRole.admin), expected);
    expect(posNavGroupLabelsForRole(UserRole.manager), expected);
  });

  testWidgets(
      'CafeSettingsPage reveals animated bottom save prompt only on change',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    CafeSettings? saved;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CafeSettingsPage(
            settings: const CafeSettings(),
            onSaveSettings: (updated) async => saved = updated,
          ),
        ),
      ),
    );

    expect(find.text('Simpan Pengaturan Kafe'), findsNothing);
    final barOpacityFinder = find.descendant(
      of: find.byType(UnsavedSettingsBar),
      matching: find.byType(AnimatedOpacity),
    );
    var opacity = tester.widget<AnimatedOpacity>(barOpacityFinder);
    expect(opacity.opacity, 0.0);

    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Kafe'),
      'Cafe Mayra Roastery',
    );
    await tester.pumpAndSettle();

    opacity = tester.widget<AnimatedOpacity>(barOpacityFinder);
    expect(opacity.opacity, 1.0);

    await tester.tap(find.text('Simpan pengaturan ini'));
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!.namaKafe, 'Cafe Mayra Roastery');
    opacity = tester.widget<AnimatedOpacity>(barOpacityFinder);
    expect(opacity.opacity, 0.0);
  });

  testWidgets(
      'CustomerDisplayContent shows full-screen banner when idle and splits on order/QRIS',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    // 1. Idle state: full-screen banner only, no Pesanan Anda panel
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CustomerDisplayContent(
            settings: CafeSettings(),
            menus: [],
            state: CustomerDisplayState(),
          ),
        ),
      ),
    );
    expect(find.text('Pesanan Anda'), findsNothing);
    expect(find.byType(PosShowcaseCarousel), findsOneWidget);
    expect(find.text('Promo Eksklusif di Aplikasi Cafe Mayra'), findsOneWidget);

    // 2. Active order + QRIS payment: split into banner (left) and order+QRIS (right)
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CustomerDisplayContent(
            settings: CafeSettings(),
            menus: [],
            state: CustomerDisplayState(
              items: [
                OrderItem(
                  menuId: 'm1',
                  namaMenu: 'Es Kopi Susu Mayra',
                  hargaSatuan: 22000,
                  qty: 1,
                ),
              ],
              subtotal: 61000,
              pajak: 6710,
              pembulatan: -210,
              totalHarga: 67500,
              orderNumber: 'CM-261129-0001',
              customerName: 'Raja',
              paymentMode: 'qris',
              qrisPayload: 'QRIS-TEST-PAYLOAD',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PosShowcaseCarousel), findsOneWidget);
    expect(find.text('Pesanan Anda'), findsOneWidget);
    expect(find.text('Pembulatan'), findsOneWidget);
    expect(find.text('-Rp 210'), findsOneWidget);
    expect(find.text('Rp 67.500'), findsNWidgets(2));
    expect(find.text('Scan QRIS di Bawah Ini'), findsOneWidget);
    expect(find.text('Konfirmasi Pembayaran QRIS'), findsOneWidget);

    // 3. Paid state: shows Pembayaran Lunas briefly, then returns to full-screen banner
    bool timedOut = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerDisplayContent(
            settings: const CafeSettings(),
            menus: const [],
            state: const CustomerDisplayState(
              items: [
                OrderItem(
                  menuId: 'm1',
                  namaMenu: 'Es Kopi Susu Mayra',
                  hargaSatuan: 22000,
                  qty: 1,
                ),
              ],
              subtotal: 22000,
              pajak: 2200,
              totalHarga: 24200,
              orderNumber: 'TRX-2911-2026-002',
              customerName: 'Ratu',
              paymentMode: 'paid',
            ),
            paidAutoReturnDuration: const Duration(seconds: 5),
            onPaidTimeout: () => timedOut = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pembayaran Lunas!'), findsOneWidget);
    expect(find.text('Pesanan Anda'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(timedOut, isTrue);
    expect(find.text('Pesanan Anda'), findsNothing);
    expect(find.byType(PosShowcaseCarousel), findsOneWidget);
    expect(find.text('Promo Eksklusif di Aplikasi Cafe Mayra'), findsOneWidget);
  });

  testWidgets(
      'MenuManagementPage filters by category, edits recipes, and confirms delete',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime.now();
    MenuItemModel? savedMenu;
    String? deletedId;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MenuManagementPage(
            menus: const [
              MenuItemModel(
                menuId: 'm1',
                nama: 'Es Kopi Susu Mayra',
                kategori: 'Kopi',
                harga: 22000,
                deskripsi: 'Signature',
                gambarUrl: '',
                isAvailable: true,
              ),
              MenuItemModel(
                menuId: 'm2',
                nama: 'Butter Croissant',
                kategori: 'Snack & Pastry',
                harga: 24000,
                deskripsi: 'Pastry',
                gambarUrl: '',
                isAvailable: true,
              ),
            ],
            inventory: [
              InventoryItem(
                itemId: 'inv_kopi',
                namaBahan: 'Biji Kopi Espresso',
                stokSaatIni: 1000,
                satuan: 'gram',
                batasMinimum: 100,
                updatedAt: now,
              ),
            ],
            onSaveMenu: (item) async => savedMenu = item,
            onDeleteMenu: (id) async => deletedId = id,
          ),
        ),
      ),
    );

    expect(find.text('Es Kopi Susu Mayra'), findsOneWidget);
    expect(find.text('Butter Croissant'), findsOneWidget);

    final snackChip = find.widgetWithText(CatalogCategoryChip, 'Snack & Pastry');
    await tester.ensureVisible(snackChip);
    await tester.pumpAndSettle();
    await tester.tap(snackChip);
    await tester.pumpAndSettle();
    expect(find.text('Es Kopi Susu Mayra'), findsNothing);
    expect(find.text('Butter Croissant'), findsOneWidget);

    await tester.ensureVisible(find.text('Semua'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Semua'));
    await tester.pumpAndSettle();

    // Test delete confirmation dialog
    await tester.tap(find.byTooltip('Hapus').first);
    await tester.pumpAndSettle();
    expect(find.text('Hapus Menu?'), findsOneWidget);
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(deletedId, 'm1');

    // Test creating menu with recipe
    await tester.tap(find.text('Tambah Menu'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Menu'),
      'Espresso Double',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Harga Normal (Rp)'),
      '20000',
    );
    await tester.pumpAndSettle();

    final dialogScrollable = find
        .descendant(
          of: find.byType(Dialog),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byTooltip('Tambah Bahan ke Resep'),
      200,
      scrollable: dialogScrollable,
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Takaran'),
      '18',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Tambah Bahan ke Resep'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tambah Bahan ke Resep'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Biji Kopi Espresso: 18 gram'),
      120,
      scrollable: dialogScrollable,
    );
    expect(find.text('Biji Kopi Espresso: 18 gram'), findsOneWidget);

    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(savedMenu, isNotNull);
    expect(savedMenu!.nama, 'Espresso Double');
    expect(savedMenu!.resep.length, 1);
    expect(savedMenu!.resep.first.jumlahPakai, 18);
  });

  testWidgets(
      'MenuManagementPage manages custom categories and catalog item discounts',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    List<CatalogCategoryConfig>? savedCategories;
    MenuItemModel? savedDiscountMenu;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MenuManagementPage(
            menus: const [
              MenuItemModel(
                menuId: 'm1',
                nama: 'Matcha Cream Latte',
                kategori: 'Matcha Series',
                harga: 28000,
                diskonTipe: PromoType.persen,
                diskonNilai: 25,
                deskripsi: 'Matcha Jepang',
                gambarUrl: '',
                isAvailable: true,
              ),
              MenuItemModel(
                menuId: 'm2',
                nama: 'Americano',
                kategori: 'Kopi',
                harga: 18000,
                deskripsi: '',
                gambarUrl: '',
                isAvailable: true,
              ),
            ],
            inventory: const [],
            settings: const CafeSettings(
              catalogCategories: [
                CatalogCategoryConfig(nama: 'Kopi', useDrinkOptions: true),
                CatalogCategoryConfig(
                  nama: 'Matcha Series',
                  useDrinkOptions: true,
                ),
              ],
            ),
            onSaveCategories: (cats, _) async => savedCategories = cats,
            onSaveMenu: (item) async => savedDiscountMenu = item,
          ),
        ),
      ),
    );

    // Custom category & discounted item badge visible
    expect(
      find.widgetWithText(CatalogCategoryChip, 'Matcha Series'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(CatalogCategoryBadge, 'Matcha Series'),
      findsOneWidget,
    );
    expect(find.text('-25%'), findsOneWidget);

    // Filter by Diskon chip shows only discounted items without checkmark overlap
    await tester.tap(find.text('Diskon'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check), findsNothing);
    expect(find.text('Matcha Cream Latte'), findsOneWidget);
    expect(find.text('Americano'), findsNothing);

    await tester.tap(find.text('Semua'));
    await tester.pumpAndSettle();

    // Open Kelola Kategori, customize icon/color, enforce product protection, and add custom category
    await tester.tap(find.text('Kelola Kategori'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Kelola Kategori'),
      ),
      findsOneWidget,
    );
    expect(find.text('1 produk'), findsNWidgets(2));

    // Selecting Box / Mentai icon on the first category card ('Kopi')
    await tester.tap(find.byTooltip('Box / Mentai').first);
    await tester.pumpAndSettle();

    // Deleting a category still used by a product is blocked
    await tester.tap(find.byTooltip('Dipakai 1 produk').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('masih dipakai 1 produk'), findsOneWidget);

    final catDialogScrollable = find
        .descendant(
          of: find.byType(Dialog),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.widgetWithText(TextField, 'Nama Kategori'),
      200,
      scrollable: catDialogScrollable,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Kategori'),
      'Bundling Hemat',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Tambah'));
    await tester.pumpAndSettle();
    expect(find.text('Bundling Hemat'), findsOneWidget);

    await tester.tap(find.text('Simpan Kategori'));
    await tester.pumpAndSettle();
    expect(savedCategories, isNotNull);
    expect(savedCategories!.first.iconKey, 'bento');
    expect(
      savedCategories!.any((c) => c.nama == 'Bundling Hemat'),
      isTrue,
    );

    // Create discounted catalog item via editor
    await tester.tap(find.text('Tambah Menu'));
    await tester.pumpAndSettle();
    expect(find.text('Menu Tersedia untuk Dipesan'), findsNothing);
    // No automatic hardcoded add-ons exist when no templates are configured
    expect(find.textContaining('Extra Espresso Shot'), findsNothing);
    expect(find.text('Tampilkan Level Gula & Es / Suhu'), findsNothing);
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Menu'),
      'Paket Kopi Pagi',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Harga Normal (Rp)'),
      '30000',
    );
    await tester.pumpAndSettle();
    final dialogScrollable = find
        .descendant(
          of: find.byType(Dialog),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Tanpa Diskon'),
      200,
      scrollable: dialogScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tanpa Diskon'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Diskon Persen (%)').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Diskon (%)'),
      '10',
    );
    await tester.pumpAndSettle();
    expect(find.text('-10%'), findsOneWidget);

    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(savedDiscountMenu, isNotNull);
    expect(savedDiscountMenu!.diskonTipe, PromoType.persen);
    expect(savedDiscountMenu!.diskonNilai, 10);
    expect(savedDiscountMenu!.hargaSetelahDiskon, 27000);
  });

  testWidgets(
      'MenuManagementPage hides Template Add-On button and configures custom Pilihan Wajib Customer per product',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    MenuItemModel? savedMenu;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MenuManagementPage(
            menus: const [],
            inventory: [
              InventoryItem(
                itemId: 'inv_es_batu',
                namaBahan: 'Es Batu',
                stokSaatIni: 2000,
                satuan: 'gram',
                batasMinimum: 300,
                updatedAt: DateTime(2026, 12, 16),
              ),
            ],
            settings: const CafeSettings(),
            onSaveMenu: (menu) async {
              savedMenu = menu;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Template Add-On'), findsNothing);

    await tester.tap(find.text('Tambah Menu'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Menu'),
      'Americano Klasik',
    );
    final dialogScrollState = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(Dialog),
            matching: find.byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            ),
          )
          .first,
    );
    dialogScrollState.position.jumpTo(250);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Tambah Temperatur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah Temperatur'));
    await tester.pumpAndSettle();

    dialogScrollState.position.jumpTo(1050);
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.widgetWithText(TextField, 'Harga Normal (Rp)'),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Harga Normal (Rp)'),
      '22000',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(savedMenu, isNotNull);
    expect(savedMenu!.requiredGroups, isNotNull);
    expect(savedMenu!.requiredGroups!.first.judul, 'Temperatur');
    expect(
      savedMenu!.requiredGroups!.first.options.map((t) => t.nama).toList(),
      ['Ice', 'Hot'],
    );
    expect(
      savedMenu!.requiredGroups!.first.options.first.inventoryItemId,
      'inv_es_batu',
    );
  });

  test('PosWalkInDraft preserves cart and resets cleanly on clearOrder/resetAll', () {
    final draft = PosWalkInDraft();
    draft.cart.add(
      const OrderItem(
        menuId: 'm1',
        namaMenu: 'Es Kopi Susu Mayra',
        hargaSatuan: 22000,
        qty: 2,
      ),
    );
    draft.serviceType = ServiceType.dineIn;
    draft.customerName = 'Ratu';
    draft.orderNote = 'Tanpa sedotan';
    draft.search = 'kopi';
    draft.category = 'Kopi';
    draft.activeTabIndex = 1;

    expect(draft.cart.length, 1);
    expect(draft.serviceType, ServiceType.dineIn);
    expect(draft.customerName, 'Ratu');

    draft.clearOrder();
    expect(draft.cart, isEmpty);
    expect(draft.serviceType, ServiceType.takeaway);
    expect(draft.customerName, isEmpty);
    expect(draft.orderNote, isEmpty);
    expect(draft.category, 'Kopi');

    draft.resetAll();
    expect(draft.search, isEmpty);
    expect(draft.category, 'Semua');
    expect(draft.activeTabIndex, 0);
  });

  testWidgets('InventoryPage filters low stock and confirms before deleting',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime.now();
    String? deletedId;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InventoryPage(
            inventory: [
              InventoryItem(
                itemId: 'i_safe',
                namaBahan: 'Biji Kopi Espresso',
                stokSaatIni: 1200,
                satuan: 'gram',
                batasMinimum: 300,
                updatedAt: now,
              ),
              InventoryItem(
                itemId: 'i_low',
                namaBahan: 'Susu Segar UHT',
                stokSaatIni: 400,
                satuan: 'ml',
                batasMinimum: 1000,
                updatedAt: now,
              ),
            ],
            onDeleteItem: (id) async => deletedId = id,
          ),
        ),
      ),
    );

    expect(find.text('Biji Kopi Espresso'), findsOneWidget);
    expect(find.text('Susu Segar UHT'), findsOneWidget);

    await tester.tap(find.text('Stok Menipis (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Biji Kopi Espresso'), findsNothing);
    expect(find.text('Susu Segar UHT'), findsOneWidget);

    await tester.tap(find.byTooltip('Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('Hapus Bahan Baku?'), findsOneWidget);
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();

    expect(deletedId, 'i_low');
  });

  testWidgets(
      'InventoryPage blocks negative stock input and calculates unit price from brand purchase',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime.now();
    InventoryItem? savedItem;
    List<String>? savedUnits;
    double? adjustedDelta;
    String? adjustedTipe;
    String? adjustedNote;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InventoryPage(
            inventory: [
              InventoryItem(
                itemId: 'i_beans',
                namaBahan: 'Biji Kopi',
                namaBrand: 'Otten Coffee',
                stokSaatIni: 50,
                satuan: 'gram',
                batasMinimum: 100,
                hargaBeliPerBrand: 260000,
                isiPerBrand: 1000,
                hargaPerSatuan: 260,
                updatedAt: now,
              ),
            ],
            onSaveItem: (item) async => savedItem = item,
            onSaveUnits: (units) async => savedUnits = units,
            onAdjustStock: (id, delta, tipe, note) async {
              adjustedDelta = delta;
              adjustedTipe = tipe;
              adjustedNote = note;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Otten Coffee'), findsOneWidget);
    expect(find.text('Unlimited'), findsNothing);
    expect(find.text('Restock / Ubah'), findsNothing);
    expect(find.text('Restock / Edit'), findsOneWidget);

    // Check brand-pack restock via merged Restock / Edit dialog (enter 2 packs of Otten Coffee @ 1000g -> +2000g)
    await tester.tap(find.text('Restock / Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Edit Info & Brand'), findsOneWidget);
    expect(find.text('Kemasan Otten Coffee (1000 gram)'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Jumlah Kemasan (Otten Coffee)'),
      '2',
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Total masuk otomatis: +2000 gram'), findsOneWidget);
    await tester.tap(find.text('Terapkan'));
    await tester.pumpAndSettle();
    expect(adjustedDelta, 2000);
    expect(adjustedTipe, 'restock');
    expect(adjustedNote, '2x Otten Coffee (1000 gram)');

    // Check Edit Info & Brand tab inside the same merged Restock / Edit dialog
    await tester.tap(find.text('Restock / Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit Info & Brand'));
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(TextField, 'Nama Bahan Baku'),
      findsOneWidget,
    );
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();

    // Check negative adjustment guard on Koreksi Opname (-100 when stock is 50)
    await tester.tap(find.text('Restock / Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Koreksi Opname (+/-)'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Selisih Opname (+/-)'),
      '-100',
    );
    await tester.tap(find.text('Terapkan'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Stok setelah mutasi tidak boleh kurang dari 0'),
      findsOneWidget,
    );
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();

    // Open Tambah Bahan, verify no Unlimited toggle, block '-1', fill brand price & qty
    await tester.tap(find.text('Tambah Bahan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unlimited'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Bahan Baku'),
      'Susu Oat',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Brand'),
      'Oatside',
    );
    await tester.tap(find.byTooltip('Kelola Satuan'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Satuan Baru'),
      'galon',
    );
    await tester.tap(find.text('Tambahkan'));
    await tester.pumpAndSettle();
    expect(savedUnits, isNotNull);
    expect(savedUnits, contains('galon'));
    await tester.tap(find.text('Selesai'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.widgetWithText(TextField, 'Stok Saat Ini'))
          .decoration
          ?.suffixText,
      ' galon',
    );

    // Kelola/Hapus satuan: satuan aktif ('gram') dilindungi, satuan tak terpakai ('galon') bisa dihapus
    await tester.tap(find.byTooltip('Kelola Satuan'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Satuan gram dipakai bahan baku aktif'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('masih dipakai oleh bahan baku aktif'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Hapus satuan galon'));
    await tester.pumpAndSettle();
    expect(savedUnits, isNot(contains('galon')));
    await tester.tap(find.text('Selesai'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.widgetWithText(TextField, 'Stok Saat Ini'))
          .decoration
          ?.suffixText,
      ' gram',
    );

    await tester.tap(find.byType(SearchableKeywordDropdown<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ml').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Stok Saat Ini'),
      '-1',
    );
    await tester.pumpAndSettle();
    final stockField = tester.widget<TextField>(
      find.widgetWithText(TextField, 'Stok Saat Ini'),
    );
    expect(stockField.controller?.text, isNot('-1'));
    expect(stockField.decoration?.suffixText, ' ml');

    await tester.enterText(
      find.widgetWithText(TextField, 'Stok Saat Ini'),
      '1000',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Harga Beli per Brand').last,
      '42000',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Isi per Brand'),
      '1000',
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Otomatis: Rp 42 / ml'), findsOneWidget);
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(savedItem, isNotNull);
    expect(savedItem!.namaBahan, 'Susu Oat');
    expect(savedItem!.namaBrand, 'Oatside');
    expect(savedItem!.stokSaatIni, 1000);
    expect(savedItem!.hargaBeliPerBrand, 42000);
    expect(savedItem!.isiPerBrand, 1000);
    expect(savedItem!.hargaPerSatuan, 42);

    // Kelola Satuan dari header halaman: hapus satuan preset yang tidak dipakai ('sachet')
    await tester.tap(find.text('Kelola Satuan'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Hapus satuan sachet'));
    await tester.pumpAndSettle();
    expect(savedUnits, isNot(contains('sachet')));
    await tester.tap(find.text('Selesai'));
    await tester.pumpAndSettle();
  });

  test('PosWalkInDraft preserves parkedOrders across clearOrder and clears on resetAll', () {
    final draft = PosWalkInDraft();
    draft.parkedOrders.add(
      ParkedOrder(
        id: 'hold_1',
        label: 'Meja Rapat',
        items: const [
          OrderItem(
            menuId: 'm1',
            namaMenu: 'Es Kopi Susu Mayra',
            hargaSatuan: 27000,
            qty: 2,
            cupSize: 'Large',
            selectedAddons: ['Extra Espresso Shot'],
          ),
        ],
        serviceType: ServiceType.dineIn,
        customerName: 'Meja Rapat',
        orderNote: '',
        savedAt: DateTime(2026, 11, 29, 10, 0),
      ),
    );

    expect(draft.parkedOrders.first.totalQty, 2);
    expect(draft.parkedOrders.first.subtotal, 54000);

    draft.clearOrder();
    expect(draft.parkedOrders.length, 1);

    draft.resetAll();
    expect(draft.parkedOrders, isEmpty);
  });

  testWidgets('BaristaQueuePage displays SLA wait indicators for delayed orders',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final overdueOrder = OrderModel(
      orderId: 'o_late',
      orderNumber: 'TRX-LATE-001',
      customerId: 'c1',
      customerName: 'Dimas',
      kasirId: 'k1',
      tipeOrder: OrderType.posWeb,
      tipeLayanan: ServiceType.dineIn,
      items: const [
        OrderItem(
          menuId: 'm1',
          namaMenu: 'Es Kopi Susu Mayra',
          hargaSatuan: 22000,
          qty: 1,
        ),
      ],
      subtotal: 22000,
      diskon: 0,
      pajak: 0,
      biayaLayanan: 0,
      totalHarga: 22000,
      metodeBayar: PaymentMethod.tunai,
      uangDiterima: 22000,
      kembalian: 0,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.menunggu,
      createdAt: DateTime.now().subtract(const Duration(minutes: 15)),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BaristaQueuePage(
            paidOrders: [overdueOrder],
            settings: const CafeSettings(),
          ),
        ),
      ),
    );

    expect(find.textContaining('Terlambat'), findsOneWidget);
  });

  testWidgets('InventoryPage switches to Riwayat Mutasi view and ReportsPage computes HPP',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime.now();
    final inventory = [
      InventoryItem(
        itemId: 'inv_kopi',
        namaBahan: 'Biji Kopi Espresso',
        stokSaatIni: 1000,
        satuan: 'gram',
        batasMinimum: 200,
        hargaPerSatuan: 250,
        updatedAt: now,
      ),
    ];
    final logs = [
      StockMutationLog(
        logId: 'log_1',
        inventoryItemId: 'inv_kopi',
        namaBahan: 'Biji Kopi Espresso',
        satuan: 'gram',
        delta: 500,
        stokSebelum: 500,
        stokSesudah: 1000,
        tipe: 'restock',
        catatan: 'Restock Pagi',
        createdAt: now,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InventoryPage(
            inventory: inventory,
            stockLogs: logs,
          ),
        ),
      ),
    );

    expect(find.textContaining('Estimasi Nilai Persediaan Aktif'), findsOneWidget);
    await tester.tap(find.text('Riwayat Mutasi (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Restock Masuk'), findsOneWidget);
    expect(find.text('+500 gram'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportsPage(
            orders: [
              OrderModel(
                orderId: 'o1',
                orderNumber: 'TRX-2911-2026-010',
                customerId: '',
                customerName: 'Pelanggan',
                kasirId: 'k1',
                tipeOrder: OrderType.posWeb,
                tipeLayanan: ServiceType.takeaway,
                items: const [
                  OrderItem(
                    menuId: 'm_kopi',
                    namaMenu: 'Americano',
                    hargaSatuan: 20000,
                    qty: 2,
                  ),
                ],
                subtotal: 40000,
                diskon: 0,
                pajak: 4000,
                biayaLayanan: 0,
                totalHarga: 44000,
                metodeBayar: PaymentMethod.tunai,
                uangDiterima: 44000,
                kembalian: 0,
                statusBayar: PaymentStatus.lunas,
                statusPesanan: OrderStatus.selesai,
                createdAt: now,
              ),
            ],
            settings: const CafeSettings(),
            menus: const [
              MenuItemModel(
                menuId: 'm_kopi',
                nama: 'Americano',
                kategori: 'Kopi Klasik',
                harga: 20000,
                deskripsi: '',
                gambarUrl: '',
                isAvailable: true,
                resep: [
                  RecipeIngredient(
                    inventoryItemId: 'inv_kopi',
                    namaBahan: 'Biji Kopi Espresso',
                    jumlahPakai: 20, // 20 * 250 = 5000 HPP/cup -> 10000 for 2x
                  ),
                ],
              ),
            ],
            inventory: inventory,
          ),
        ),
      ),
    );

    expect(find.text('Estimasi HPP (Modal)'), findsOneWidget);
    expect(find.text('Estimasi Laba Kotor'), findsOneWidget);
    expect(find.text('Rp 10.000'), findsWidgets);
    expect(find.text('Rp 30.000'), findsWidgets);
    expect(find.textContaining('75.0%'), findsWidgets);
  });

  testWidgets('SmoothScrollController eases vertical mouse-wheel scrolling',
      (tester) async {
    final ctrl = SmoothScrollController();
    addTearDown(ctrl.dispose);

    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const SmoothScrollBehavior(),
        home: Scaffold(
          body: ListView.builder(
            controller: ctrl,
            itemCount: 40,
            itemBuilder: (_, idx) => SizedBox(
              height: 60,
              child: Text('Row $idx'),
            ),
          ),
        ),
      ),
    );

    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(const Offset(200, 200)));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(ctrl.offset, greaterThan(0));
    expect(ctrl.offset, lessThan(120));

    await tester.pumpAndSettle();
    expect(ctrl.offset, closeTo(120, 0.5));
  });

  testWidgets(
      'TransactionsPage loads batches of 25 and keeps cut-off days in 1 complete section',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    // 15 on Nov 29 + 15 on Nov 28 (cut at 25 -> extended to 30 as 1 section)
    // + 10 on Nov 27 = 40 total orders.
    final orders = <OrderModel>[
      for (int i = 0; i < 15; i++)
        _buildSampleTestOrder(
          idx: i + 1,
          createdAt: DateTime(2026, 11, 29, 10, i),
        ),
      for (int i = 0; i < 15; i++)
        _buildSampleTestOrder(
          idx: 16 + i,
          createdAt: DateTime(2026, 11, 28, 10, i),
        ),
      for (int i = 0; i < 10; i++)
        _buildSampleTestOrder(
          idx: 31 + i,
          createdAt: DateTime(2026, 11, 27, 10, i),
        ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TransactionsPage(
            currentUser: AppUser(
              uid: 'u1',
              nama: 'Admin Mayra',
              email: 'admin@cafemayra.id',
              role: UserRole.admin,
              createdAt: DateTime(2026, 11, 29, 10, 0),
            ),
            orders: orders,
            settings: const CafeSettings(),
            orderRepo: _DummyOrderRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Menampilkan 30 dari 40 transaksi'), findsOneWidget);

    final scrollableFinder = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    final nov28Header = find.textContaining('SABTU, 28 NOVEMBER 2026 • 15 TRANSAKSI');
    await tester.scrollUntilVisible(
      nov28Header,
      400,
      scrollable: scrollableFinder,
      maxScrolls: 100,
    );
    await tester.pumpAndSettle();
    expect(nov28Header, findsOneWidget);

    // Scroll to the bottom of the currently loaded 30 orders to trigger lazy load.
    final listView = tester.widget<ListView>(find.byType(ListView));
    final scrollCtrl = listView.controller!;
    scrollCtrl.jumpTo(scrollCtrl.position.maxScrollExtent);
    await tester.pump();

    expect(
      find.text('Memuat transaksi berikutnya (10 lagi)...'),
      findsOneWidget,
    );

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();

    expect(find.text('40 transaksi'), findsOneWidget);
    expect(find.textContaining('Tampilkan lebih banyak'), findsNothing);
  });

  testWidgets('ReportsPage uses enlarged table rows and lazy-loads on scroll',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime.now();
    final orders = List.generate(30, (i) {
      return _buildSampleTestOrder(
        idx: i + 1,
        createdAt: DateTime(now.year, now.month, now.day, 9, i % 60),
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportsPage(
            orders: orders,
            settings: const CafeSettings(),
            menus: const [],
            inventory: const [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify enlarged table rows (>= 62px tall) and full wrap without horizontal scroll.
    final firstOrderFinder = find.text(orders.first.orderNumber);
    expect(firstOrderFinder, findsOneWidget);
    final firstOrderText = tester.widget<Text>(firstOrderFinder);
    expect(firstOrderText.overflow, isNot(TextOverflow.ellipsis));

    // All columns including STATUS must be visible at once without horizontal scrolling.
    expect(find.text('STATUS'), findsOneWidget);
    final horizScrollView = tester.widget<SingleChildScrollView>(
      find.byWidgetPredicate(
        (w) =>
            w is SingleChildScrollView &&
            w.scrollDirection == Axis.horizontal &&
            w.physics is NeverScrollableScrollPhysics,
      ),
    );
    expect(horizScrollView.controller!.position.maxScrollExtent, 0);

    final rowBoxFinder = find
        .ancestor(
          of: firstOrderFinder,
          matching: find.byType(ConstrainedBox),
        )
        .first;
    expect(tester.getSize(rowBoxFinder).height, greaterThanOrEqualTo(62));

    // Scroll table body vertically to trigger automatic lazy load for remaining 5.
    final tableListView = tester.widget<ListView>(
      find.byType(ListView).last,
    );
    final vertCtrl = tableListView.controller!;
    vertCtrl.jumpTo(vertCtrl.position.maxScrollExtent);
    await tester.pump();

    expect(find.text('Memuat data berikutnya (5 lagi)...'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();

    expect(find.textContaining('Memuat data berikutnya'), findsNothing);
    vertCtrl.jumpTo(vertCtrl.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text(orders.last.orderNumber), findsOneWidget);
  });

  testWidgets('HoverDataRow highlights background color on mouse hover',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: HoverDataRow(
            child: SizedBox(
              width: 300,
              height: 60,
              child: Center(child: Text('Baris Data')),
            ),
          ),
        ),
      ),
    );

    BoxDecoration readDecoration() {
      final container = tester.widget<AnimatedContainer>(
        find.byType(AnimatedContainer),
      );
      return container.decoration! as BoxDecoration;
    }

    expect(readDecoration().color, Colors.white);

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await tester.pump();

    await gesture.moveTo(tester.getCenter(find.text('Baris Data')));
    await tester.pumpAndSettle();
    expect(readDecoration().color, isNot(Colors.white));

    await gesture.moveTo(const Offset(500, 500));
    await tester.pumpAndSettle();
    expect(readDecoration().color, Colors.white);
  });

  testWidgets('ReportsPage displays PRODUK PALING TIDAK TERLARIS including unsold items',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime.now();
    final menus = [
      const MenuItemModel(
        menuId: 'm_best',
        nama: 'Es Kopi Susu Mayra',
        kategori: 'Kopi',
        harga: 22000,
        deskripsi: 'Best seller',
        gambarUrl: '',
        isAvailable: true,
      ),
      const MenuItemModel(
        menuId: 'm_slow',
        nama: 'Teh Tarik Jahe',
        kategori: 'Non-Kopi',
        harga: 18000,
        deskripsi: 'Low seller',
        gambarUrl: '',
        isAvailable: true,
      ),
      const MenuItemModel(
        menuId: 'm_unsold',
        nama: 'Soda Gembira Spesial',
        kategori: 'Non-Kopi',
        harga: 20000,
        deskripsi: 'Unsold menu',
        gambarUrl: '',
        isAvailable: true,
      ),
    ];

    final order = OrderModel(
      orderId: 'o_rank',
      orderNumber: 'TRX-RANK-001',
      customerId: '',
      customerName: 'Pelanggan',
      kasirId: 'k1',
      tipeOrder: OrderType.posWeb,
      tipeLayanan: ServiceType.dineIn,
      items: const [
        OrderItem(
          menuId: 'm_best',
          namaMenu: 'Es Kopi Susu Mayra',
          hargaSatuan: 22000,
          qty: 6,
        ),
        OrderItem(
          menuId: 'm_slow',
          namaMenu: 'Teh Tarik Jahe',
          hargaSatuan: 18000,
          qty: 1,
        ),
      ],
      subtotal: 150000,
      diskon: 0,
      pajak: 0,
      biayaLayanan: 0,
      totalHarga: 150000,
      metodeBayar: PaymentMethod.qris,
      uangDiterima: 150000,
      kembalian: 0,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.selesai,
      createdAt: now,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportsPage(
            orders: [order],
            settings: const CafeSettings(),
            menus: menus,
            inventory: const [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PRODUK TERLARIS'), findsOneWidget);
    expect(find.text('PRODUK PALING TIDAK TERLARIS'), findsOneWidget);
    expect(find.text('Soda Gembira Spesial'), findsOneWidget);
    expect(find.text('0x • Rp 0'), findsOneWidget);
  });

  testWidgets('StaffAuthScreen 1-click quick login signs in Barista, Manager, and Admin',
      (tester) async {
    final signedIn = <(String, String)>[];
    final fakeAuth = _FakeStaffAuthService((email, password) async {
      signedIn.add((email, password));
      final role = switch (email) {
        'admin@cafemayra.com' => UserRole.admin,
        'manager@cafemayra.com' => UserRole.manager,
        _ => UserRole.barista,
      };
      return AppUser(
        uid: 'uid_${role.value}',
        nama: 'Test ${role.label}',
        email: email,
        role: role,
        createdAt: DateTime(2026, 11, 29),
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: StaffAuthScreen(authService: fakeAuth),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Barista'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manager'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Admin'));
    await tester.pumpAndSettle();

    expect(signedIn, [
      ('barista@cafemayra.com', 'mayra123'),
      ('manager@cafemayra.com', 'mayra123'),
      ('admin@cafemayra.com', 'mayra123'),
    ]);
  });

  testWidgets(
      'TransactionsPage opens Detail Transaksi dialog with Nota/PDF/Hapus and BaristaQueuePage renders non-drink descriptions',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final order = OrderModel(
      orderId: 'o_det',
      orderNumber: 'TRX-2911-2026-999',
      customerId: '',
      customerName: 'Pelanggan Umum',
      kasirId: 'kasir_1',
      tipeOrder: OrderType.posWeb,
      tipeLayanan: ServiceType.dineIn,
      items: const [
        OrderItem(
          menuId: 'm_croissant',
          namaMenu: 'Butter Croissant',
          hargaSatuan: 22000,
          qty: 1,
          cupSize: '-',
          sugarLevel: '-',
          iceLevel: '-',
        ),
      ],
      subtotal: 22000,
      diskon: 0,
      pajak: 0,
      biayaLayanan: 0,
      totalHarga: 22000,
      metodeBayar: PaymentMethod.tunai,
      uangDiterima: 25000,
      kembalian: 3000,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.diproses,
      createdAt: DateTime(2026, 11, 29, 16, 7),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TransactionsPage(
            currentUser: AppUser(
              uid: 'u1',
              nama: 'Admin Mayra',
              email: 'admin@cafemayra.com',
              role: UserRole.admin,
              createdAt: DateTime(2026, 11, 29),
            ),
            orders: [order],
            settings: const CafeSettings(),
            orderRepo: _DummyOrderRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // No print button directly in ledger rows; tapping row opens Detail Transaksi
    expect(find.byIcon(Icons.print_outlined), findsNothing);
    await tester.tap(find.text('Pelanggan Umum'));
    await tester.pumpAndSettle();

    expect(find.text('Detail Transaksi'), findsOneWidget);
    expect(find.text('#TRX-2911-2026-999'), findsOneWidget);
    expect(find.text('Nota'), findsOneWidget);
    expect(find.text('PDF'), findsOneWidget);
    expect(find.text('Hapus'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byIcon(Icons.close_rounded),
      ),
    );
    await tester.pumpAndSettle();

    // Verify BaristaQueuePage renders clean description for non-drink item instead of Gula: - • Es: -
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BaristaQueuePage(
            paidOrders: [order],
            settings: const CafeSettings(),
            menus: const [
              MenuItemModel(
                menuId: 'm_croissant',
                nama: 'Butter Croissant',
                kategori: 'Snack & Pastry',
                harga: 22000,
                deskripsi: 'Croissant mentega renyah panggang hangat',
                gambarUrl: '',
                isAvailable: true,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Gula: -'), findsNothing);
    expect(
      find.text('Snack & Pastry • Croissant mentega renyah panggang hangat'),
      findsOneWidget,
    );
  });

  testWidgets(
      'CafeSettingsPage edits store profile, toggles printer mode, and saves',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    CafeSettings? saved;
    bool openedReports = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CafeSettingsPage(
            settings: const CafeSettings(),
            onOpenReports: () => openedReports = true,
            onSaveSettings: (updated) async => saved = updated,
          ),
        ),
      ),
    );

    expect(find.text('Pesanan via & pengiriman'), findsNothing);
    expect(find.text('Kelola Akun Karyawan'), findsNothing);
    expect(find.text('Tema tampilan'), findsNothing);

    final listScrollable = find.byType(Scrollable).first;
    Future<void> scrollToClear(Finder finder, {double delta = 150}) async {
      await tester.scrollUntilVisible(
        finder,
        delta,
        scrollable: listScrollable,
      );
      await Scrollable.ensureVisible(
        tester.element(finder),
        alignment: 0.3,
      );
      await tester.pumpAndSettle();
    }

    // 1. Open reports CTA
    await tester.tap(find.text('Buka Laporan Keuangan'));
    await tester.pumpAndSettle();
    expect(openedReports, isTrue);

    // 2. Edit store name
    await scrollToClear(find.widgetWithText(TextField, 'Nama Kafe'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Kafe'),
      'Cafe Mayra Roastery',
    );
    await tester.pumpAndSettle();

    // 3. Switch printer mode to Bluetooth
    await scrollToClear(find.text('Bluetooth'));
    await tester.tap(find.text('Bluetooth'));
    await tester.pumpAndSettle();

    // 4. Save via bottom popup save bar
    final popupSaveBtn = find.text('Simpan pengaturan ini');
    expect(popupSaveBtn, findsOneWidget);
    await tester.tap(popupSaveBtn);
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!.namaKafe, 'Cafe Mayra Roastery');
    expect(saved!.printMode, 'bluetooth');
  });

  testWidgets(
      'CustomerAccountsPage displays KPI metrics, filters, and customer ledger',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 11, 29, 10, 0);
    final orders = [
      _buildSampleTestOrder(idx: 1, createdAt: now),
      _buildSampleTestOrder(
        idx: 1,
        createdAt: now.subtract(const Duration(days: 1)),
      ),
      _buildSampleTestOrder(idx: 2, createdAt: now),
      _buildSampleTestOrder(
        idx: 4,
        createdAt: now,
        customerId: '',
        customerName: 'Raja (Guest)',
      ),
      _buildSampleTestOrder(
        idx: 5,
        createdAt: now,
        customerId: '',
        customerName: 'Andi (Guest)',
      ),
    ];
    final users = [
      AppUser(
        uid: 'c_1',
        nama: 'Kantor Kelurahan',
        email: 'kelurahan@example.com',
        whatsapp: '08005400872',
        role: UserRole.customer,
        createdAt: now,
      ),
      AppUser(
        uid: 'c_3',
        nama: 'Budi App',
        email: 'budi@example.com',
        role: UserRole.customer,
        createdAt: now,
      ),
      AppUser(
        uid: 'c_raja',
        nama: 'Raja',
        email: 'raja@example.com',
        whatsapp: '081317215190',
        role: UserRole.customer,
        createdAt: now,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerAccountsPage(
            orders: orders,
            users: users,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PELANGGAN'), findsOneWidget);
    expect(find.text('TOTAL PELANGGAN'), findsOneWidget);
    expect(find.text('Kantor Kelurahan'), findsOneWidget);
    expect(find.text('Baru di aplikasi'), findsWidgets);
    // All guest orders combine into 1 single "Akun Guest" ledger row
    expect(find.text('Akun Guest'), findsOneWidget);
    expect(find.text('Raja (Guest)'), findsNothing);
    expect(find.text('Andi (Guest)'), findsNothing);
    expect(find.text('Raja'), findsOneWidget);

    // Filter to Repeat order only (Kantor Kelurahan and combined Akun Guest each have 2 orders)
    await tester.tap(find.text('Repeat order'));
    await tester.pumpAndSettle();
    expect(find.text('Kantor Kelurahan'), findsOneWidget);
    expect(find.text('Akun Guest'), findsOneWidget);
    expect(find.text('Budi App'), findsNothing);
    expect(find.text('Raja'), findsNothing);

    await tester.tap(find.text('Baru di aplikasi').first);
    await tester.pumpAndSettle();
    expect(find.text('Budi App'), findsOneWidget);
    expect(find.text('Raja'), findsOneWidget);
    expect(find.text('Kantor Kelurahan'), findsNothing);

    await tester.tap(find.text('Semua'));
    await tester.pumpAndSettle();

    // Tambah Pelanggan rejects duplicate phone/email even when name matches
    await tester.tap(find.text('Tambah'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Pelanggan / Instansi'),
      'Raja',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'No. WhatsApp (opsional)'),
      '+62 813-1721-5190',
    );
    await tester.tap(find.text('Simpan Pelanggan'));
    await tester.pumpAndSettle();
    expect(
      find.text('No. telpon sudah digunakan oleh akun Raja.'),
      findsOneWidget,
    );

    await tester.enterText(
      find.widgetWithText(TextField, 'No. WhatsApp (opsional)'),
      '081900001111',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Email (opsional)'),
      'RAJA@example.com',
    );
    await tester.tap(find.text('Simpan Pelanggan'));
    await tester.pumpAndSettle();
    expect(
      find.text('Email sudah digunakan oleh akun Raja.'),
      findsOneWidget,
    );

    // Same name with unique phone & email clears validation error cleanly
    await tester.enterText(
      find.widgetWithText(TextField, 'Email (opsional)'),
      'raja.baru@example.com',
    );
    await tester.tap(find.text('Simpan Pelanggan'));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Pelanggan Baru'), findsNothing);
  });

  testWidgets(
      'StaffManagementPage displays RBAC matrix and filters exclusively staff accounts',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 11, 29, 10, 0);
    final adminUser = AppUser(
      uid: 'u_admin',
      nama: 'Admin Cafe Mayra',
      email: 'admin@cafemayra.com',
      role: UserRole.admin,
      createdAt: now,
    );
    final baristaUser = AppUser(
      uid: 'u_barista',
      nama: 'Barista Rina',
      email: 'rina@cafemayra.com',
      role: UserRole.barista,
      createdAt: now,
    );
    final customerUser = AppUser(
      uid: 'u_cust',
      nama: 'Pelanggan App',
      email: 'cust@example.com',
      role: UserRole.customer,
      createdAt: now,
    );

    final fakeAuth = _FakeStaffAuthService(
      (email, password) async => adminUser,
      usersStream: Stream.value([adminUser, baristaUser, customerUser]),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StaffManagementPage(
            currentUser: adminUser,
            authService: fakeAuth,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('STAFF & HAK AKSES'), findsOneWidget);
    expect(find.text('MATRIKS HAK AKSES PERAN (RBAC)'), findsOneWidget);
    expect(find.text('Tambah Akun Staf'), findsOneWidget);
    expect(find.text('Admin Cafe Mayra (Anda)'), findsOneWidget);
    expect(find.text('Barista Rina'), findsOneWidget);
    // Customer should not show up in Staff & Hak Akses list
    expect(find.text('Pelanggan App'), findsNothing);
  });

  testWidgets(
      'StaffManagementPage allows Manager to view staff read-only and open Barista-only registration dialog',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 11, 29, 10, 0);
    final managerUser = AppUser(
      uid: 'u_mgr',
      nama: 'Manager Maya',
      email: 'manager@cafemayra.com',
      role: UserRole.manager,
      createdAt: now,
    );
    final adminUser = AppUser(
      uid: 'u_admin',
      nama: 'Admin Cafe Mayra',
      email: 'admin@cafemayra.com',
      role: UserRole.admin,
      createdAt: now,
    );
    final baristaUser = AppUser(
      uid: 'u_barista',
      nama: 'Barista Rina',
      email: 'rina@cafemayra.com',
      role: UserRole.barista,
      createdAt: now,
    );

    final statusUpdates = <({String uid, UserRole role, bool isActive})>[];
    final fakeAuth = _FakeStaffAuthService(
      (email, password) async => managerUser,
      usersStream: Stream.value([adminUser, managerUser, baristaUser]),
      onUpdateStatus: ({required uid, required role, required isActive}) async {
        statusUpdates.add((uid: uid, role: role, isActive: isActive));
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StaffManagementPage(
            currentUser: managerUser,
            authService: fakeAuth,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('STAFF & HAK AKSES'), findsOneWidget);
    expect(find.text('Manager Maya (Anda)'), findsOneWidget);
    expect(find.text('Admin Cafe Mayra'), findsOneWidget);
    expect(find.text('Barista Rina'), findsOneWidget);
    expect(find.text('Tambah Akun Staf'), findsOneWidget);

    // Manager cannot reassign roles via dropdown, and Switch is enabled only for Barista rows
    expect(find.byType(DropdownButton<UserRole>), findsNothing);
    expect(find.byType(Switch), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(statusUpdates.length, 1);
    expect(statusUpdates.first.uid, 'u_barista');
    expect(statusUpdates.first.isActive, isFalse);

    // Opening Tambah Akun Staf restricts registration role to Barista only
    await tester.tap(find.text('Tambah Akun Staf'));
    await tester.pumpAndSettle();

    final dialogFinder = find.byType(AlertDialog);
    expect(dialogFinder, findsOneWidget);
    expect(
      find.descendant(
        of: dialogFinder,
        matching: find.text(
          'Sebagai Manager, Anda dapat mendaftarkan akun Barista baru.',
        ),
      ),
      findsOneWidget,
    );
    final roleDropdown = tester.widget<SearchableKeywordDropdown<UserRole>>(
      find.descendant(
        of: dialogFinder,
        matching: find.byType(SearchableKeywordDropdown<UserRole>),
      ),
    );
    expect(roleDropdown.enabled, isFalse);
    expect(roleDropdown.options.map((item) => item.value).toList(), [
      UserRole.barista,
    ]);
  });

  testWidgets(
      'PosCashierPage opens new Pembayaran popup with DB customer lookup, note, 3 payment methods, and clears cart after save',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 11, 29, 10, 0);
    final kasir = AppUser(
      uid: 'u_kasir',
      nama: 'Barista Kasir',
      email: 'barista@cafemayra.com',
      role: UserRole.barista,
      createdAt: now,
    );
    final dbCustomers = [
      AppUser(
        uid: 'cust_dian',
        nama: 'Dian Pratama',
        email: 'dian@example.com',
        whatsapp: '081234567890',
        role: UserRole.customer,
        createdAt: now,
      ),
      AppUser(
        uid: 'cust_budi',
        nama: 'Budi Santoso',
        email: 'budi@example.com',
        whatsapp: '089876543210',
        role: UserRole.customer,
        createdAt: now,
      ),
    ];
    final draft = PosWalkInDraft()
      ..cart.add(
        const OrderItem(
          menuId: 'm1',
          namaMenu: 'Kopi Susu Senja',
          hargaSatuan: 30000,
          qty: 1,
        ),
      );
    final orderRepo = _FakePosOrderRepository();
    final displayRepo = _FakeDisplayRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PosCashierPage(
            currentUser: kasir,
            menus: const [
              MenuItemModel(
                menuId: 'm1',
                nama: 'Kopi Susu Senja',
                kategori: 'Kopi Klasik',
                harga: 30000,
                deskripsi: 'Kopi susu gula aren',
                gambarUrl: '',
                isAvailable: true,
              ),
            ],
            waitingOrders: const [],
            paidOrders: const [],
            customers: dbCustomers,
            settings: const CafeSettings(
              pajakPersen: 0,
              servicePersen: 0,
              autoPrintReceipt: false,
            ),
            orderRepo: orderRepo,
            displayRepo: displayRepo,
            draft: draft,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Kopi Susu Senja'), findsNWidgets(2));

    // Open payment popup
    await tester.tap(find.byIcon(Icons.payments_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Pembayaran'), findsOneWidget);
    expect(find.text('PILIHAN PELANGGAN'), findsOneWidget);
    expect(find.text('Akun Guest'), findsOneWidget);
    expect(find.text('Akun Customer'), findsOneWidget);
    expect(find.text('CATATAN'), findsOneWidget);
    expect(find.text('CARA BAYAR'), findsOneWidget);
    expect(find.text('Tunai'), findsOneWidget);
    expect(find.text('QRIS'), findsOneWidget);
    expect(find.text('Transfer'), findsOneWidget);
    expect(find.text('Kredit'), findsNothing);

    // Default mode is Akun Guest (name-only input, no DB account picker)
    expect(
      find.widgetWithText(TextField, 'Masukkan nama guest (opsional)'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(TextField, 'Input nama / no telpon'),
      findsNothing,
    );

    // Switch to Akun Customer -> search DB customer by phone/name and select
    await tester.tap(find.text('Akun Customer'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Input nama / no telpon'),
      '081234',
    );
    await tester.pumpAndSettle();
    expect(find.text('Dian Pratama'), findsOneWidget);
    expect(find.text('Budi Santoso'), findsNothing);
    await tester.tap(find.text('Dian Pratama'));
    await tester.pumpAndSettle();

    // Enter note
    await tester.enterText(
      find.widgetWithText(TextField, 'opsional (mis. less ice, extra shot)'),
      'Less ice, pisah gula',
    );
    await tester.pumpAndSettle();

    // Switch cara bayar to Transfer and check bank info
    await tester.ensureVisible(find.text('Transfer'));
    await tester.tap(find.text('Transfer'));
    await tester.pumpAndSettle();
    expect(find.text('Transfer ke'), findsOneWidget);
    expect(find.text('BCA 000-000-000'), findsOneWidget);

    // Save transaction
    await tester.ensureVisible(find.text('Simpan Transaksi'));
    await tester.tap(find.text('Simpan Transaksi'));
    await tester.pumpAndSettle();

    expect(find.text('Pembayaran'), findsNothing);
    expect(orderRepo.createdOrder, isNotNull);
    expect(orderRepo.createdOrder!.customerId, 'cust_dian');
    expect(orderRepo.createdOrder!.customerName, 'Dian Pratama');
    expect(orderRepo.createdOrder!.catatan, 'Less ice, pisah gula');
    expect(orderRepo.createdOrder!.metodeBayar, PaymentMethod.debit);

    // Cart must be completely cleared after completion
    expect(draft.cart, isEmpty);

    // Close post-payment dialog and verify empty cart state in POS
    await tester.tap(find.text('Tutup'));
    await tester.pumpAndSettle();
    expect(find.text('Ketuk menu untuk menambahkan'), findsOneWidget);
  });

  testWidgets(
      'PosCashierPage Pembayaran Akun Guest saves guest name without customerId',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 11, 29, 10, 0);
    final kasir = AppUser(
      uid: 'u_kasir',
      nama: 'Barista Kasir',
      email: 'barista@cafemayra.com',
      role: UserRole.barista,
      createdAt: now,
    );
    final draft = PosWalkInDraft()
      ..cart.add(
        const OrderItem(
          menuId: 'm1',
          namaMenu: 'Kopi Susu Senja',
          hargaSatuan: 30000,
          qty: 1,
        ),
      );
    final orderRepo = _FakePosOrderRepository();
    final displayRepo = _FakeDisplayRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PosCashierPage(
            currentUser: kasir,
            menus: const [
              MenuItemModel(
                menuId: 'm1',
                nama: 'Kopi Susu Senja',
                kategori: 'Kopi Klasik',
                harga: 30000,
                deskripsi: 'Kopi susu gula aren',
                gambarUrl: '',
                isAvailable: true,
              ),
            ],
            waitingOrders: const [],
            paidOrders: const [],
            customers: [
              AppUser(
                uid: 'cust_dian',
                nama: 'Dian Pratama',
                email: 'dian@example.com',
                whatsapp: '081234567890',
                role: UserRole.customer,
                createdAt: now,
              ),
            ],
            settings: const CafeSettings(
              pajakPersen: 0,
              servicePersen: 0,
              autoPrintReceipt: false,
            ),
            orderRepo: orderRepo,
            displayRepo: displayRepo,
            draft: draft,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.payments_rounded));
    await tester.pumpAndSettle();

    // Enter guest name directly in Akun Guest mode -> auto-suffixed with (Guest)
    await tester.enterText(
      find.widgetWithText(TextField, 'Masukkan nama guest (opsional)'),
      'Raja',
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Simpan Transaksi'));
    await tester.tap(find.text('Simpan Transaksi'));
    await tester.pumpAndSettle();

    expect(orderRepo.createdOrder, isNotNull);
    expect(orderRepo.createdOrder!.customerId, '');
    expect(orderRepo.createdOrder!.customerName, 'Raja (Guest)');
  });

  testWidgets(
      'PosCashierPage renders responsively on tablet portrait, tablet landscape, and PC without overflow',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 11, 29, 10, 0);
    final kasir = AppUser(
      uid: 'u_kasir',
      nama: 'Barista Kasir',
      email: 'barista@cafemayra.com',
      role: UserRole.barista,
      createdAt: now,
    );
    final orderRepo = _FakePosOrderRepository();
    final displayRepo = _FakeDisplayRepository();

    for (final size in const [
      Size(768, 1024), // Tablet Portrait
      Size(1024, 768), // Tablet Landscape
      Size(1440, 900), // PC Desktop
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PosCashierPage(
              currentUser: kasir,
              menus: const [
                MenuItemModel(
                  menuId: 'm1',
                  nama: 'Kopi Susu Senja',
                  kategori: 'Kopi Klasik',
                  harga: 30000,
                  deskripsi: 'Kopi susu gula aren',
                  gambarUrl: '',
                  isAvailable: true,
                ),
                MenuItemModel(
                  menuId: 'm2',
                  nama: 'American Matcha',
                  kategori: 'Matcha',
                  harga: 25000,
                  deskripsi: 'Matcha premium dingin',
                  gambarUrl: '',
                  isAvailable: false,
                ),
              ],
              waitingOrders: const [],
              paidOrders: const [],
              settings: const CafeSettings(),
              orderRepo: orderRepo,
              displayRepo: displayRepo,
              draft: PosWalkInDraft(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Kopi Susu Senja'), findsOneWidget);
      expect(find.text('American Matcha'), findsOneWidget);
      expect(find.text('HABIS'), findsOneWidget);
      expect(find.text('Keranjang POS'), findsOneWidget);
    }
  });

  testWidgets(
      'ReportsPage chart scrolls horizontally on wheel without scrolling page vertically',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final today = DateTime.now();
    final orders = List.generate(
      25,
      (i) => _buildSampleTestOrder(
        idx: i + 1,
        createdAt: DateTime(today.year, today.month - i, 10, 10, 0),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportsPage(
            orders: orders,
            settings: const CafeSettings(),
            menus: const [],
            inventory: const [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Ensure 25 monthly buckets are visible for horizontal wheel scrolling
    await tester.tap(find.text('Semua data'));
    await tester.pumpAndSettle();

    final chartScrollView = tester.widget<SingleChildScrollView>(
      find.byType(SingleChildScrollView).first,
    );
    final chartCtrl = chartScrollView.controller!;
    expect(chartCtrl.offset, 0);

    final outerList = tester.widget<ListView>(find.byType(ListView).first);
    final outerCtrl = outerList.controller!;
    final initialOuterOffset = outerCtrl.offset;

    final chartCenter = tester.getCenter(find.byWidget(chartScrollView));
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(chartCenter));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
    await tester.pumpAndSettle();

    expect(chartCtrl.offset, greaterThan(0));
    expect(outerCtrl.offset, equals(initialOuterOffset));
  });

  testWidgets(
      'ReportsPage chart switches to hourly granularity on Hari ini and toggles Batang/Garis mode',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime.now();
    final orders = [
      _buildSampleTestOrder(
        idx: 1,
        createdAt: DateTime(now.year, now.month, now.day, 9, 15),
      ),
      _buildSampleTestOrder(
        idx: 2,
        createdAt: DateTime(now.year, now.month, now.day, 14, 30),
      ),
      _buildSampleTestOrder(
        idx: 3,
        createdAt: DateTime(now.year, now.month, now.day, 19, 45),
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportsPage(
            orders: orders,
            settings: const CafeSettings(),
            menus: const [],
            inventory: const [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Default preset is Bulan ini -> Per Hari
    expect(find.text('Per Hari'), findsOneWidget);

    // Switch to Hari Ini -> continuous hourly breakdown (08:00 - 22:00)
    await tester.tap(find.text('Hari Ini'));
    await tester.pumpAndSettle();

    expect(find.text('Per Jam'), findsOneWidget);
    expect(find.text('08:00'), findsOneWidget);
    expect(find.text('14:00'), findsOneWidget);
    expect(find.text('22:00'), findsOneWidget);

    // Toggle to smooth Area/Line mode (Garis) and back to Batang
    await tester.tap(find.byKey(const Key('chart_mode_line')));
    await tester.pumpAndSettle();
    expect(find.text('08:00'), findsOneWidget);
    expect(find.text('22:00'), findsOneWidget);

    await tester.tap(find.byKey(const Key('chart_mode_bar')));
    await tester.pumpAndSettle();
    expect(find.text('Per Jam'), findsOneWidget);
  });

  testWidgets(
      'ReportsPage detail table hands off overscroll at top to parent page on tablet touch drag',
      (tester) async {
    tester.view.physicalSize = const Size(820, 1180);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime.now();
    final orders = List.generate(
      30,
      (i) => _buildSampleTestOrder(
        idx: i + 1,
        createdAt: DateTime(now.year, now.month, now.day, 10, i % 60),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportsPage(
            orders: orders,
            settings: const CafeSettings(),
            menus: const [],
            inventory: const [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final outerList = tester.widget<ListView>(find.byType(ListView).first);
    final outerCtrl = outerList.controller!;

    // Scroll parent page all the way down so Detail Penjualan table fills the tablet viewport
    outerCtrl.jumpTo(outerCtrl.position.maxScrollExtent);
    await tester.pumpAndSettle();
    final bottomOuterOffset = outerCtrl.offset;
    expect(bottomOuterOffset, greaterThan(100));

    // Inner table is currently at top (pixels == 0)
    final tableFinder = find.byKey(const ValueKey('report_detail_table_list'));
    expect(tableFinder, findsOneWidget);
    final innerCtrl = tester.widget<ListView>(tableFinder).controller!;
    expect(innerCtrl.offset, 0);

    // Swipe downward (scroll UP) directly on the inner table -> hands off cleanly to parent page!
    await tester.drag(tableFinder, const Offset(0, 320));
    await tester.pumpAndSettle();

    expect(innerCtrl.offset, 0);
    expect(outerCtrl.offset, lessThan(bottomOuterOffset - 100));
  });

  testWidgets('LazyMenuGate shows loading placeholder on open then lazily builds menu body',
      (tester) async {
    int currentIdx = 0;
    const labels = ['Kasir POS', 'Laporan & HPP'];

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (ctx, setState) => Scaffold(
            body: Column(
              children: [
                ElevatedButton(
                  onPressed: () => setState(() => currentIdx = 1),
                  child: const Text('Buka Laporan'),
                ),
                Expanded(
                  child: LazyMenuGate(
                    key: ValueKey('menu_$currentIdx'),
                    label: labels[currentIdx],
                    builder: (_) => Text('Isi ${labels[currentIdx]}'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // Frame 1: loading placeholder shown before post-frame lazy mount
    expect(find.text('Memuat Kasir POS...'), findsOneWidget);
    expect(find.text('Isi Kasir POS'), findsNothing);

    await tester.pumpAndSettle();
    expect(find.text('Isi Kasir POS'), findsOneWidget);

    // Switching to another menu re-triggers LazyMenuGate cleanly
    await tester.tap(find.text('Buka Laporan'));
    await tester.pump();
    expect(find.text('Memuat Laporan & HPP...'), findsOneWidget);
    expect(find.text('Isi Laporan & HPP'), findsNothing);

    await tester.pumpAndSettle();
    expect(find.text('Isi Laporan & HPP'), findsOneWidget);
  });

  testWidgets('BaristaQueuePage defers new-order snackbar cleanly across widget updates',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final order1 = _buildSampleTestOrder(idx: 1, createdAt: DateTime.now());
    final order2 = OrderModel(
      orderId: 'ord_2',
      orderNumber: 'TRX-0312-2026-002',
      customerId: 'c2',
      customerName: 'Sari',
      kasirId: 'k1',
      tipeOrder: OrderType.posWeb,
      tipeLayanan: ServiceType.dineIn,
      items: const [
        OrderItem(
          menuId: 'm1',
          namaMenu: 'Iced Americano',
          hargaSatuan: 18000,
          qty: 1,
        ),
      ],
      subtotal: 18000,
      diskon: 0,
      pajak: 0,
      biayaLayanan: 0,
      totalHarga: 18000,
      metodeBayar: PaymentMethod.tunai,
      uangDiterima: 20000,
      kembalian: 2000,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.menunggu,
      createdAt: DateTime.now(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BaristaQueuePage(
            paidOrders: [order1],
            settings: const CafeSettings(),
            menus: const [],
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BaristaQueuePage(
            paidOrders: [order1, order2],
            settings: const CafeSettings(),
            menus: const [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      find.text('Pesanan baru masuk (1) ke antrean Customer!'),
      findsOneWidget,
    );
  });

  testWidgets('InventoryPage rejects NaN on Koreksi Opname without adjusting stock',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    var adjusted = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InventoryPage(
            inventory: [
              InventoryItem(
                itemId: 'i_nan',
                namaBahan: 'Gula Aren',
                stokSaatIni: 100,
                satuan: 'gram',
                batasMinimum: 50,
                updatedAt: DateTime.now(),
              ),
            ],
            onAdjustStock: (_, _, _, _) async => adjusted = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Restock / Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Koreksi Opname (+/-)'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Selisih Opname (+/-)'),
      'NaN',
    );
    await tester.tap(find.text('Terapkan'));
    await tester.pumpAndSettle();

    expect(adjusted, isFalse);
    expect(find.text('Masukkan jumlah mutasi yang valid.'), findsOneWidget);
  });

  testWidgets('ReportsPage falls back to namaMenu for HPP and subtracts proportional order discount',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime.now();
    final paidDiscountedOrder = OrderModel(
      orderId: 'o_disc',
      orderNumber: 'TRX-0312-2026-088',
      customerId: 'c1',
      customerName: 'Dina',
      kasirId: 'k1',
      tipeOrder: OrderType.posWeb,
      tipeLayanan: ServiceType.dineIn,
      items: const [
        OrderItem(
          menuId: 'legacy_renamed_id',
          namaMenu: 'Kopi Tubruk',
          hargaSatuan: 20000,
          qty: 1,
        ),
      ],
      subtotal: 20000,
      diskon: 5000,
      pajak: 0,
      biayaLayanan: 0,
      totalHarga: 15000,
      metodeBayar: PaymentMethod.qris,
      uangDiterima: 15000,
      kembalian: 0,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.selesai,
      createdAt: now,
    );

    final unpaidOrder = OrderModel(
      orderId: 'o_unpaid',
      orderNumber: 'TRX-0312-2026-089',
      customerId: 'c2',
      customerName: 'Belum Bayar',
      kasirId: '',
      tipeOrder: OrderType.appAndroid,
      tipeLayanan: ServiceType.takeaway,
      items: const [
        OrderItem(
          menuId: 'legacy_renamed_id',
          namaMenu: 'Kopi Tubruk',
          hargaSatuan: 20000,
          qty: 2,
        ),
      ],
      subtotal: 40000,
      diskon: 10000,
      pajak: 0,
      biayaLayanan: 0,
      totalHarga: 30000,
      metodeBayar: PaymentMethod.tunai,
      uangDiterima: 0,
      kembalian: 0,
      statusBayar: PaymentStatus.belumBayar,
      statusPesanan: OrderStatus.menunggu,
      createdAt: now,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportsPage(
            orders: [paidDiscountedOrder, unpaidOrder],
            settings: const CafeSettings(),
            inventory: [
              InventoryItem(
                itemId: 'inv_kopi',
                namaBahan: 'Biji Kopi',
                stokSaatIni: 500,
                satuan: 'gram',
                batasMinimum: 50,
                hargaPerSatuan: 200,
                updatedAt: now,
              ),
            ],
            menus: const [
              MenuItemModel(
                menuId: 'new_catalog_id',
                nama: 'Kopi Tubruk',
                kategori: 'Kopi',
                harga: 20000,
                deskripsi: 'Kopi tubruk hitam klasik',
                gambarUrl: '',
                isAvailable: true,
                resep: [
                  RecipeIngredient(
                    inventoryItemId: 'inv_kopi',
                    namaBahan: 'Biji Kopi',
                    jumlahPakai: 20,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Paid revenue is 15.000; HPP via namaMenu fallback is 20 * 200 = 4.000 -> Laba Kotor = 11.000.
    // Unpaid order's 10.000 discount must be excluded (only 5.000 discount shown).
    expect(find.text('Rp 4.000'), findsOneWidget);
    expect(find.text('Rp 11.000'), findsOneWidget);
    expect(find.textContaining('Rp 5.000'), findsWidgets);
  });

  testWidgets(
      'MenuManagementPage Edit Produk stacks Kategori and Label Visual vertically and saves multi-category',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    MenuItemModel? updatedMenu;
    final initialMenu = MenuItemModel(
      menuId: 'm_edit_multi',
      nama: 'Kopi Susu Caramel',
      kategori: 'Signature Mayra',
      harga: 24000,
      deskripsi: 'Kopi susu manis karamel',
      gambarUrl: '',
      isAvailable: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MenuManagementPage(
            menus: [initialMenu],
            inventory: const [],
            settings: CafeSettings(
              catalogCategories: [
                const CatalogCategoryConfig(
                  nama: 'Signature Mayra',
                  useDrinkOptions: true,
                ),
                const CatalogCategoryConfig(
                  nama: 'Coffee Classic',
                  useDrinkOptions: true,
                ),
              ],
            ),
            onSaveMenu: (m) async => updatedMenu = m,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Edit Menu & Resep'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Produk'), findsOneWidget);
    final dialogScrollable = find
        .descendant(
          of: find.byType(Dialog),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('LABEL VISUAL'),
      250,
      scrollable: dialogScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('LABEL VISUAL'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('KATEGORI (BISA PILIH > 1)'),
      250,
      scrollable: dialogScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('KATEGORI (BISA PILIH > 1)'), findsOneWidget);

    final secondChip = find.descendant(
      of: find.byType(Dialog),
      matching: find.widgetWithText(FilterChip, 'Coffee Classic'),
    );
    await tester.ensureVisible(secondChip);
    await tester.tap(secondChip);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(updatedMenu, isNotNull);
    expect(
      updatedMenu!.resolvedCategories,
      ['Signature Mayra', 'Coffee Classic'],
    );
    expect(updatedMenu!.hasCategory('Coffee Classic'), isTrue);
  });

  testWidgets(
      'MenuManagementPage supports decimal and comma recipe quantities like 0,15 liter without truncating',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    MenuItemModel? savedMenu;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MenuManagementPage(
            menus: const [],
            inventory: [
              InventoryItem(
                itemId: 'inv_air',
                namaBahan: 'Air Panas',
                namaBrand: 'Aqua',
                stokSaatIni: 285,
                satuan: 'liter',
                batasMinimum: 70,
                hargaPerSatuan: 1205,
                updatedAt: DateTime(2026, 12, 3),
              ),
            ],
            onSaveMenu: (m) async => savedMenu = m,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tambah Menu'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Menu'),
      'Americano',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Harga Normal (Rp)'),
      '18000',
    );
    await tester.pumpAndSettle();

    final dialogScrollable = find
        .descendant(
          of: find.byType(Dialog),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byTooltip('Tambah Bahan ke Resep'),
      200,
      scrollable: dialogScrollable,
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Takaran'),
      '0,15',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Tambah Bahan ke Resep'));
    await tester.tap(find.byTooltip('Tambah Bahan ke Resep'));
    await tester.pumpAndSettle();

    expect(find.text('Air Panas: 0.15 liter'), findsOneWidget);
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(savedMenu, isNotNull);
    expect(savedMenu!.resep.first.jumlahPakai, 0.15);
  });

  testWidgets(
      'InventoryPage calculates brand unit cost directly in base Satuan without unit conversion',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    InventoryItem? savedItem;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InventoryPage(
            inventory: [
              InventoryItem(
                itemId: 'inv_galon',
                namaBahan: 'Air Panas',
                namaBrand: 'Aqua',
                stokSaatIni: 19000,
                satuan: 'ml',
                batasMinimum: 5000,
                hargaBeliPerBrand: 19000,
                isiPerBrand: 19000,
                hargaPerSatuan: 1,
                updatedAt: DateTime(2026, 12, 3),
              ),
            ],
            onSaveItem: (item) async => savedItem = item,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Brand: Rp 19.000 / 19000 ml'),
      findsOneWidget,
    );

    await tester.tap(find.text('Tambah Bahan'));
    await tester.pumpAndSettle();
    expect(find.text('Satuan Brand'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Bahan Baku'),
      'Susu Segar',
    );
    await tester.tap(find.widgetWithText(SearchableKeywordDropdown<String>, 'Satuan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ml').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Harga Beli per Brand').last,
      '40000',
    );
    await tester.enterText(find.widgetWithText(TextField, 'Isi per Brand'), '2000');
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Otomatis: Rp 20 / ml (Rp 40.000 ÷ 2000 ml)'),
      findsOneWidget,
    );

    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(savedItem, isNotNull);
    expect(savedItem!.satuan, 'ml');
    expect(savedItem!.isiPerBrand, 2000);
    expect(savedItem!.hargaPerSatuan, 20);
  });

  testWidgets(
      'Delete guards block deleting related inventory, menu, and active/open-shift transactions',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    String? deletedInventoryId;
    String? deletedMenuId;

    // 1. InventoryPage blocks deleting ingredient still used by a menu recipe
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InventoryPage(
            inventory: [
              InventoryItem(
                itemId: 'inv_kopi',
                namaBahan: 'Biji Kopi',
                stokSaatIni: 1000,
                satuan: 'gram',
                batasMinimum: 200,
                hargaPerSatuan: 250,
                updatedAt: DateTime(2026, 12, 3),
              ),
            ],
            menus: const [
              MenuItemModel(
                menuId: 'm_espresso',
                nama: 'Espresso',
                kategori: 'Kopi',
                harga: 18000,
                deskripsi: 'Shot espresso',
                gambarUrl: '',
                isAvailable: true,
                resep: [
                  RecipeIngredient(
                    inventoryItemId: 'inv_kopi',
                    namaBahan: 'Biji Kopi',
                    jumlahPakai: 18,
                  ),
                ],
              ),
            ],
            onDeleteItem: (id) async => deletedInventoryId = id,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('Bahan Tidak Dapat Dihapus'), findsOneWidget);
    expect(find.textContaining('Espresso'), findsWidgets);
    await tester.tap(find.text('Mengerti'));
    await tester.pumpAndSettle();
    expect(deletedInventoryId, isNull);

    // 2. MenuManagementPage blocks deleting menu referenced by shelves or orders
    final linkedOrder = _buildSampleTestOrder(
      idx: 77,
      createdAt: DateTime(2026, 12, 3),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MenuManagementPage(
            menus: const [
              MenuItemModel(
                menuId: 'm1',
                nama: 'Iced Americano',
                kategori: 'Kopi',
                harga: 18000,
                deskripsi: 'Segar',
                gambarUrl: '',
                isAvailable: true,
              ),
            ],
            inventory: const [],
            orders: [linkedOrder],
            settings: const CafeSettings(
              customerHomeShelvesCustomized: true,
              customerHomeShelves: [
                CustomerHomeShelf(
                  shelfId: 's_fav',
                  title: 'Menu Pilihan',
                  menuIds: ['m1'],
                ),
              ],
            ),
            onDeleteMenu: (id) async => deletedMenuId = id,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('Menu Tidak Dapat Dihapus'), findsOneWidget);
    expect(find.textContaining('Menu Pilihan'), findsOneWidget);
    expect(find.textContaining('#${linkedOrder.orderNumber}'), findsWidgets);
    await tester.tap(find.text('Mengerti'));
    await tester.pumpAndSettle();
    expect(deletedMenuId, isNull);

    // 3. TransactionsPage blocks deleting transaction on active queue
    final adminUser = AppUser(
      uid: 'admin_1',
      nama: 'Admin',
      email: 'admin@cafemayra.id',
      role: UserRole.admin,
      createdAt: DateTime(2026, 12, 1),
    );
    final activeOrder = OrderModel(
      orderId: 'o_active',
      orderNumber: 'TRX-0312-2026-088',
      customerId: 'c1',
      customerName: 'Sari',
      kasirId: 'k1',
      tipeOrder: OrderType.posWeb,
      tipeLayanan: ServiceType.dineIn,
      items: linkedOrder.items,
      subtotal: 18000,
      diskon: 0,
      pajak: 1800,
      biayaLayanan: 0,
      totalHarga: 19800,
      metodeBayar: PaymentMethod.qris,
      uangDiterima: 19800,
      kembalian: 0,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.diproses,
      createdAt: DateTime(2026, 12, 3),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TransactionsPage(
            currentUser: adminUser,
            orders: [activeOrder],
            settings: const CafeSettings(),
            orderRepo: _DummyOrderRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sari'));
    await tester.pumpAndSettle();
    expect(find.text('Detail Transaksi'), findsOneWidget);

    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('Transaksi Tidak Dapat Dihapus'), findsOneWidget);
    expect(find.textContaining('antrean barista'), findsOneWidget);
    await tester.tap(find.text('Mengerti'));
    await tester.pumpAndSettle();
  });

  testWidgets(
      'PosShell switches active branch, manages branches, and hides Second Display when disabled',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final adminUser = AppUser(
      uid: 'admin_1',
      nama: 'Admin',
      email: 'admin@cafemayra.id',
      role: UserRole.admin,
      createdAt: DateTime(2026, 12, 1),
    );
    final initialSettings = CafeSettings(
      branches: const [
        CafeBranch(branchId: 'cabang_utama', nama: 'Pusat', isOpen: true),
        CafeBranch(branchId: 'branch_2', nama: 'Cabang Kemang', isOpen: true),
      ],
      enableSecondDisplay: true,
    );
    final fakeSettingsRepo = _FakeShellSettingsRepository(initialSettings);
    addTearDown(fakeSettingsRepo.dispose);
    final fakeMenuRepo = _FakeShellMenuRepository([
      const MenuItemModel(
        menuId: 'm_global',
        nama: 'Kopi Susu Global',
        kategori: 'Kopi',
        harga: 22000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
      ),
    ]);
    final fakeInvRepo = _FakeShellInventoryRepository([
      InventoryItem(
        itemId: 'inv_1',
        namaBahan: 'Susu Oat Pusat',
        stokSaatIni: 2,
        satuan: 'liter',
        batasMinimum: 5,
        branchId: 'cabang_utama',
        updatedAt: DateTime(2026, 12, 1),
      ),
      InventoryItem(
        itemId: 'inv_2',
        namaBahan: 'Matcha Kemang',
        stokSaatIni: 10,
        satuan: 'gram',
        batasMinimum: 2,
        branchId: 'branch_2',
        updatedAt: DateTime(2026, 12, 1),
      ),
    ]);
    final fakeOrderRepo = _FakeShellOrderRepository();
    final fakeAuth = _FakeStaffAuthService((_, _) async => adminUser);

    await tester.pumpWidget(
      MaterialApp(
        home: PosShell(
          currentUser: adminUser,
          authService: fakeAuth,
          settingsRepo: fakeSettingsRepo,
          menuRepo: fakeMenuRepo,
          inventoryRepo: fakeInvRepo,
          orderRepo: fakeOrderRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Initially on Pusat and Second Display is visible in sidebar
    expect(find.text('Pusat'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Layar ke-2 Kasir'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Layar ke-2 Kasir'), findsOneWidget);

    // Switch branch via Pindah Cabang dialog
    await tester.tap(find.text('Pindah'));
    await tester.pumpAndSettle();
    expect(find.text('Pindah & Kelola Cabang'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Cabang Kemang'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cabang Kemang'), findsWidgets);

    // Turning off enableSecondDisplay hides Second Display nav item
    await fakeSettingsRepo.saveSettings(
      initialSettings.copyWith(enableSecondDisplay: false),
    );
    await tester.pumpAndSettle();
    expect(find.text('Layar ke-2 Kasir'), findsNothing);
    expect(
      posNavGroupLabelsForRole(UserRole.admin, enableSecondDisplay: false),
      isNotEmpty,
    );
  });

  testWidgets(
      'MenuManagementPage & InventoryPage scope per branch and CustomerAppConfigPage blocks deleting linked branch',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final settings = CafeSettings(
      branches: const [
        CafeBranch(branchId: 'cabang_utama', nama: 'Pusat', isOpen: true),
        CafeBranch(branchId: 'branch_2', nama: 'Cabang Kemang', isOpen: true),
      ],
    );
    InventoryItem? savedInv;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InventoryPage(
            inventory: [
              InventoryItem(
                itemId: 'inv_pusat',
                namaBahan: 'Gula Aren Pusat',
                stokSaatIni: 10,
                satuan: 'gram',
                batasMinimum: 2,
                branchId: 'cabang_utama',
                updatedAt: DateTime(2026, 12, 1),
              ),
              InventoryItem(
                itemId: 'inv_kemang',
                namaBahan: 'Biji Kemang',
                stokSaatIni: 10,
                satuan: 'gram',
                batasMinimum: 2,
                branchId: 'branch_2',
                updatedAt: DateTime(2026, 12, 1),
              ),
            ],
            settings: settings,
            activeBranchId: 'branch_2',
            onSaveItem: (item) async => savedInv = item,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cabang Aktif: Cabang Kemang'), findsOneWidget);
    expect(find.text('Biji Kemang'), findsOneWidget);
    expect(find.text('Gula Aren Pusat'), findsNothing);

    await tester.tap(find.text('Tambah Bahan'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Bahan Baku'),
      'Susu Segar Kemang',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(savedInv, isNotNull);
    expect(savedInv!.branchId, 'branch_2');

    // MenuManagementPage hides menus exclusive to other branch
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MenuManagementPage(
            menus: const [
              MenuItemModel(
                menuId: 'm_global',
                nama: 'Americano Global',
                kategori: 'Kopi',
                harga: 18000,
                deskripsi: '',
                gambarUrl: '',
                isAvailable: true,
              ),
              MenuItemModel(
                menuId: 'm_pusat',
                nama: 'Menu Khusus Pusat',
                kategori: 'Kopi',
                harga: 25000,
                deskripsi: '',
                gambarUrl: '',
                isAvailable: true,
                branchId: 'cabang_utama',
              ),
              MenuItemModel(
                menuId: 'm_kemang',
                nama: 'Menu Khusus Kemang',
                kategori: 'Kopi',
                harga: 26000,
                deskripsi: '',
                gambarUrl: '',
                isAvailable: true,
                branchId: 'branch_2',
              ),
            ],
            inventory: const [],
            settings: settings,
            activeBranchId: 'branch_2',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Americano Global'), findsOneWidget);
    expect(find.text('Menu Khusus Kemang'), findsOneWidget);
    expect(find.text('Menu Khusus Pusat'), findsNothing);

    // CustomerAppConfigPage blocks deleting branch_2 when menu uses branch_2
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerAppConfigPage(
            settings: settings,
            menus: const [
              MenuItemModel(
                menuId: 'm_kemang',
                nama: 'Menu Khusus Kemang',
                kategori: 'Kopi',
                harga: 26000,
                deskripsi: '',
                gambarUrl: '',
                isAvailable: true,
                branchId: 'branch_2',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final deleteBranchBtn = find.byTooltip('Hapus cabang').last;
    await tester.scrollUntilVisible(
      deleteBranchBtn,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(
      tester.element(deleteBranchBtn),
      alignment: 0.3,
    );
    await tester.pumpAndSettle();
    await tester.tap(deleteBranchBtn);
    await tester.pumpAndSettle();
    expect(find.text('Cabang Tidak Dapat Dihapus'), findsOneWidget);
    await tester.tap(find.text('Mengerti'));
    await tester.pumpAndSettle();
  });

  testWidgets(
      'CafeSettingsPage saves USB cable printer mode, Second Display toggle, and builds ESC/POS receipt',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    CafeSettings? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CafeSettingsPage(
            settings: const CafeSettings(),
            onSaveSettings: (updated) async => saved = updated,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final listScrollable = find.byType(Scrollable).first;
    Future<void> scrollToClear(Finder finder, {double delta = 180}) async {
      await tester.scrollUntilVisible(
        finder,
        delta,
        scrollable: listScrollable,
      );
      await Scrollable.ensureVisible(
        tester.element(finder),
        alignment: 0.3,
      );
      await tester.pumpAndSettle();
    }

    await scrollToClear(find.text('Kabel USB'));
    await tester.tap(find.text('Kabel USB'));
    await tester.pumpAndSettle();
    expect(find.text('Sambungkan Kabel'), findsOneWidget);
    expect(find.text('Sambungkan Bluetooth'), findsNothing);

    await tester.tap(find.text('Bluetooth'));
    await tester.pumpAndSettle();
    expect(find.text('Sambungkan Bluetooth'), findsOneWidget);
    expect(find.text('Sambungkan Kabel'), findsNothing);

    await tester.tap(find.text('Kabel USB'));
    await tester.pumpAndSettle();
    expect(find.text('Sambungkan Kabel'), findsOneWidget);

    await scrollToClear(find.text('Tampilkan Fitur Layar ke-2 Customer'));
    await tester.tap(find.text('Tampilkan Fitur Layar ke-2 Customer'));
    await tester.pumpAndSettle();

    final saveBtn = find.text('Simpan pengaturan ini');
    expect(saveBtn, findsOneWidget);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!.printMode, 'cable');
    expect(saved!.enableSecondDisplay, isFalse);

    final sampleOrder = _buildSampleTestOrder(
      idx: 7,
      createdAt: DateTime(2026, 12, 3, 12, 0),
    );
    final escPos = ThermalPrinterService.buildEscPosCustomerReceipt(
      sampleOrder,
      const CafeSettings(namaKafe: 'Cafe Mayra'),
    );
    expect(escPos.take(2).toList(), [0x1B, 0x40]);
    expect(String.fromCharCodes(escPos), contains('CAFE MAYRA'));
    expect(String.fromCharCodes(escPos), contains('Iced Americano'));
  });

  testWidgets(
      'MenuManagementPage picks image from database gallery and blocks deleting linked image',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const serverImgUrl =
        'https://rajaantawijaya.my.id/project/cafe_mayra/images/kopi-susu.jpg';
    final initialMedia = [
      MediaImageItem(
        imageId: 'img_1',
        nama: 'Kopi Susu Gula Aren',
        url: serverImgUrl,
        createdAt: DateTime(2026, 12, 4),
      ),
    ];
    MenuItemModel? savedMenu;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MenuManagementPage(
            menus: const [
              MenuItemModel(
                menuId: 'm_used',
                nama: 'Es Kopi Susu',
                kategori: 'Kopi',
                harga: 22000,
                deskripsi: '',
                gambarUrl: serverImgUrl,
                isAvailable: true,
              ),
            ],
            inventory: const [],
            initialMedia: initialMedia,
            onSaveMenu: (item) async => savedMenu = item,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Buka Lihat Foto dan cek guard hapus foto yang masih dipakai menu
    await tester.tap(find.text('Lihat Foto'));
    await tester.pumpAndSettle();
    expect(find.text('Kopi Susu Gula Aren'), findsOneWidget);
    await tester.tap(
      find
          .descendant(
            of: find.byType(MediaGalleryDialog),
            matching: find.byIcon(Icons.delete_outline),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Foto Tidak Dapat Dihapus'), findsOneWidget);
    await tester.tap(find.text('Mengerti'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    // 2. Tambah Menu dan pilih foto lewat tombol Ubah (tanpa URL manual)
    await tester.tap(find.text('Tambah Menu'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Menu'),
      'Latte Spesial',
    );
    await tester.ensureVisible(find.text('Ubah'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ubah'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kopi Susu Gula Aren'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.widgetWithText(TextField, 'Harga Normal (Rp)'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(Dialog),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Harga Normal (Rp)'),
      '25000',
    );

    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(savedMenu, isNotNull);
    expect(savedMenu!.gambarUrl, serverImgUrl);
  });

  testWidgets(
      'MediaGalleryPage renders Upload Foto card, saves uploaded photo to database, and lists all photos',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const tinyPngBase64 =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaGalleryPage(
            settings: const CafeSettings(),
            menus: const [],
            initialMedia: const [],
            onPickImage: () async => tinyPngBase64,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Lihat Foto & Galeri Database'), findsOneWidget);
    await tester.tap(find.text('Upload Foto'));
    await tester.pumpAndSettle();
    expect(find.text('Simpan Foto Baru'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Foto'),
      'Foto Matcha Baru',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('Foto Matcha Baru'), findsOneWidget);
    expect(find.text('1 Foto'), findsOneWidget);
    expect(find.byType(CafeImageView), findsWidgets);
  });

  testWidgets(
      'PosCashierPage blocks ordering, labels, greys card, and converts photo to grayscale when recipe missing or stock insufficient',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const tinyPngDataUri =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
    final kasir = AppUser(
      uid: 'u_kasir',
      nama: 'Barista Kasir',
      email: 'barista@cafemayra.com',
      role: UserRole.barista,
      createdAt: DateTime(2026, 12, 5),
    );
    final inventory = [
      InventoryItem(
        itemId: 'inv_kopi',
        namaBahan: 'Biji Kopi',
        stokSaatIni: 5,
        satuan: 'gram',
        batasMinimum: 50,
        updatedAt: DateTime(2026, 12, 5),
      ),
      InventoryItem(
        itemId: 'inv_teh',
        namaBahan: 'Teh Hitam',
        stokSaatIni: 200,
        satuan: 'ml',
        batasMinimum: 20,
        updatedAt: DateTime(2026, 12, 5),
      ),
    ];
    final draft = PosWalkInDraft();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PosCashierPage(
            currentUser: kasir,
            menus: const [
              MenuItemModel(
                menuId: 'm_no_recipe',
                nama: 'Espresso Tanpa Resep',
                kategori: 'Kopi',
                harga: 18000,
                deskripsi: '',
                gambarUrl: tinyPngDataUri,
                isAvailable: true,
              ),
              MenuItemModel(
                menuId: 'm_low_stock',
                nama: 'Latte Kurang Bahan',
                kategori: 'Kopi',
                harga: 24000,
                deskripsi: '',
                gambarUrl: tinyPngDataUri,
                isAvailable: true,
                resep: [
                  RecipeIngredient(
                    inventoryItemId: 'inv_kopi',
                    namaBahan: 'Biji Kopi',
                    jumlahPakai: 18,
                  ),
                ],
              ),
              MenuItemModel(
                menuId: 'm_ready',
                nama: 'Iced Tea Ready',
                kategori: 'Teh',
                harga: 15000,
                deskripsi: '',
                gambarUrl: tinyPngDataUri,
                isAvailable: true,
                resep: [
                  RecipeIngredient(
                    inventoryItemId: 'inv_teh',
                    namaBahan: 'Teh Hitam',
                    jumlahPakai: 50,
                  ),
                ],
              ),
            ],
            inventory: inventory,
            waitingOrders: const [],
            paidOrders: const [],
            customers: const [],
            settings: const CafeSettings(),
            orderRepo: _FakePosOrderRepository(),
            displayRepo: _FakeDisplayRepository(),
            draft: draft,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('BELUM ADA RESEP'), findsOneWidget);
    expect(find.text('BAHAN HABIS'), findsOneWidget);

    final imageViews =
        tester.widgetList<CafeImageView>(find.byType(CafeImageView)).toList();
    expect(imageViews.length, 3);
    expect(imageViews[0].grayscale, isTrue);
    expect(imageViews[1].grayscale, isTrue);
    expect(imageViews[2].grayscale, isFalse);

    await tester.tap(find.text('Espresso Tanpa Resep'));
    await tester.pumpAndSettle();
    expect(draft.cart, isEmpty);

    await tester.tap(find.text('Latte Kurang Bahan'));
    await tester.pumpAndSettle();
    expect(draft.cart, isEmpty);

    await tester.tap(find.text('Iced Tea Ready'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tambah •'), findsOneWidget);
  });

  testWidgets(
      'POS handles cup variants, add-on stock-out, and takeaway-only bowl packaging',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const tinyPngDataUri =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
    final now = DateTime(2026, 12, 5);
    final inventory = [
      InventoryItem(
        itemId: 'inv_kopi',
        namaBahan: 'Biji Kopi',
        stokSaatIni: 500,
        satuan: 'gram',
        batasMinimum: 50,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_cup_16',
        namaBahan: 'Cup Iced PET 16oz + Lid',
        stokSaatIni: 10,
        satuan: 'pcs',
        batasMinimum: 5,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_cup_hot',
        namaBahan: 'Cup Hot Paper 12oz + Sleeve',
        stokSaatIni: 0,
        satuan: 'pcs',
        batasMinimum: 5,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_oat',
        namaBahan: 'Oat Milk',
        stokSaatIni: 0,
        satuan: 'ml',
        batasMinimum: 100,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_beras',
        namaBahan: 'Beras Jepang',
        stokSaatIni: 500,
        satuan: 'gram',
        batasMinimum: 100,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_bowl',
        namaBahan: 'Paper Bowl 650ml + Lid',
        stokSaatIni: 0,
        satuan: 'pcs',
        batasMinimum: 5,
        updatedAt: now,
      ),
    ];

    final menus = [
      MenuItemModel(
        menuId: 'm_latte',
        nama: 'Cafe Latte Varian',
        kategori: 'Kopi',
        harga: 25000,
        deskripsi: '',
        gambarUrl: tinyPngDataUri,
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
        customAddons: const [
          MenuAddonOption(
            nama: 'Oat Milk',
            harga: 7000,
            inventoryItemId: 'inv_oat',
            namaBahan: 'Oat Milk',
            jumlahPakai: 60,
          ),
        ],
        resep: const [
          RecipeIngredient(
            inventoryItemId: 'inv_kopi',
            namaBahan: 'Biji Kopi',
            jumlahPakai: 18,
          ),
        ],
      ),
      const MenuItemModel(
        menuId: 'm_bowl',
        nama: 'Katsu Rice Bowl',
        kategori: 'Makanan Berat',
        harga: 35000,
        deskripsi: '',
        gambarUrl: tinyPngDataUri,
        isAvailable: true,
        takeawayPackagingInventoryItemId: 'inv_bowl',
        takeawayPackagingNamaBahan: 'Paper Bowl 650ml + Lid',
        takeawayPackagingQty: 1,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_beras',
            namaBahan: 'Beras Jepang',
            jumlahPakai: 180,
          ),
        ],
      ),
    ];

    final draft = PosWalkInDraft();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PosCashierPage(
            currentUser: AppUser(
              uid: 'k1',
              nama: 'Kasir Demo',
              email: 'kasir@cafemayra.com',
              role: UserRole.barista,
              createdAt: now,
            ),
            menus: menus,
            inventory: inventory,
            waitingOrders: const [],
            paidOrders: const [],
            customers: const [],
            settings: const CafeSettings(),
            orderRepo: _FakePosOrderRepository(),
            displayRepo: _FakeDisplayRepository(),
            draft: draft,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Default POS service type is Takeaway: Katsu Rice Bowl needs Paper Bowl
    // which has 0 stock, so it shows BAHAN HABIS.
    expect(find.text('BAHAN HABIS'), findsOneWidget);

    // Switch service type to Dine-In: Paper Bowl is not needed, so BAHAN HABIS clears.
    await tester.tap(find.text('Dine-In'));
    await tester.pumpAndSettle();
    expect(find.text('BAHAN HABIS'), findsNothing);

    // Open Cafe Latte Varian: Hot 12oz cup and Oat Milk add-on show Habis.
    await tester.tap(find.text('Cafe Latte Varian'));
    await tester.pumpAndSettle();
    expect(find.text('Ukuran'), findsOneWidget);
    expect(find.text('Hot 12oz'), findsOneWidget);
    expect(find.text('Oat Milk'), findsOneWidget);
    expect(find.text('Habis'), findsNWidgets(2));
    expect(find.textContaining('Tambah •'), findsOneWidget);
  });

  testWidgets(
      'InventoryPage separates Stok Bahan Baku and Stok Kemasan tabs and saves packaging items',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 12, 5);
    InventoryItem? saved;
    final inventory = [
      InventoryItem(
        itemId: 'inv_kopi',
        namaBahan: 'Biji Kopi Arabica',
        kategori: InventoryCategory.bahanBaku,
        stokSaatIni: 1500,
        satuan: 'gram',
        batasMinimum: 300,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_cup',
        namaBahan: 'Cup Iced 16oz + Lid',
        kategori: InventoryCategory.kemasan,
        stokSaatIni: 200,
        satuan: 'pcs',
        batasMinimum: 50,
        updatedAt: now,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InventoryPage(
            inventory: inventory,
            onSaveItem: (item) async => saved = item,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Stok Bahan Baku (1)'), findsOneWidget);
    expect(find.text('Stok Kemasan (1)'), findsOneWidget);
    expect(find.text('Biji Kopi Arabica'), findsOneWidget);
    expect(find.text('Cup Iced 16oz + Lid'), findsNothing);
    expect(find.text('Tambah Bahan'), findsOneWidget);

    await tester.tap(find.text('Stok Kemasan (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Cup Iced 16oz + Lid'), findsOneWidget);
    expect(find.text('Biji Kopi Arabica'), findsNothing);
    expect(find.text('Tambah Kemasan'), findsOneWidget);

    await tester.tap(find.text('Tambah Kemasan'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Kemasan'),
      'Paper Bowl 650ml + Lid',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Stok Saat Ini'),
      '150',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!.namaBahan, 'Paper Bowl 650ml + Lid');
    expect(saved!.kategori, InventoryCategory.kemasan);
    expect(saved!.stokSaatIni, 150);
  });

  testWidgets(
      'MenuManagementPage keeps Ketersediaan Cabang visible on Global and saves Dine-In & Takeaway variant packaging',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 12, 6);
    MenuItemModel? savedMenu;
    final inventory = [
      InventoryItem(
        itemId: 'inv_kopi',
        namaBahan: 'Biji Kopi Arabica',
        kategori: InventoryCategory.bahanBaku,
        stokSaatIni: 1000,
        satuan: 'gram',
        batasMinimum: 100,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_cup_dine',
        namaBahan: 'Cup Kaca Dine-In',
        kategori: InventoryCategory.kemasan,
        stokSaatIni: 40,
        satuan: 'pcs',
        batasMinimum: 5,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_cup_take',
        namaBahan: 'Cup PET 16oz Takeaway',
        kategori: InventoryCategory.kemasan,
        stokSaatIni: 120,
        satuan: 'pcs',
        batasMinimum: 20,
        updatedAt: now,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MenuManagementPage(
            menus: const [],
            inventory: inventory,
            // Single branch configured -> switching to Global must NOT hide Ketersediaan Cabang!
            settings: const CafeSettings(
              branches: [
                CafeBranch(branchId: 'cabang_utama', nama: 'Pusat', isOpen: true),
              ],
            ),
            activeBranchId: 'cabang_utama',
            onSaveMenu: (m) async => savedMenu = m,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tambah Menu'));
    await tester.pumpAndSettle();

    expect(find.text('Tambah Menu Baru'), findsOneWidget);
    // New menu defaults automatically to Global, and branch selector stays visible with 1 configured branch.
    final dialogScrollableBranch = find
        .descendant(
          of: find.byType(Dialog),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('KETERSEDIAAN CABANG'),
      200,
      scrollable: dialogScrollableBranch,
    );
    await tester.pumpAndSettle();
    expect(find.text('KETERSEDIAAN CABANG'), findsOneWidget);
    expect(find.text('Semua Cabang (Global)'), findsOneWidget);
    await tester.tap(find.text('Semua Cabang (Global)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Khusus: Pusat').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Khusus: Pusat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Semua Cabang (Global)').last);
    await tester.pumpAndSettle();
    expect(find.text('KETERSEDIAAN CABANG'), findsOneWidget);
    expect(find.text('Semua Cabang (Global)'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Menu'),
      'Es Kopi Kemasan Ganda',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Harga Normal (Rp)'),
      '26000',
    );

    final dialogScrollView = find
        .descendant(
          of: find.byType(Dialog),
          matching: find.byType(SingleChildScrollView),
        )
        .first;
    await tester.drag(dialogScrollView, const Offset(0, -700));
    await tester.pumpAndSettle();

    final terpisahChip = find.descendant(
      of: find.byType(Dialog),
      matching: find.text('Terpisah'),
    );
    await tester.ensureVisible(terpisahChip);
    await tester.pumpAndSettle();

    await tester.tap(terpisahChip);
    await tester.pumpAndSettle();

    expect(
      find.descendant(of: find.byType(Dialog), matching: find.text('Dine-In')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Tanpa Dine-In'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Tanpa Dine-In'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cup Kaca Dine-In (pcs)').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tanpa Takeaway'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cup PET 16oz Takeaway (pcs)').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(savedMenu, isNotNull);
    expect(savedMenu!.branchId, isEmpty);
    expect(savedMenu!.variants, isNotNull);
    expect(savedMenu!.variants!.length, 1);
    expect(savedMenu!.variants!.first.effectiveDineInPackagingId, 'inv_cup_dine');
    expect(
      savedMenu!.variants!.first.effectiveTakeawayPackagingId,
      'inv_cup_take',
    );
  });

  test('buildPosTheme unifies ChoiceChip and SegmentedButton to espresso/white StadiumBorder pills', () {
    final theme = buildPosTheme();
    expect(theme.chipTheme.shape, isA<StadiumBorder>());
    expect(theme.chipTheme.showCheckmark, isFalse);

    final selectedColor =
        theme.chipTheme.color?.resolve({WidgetState.selected});
    final unselectedColor = theme.chipTheme.color?.resolve({});
    expect(selectedColor, PosColors.espresso);
    expect(unselectedColor, PosColors.surface);

    final selectedLabel = (theme.chipTheme.labelStyle as WidgetStateTextStyle)
        .resolve({WidgetState.selected});
    final unselectedLabel =
        (theme.chipTheme.labelStyle as WidgetStateTextStyle).resolve({});
    expect(selectedLabel.color, Colors.white);
    expect(unselectedLabel.color, PosColors.espresso);

    final segSelectedBg = theme.segmentedButtonTheme.style?.backgroundColor
        ?.resolve({WidgetState.selected});
    final segUnselectedBg =
        theme.segmentedButtonTheme.style?.backgroundColor?.resolve({});
    final segShape = theme.segmentedButtonTheme.style?.shape?.resolve({});
    expect(segSelectedBg, PosColors.espresso);
    expect(segUnselectedBg, PosColors.surface);
    expect(segShape, isA<StadiumBorder>());
  });

  testWidgets(
      'InventoryPage suggests existing Nama Brand on prefix typing and removes Harga Beli / Satuan field',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 12, 6);
    InventoryItem? saved;
    final inventory = [
      InventoryItem(
        itemId: 'inv_1',
        namaBahan: 'Cup Iced 16oz',
        namaBrand: 'StarSide',
        kategori: InventoryCategory.kemasan,
        stokSaatIni: 100,
        satuan: 'pcs',
        batasMinimum: 20,
        hargaBeliPerBrand: 37500,
        isiPerBrand: 50,
        hargaPerSatuan: 750,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_2',
        namaBahan: 'Susu Segar UHT',
        namaBrand: 'Greenfields',
        kategori: InventoryCategory.bahanBaku,
        stokSaatIni: 2000,
        satuan: 'ml',
        batasMinimum: 500,
        updatedAt: now,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InventoryPage(
            inventory: inventory,
            onSaveItem: (item) async => saved = item,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Stok Kemasan (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah Kemasan'));
    await tester.pumpAndSettle();

    // Direct Harga Beli / Satuan input is removed in favor of Kalkulator Kemasan Brand.
    expect(find.widgetWithText(TextField, 'Harga Beli / Satuan'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Kemasan'),
      'Gelas Plastik 17 Oz',
    );
    // Focus & type 'S' in Nama Brand -> shows existing brand suggestion 'StarSide'
    await tester.tap(find.widgetWithText(TextField, 'Nama Brand'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Brand'),
      'S',
    );
    await tester.pumpAndSettle();

    expect(find.text('StarSide'), findsNWidgets(2));
    await tester.tap(find.text('StarSide').last);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(SearchableKeywordDropdown<String>, 'Satuan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('pcs').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Stok Saat Ini'),
      '200',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Harga Beli per Brand'),
      '37500',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Isi per Brand'),
      '50',
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Otomatis: Rp 750 / pcs (Rp 37.500 ÷ 50 pcs)'),
      findsOneWidget,
    );

    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!.namaBahan, 'Gelas Plastik 17 Oz');
    expect(saved!.namaBrand, 'StarSide');
    expect(saved!.kategori, InventoryCategory.kemasan);
    expect(saved!.hargaPerSatuan, 750);
  });

  testWidgets(
      'CustomerAppConfigPage adds banner with gallery picker, toggles visibility, and saves customerBanners',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    CafeSettings? savedSettings;
    const tinyPngDataUri =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

    await tester.pumpWidget(
      MaterialApp(
        theme: buildPosTheme(),
        home: Scaffold(
          body: CustomerAppConfigPage(
            settings: const CafeSettings(),
            menus: const [],
            initialMedia: [
              MediaImageItem(
                imageId: 'img_banner_1',
                nama: 'Foto Banner Cafe',
                url: tinyPngDataUri,
                createdAt: DateTime(2026, 12, 6),
              ),
            ],
            onSaveSettings: (s) async => savedSettings = s,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Banner Beranda Customer'), findsOneWidget);
    expect(find.text('Tambah Banner'), findsOneWidget);

    await tester.tap(find.text('Tambah Banner'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Judul Banner (Opsional jika pakai foto)'),
      'Promo Spesial Akhir Pekan',
    );
    await tester.tap(find.text('Ubah Foto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foto Banner Cafe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan Banner'));
    await tester.pumpAndSettle();

    expect(find.text('Promo Spesial Akhir Pekan'), findsOneWidget);
    expect(find.text('Banner: Promo Spesial Akhir Pekan'), findsOneWidget);

    await tester.ensureVisible(find.text('Simpan pengaturan ini'));
    await tester.tap(find.text('Simpan pengaturan ini'));
    await tester.pumpAndSettle();

    expect(savedSettings, isNotNull);
    expect(savedSettings!.customerShowBanner, isTrue);
    expect(savedSettings!.customerBanners.length, 1);
    expect(
      savedSettings!.customerBanners.first.title,
      'Promo Spesial Akhir Pekan',
    );
    expect(savedSettings!.customerBanners.first.imageUrl, tinyPngDataUri);

    // Let the save SnackBar dismiss so the second UnsavedSettingsBar tap isn't obscured.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Turning off customerShowBanner triggers save prompt and saves false.
    await tester.ensureVisible(find.text('Tampilkan Banner di Beranda Customer'));
    await tester.tap(find.text('Tampilkan Banner di Beranda Customer'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Simpan pengaturan ini'));
    await tester.tap(find.text('Simpan pengaturan ini'));
    await tester.pumpAndSettle();

    expect(savedSettings!.customerShowBanner, isFalse);
  });

  testWidgets(
      'Tambah Cabang Baru uses Time picker for Jam Operasional and formats range',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final parsed = OperationalHoursField.parseHours('09.30 - 21.45 WITA');
    expect(parsed.open, const TimeOfDay(hour: 9, minute: 30));
    expect(parsed.close, const TimeOfDay(hour: 21, minute: 45));
    expect(parsed.zone, 'WITA');

    CafeSettings? savedSettings;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildPosTheme(),
        home: Scaffold(
          body: CustomerAppConfigPage(
            settings: const CafeSettings(),
            menus: const [],
            onSaveSettings: (s) async => savedSettings = s,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Tambah Cabang'));
    await tester.tap(find.text('Tambah Cabang'));
    await tester.pumpAndSettle();

    expect(find.text('Tambah Cabang Baru'), findsOneWidget);
    expect(find.byType(OperationalHoursField), findsOneWidget);
    expect(find.text('08.00'), findsOneWidget);
    expect(find.text('22.00'), findsOneWidget);

    // Open TimePickerDialog for opening hours and confirm.
    await tester.tap(find.byTooltip('Pilih jam buka'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih Jam Buka Cabang'), findsOneWidget);
    // Switch to keyboard input mode and enter 09:30.
    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();
    final timeInputs = find.byType(TextFormField);
    await tester.enterText(timeInputs.at(0), '09');
    await tester.enterText(timeInputs.at(1), '30');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pilih'));
    await tester.pumpAndSettle();

    expect(find.text('09.30'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Cabang'),
      'Cafe Mayra - Bandung',
    );
    await tester.tap(find.text('Simpan Cabang'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Simpan pengaturan ini'));
    await tester.tap(find.text('Simpan pengaturan ini'));
    await tester.pumpAndSettle();

    expect(savedSettings, isNotNull);
    expect(savedSettings!.branches.last.nama, 'Cafe Mayra - Bandung');
    expect(
      savedSettings!.branches.last.jamOperasional,
      '09.30 - 22.00 WIB',
    );
  });

  testWidgets(
      'CafeSettingsPage Custom Struk updates preview, saves options, and builds ESC/POS receipt',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    CafeSettings? saved;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildPosTheme(),
        home: Scaffold(
          body: CafeSettingsPage(
            settings: const CafeSettings(),
            onSaveSettings: (updated) async => saved = updated,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final listScrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Custom Struk'),
      200,
      scrollable: listScrollable,
    );
    await tester.pumpAndSettle();

    expect(find.text('PRATINJAU STRUK (100%)'), findsOneWidget);
    expect(find.text('Upload Logo'), findsOneWidget);
    expect(find.text('1x Matcha Cream Latte'), findsOneWidget);
    expect(find.text('1x Croissant Butter'), findsOneWidget);
    expect(find.text('Subtotal'), findsOneWidget);
    expect(find.text('Bayar (Tunai)'), findsOneWidget);

    // Selected toggle pill must render readable white text on espresso pill.
    final sloganText = tester.widget<Text>(find.text('Slogan'));
    expect(sloganText.style?.color, Colors.white);

    // Enable Wi-Fi info and disable item customization details.
    await Scrollable.ensureVisible(
      tester.element(find.text('Detail Varian & Add-On')),
      alignment: 0.35,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Detail Varian & Add-On'));
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(
      tester.element(find.text('Info Wi-Fi')),
      alignment: 0.35,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Info Wi-Fi'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.widgetWithText(TextField, 'Nama Wi-Fi (SSID)'),
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Wi-Fi (SSID)'),
      'CafeMayra_5G',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Password Wi-Fi'),
      'kopi2026',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Promo / Catatan Struk'),
      'Kumpulkan 5 struk dapat 1 gratis!',
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Wi-Fi: CafeMayra_5G'), findsOneWidget);

    await tester.ensureVisible(find.text('Simpan pengaturan ini'));
    await tester.tap(find.text('Simpan pengaturan ini'));
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!.receiptShowWifi, isTrue);
    expect(saved!.receiptShowCustomizations, isFalse);
    expect(saved!.receiptWifiName, 'CafeMayra_5G');
    expect(saved!.receiptWifiPassword, 'kopi2026');
    expect(saved!.receiptPromoText, 'Kumpulkan 5 struk dapat 1 gratis!');

    final sampleOrder = _buildSampleTestOrder(
      idx: 11,
      createdAt: DateTime(2026, 12, 6, 14, 0),
    );
    final escPosText = String.fromCharCodes(
      ThermalPrinterService.buildEscPosCustomerReceipt(sampleOrder, saved!),
    );
    expect(escPosText, contains('Wi-Fi: CafeMayra_5G | Pass: kopi2026'));
    expect(escPosText, contains('Kumpulkan 5 struk dapat 1 gratis!'));
    expect(escPosText, isNot(contains('Normal Sugar')));
  });

  testWidgets(
      'MenuManagementPage filters Kemasan dropdown strictly and saves Dine-In & Takeaway packaging in Pilihan Wajib Customer',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 12, 15);
    final inventory = [
      InventoryItem(
        itemId: 'inv_kopi',
        namaBahan: 'Biji Kopi Arabica',
        kategori: InventoryCategory.bahanBaku,
        stokSaatIni: 500,
        satuan: 'gram',
        batasMinimum: 50,
        hargaPerSatuan: 300,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_cup16',
        namaBahan: 'Cup Iced PET 16oz + Lid',
        kategori: InventoryCategory.kemasan,
        stokSaatIni: 100,
        satuan: 'pcs',
        batasMinimum: 20,
        hargaPerSatuan: 900,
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
    );

    MenuItemModel? savedMenu;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildPosTheme(),
        home: Scaffold(
          body: MenuManagementPage(
            menus: const [americano],
            inventory: inventory,
            settings: const CafeSettings(),
            onSaveMenu: (m) async => savedMenu = m,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Edit Menu & Resep').first);
    await tester.pumpAndSettle();

    expect(find.text('Ukuran & Kemasan'), findsNothing);

    await tester.ensureVisible(find.text('Tambah Grup Pilihan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah Grup Pilihan'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Display'),
      'Ukuran',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Opsi 1'),
      'Regular',
    );

    // Select mode 'Semua' in unified Kemasan card (auto-links Pilihan Wajib Customer).
    final semuaChip = find.descendant(
      of: find.byType(Dialog),
      matching: find.text('Semua'),
    );
    await Scrollable.ensureVisible(
      tester.element(semuaChip),
      alignment: 0.3,
    );
    await tester.pumpAndSettle();
    await tester.tap(semuaChip);
    await tester.pumpAndSettle();

    // Verify Kemasan dropdown strictly contains ONLY Stok Kemasan.
    final pilihKemasan = find.descendant(
      of: find.byType(Dialog),
      matching: find.text('Pilih kemasan'),
    );
    await Scrollable.ensureVisible(
      tester.element(pilihKemasan),
      alignment: 0.3,
    );
    await tester.pumpAndSettle();
    await tester.tap(pilihKemasan);
    await tester.pumpAndSettle();
    expect(find.text('Cup Iced PET 16oz + Lid (pcs)'), findsOneWidget);
    expect(
      find.textContaining('Biji Kopi Arabica (gram) • Bahan'),
      findsNothing,
    );
    await tester.tap(find.text('Cup Iced PET 16oz + Lid (pcs)').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(savedMenu, isNotNull);
    expect(savedMenu!.requiredGroups, isNotNull);
    expect(savedMenu!.requiredGroups!.first.judul, 'Ukuran');
    final opt = savedMenu!.requiredGroups!.first.options.first;
    expect(opt.nama, 'Regular');
    expect(opt.dineInPackagingInventoryItemId, 'inv_cup16');
    expect(opt.takeawayPackagingInventoryItemId, 'inv_cup16');

    final usage = OrderRepository.computeInventoryUsage(
      OrderModel(
        orderId: 'ord_pack',
        orderNumber: 'TRX-1',
        customerId: 'c1',
        customerName: 'Budi',
        kasirId: 'k1',
        tipeOrder: OrderType.posWeb,
        tipeLayanan: ServiceType.dineIn,
        items: const [
          OrderItem(
            menuId: 'm_ame',
            namaMenu: 'Americano',
            hargaSatuan: 22000,
            qty: 2,
            selectedAddons: ['Ukuran: Regular'],
          ),
        ],
        subtotal: 44000,
        diskon: 0,
        pajak: 0,
        biayaLayanan: 0,
        totalHarga: 44000,
        metodeBayar: PaymentMethod.tunai,
        uangDiterima: 44000,
        kembalian: 0,
        statusBayar: PaymentStatus.lunas,
        statusPesanan: OrderStatus.menunggu,
        createdAt: now,
      ),
      [savedMenu!],
    );
    expect(usage['inv_kopi'], 28);
    expect(usage['inv_cup16'], 2);
  });

  testWidgets(
      'MenuManagementPage shows inline validation errors and strips non-digits from Rupiah price',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    MenuItemModel? savedMenu;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MenuManagementPage(
            menus: const [],
            inventory: const [],
            settings: const CafeSettings(),
            onSaveMenu: (m) async => savedMenu = m,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tambah Menu'));
    await tester.pumpAndSettle();

    // Tapping Simpan with empty name shows clear validation message.
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Nama Menu wajib diisi.'), findsOneWidget);
    expect(savedMenu, isNull);

    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Menu'),
      'Es Kopi Valid',
    );
    // Enter letters & dot into Harga Normal (Rp): formatter strips non-digits -> 25000.
    await tester.enterText(
      find.widgetWithText(TextField, 'Harga Normal (Rp)'),
      '25.000abc',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(savedMenu, isNotNull);
    expect(savedMenu!.nama, 'Es Kopi Valid');
    expect(savedMenu!.harga, 25000);
  });

  testWidgets('CafeSettingsPage rejects out-of-range tax percentage before saving',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    var saved = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CafeSettingsPage(
            settings: const CafeSettings(),
            onSaveSettings: (_) async => saved = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Pajak (%)'),
      '150',
    );
    await tester.pumpAndSettle();

    final saveBtn = find.text('Simpan pengaturan ini');
    await tester.ensureVisible(saveBtn);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();

    expect(saved, isFalse);
    expect(
      find.text('Pajak (%) harus di antara 0% sampai 100%.'),
      findsOneWidget,
    );
  });

  testWidgets(
      'MenuManagementPage auto-copies global menu ingredients to Cafe 2 with qty 0 on save',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 12, 15);
    const settings = CafeSettings(
      branches: [
        CafeBranch(branchId: 'cabang_utama', nama: 'Cafe 1'),
        CafeBranch(branchId: 'cabang_2', nama: 'Cafe 2'),
      ],
    );
    final inventory = [
      InventoryItem(
        itemId: 'inv_kopi',
        namaBahan: 'Biji Kopi Espresso',
        namaBrand: 'Otten',
        kategori: InventoryCategory.bahanBaku,
        stokSaatIni: 1000,
        satuan: 'gram',
        batasMinimum: 200,
        hargaPerSatuan: 260,
        branchId: 'cabang_utama',
        updatedAt: now,
      ),
    ];

    MenuItemModel? savedMenu;
    List<InventoryItem> copiedItems = const [];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MenuManagementPage(
            menus: const [],
            inventory: inventory,
            settings: settings,
            activeBranchId: 'cabang_utama',
            onSaveMenu: (m) async => savedMenu = m,
            onCopyMissingBranchInventory: (items) async => copiedItems = items,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tambah Menu'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Menu'),
      'Americano Multi Cabang',
    );
    // Switch Target Cabang to Global ('Semua Cabang (Global)')
    await tester.tap(
      find.widgetWithText(SearchableKeywordDropdown<String>, 'Target Cabang'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Semua Cabang (Global)').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Harga Normal (Rp)'),
      '22000',
    );

    // Add Biji Kopi Espresso (14 gram) to recipe
    final addRecipeBtn = find.byTooltip('Tambah Bahan ke Resep');
    final dialogScrollView = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(SingleChildScrollView),
    );
    await tester.drag(dialogScrollView.first, const Offset(0, -1400));
    await tester.pumpAndSettle();
    await tester.ensureVisible(addRecipeBtn);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Takaran'), '14');
    await tester.tap(addRecipeBtn);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(savedMenu, isNotNull);
    expect(savedMenu!.isGlobal, isTrue);
    expect(copiedItems.length, 1);
    expect(copiedItems.first.branchId, 'cabang_2');
    expect(copiedItems.first.sourceItemId, 'inv_kopi');
    expect(copiedItems.first.namaBahan, 'Biji Kopi Espresso');
    expect(copiedItems.first.stokSaatIni, 0);
    expect(
      find.textContaining('disalin ke cabang lain (stok awal 0)'),
      findsOneWidget,
    );
  });

  testWidgets(
      'ReportsPage switches cleanly between Global, Cabang Utama, and Cabang 2 with per-branch breakdown',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime.now();
    const settings = CafeSettings(
      branches: [
        CafeBranch(branchId: 'cabang_utama', nama: 'Cabang Utama'),
        CafeBranch(branchId: 'cabang_2', nama: 'Cabang 2'),
      ],
    );

    final orders = [
      OrderModel(
        orderId: 'o_c1',
        orderNumber: 'TRX-C1-001',
        customerId: 'c1',
        customerName: 'Pelanggan C1',
        kasirId: 'k1',
        branchId: 'cabang_utama',
        tipeOrder: OrderType.posWeb,
        tipeLayanan: ServiceType.dineIn,
        items: const [
          OrderItem(
            menuId: 'm1',
            namaMenu: 'Americano',
            hargaSatuan: 25000,
            qty: 2,
          ),
        ],
        subtotal: 50000,
        diskon: 0,
        pajak: 0,
        biayaLayanan: 0,
        totalHarga: 50000,
        metodeBayar: PaymentMethod.tunai,
        uangDiterima: 50000,
        kembalian: 0,
        statusBayar: PaymentStatus.lunas,
        statusPesanan: OrderStatus.selesai,
        createdAt: now,
      ),
      OrderModel(
        orderId: 'o_c2',
        orderNumber: 'TRX-C2-001',
        customerId: 'c2',
        customerName: 'Pelanggan C2',
        kasirId: 'k2',
        branchId: 'cabang_2',
        tipeOrder: OrderType.posWeb,
        tipeLayanan: ServiceType.takeaway,
        items: const [
          OrderItem(
            menuId: 'm2',
            namaMenu: 'Matcha Latte',
            hargaSatuan: 30000,
            qty: 1,
          ),
        ],
        subtotal: 30000,
        diskon: 0,
        pajak: 0,
        biayaLayanan: 0,
        totalHarga: 30000,
        metodeBayar: PaymentMethod.qris,
        uangDiterima: 30000,
        kembalian: 0,
        statusBayar: PaymentStatus.lunas,
        statusPesanan: OrderStatus.selesai,
        createdAt: now,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportsPage(
            orders: orders,
            settings: settings,
            activeBranchId: '', // Starts in Global view
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Global view shows combined Rp 80.000 + Ringkasan Per Cabang card
    expect(find.text('Global (Semua Cabang)'), findsOneWidget);
    expect(find.text('RINGKASAN PER CABANG (KLIK UNTUK FILTER)'), findsOneWidget);
    expect(find.text('Rp 80.000'), findsAtLeastNWidgets(1));

    // Switch to Cabang Utama -> Rp 50.000 only, hides global breakdown card
    await tester.tap(find.widgetWithText(ChoiceChip, 'Cabang Utama'));
    await tester.pumpAndSettle();
    expect(find.text('RINGKASAN PER CABANG (KLIK UNTUK FILTER)'), findsNothing);
    expect(find.text('Rp 50.000'), findsAtLeastNWidgets(1));
    expect(find.text('Rp 80.000'), findsNothing);

    // Switch to Cabang 2 -> Rp 30.000 only
    await tester.tap(find.widgetWithText(ChoiceChip, 'Cabang 2'));
    await tester.pumpAndSettle();
    expect(find.text('Rp 30.000'), findsAtLeastNWidgets(1));
    expect(find.text('Rp 50.000'), findsNothing);
  });

  testWidgets(
      'MenuManagementPage lets user toggle add-on templates and save custom add-on as template during product creation',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    MenuItemModel? savedMenu;
    CafeSettings? savedSettings;
    final now = DateTime(2026, 12, 16);
    final inventory = [
      InventoryItem(
        itemId: 'inv_gula',
        namaBahan: 'Sirup Gula Aren',
        stokSaatIni: 3000,
        satuan: 'ml',
        batasMinimum: 500,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_es',
        namaBahan: 'Es Batu Kristal',
        stokSaatIni: 5000,
        satuan: 'gram',
        batasMinimum: 1000,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_telur',
        namaBahan: 'Telur Ayam',
        stokSaatIni: 30,
        satuan: 'pcs',
        batasMinimum: 10,
        updatedAt: now,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MenuManagementPage(
            menus: const [],
            inventory: inventory,
            settings: const CafeSettings(
              addonTemplates: [
                MenuAddonOption(
                  nama: 'Gula',
                  harga: 0,
                  inventoryItemId: 'inv_gula',
                  namaBahan: 'Sirup Gula Aren',
                  jumlahPakai: 15,
                ),
                MenuAddonOption(
                  nama: 'Es Batu',
                  harga: 0,
                  inventoryItemId: 'inv_es',
                  namaBahan: 'Es Batu Kristal',
                  jumlahPakai: 100,
                ),
                MenuAddonOption(
                  nama: 'Telur Mata Sapi',
                  harga: 5000,
                  inventoryItemId: 'inv_telur',
                  namaBahan: 'Telur Ayam',
                  jumlahPakai: 1,
                ),
              ],
            ),
            onSaveMenu: (m) async => savedMenu = m,
            onSaveCustomization: (s) async => savedSettings = s,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tambah Menu'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Menu'),
      'Kopi Susu Spesial',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Harga Normal (Rp)'),
      '45000',
    );

    final dialogScrollView = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(SingleChildScrollView),
    );
    await tester.drag(dialogScrollView.first, const Offset(0, -1600));
    await tester.pumpAndSettle();

    expect(find.text('Tampilkan Level Gula & Es / Suhu'), findsNothing);

    // Toggle Gula (Gratis) and Telur Mata Sapi ON; leave Es Batu OFF
    final gulaChip = find.textContaining('Gula (Gratis)');
    await tester.ensureVisible(gulaChip);
    await tester.tap(gulaChip);
    await tester.pumpAndSettle();

    final telurChip = find.textContaining('Telur Mata Sapi (+Rp 5.000)');
    await tester.ensureVisible(telurChip);
    await tester.tap(telurChip);
    await tester.pumpAndSettle();

    // Add a new custom add-on and save it as a reusable template too
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Add-On'),
      'Vanilla Syrup',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Harga (0 = Gratis)'),
      '4000',
    );
    await tester.ensureVisible(find.byTooltip('Tambah Add-On'));
    await tester.tap(find.byTooltip('Tambah Add-On'));
    await tester.pumpAndSettle();

    expect(find.text('3 aktif'), findsOneWidget);

    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(savedMenu, isNotNull);
    expect(
      savedMenu!.customAddons!.map((a) => a.nama).toList(),
      ['Gula', 'Telur Mata Sapi', 'Vanilla Syrup'],
    );
    expect(savedSettings, isNotNull);
    expect(
      savedSettings!.addonTemplates.any(
        (t) => t.nama == 'Vanilla Syrup' && t.harga == 4000,
      ),
      isTrue,
    );
  });

  testWidgets(
      'AddonManagementPage creates AddonGroupTemplate with live preview and MenuManagementPage toggles it on products',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    CafeSettings? savedAddonSettings;
    final now = DateTime(2026, 12, 16);
    final inventory = [
      InventoryItem(
        itemId: 'inv_gula',
        namaBahan: 'Sirup Gula Aren',
        stokSaatIni: 3000,
        satuan: 'ml',
        batasMinimum: 500,
        updatedAt: now,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddonManagementPage(
            settings: const CafeSettings(),
            inventory: inventory,
            onSaveSettings: (updated) async => savedAddonSettings = updated,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Template Add-On'), findsOneWidget);
    await tester.tap(find.text('Buat Template'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Judul Add-On'),
      'Level Gula',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Pilihan'),
      'Normal',
    );
    await tester.tap(find.byTooltip('Tambah Pilihan'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Pilihan'),
      'Extra Sugar',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Harga (0 = Gratis)'),
      '2000',
    );
    await tester.tap(find.byTooltip('Tambah Pilihan'));
    await tester.pumpAndSettle();

    expect(find.text('PREVIEW TAMPILAN'), findsOneWidget);
    await tester.tap(find.text('Simpan Template'));
    await tester.pumpAndSettle();

    expect(savedAddonSettings, isNotNull);
    expect(savedAddonSettings!.addonGroups.length, 1);
    final createdGroup = savedAddonSettings!.addonGroups.first;
    expect(createdGroup.judul, 'Level Gula');
    expect(createdGroup.allowMultiple, isFalse);
    expect(createdGroup.ruleBadgeLabel, 'Pilih 1');
    expect(
      createdGroup.options.map((o) => o.nama).toList(),
      ['Normal', 'Extra Sugar'],
    );

    // Verify MenuManagementPage can toggle this created AddonGroupTemplate ON
    MenuItemModel? savedMenu;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MenuManagementPage(
            menus: const [],
            inventory: inventory,
            settings: savedAddonSettings!,
            onSaveMenu: (m) async => savedMenu = m,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tambah Menu'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Menu'),
      'Es Kopi Susu',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Harga Normal (Rp)'),
      '22000',
    );

    final dialogScrollView = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(SingleChildScrollView),
    );
    await tester.drag(dialogScrollView.first, const Offset(0, -1600));
    await tester.pumpAndSettle();

    final groupTitle = find.text('Level Gula');
    await tester.ensureVisible(groupTitle);
    await tester.tap(groupTitle);
    await tester.pumpAndSettle();

    expect(find.text('1 aktif'), findsOneWidget);
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(savedMenu, isNotNull);
    expect(savedMenu!.addonGroupIds, [createdGroup.groupId]);
  });

  testWidgets(
      'Tambah Cabang Baru toggle controls whether menu & inventory are cloned from primary branch',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final clonedTargets = <String>[];
    CafeSettings? savedSettings;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerAppConfigPage(
            settings: const CafeSettings(
              branches: [
                CafeBranch(branchId: 'cabang_utama', nama: 'Cafe Mayra Utama'),
              ],
            ),
            menus: const [],
            onSaveSettings: (s) async => savedSettings = s,
            onCloneBranchFromPrimary: (targetId, _) async {
              clonedTargets.add(targetId);
              return (inventoryCount: 5, menuCount: 2);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1) Add branch with toggle ON (default) -> triggers cloning on save
    await tester.ensureVisible(find.text('Tambah Cabang'));
    await tester.tap(find.text('Tambah Cabang'));
    await tester.pumpAndSettle();

    expect(
      find.text('Samakan menu & bahan baku dengan cabang utama?'),
      findsOneWidget,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Cabang'),
      'Cabang Kemang',
    );
    await tester.tap(find.text('Simpan Cabang'));
    await tester.pumpAndSettle();

    // 2) Add another branch with toggle switched OFF -> skips cloning on save
    await tester.ensureVisible(find.text('Tambah Cabang'));
    await tester.tap(find.text('Tambah Cabang'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Nama Cabang'),
      'Cabang Mandiri',
    );
    await tester.tap(
      find.text('Samakan menu & bahan baku dengan cabang utama?'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan Cabang'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Simpan pengaturan ini'));
    await tester.pumpAndSettle();

    expect(savedSettings, isNotNull);
    expect(savedSettings!.branches.length, 3);
    final kemang = savedSettings!.branches
        .firstWhere((b) => b.nama == 'Cabang Kemang');
    final mandiri = savedSettings!.branches
        .firstWhere((b) => b.nama == 'Cabang Mandiri');
    expect(clonedTargets, [kemang.branchId]);
    expect(clonedTargets.contains(mandiri.branchId), isFalse);
  });

  testWidgets(
      'PosShell automatically deducts inventory for paid Customer QRIS orders without re-deducting legacy orders',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 12, 22, 14, 0);
    final cup = InventoryItem(
      itemId: 'inv_cup_16',
      namaBahan: 'Cup Iced PET 16oz',
      kategori: InventoryCategory.kemasan,
      stokSaatIni: 50,
      satuan: 'pcs',
      batasMinimum: 10,
      updatedAt: now,
    );
    const americano = MenuItemModel(
      menuId: 'm_ame',
      nama: 'Americano',
      kategori: 'Kopi',
      harga: 22000,
      deskripsi: 'Espresso + air',
      gambarUrl: '',
      isAvailable: true,
      requiredGroups: [
        AddonGroupTemplate(
          groupId: 'req_size',
          judul: 'Ukuran',
          allowMultiple: false,
          isRequired: true,
          showAtTop: true,
          options: [
            MenuAddonOption(
              nama: 'Regular',
              harga: 0,
              dineInPackagingInventoryItemId: 'inv_cup_16',
              dineInPackagingNamaBahan: 'Cup Iced PET 16oz',
              takeawayPackagingInventoryItemId: 'inv_cup_16',
              takeawayPackagingNamaBahan: 'Cup Iced PET 16oz',
            ),
          ],
        ),
      ],
    );
    final paidCustomerOrder = OrderModel(
      orderId: 'ord_cust_qris',
      orderNumber: 'TRX-2212-2026-001',
      customerId: 'cust_1',
      customerName: 'Siti',
      kasirId: '',
      branchId: 'cabang_utama',
      tipeOrder: OrderType.appAndroid,
      tipeLayanan: ServiceType.dineIn,
      items: const [
        OrderItem(
          menuId: 'm_ame',
          namaMenu: 'Americano',
          hargaSatuan: 22000,
          qty: 2,
          selectedAddons: ['Ukuran: Regular'],
        ),
      ],
      subtotal: 44000,
      diskon: 0,
      pajak: 0,
      biayaLayanan: 0,
      totalHarga: 44000,
      metodeBayar: PaymentMethod.qris,
      uangDiterima: 44000,
      kembalian: 0,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.menunggu,
      inventoryDeducted: false,
      createdAt: now,
    );
    final alreadyDeductedOrder = _buildSampleTestOrder(
      idx: 99,
      createdAt: now,
    );
    final unpaidCashOrder = OrderModel(
      orderId: 'ord_unpaid',
      orderNumber: 'TRX-2212-2026-002',
      customerId: 'cust_2',
      customerName: 'Dodi',
      kasirId: '',
      branchId: 'cabang_utama',
      tipeOrder: OrderType.appAndroid,
      tipeLayanan: ServiceType.takeaway,
      items: const [],
      subtotal: 22000,
      diskon: 0,
      pajak: 0,
      biayaLayanan: 0,
      totalHarga: 22000,
      metodeBayar: PaymentMethod.tunai,
      uangDiterima: 0,
      kembalian: 0,
      statusBayar: PaymentStatus.belumBayar,
      statusPesanan: OrderStatus.menunggu,
      inventoryDeducted: false,
      createdAt: now,
    );

    final orderRepo = _FakeShellOrderRepository(
      orders: [paidCustomerOrder, alreadyDeductedOrder, unpaidCashOrder],
    );
    final settingsRepo = _FakeShellSettingsRepository(const CafeSettings());
    addTearDown(settingsRepo.dispose);

    final baristaUser = AppUser(
      uid: 'barista_1',
      nama: 'Barista Mayra',
      email: 'barista@mayra.id',
      role: UserRole.barista,
      createdAt: now,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildPosTheme(),
        home: PosShell(
          currentUser: baristaUser,
          authService: _FakeStaffAuthService((_, _) async => baristaUser),
          menuRepo: _FakeShellMenuRepository(const [americano]),
          inventoryRepo: _FakeShellInventoryRepository([cup]),
          orderRepo: orderRepo,
          settingsRepo: settingsRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(orderRepo.deductedOrderIds, ['ord_cust_qris']);
  });

  testWidgets(
      'SearchableKeywordDropdown filters prefix matches like "be" -> "Beans"',
      (tester) async {
    String selected = '';
    await tester.pumpWidget(
      MaterialApp(
        theme: buildPosTheme(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: StatefulBuilder(
              builder: (context, setState) => SearchableKeywordDropdown<String>(
                value: selected,
                decoration: const InputDecoration(
                  labelText: 'Bahan Baku (Opsional)',
                ),
                options: const [
                  SearchableKeywordOption(
                    value: '',
                    label: 'Tanpa Potong Stok',
                    isPlaceholder: true,
                  ),
                  SearchableKeywordOption(
                    value: 'inv_beans_1',
                    label: 'Beans Espresso Arabica (gram)',
                  ),
                  SearchableKeywordOption(
                    value: 'inv_beans_2',
                    label: 'Beans House Blend (gram)',
                  ),
                  SearchableKeywordOption(
                    value: 'inv_milk',
                    label: 'Susu Segar UHT Full Cream (ml)',
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => selected = v);
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final field = find.byType(TextField);
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.enterText(field, 'be');
    await tester.pumpAndSettle();

    // Prefix matches for "be" appear while non-matching Susu Segar is filtered out
    expect(find.text('Beans Espresso Arabica (gram)', findRichText: true), findsOneWidget);
    expect(find.text('Beans House Blend (gram)', findRichText: true), findsOneWidget);
    expect(find.text('Susu Segar UHT Full Cream (ml)', findRichText: true), findsNothing);

    await tester.tap(find.text('Beans Espresso Arabica (gram)', findRichText: true));
    await tester.pumpAndSettle();
    expect(selected, 'inv_beans_1');
  });

  testWidgets(
      'MenuManagementPage ResizableDataTable resizes columns on drag and resets on double-tap',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime.now();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MenuManagementPage(
            menus: const [
              MenuItemModel(
                menuId: 'm_resize',
                nama: 'Americano Espresso',
                kategori: 'Kopi Klasik',
                harga: 19000,
                deskripsi: 'Double shot',
                gambarUrl: '',
                isAvailable: true,
                resep: [
                  RecipeIngredient(
                    inventoryItemId: 'inv_beans',
                    namaBahan: 'Beans Espresso',
                    jumlahPakai: 18,
                  ),
                ],
              ),
            ],
            inventory: [
              InventoryItem(
                itemId: 'inv_beans',
                namaBahan: 'Beans Espresso',
                stokSaatIni: 1000,
                satuan: 'gram',
                batasMinimum: 200,
                hargaPerSatuan: 250,
                updatedAt: now,
              ),
            ],
            settings: const CafeSettings(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final resizer = find.byKey(const ValueKey('col_resizer_0'));
    expect(resizer, findsOneWidget);

    final initialCenter = tester.getCenter(resizer);

    // Drag divider 0 to the right by 100px in realistic pointer steps and verify
    // live width indicator & new column position
    final gesture = await tester.startGesture(initialCenter);
    await gesture.moveBy(const Offset(20, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();

    expect(find.textContaining('PRODUK & KATEGORI:'), findsOneWidget);
    expect(find.textContaining('px'), findsOneWidget);

    final widenedCenter = tester.getCenter(resizer);
    expect(widenedCenter.dx, greaterThan(initialCenter.dx + 60));

    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.textContaining('PRODUK & KATEGORI:'), findsNothing);

    // Double-tap divider to reset back to default column widths
    await tester.tap(resizer);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(resizer);
    await tester.pumpAndSettle();

    final resetCenter = tester.getCenter(resizer);
    expect(resetCenter.dx, closeTo(initialCenter.dx, 2.0));
  });

  testWidgets(
      'ReportsPage unifies all guest orders under single "Guest" label while preserving member names',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime.now();
    final guestAccount = AppUser(
      uid: 'u_guest_app',
      nama: 'Tamu Cepat',
      email: '',
      role: UserRole.customer,
      isGuest: true,
      createdAt: now,
    );
    final memberAccount = AppUser(
      uid: 'u_member_1',
      nama: 'Sinta Rahma',
      email: 'sinta@mail.com',
      role: UserRole.customer,
      isGuest: false,
      createdAt: now,
    );

    final orders = [
      _buildSampleTestOrder(
        idx: 1,
        createdAt: now,
        customerId: '',
        customerName: 'Raja (Guest)',
      ),
      _buildSampleTestOrder(
        idx: 2,
        createdAt: now,
        customerId: '',
        customerName: 'Andi (Guest)',
      ),
      _buildSampleTestOrder(
        idx: 3,
        createdAt: now,
        customerId: guestAccount.uid,
        customerName: guestAccount.nama,
      ),
      _buildSampleTestOrder(
        idx: 4,
        createdAt: now,
        customerId: memberAccount.uid,
        customerName: memberAccount.nama,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportsPage(
            orders: orders,
            settings: const CafeSettings(),
            users: [guestAccount, memberAccount],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // All 3 guest orders display strictly as "Guest"
    expect(find.text('Guest'), findsNWidgets(3));
    expect(find.text('Raja (Guest)'), findsNothing);
    expect(find.text('Andi (Guest)'), findsNothing);
    expect(find.text('Tamu Cepat'), findsNothing);

    // Registered member keeps their real name
    expect(find.text('Sinta Rahma'), findsOneWidget);
  });

  testWidgets(
      'PosShell separates Riwayat Transaksi and Laporan & HPP per role and TransactionsPage filters by period',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    // 1. Sidebar separates Riwayat Transaksi & Laporan & HPP for Manager/Admin,
    //    while Barista only sees Riwayat Transaksi.
    final managerItems = posNavItemLabelsForRole(UserRole.manager);
    expect(managerItems, contains('Riwayat Transaksi'));
    expect(managerItems, contains('Laporan & HPP'));

    final baristaItems = posNavItemLabelsForRole(UserRole.barista);
    expect(baristaItems, contains('Riwayat Transaksi'));
    expect(baristaItems, isNot(contains('Laporan & HPP')));

    // 2. TransactionsPage filters by period presets (Semua waktu / Hari Ini / 7 Hari / Bulan Ini)
    final now = DateTime.now();
    final todayOrder = _buildSampleTestOrder(
      idx: 1,
      createdAt: DateTime(now.year, now.month, now.day, 10, 0),
      customerId: 'u_cust_1',
      customerName: 'Dina Hari Ini',
    );
    final fiveDaysAgo = now.subtract(const Duration(days: 5));
    final weekOrder = _buildSampleTestOrder(
      idx: 2,
      createdAt: DateTime(
        fiveDaysAgo.year,
        fiveDaysAgo.month,
        fiveDaysAgo.day,
        14,
        0,
      ),
      customerId: 'u_cust_2',
      customerName: 'Budi 5 Hari Lalu',
    );
    final oldDate = DateTime(now.year, now.month - 2, 10, 11, 0);
    final oldOrder = _buildSampleTestOrder(
      idx: 3,
      createdAt: oldDate,
      customerId: 'u_cust_3',
      customerName: 'Tono Lama',
    );

    final managerUser = AppUser(
      uid: 'u_mgr',
      nama: 'Manager Cafe',
      email: 'manager@cafemayra.com',
      role: UserRole.manager,
      createdAt: now,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TransactionsPage(
            currentUser: managerUser,
            orders: [todayOrder, weekOrder, oldOrder],
            settings: const CafeSettings(),
            orderRepo: _DummyOrderRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Default: Semua waktu shows all 3 orders
    expect(find.textContaining(todayOrder.orderNumber), findsOneWidget);
    expect(find.textContaining(weekOrder.orderNumber), findsOneWidget);
    expect(find.textContaining(oldOrder.orderNumber), findsOneWidget);
    expect(find.byKey(const Key('tx_pick_date_range_btn')), findsOneWidget);

    // Filter: Hari Ini -> only todayOrder
    await tester.tap(find.text('Hari Ini'));
    await tester.pumpAndSettle();
    expect(find.textContaining(todayOrder.orderNumber), findsOneWidget);
    expect(find.textContaining(weekOrder.orderNumber), findsNothing);
    expect(find.textContaining(oldOrder.orderNumber), findsNothing);

    // Filter: 7 Hari -> todayOrder + weekOrder, excludes oldOrder
    await tester.tap(find.text('7 Hari'));
    await tester.pumpAndSettle();
    expect(find.textContaining(todayOrder.orderNumber), findsOneWidget);
    expect(find.textContaining(weekOrder.orderNumber), findsOneWidget);
    expect(find.textContaining(oldOrder.orderNumber), findsNothing);

    // Reset back to Semua waktu -> all 3 visible again
    await tester.tap(find.text('Semua waktu'));
    await tester.pumpAndSettle();
    expect(find.textContaining(oldOrder.orderNumber), findsOneWidget);
  });

  testWidgets(
      'StaffManagementPage lets Admin customize per-role feature permissions and updates PosShell nav groups',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 12, 29, 10, 0);
    final adminUser = AppUser(
      uid: 'u_admin',
      nama: 'Admin Cafe Mayra',
      email: 'admin@cafemayra.com',
      role: UserRole.admin,
      createdAt: now,
    );
    final fakeAuth = _FakeStaffAuthService(
      (email, password) async => adminUser,
      usersStream: Stream.value([adminUser]),
    );
    CafeSettings? savedSettings;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StaffManagementPage(
            currentUser: adminUser,
            authService: fakeAuth,
            settings: const CafeSettings(),
            onSaveSettings: (next) async => savedSettings = next,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Default Barista nav does NOT include 'Menu & Stok'
    expect(
      posNavGroupLabelsForRole(UserRole.barista),
      isNot(contains('Menu & Stok')),
    );

    // Open Pengaturan Hak Akses Fitur dialog and toggle Stok ON for Barista
    await tester.tap(find.byKey(const ValueKey('open_role_permissions_btn')));
    await tester.pumpAndSettle();

    final invSwitch = find.byKey(const ValueKey('role_perm_barista_inventory'));
    await tester.ensureVisible(invSwitch);
    await tester.tap(invSwitch);
    await tester.pumpAndSettle();

    final saveBtn = find.byKey(const ValueKey('save_role_permissions_btn'));
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();

    expect(savedSettings, isNotNull);
    expect(
      savedSettings!.roleCanAccessFeature(
        UserRole.barista,
        PosFeatureKey.inventory,
      ),
      isTrue,
    );
    expect(
      posNavGroupLabelsForRole(UserRole.barista, settings: savedSettings!),
      contains('Menu & Stok'),
    );
  });

  testWidgets(
      'CustomerAccountsPage ranks Top 10 spenders excluding Guest and exports valid PDF report',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 12, 29, 12, 0);
    // Create 12 registered accounts with distinct spend (120k down to 10k) + 1 large Guest order (500k)
    final users = <AppUser>[
      for (int i = 1; i <= 12; i++)
        AppUser(
          uid: 'u_top_$i',
          nama: 'Member $i',
          email: 'member$i@mail.com',
          whatsapp: '0812000000${i.toString().padLeft(2, '0')}',
          role: UserRole.customer,
          createdAt: now,
        ),
    ];
    final orders = <OrderModel>[
      OrderModel(
        orderId: 'o_guest_big',
        orderNumber: 'TRX-2912-2026-999',
        customerId: '',
        customerName: 'Tamu Besar (Guest)',
        kasirId: 'k1',
        tipeOrder: OrderType.posWeb,
        tipeLayanan: ServiceType.dineIn,
        items: const [
          OrderItem(
            menuId: 'm1',
            namaMenu: 'Americano',
            hargaSatuan: 500000,
            qty: 1,
          ),
        ],
        subtotal: 500000,
        diskon: 0,
        pajak: 0,
        biayaLayanan: 0,
        totalHarga: 500000,
        metodeBayar: PaymentMethod.qris,
        uangDiterima: 500000,
        kembalian: 0,
        statusBayar: PaymentStatus.lunas,
        statusPesanan: OrderStatus.selesai,
        createdAt: now,
      ),
      for (int i = 1; i <= 12; i++)
        OrderModel(
          orderId: 'o_top_$i',
          orderNumber: 'TRX-2912-2026-${i.toString().padLeft(3, '0')}',
          customerId: 'u_top_$i',
          customerName: 'Member $i',
          kasirId: 'k1',
          tipeOrder: OrderType.appAndroid,
          tipeLayanan: ServiceType.takeaway,
          items: [
            OrderItem(
              menuId: 'm1',
              namaMenu: 'Es Kopi Susu',
              hargaSatuan: (13 - i) * 10000.0, // Member 1 = 120k .. Member 12 = 10k
              qty: 1,
            ),
          ],
          subtotal: (13 - i) * 10000.0,
          diskon: 0,
          pajak: 0,
          biayaLayanan: 0,
          totalHarga: (13 - i) * 10000.0,
          metodeBayar: PaymentMethod.qris,
          uangDiterima: (13 - i) * 10000.0,
          kembalian: 0,
          statusBayar: PaymentStatus.lunas,
          statusPesanan: OrderStatus.selesai,
          createdAt: now,
        ),
    ];

    List<CustomerReportEntry>? capturedAll;
    List<CustomerReportEntry>? capturedTop;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerAccountsPage(
            orders: orders,
            users: users,
            onExportPdf: (all, top) async {
              capturedAll = all;
              capturedTop = top;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Rank #1 badge appears for Member 1 (top registered spender), NOT Akun Guest
    expect(find.text('#1'), findsOneWidget);
    expect(find.text('Top 10 Belanja'), findsOneWidget);
    expect(find.text('Export PDF'), findsOneWidget);

    // Filter to Top 10 Belanja -> strictly top 10 registered accounts, no Akun Guest, no Member 11/12
    await tester.tap(find.text('Top 10 Belanja'));
    await tester.pumpAndSettle();
    expect(find.text('TOP 10 PERINGKAT PENGELUARAN TERBANYAK'), findsOneWidget);
    expect(find.text('Member 1'), findsOneWidget);
    expect(find.text('Member 10'), findsOneWidget);
    expect(find.text('Member 11'), findsNothing);
    expect(find.text('Member 12'), findsNothing);
    expect(find.text('Akun Guest'), findsNothing);

    // Click Export PDF button and verify callback payload + PDF byte generation
    await tester.tap(find.byKey(const ValueKey('export_customers_pdf_btn')));
    await tester.pumpAndSettle();

    expect(capturedTop, isNotNull);
    expect(capturedTop!.length, 10);
    expect(capturedTop!.first.name, 'Member 1');
    expect(capturedTop!.last.name, 'Member 10');
    expect(capturedTop!.any((e) => e.isGuestBucket), isFalse);

    final pdfBytes = await ReportExporter.buildCustomerReportPdfBytes(
      settings: const CafeSettings(),
      allRows: capturedAll!,
      topSpenders: capturedTop!,
      totalCustomers: 13,
      repeatCustomers: 0,
      repeatPercent: 0,
      avgSpend: 100000,
      totalSpend: 1280000,
      filterLabel: 'Top 10 Belanja',
    );
    expect(pdfBytes.length, greaterThan(500));
    expect(String.fromCharCodes(pdfBytes.take(5)), '%PDF-');
  });

  testWidgets(
      'PosShell shows bottom-left mobile order notification beside sidebar and navigates to Bayar di Kasir',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final orderRepo = _FakeShellOrderRepository(orders: const []);
    final settingsRepo = _FakeShellSettingsRepository(const CafeSettings());
    addTearDown(orderRepo.dispose);
    addTearDown(settingsRepo.dispose);

    final staff = AppUser(
      uid: 'admin_notif',
      nama: 'Admin Mayra',
      email: 'admin@cafemayra.com',
      role: UserRole.admin,
      createdAt: DateTime(2026, 12, 1),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PosShell(
          currentUser: staff,
          authService: _FakeStaffAuthService((_, _) async => staff),
          menuRepo: _FakeShellMenuRepository(const []),
          orderRepo: orderRepo,
          inventoryRepo: _FakeShellInventoryRepository(const []),
          settingsRepo: settingsRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pesanan Baru dari HP'), findsNothing);

    // Emit a new mobile Bayar di Kasir order
    final hpOrder = OrderModel(
      orderId: 'ord_hp_1',
      orderNumber: 'TRX-3012-2026-088',
      customerId: 'cust_hp_1',
      customerName: 'Rina Mobile',
      kasirId: '',
      tipeOrder: OrderType.appAndroid,
      tipeLayanan: ServiceType.takeaway,
      items: const [
        OrderItem(
          menuId: 'm1',
          namaMenu: 'Iced Americano',
          hargaSatuan: 19000,
          qty: 2,
        ),
      ],
      subtotal: 38000,
      diskon: 0,
      pajak: 3800,
      biayaLayanan: 0,
      totalHarga: 41800,
      metodeBayar: PaymentMethod.tunai,
      uangDiterima: 0,
      kembalian: 0,
      statusBayar: PaymentStatus.belumBayar,
      statusPesanan: OrderStatus.menunggu,
      createdAt: DateTime.now(),
    );
    orderRepo.emitOrders([hpOrder]);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Pesanan Baru dari HP'), findsOneWidget);
    expect(find.text('Rina Mobile'), findsOneWidget);
    expect(find.text('Bayar di Kasir'), findsWidgets);
    expect(find.text('Buka Kasir'), findsNothing);
    expect(find.byTooltip('Tutup notifikasi'), findsNothing);
    final timerLineFinder =
        find.byKey(const ValueKey('mobile_order_alert_timer_line'));
    expect(timerLineFinder, findsOneWidget);
    final initialProgress =
        tester.widget<LinearProgressIndicator>(timerLineFinder).value!;
    expect(initialProgress, greaterThan(0.5));
    expect(initialProgress, lessThan(1.0));

    // Verify notification is placed at the bottom-left right beside the 256px sidebar
    final cardRect = tester.getRect(
      find.byKey(const ValueKey('mobile_order_alert_ord_hp_1')),
    );
    expect(cardRect.left, closeTo(256 + 16, 4));
    expect(cardRect.bottom, closeTo(900 - 16, 4));

    // Timer line shrinks further after 2 more seconds
    await tester.pump(const Duration(seconds: 2));
    final midProgress =
        tester.widget<LinearProgressIndicator>(timerLineFinder).value!;
    expect(midProgress, lessThan(initialProgress));

    // Auto-dismisses automatically after 5 seconds total
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Pesanan Baru dari HP'), findsNothing);
  });

  testWidgets(
      'PosCashierPage supports quick Buat Akun customer creation and Bayar di Kasir Cancel with stale badge',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final orderRepo = _FakePosOrderRepository();
    final createdUsers = <AppUser>[];
    final staleOrder = OrderModel(
      orderId: 'ord_wait_spam',
      orderNumber: 'TRX-3012-2026-091',
      customerId: 'cust_prank',
      customerName: 'Akun Iseng',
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
      statusBayar: PaymentStatus.belumBayar,
      statusPesanan: OrderStatus.menunggu,
      createdAt: DateTime.now().subtract(const Duration(minutes: 22)),
    );

    final staff = AppUser(
      uid: 'barista_1',
      nama: 'Barista Mayra',
      email: 'barista@cafemayra.com',
      role: UserRole.barista,
      createdAt: DateTime(2026, 12, 1),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PosCashierPage(
            currentUser: staff,
            menus: const [
              MenuItemModel(
                menuId: 'm1',
                nama: 'Iced Americano',
                kategori: 'Kopi Klasik',
                harga: 19000,
                deskripsi: 'Espresso + Air',
                gambarUrl: '',
                isAvailable: true,
              ),
            ],
            waitingOrders: [staleOrder],
            paidOrders: const [],
            settings: const CafeSettings(),
            orderRepo: orderRepo,
            displayRepo: _FakeDisplayRepository(),
            onCreateCustomer: ({
              required String nama,
              required String whatsapp,
              required String email,
            }) async {
              final user = AppUser(
                uid: 'cust_quick_1',
                nama: nama,
                whatsapp: whatsapp,
                email: email,
                role: UserRole.customer,
                createdAt: DateTime.now(),
              );
              createdUsers.add(user);
              return user;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1) Quick Buat Akun button in Kasir POS toolbar
    expect(
      find.byKey(const ValueKey('pos_quick_create_customer_btn')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('pos_quick_create_customer_btn')),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('quick_create_customer_name')),
      'Budi WalkIn',
    );
    await tester.enterText(
      find.byKey(const ValueKey('quick_create_customer_whatsapp')),
      '081234567890',
    );
    await tester.tap(find.byKey(const ValueKey('quick_create_customer_submit')));
    await tester.pumpAndSettle();

    expect(createdUsers.length, 1);
    expect(createdUsers.first.nama, 'Budi WalkIn');
    expect(find.text('Customer: Budi WalkIn'), findsOneWidget);

    // 2) Switch to Bayar di Kasir tab -> see stale badge & Cancel button
    await tester.tap(find.text('Bayar di Kasir'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Potensi Batal'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('cancel_waiting_ord_wait_spam')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const ValueKey('cancel_waiting_ord_wait_spam')),
    );
    await tester.pumpAndSettle();

    // Switch to Spam / Timeout mode as Barista: sees 15 & 30 Menit, not 24 Jam
    await tester.tap(find.byKey(const ValueKey('cancel_mode_timeout')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('timeout_dur_15m')), findsOneWidget);
    expect(find.byKey(const ValueKey('timeout_dur_30m')), findsOneWidget);
    expect(find.byKey(const ValueKey('timeout_dur_1440m')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('timeout_dur_30m')));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('confirm_cancel_waiting_order_btn')),
    );
    await tester.pumpAndSettle();

    expect(orderRepo.canceledOrderIds, ['ord_wait_spam']);
    expect(orderRepo.lastCancelAuthorizedBy, 'Barista Mayra');
    expect(orderRepo.lastCancelReason, contains('Timeout 30 Menit'));
    expect(orderRepo.lastCancelTimeout, const Duration(minutes: 30));
  });

  testWidgets(
      'BaristaQueuePage Ceklis Semua checks all items in 1 click without auto-completing until Konfirmasi Siap Diambil',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final order = OrderModel(
      orderId: 'ord_quick_check',
      orderNumber: 'TRX-3012-2026-099',
      customerId: 'c1',
      customerName: 'Dina',
      kasirId: 'k1',
      tipeOrder: OrderType.appAndroid,
      tipeLayanan: ServiceType.takeaway,
      items: const [
        OrderItem(
          menuId: 'm1',
          namaMenu: 'Iced Americano',
          hargaSatuan: 19000,
          qty: 2,
          doneQty: 0,
        ),
        OrderItem(
          menuId: 'm2',
          namaMenu: 'Matcha Latte',
          hargaSatuan: 27000,
          qty: 1,
          doneQty: 0,
        ),
      ],
      subtotal: 65000,
      diskon: 0,
      pajak: 6500,
      biayaLayanan: 0,
      totalHarga: 71500,
      metodeBayar: PaymentMethod.qris,
      uangDiterima: 71500,
      kembalian: 0,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.diproses,
      createdAt: DateTime.now(),
    );

    final savedChecklists = <List<OrderItem>>[];
    final completedIds = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BaristaQueuePage(
            paidOrders: [order],
            settings: const CafeSettings(),
            onChecklistSave: (_, items) async => savedChecklists.add(items),
            onStatusChange: (o, next) async {
              if (next == OrderStatus.selesai) completedIds.add(o.orderId);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('0/3 siap'), findsOneWidget);
    expect(find.text('Belum Semua Siap (0%)'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('check_all_items_ord_quick_check')),
      findsOneWidget,
    );

    // Tap quick Ceklis Semua button -> marks all 3 units done, does NOT finish yet
    await tester.tap(
      find.byKey(const ValueKey('check_all_items_ord_quick_check')),
    );
    await tester.pumpAndSettle();

    expect(savedChecklists.length, 1);
    expect(savedChecklists.single.every((i) => i.remainingQty == 0), isTrue);
    expect(find.text('3/3 siap'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(completedIds, isEmpty);
    expect(find.text('Konfirmasi Siap Diambil'), findsOneWidget);

    // Tap Konfirmasi Siap Diambil -> completes order
    await tester.tap(find.text('Konfirmasi Siap Diambil'));
    await tester.pumpAndSettle();

    expect(completedIds, ['ord_quick_check']);
  });

  testWidgets(
      'ManagerAiChatPage is visible for Manager/Admin only, injects live cafe context, streams answers, and handles errors with retry',
      (tester) async {
    tester.view.physicalSize = const Size(1360, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 1) RBAC sidebar visibility: Manager & Admin see Asisten AI, Barista does not
    expect(posNavItemLabelsForRole(UserRole.manager), contains('Asisten AI'));
    expect(posNavItemLabelsForRole(UserRole.admin), contains('Asisten AI'));
    expect(
      posNavItemLabelsForRole(UserRole.barista),
      isNot(contains('Asisten AI')),
    );

    final manager = AppUser(
      uid: 'mgr_ai',
      nama: 'Manager Mayra',
      email: 'manager@cafemayra.com',
      role: UserRole.manager,
      createdAt: DateTime(2026, 12, 1),
    );
    final now = DateTime.now();
    final stock = [
      InventoryItem(
        itemId: 'inv_beans',
        namaBahan: 'Beans Espresso Arabica',
        stokSaatIni: 200,
        satuan: 'gram',
        batasMinimum: 500,
        hargaPerSatuan: 270,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_oat',
        namaBahan: 'Oat Milk Barista',
        stokSaatIni: 0,
        satuan: 'ml',
        batasMinimum: 1000,
        hargaPerSatuan: 38,
        updatedAt: now,
      ),
    ];
    const menus = [
      MenuItemModel(
        menuId: 'm_ame',
        nama: 'Iced Americano',
        kategori: 'Kopi Klasik',
        harga: 19000,
        deskripsi: 'Espresso + Air',
        gambarUrl: '',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_beans',
            namaBahan: 'Beans Espresso Arabica',
            jumlahPakai: 16,
          ),
        ],
      ),
    ];
    final orders = [
      _buildSampleTestOrder(idx: 1, createdAt: now, customerName: 'Raja'),
      _buildSampleTestOrder(idx: 2, createdAt: now, customerName: 'Sari'),
    ];
    final fakeBackend = _FakeManagerAiBackend();
    final fakeHistoryStore = _InMemoryAiHistoryStore();
    final sessionCache = ManagerAiSessionCache();

    Widget buildAiPage() => MaterialApp(
          home: Scaffold(
            body: ManagerAiChatPage(
              currentUser: manager,
              orders: orders,
              menus: menus,
              inventory: stock,
              users: [manager],
              settings: const CafeSettings(),
              backend: fakeBackend,
              historyStore: fakeHistoryStore,
              sessionCache: sessionCache,
              onPickFile: (_) async => PickedAiFile(
                name: 'laporan_mingguan.csv',
                mimeType: 'text/csv',
                bytes: Uint8List.fromList('menu,qty\nAmericano,42'.codeUnits),
              ),
            ),
          ),
        );

    await tester.pumpWidget(buildAiPage());
    await tester.pumpAndSettle();

    // Gemini Sidebar (Foto 3): Mayra AI, Search, Collapse, Percakapan baru, Koleksi, Gambar, Data Live
    expect(find.text('Mayra AI'), findsOneWidget);
    expect(find.byKey(const ValueKey('ai_gemini_composer_pill')), findsOneWidget);
    expect(find.text('Otomatis'), findsOneWidget);
    expect(find.byKey(const ValueKey('ai_quick_prompt_0')), findsOneWidget);
    expect(find.byKey(const ValueKey('ai_history_sidebar')), findsOneWidget);
    expect(find.byKey(const ValueKey('ai_sidebar_search_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('ai_nav_koleksi')), findsOneWidget);
    expect(find.byKey(const ValueKey('ai_nav_gambar')), findsOneWidget);
    expect(find.text('Riwayat Chat (0)'), findsOneWidget);

    // Collapsing sidebar shrinks to slim Gemini rail, expanding brings it back
    await tester.tap(find.byKey(const ValueKey('ai_toggle_history_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai_collapsed_rail')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ai_toggle_history_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai_history_sidebar')), findsOneWidget);

    // Sidebar navigation: Koleksi & Gambar views switch cleanly
    await tester.tap(find.byKey(const ValueKey('ai_nav_koleksi')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai_koleksi_view')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ai_nav_gambar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai_gambar_view')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ai_new_chat_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai_quick_prompt_0')), findsOneWidget);

    // Gemini "+" Tool & Attachment Menu (Foto 2): Upload file + Telusuri Google
    await tester.tap(find.byKey(const ValueKey('ai_composer_plus_menu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai_plus_menu_card')), findsOneWidget);
    expect(find.byKey(const ValueKey('ai_tool_upload_file')), findsOneWidget);
    expect(find.byKey(const ValueKey('ai_tool_google_search')), findsOneWidget);
    expect(find.byKey(const ValueKey('ai_tool_generate_image')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ai_tool_upload_file')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai_attachment_chip_0')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ai_composer_plus_menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai_tool_google_search')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai_active_tool_chip')), findsOneWidget);

    // Inline typing autocomplete suggestions appear while typing
    await tester.enterText(
      find.byKey(const ValueKey('ai_chat_input')),
      'omz',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai_typing_suggestion_0')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('ai_chat_input')), '');
    await tester.pumpAndSettle();

    // 2) Tap quick prompt -> streams reply with attachment & Google Search mode, strips <<SARAN>> tags & shows follow-up chips
    await tester.tap(find.byKey(const ValueKey('ai_quick_prompt_0')));
    await tester.pumpAndSettle();

    expect(fakeBackend.lastModelName, ManagerAiModelOption.defaultModelId);
    expect(fakeBackend.lastToolMode, ManagerAiToolMode.googleSearch);
    expect(fakeBackend.lastAttachmentCount, 1);
    expect(fakeBackend.lastSystemInstruction, contains('Beans Espresso Arabica'));
    expect(fakeBackend.lastSystemInstruction, contains('Oat Milk Barista'));
    expect(fakeBackend.lastSystemInstruction, contains('Iced Americano'));
    expect(find.textContaining('Ringkasan cabang'), findsOneWidget);
    expect(find.textContaining('<<SARAN>>'), findsNothing);
    expect(find.byKey(const ValueKey('ai_followup_chip_0')), findsOneWidget);
    expect(find.text('Riwayat Chat (1)'), findsOneWidget);
    expect(fakeHistoryStore.loadThreads(manager.uid).length, 1);

    // 2b) Navigating away to another POS menu & coming back preserves active chat, draft & tool mode (no reset!)
    await tester.enterText(
      find.byKey(const ValueKey('ai_chat_input')),
      'Draft belum dikirim',
    );
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Menu Lain'))));
    await tester.pumpAndSettle();
    await tester.pumpWidget(buildAiPage());
    await tester.pumpAndSettle();

    expect(find.textContaining('Ringkasan cabang'), findsOneWidget);
    expect(find.byKey(const ValueKey('ai_active_tool_chip')), findsOneWidget);
    expect(find.text('Draft belum dikirim'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('ai_chat_input')), '');
    await tester.pump();

    // 3) Simulate Firebase AI Logic not enabled error -> shows typing suggestions, error + retry works
    fakeBackend.failNext = true;
    await tester.enterText(
      find.byKey(const ValueKey('ai_chat_input')),
      'Cek stok',
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('ai_typing_suggestion_0')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ai_chat_send_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Kendala AI'), findsOneWidget);
    expect(find.byKey(const ValueKey('ai_retry_btn')), findsOneWidget);

    fakeBackend.failNext = false;
    await tester.tap(find.byKey(const ValueKey('ai_retry_btn')));
    await tester.pumpAndSettle();

    expect(fakeBackend.callCount, 3);

    // 4) Percakapan baru resets conversation back to welcome screen while keeping saved history
    await tester.tap(find.byKey(const ValueKey('ai_new_chat_btn')));
    await tester.pumpAndSettle();
    expect(fakeBackend.resetCount, 2);
    expect(find.byKey(const ValueKey('ai_quick_prompt_0')), findsOneWidget);
    expect(find.text('Riwayat Chat (1)'), findsOneWidget);

    // 5) Clicking saved thread in Riwayat Chat restores messages & passes history on next send
    final savedThreadId = fakeHistoryStore.loadThreads(manager.uid).first.threadId;
    await tester.tap(find.byKey(ValueKey('ai_history_item_$savedThreadId')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ringkasan cabang'), findsWidgets);

    await tester.enterText(
      find.byKey(const ValueKey('ai_chat_input')),
      'Lanjut saran promo',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ai_chat_send_btn')));
    await tester.pumpAndSettle();
    expect(fakeBackend.lastHistoryLength, greaterThan(0));

    // 6) Delete thread removes it from Riwayat Chat and returns to welcome screen
    await tester.tap(find.byKey(ValueKey('ai_history_delete_$savedThreadId')));
    await tester.pumpAndSettle();
    expect(find.text('Riwayat Chat (0)'), findsOneWidget);
    expect(fakeHistoryStore.loadThreads(manager.uid), isEmpty);

    // 7) Mobile layout (390x844) renders Gemini pill composer, prompts & slide-in sidebar drawer without overflow
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai_mobile_header')), findsOneWidget);
    expect(find.byKey(const ValueKey('ai_gemini_composer_pill')), findsOneWidget);
    expect(find.byKey(const ValueKey('ai_history_sidebar')), findsNothing);
    expect(find.byKey(const ValueKey('ai_quick_prompt_0')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Tapping quick prompt on mobile renders follow-up suggestions & opens Gemini sidebar drawer cleanly
    await tester.tap(find.byKey(const ValueKey('ai_quick_prompt_0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai_followup_chip_0')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ai_toggle_history_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ai_history_sidebar')), findsOneWidget);
    expect(find.text('Riwayat Chat (1)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'CustomerAccountsPage blocks Barista from editing customer data while allowing Manager',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final now = DateTime.now();
    final barista = AppUser(
      uid: 'barista_1',
      nama: 'Barista Dina',
      email: 'dina@mayra.id',
      role: UserRole.barista,
      createdAt: now,
    );
    final manager = AppUser(
      uid: 'manager_1',
      nama: 'Manager Budi',
      email: 'budi@mayra.id',
      role: UserRole.manager,
      createdAt: now,
    );
    final customer = AppUser(
      uid: 'cust_edit_test',
      nama: 'Pelanggan Sinta',
      email: 'sinta@test.com',
      whatsapp: '081234567890',
      role: UserRole.customer,
      createdAt: now,
    );
    final authService = _FakeStaffAuthService((_, _) async => manager);

    // 1) Barista opens customer detail -> read-only, no edit fields or save button
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerAccountsPage(
            orders: const [],
            users: [customer],
            currentUser: barista,
            authService: authService,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pelanggan Sinta'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('customer_detail_uid_box')),
      findsOneWidget,
    );
    expect(find.text('cust_edit_test'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('customer_edit_restricted_notice')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('customer_edit_name_field')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('customer_save_profile_btn')),
      findsNothing,
    );

    await tester.tap(find.text('Tutup'));
    await tester.pumpAndSettle();

    // 2) Manager opens same customer detail -> edit fields & save button available
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerAccountsPage(
            orders: const [],
            users: [customer],
            currentUser: manager,
            authService: authService,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pelanggan Sinta'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('customer_edit_restricted_notice')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('customer_edit_name_field')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('customer_save_profile_btn')),
      findsOneWidget,
    );
  });
}

class _InMemoryAiHistoryStore implements ManagerAiHistoryStore {
  final Map<String, List<ManagerAiChatThread>> _byUid = {};

  @override
  List<ManagerAiChatThread> loadThreads(String userUid) =>
      List<ManagerAiChatThread>.from(_byUid[userUid] ?? const []);

  @override
  void saveThreads(String userUid, List<ManagerAiChatThread> threads) {
    _byUid[userUid] = List<ManagerAiChatThread>.from(threads);
  }

  @override
  void clearThreads(String userUid) {
    _byUid.remove(userUid);
  }
}

class _FakeManagerAiBackend extends ManagerAiChatBackend {
  int callCount = 0;
  int resetCount = 0;
  int lastHistoryLength = 0;
  int lastAttachmentCount = 0;
  ManagerAiToolMode lastToolMode = ManagerAiToolMode.none;
  bool failNext = false;
  String lastPrompt = '';
  String lastSystemInstruction = '';
  String lastModelName = '';

  @override
  Stream<ManagerAiStreamEvent> sendRichStream({
    required String prompt,
    required String systemInstruction,
    required String modelName,
    List<ManagerAiMessageRecord> history = const [],
    List<ManagerAiAttachment> attachments = const [],
    ManagerAiToolMode toolMode = ManagerAiToolMode.none,
  }) async* {
    lastAttachmentCount = attachments.length;
    lastToolMode = toolMode;
    await for (final delta in sendMessageStream(
      prompt: prompt,
      systemInstruction: systemInstruction,
      modelName: modelName,
      history: history,
    )) {
      yield ManagerAiStreamEvent(
        textDelta: delta,
        sources: toolMode == ManagerAiToolMode.googleSearch
            ? const [
                ManagerAiGroundingSource(
                  title: 'Tren Kopi Indonesia 2026',
                  uri: 'https://example.com/tren-kopi',
                ),
              ]
            : const [],
      );
    }
  }

  @override
  Stream<String> sendMessageStream({
    required String prompt,
    required String systemInstruction,
    required String modelName,
    List<ManagerAiMessageRecord> history = const [],
  }) async* {
    callCount++;
    lastPrompt = prompt;
    lastSystemInstruction = systemInstruction;
    lastModelName = modelName;
    lastHistoryLength = history.length;
    if (failNext) {
      throw const ManagerAiException(
        'Firebase AI Logic belum diaktifkan di Firebase Console.',
      );
    }
    yield '### Ringkasan cabang\n';
    yield '- **Omzet hari ini** terpantau stabil.\n';
    yield '- Segera restock **Oat Milk Barista**.\n';
    yield '<<SARAN>>\n- Buat daftar belanja restock prioritas\n- Cek margin menu terendah\n- Rekomendasi promo bundling minggu ini\n<<END_SARAN>>';
  }

  @override
  void resetSession() {
    resetCount++;
  }
}

OrderModel _buildSampleTestOrder({
  required int idx,
  required DateTime createdAt,
  String? customerId,
  String? customerName,
}) {
  final dayStr =
      '${createdAt.day.toString().padLeft(2, '0')}${createdAt.month.toString().padLeft(2, '0')}-${createdAt.year}';
  return OrderModel(
    orderId: 'o_$idx',
    orderNumber: 'TRX-$dayStr-${idx.toString().padLeft(3, '0')}',
    customerId: customerId ?? 'c_$idx',
    customerName: customerName ?? 'Pelanggan $idx',
    kasirId: 'k1',
    tipeOrder: OrderType.posWeb,
    tipeLayanan: ServiceType.dineIn,
    items: const [
      OrderItem(
        menuId: 'm1',
        namaMenu: 'Iced Americano',
        hargaSatuan: 18000,
        qty: 1,
      ),
    ],
    subtotal: 18000,
    diskon: 0,
    pajak: 1800,
    biayaLayanan: 0,
    totalHarga: 19800,
    metodeBayar: PaymentMethod.qris,
    uangDiterima: 19800,
    kembalian: 0,
    statusBayar: PaymentStatus.lunas,
    statusPesanan: OrderStatus.selesai,
    createdAt: createdAt,
  );
}

class _DummyOrderRepository implements OrderRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePosOrderRepository implements OrderRepository {
  OrderModel? createdOrder;
  final List<String> canceledOrderIds = [];
  String lastCancelAuthorizedBy = '';
  String lastCancelReason = '';
  Duration lastCancelTimeout = Duration.zero;

  @override
  Future<String> generateNextOrderNumber([DateTime? now]) async =>
      'TRX-2911-2026-001';

  @override
  Future<bool> cancelWaitingOrder({
    required OrderModel order,
    required String authorizedBy,
    required String reason,
    Duration timeoutDuration = Duration.zero,
  }) async {
    canceledOrderIds.add(order.orderId);
    lastCancelAuthorizedBy = authorizedBy;
    lastCancelReason = reason;
    lastCancelTimeout = timeoutDuration;
    return true;
  }

  @override
  Future<OrderModel> createOrder(
    OrderModel order, {
    List<MenuItemModel> menuCatalog = const [],
    List<InventoryItem> inventoryCatalog = const [],
    CafeSettings? settings,
    bool deductInventory = true,
  }) async {
    final saved = OrderModel(
      orderId: 'order_1',
      orderNumber: order.orderNumber,
      customerId: order.customerId,
      customerName: order.customerName,
      kasirId: order.kasirId,
      branchId: order.branchId,
      tipeOrder: order.tipeOrder,
      tipeLayanan: order.tipeLayanan,
      items: order.items,
      subtotal: order.subtotal,
      diskon: order.diskon,
      pajak: order.pajak,
      biayaLayanan: order.biayaLayanan,
      pembulatan: order.pembulatan,
      totalHarga: order.totalHarga,
      metodeBayar: order.metodeBayar,
      uangDiterima: order.uangDiterima,
      kembalian: order.kembalian,
      statusBayar: order.statusBayar,
      statusPesanan: order.statusPesanan,
      catatan: order.catatan,
      createdAt: order.createdAt,
    );
    createdOrder = saved;
    return saved;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDisplayRepository implements CustomerDisplayRepository {
  @override
  Stream<CustomerDisplayState> watchDisplayState({String branchId = ''}) =>
      const Stream<CustomerDisplayState>.empty();

  @override
  Future<void> updateDisplayState(
    CustomerDisplayState state, {
    String branchId = '',
  }) async {}

  @override
  Future<void> clearDisplayState({String branchId = ''}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeShellSettingsRepository implements SettingsRepository {
  _FakeShellSettingsRepository(this._current);

  CafeSettings _current;
  final _ctrl = StreamController<CafeSettings>.broadcast();

  void dispose() => _ctrl.close();

  @override
  Stream<CafeSettings> watchSettings() async* {
    yield _current;
    yield* _ctrl.stream;
  }

  @override
  Future<void> saveSettings(CafeSettings settings) async {
    _current = settings;
    if (!_ctrl.isClosed) _ctrl.add(settings);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeShellMenuRepository implements MenuRepository {
  _FakeShellMenuRepository(this._menus);

  final List<MenuItemModel> _menus;

  @override
  Stream<List<MenuItemModel>> watchMenus() => Stream.value(_menus);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeShellInventoryRepository implements InventoryRepository {
  _FakeShellInventoryRepository(this._items);

  final List<InventoryItem> _items;

  @override
  Stream<List<InventoryItem>> watchInventory() => Stream.value(_items);

  @override
  Stream<List<StockMutationLog>> watchStockLogs({int limit = 250}) =>
      Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeShellOrderRepository implements OrderRepository {
  _FakeShellOrderRepository({List<OrderModel> orders = const []})
      : _currentOrders = orders;

  List<OrderModel> _currentOrders;
  final _ctrl = StreamController<List<OrderModel>>.broadcast();
  final List<String> deductedOrderIds = [];

  void emitOrders(List<OrderModel> next) {
    _currentOrders = next;
    if (!_ctrl.isClosed) _ctrl.add(next);
  }

  void dispose() => _ctrl.close();

  @override
  Stream<List<OrderModel>> watchAllOrders({int? limit}) async* {
    yield _currentOrders;
    yield* _ctrl.stream;
  }

  @override
  Future<bool> deductInventoryForOrderIfNeeded(
    OrderModel order, {
    required List<MenuItemModel> menuCatalog,
    List<InventoryItem> inventoryCatalog = const [],
    CafeSettings? settings,
  }) async {
    deductedOrderIds.add(order.orderId);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeStaffAuthService implements AuthService {
  _FakeStaffAuthService(
    this._onSignIn, {
    this.usersStream,
    this.onUpdateStatus,
  });
  final Future<AppUser> Function(String email, String password) _onSignIn;
  final Stream<List<AppUser>>? usersStream;
  final Future<void> Function({
    required String uid,
    required UserRole role,
    required bool isActive,
  })? onUpdateStatus;

  @override
  Stream<List<AppUser>> watchAllUsers({int limit = 250}) =>
      usersStream ?? const Stream<List<AppUser>>.empty();

  @override
  Stream<List<AppUser>> watchStaffUsers() => watchAllUsers();

  @override
  Future<void> updateUserRoleAndStatus({
    required String uid,
    required UserRole role,
    required bool isActive,
    String? nama,
  }) async {
    await onUpdateStatus?.call(uid: uid, role: role, isActive: isActive);
  }

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) =>
      _onSignIn(email, password);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
