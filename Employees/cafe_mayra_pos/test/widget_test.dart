import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:cafe_mayra_pos/screens/barista_queue_page.dart';
import 'package:cafe_mayra_pos/screens/cafe_settings_page.dart';
import 'package:cafe_mayra_pos/screens/customer_accounts_page.dart';
import 'package:cafe_mayra_pos/screens/customer_display_window_page.dart';
import 'package:cafe_mayra_pos/screens/inventory_page.dart';
import 'package:cafe_mayra_pos/screens/menu_management_page.dart';
import 'package:cafe_mayra_pos/screens/pos_cashier_page.dart';
import 'package:cafe_mayra_pos/screens/pos_shell.dart';
import 'package:cafe_mayra_pos/screens/reports_page.dart';
import 'package:cafe_mayra_pos/screens/second_display_config_page.dart';
import 'package:cafe_mayra_pos/screens/staff_auth_screen.dart';
import 'package:cafe_mayra_pos/screens/staff_management_page.dart';
import 'package:cafe_mayra_pos/screens/transactions_page.dart';
import 'package:cafe_mayra_pos/services/thermal_printer_service.dart';
import 'package:cafe_mayra_pos/widgets/debug_reset_dialog.dart';
import 'package:cafe_mayra_pos/widgets/hover_data_row.dart';
import 'package:cafe_mayra_pos/widgets/pos_showcase_carousel.dart';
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
            promos: [
              PromoModel(
                promoId: 'p1',
                nama: 'Promo Mayra Pagi 15%',
                kode: 'MAYRA15',
                tipe: PromoType.persen,
                nilai: 15,
              ),
            ],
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
    expect(find.text('Promo Mayra Pagi 15%'), findsOneWidget);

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
      shiftId: 's1',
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
    expect(find.text('Ceklis Semua (0%)'), findsOneWidget);

    await tester.tap(find.text('Ceklis Semua (0%)'));
    await tester.pumpAndSettle();
    expect(completedIds, isEmpty);

    await tester.tap(find.text('1x Es Kopi Susu Mayra'));
    await tester.pumpAndSettle();

    expect(find.text('50%'), findsOneWidget);
    expect(find.text('1/2 siap'), findsOneWidget);
    expect(find.text('Belum Dibuat (1)'), findsNWidgets(2));
    expect(find.text('Sudah Dibuat (1)'), findsOneWidget);
    expect(find.text('Ceklis Semua (50%)'), findsOneWidget);

    await tester.tap(find.text('Ceklis Semua (50%)'));
    await tester.pumpAndSettle();
    expect(completedIds, isEmpty);

    await tester.tap(find.text('1x Caramel Macchiato'));
    await tester.pumpAndSettle();

    expect(find.text('100%'), findsOneWidget);
    expect(find.text('2/2 siap'), findsOneWidget);
    expect(find.text('Sudah Dibuat (2)'), findsOneWidget);
    expect(find.text('Siap Diambil (100%)'), findsOneWidget);

    await tester.tap(find.text('Siap Diambil (100%)'));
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
      shiftId: 's1',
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
      shiftId: 's1',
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
      shiftId: 's1',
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
    bool seededPromos = false;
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
                  onSeedSamplePromos: () async {
                    seededPromos = true;
                    return 6;
                  },
                  onClearCustomerUsers: () async {
                    clearedUsersButton = true;
                    return 15;
                  },
                  onConfirmReset: ({
                    required clearOrders,
                    required clearShifts,
                    required clearUsers,
                    required resetCustomerDisplay,
                    required resetInventory,
                    required resetMenus,
                    required resetPromos,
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
    expect(find.text('Generate Daftar Promo'), findsOneWidget);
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
    await tester.tap(find.text('Generate Daftar Promo'));
    await tester.pumpAndSettle();
    expect(seededPromos, isTrue);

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
            promos: const [],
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

    final promosToggle = find.text('Tampilkan Slide Promo di Showcase');
    await scrollToClear(promosToggle);
    await tester.tap(promosToggle);
    await tester.pumpAndSettle();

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
    expect(savedSettings!.displayShowPromos, isFalse);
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
            promos: [],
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
            promos: [],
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
            promos: const [],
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
                shiftId: 's1',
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
            shifts: const [],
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
            shifts: const [],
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
      shiftId: 's1',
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
            shifts: const [],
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
      shiftId: 's1',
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
        customerSegment: 'Kantor/Instansi',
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
    expect(find.text('Kantor/Instansi'), findsNWidgets(2)); // filter chip + badge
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

    final baseDay = DateTime(2026, 11, 1);
    final orders = List.generate(
      25,
      (i) => _buildSampleTestOrder(
        idx: i + 1,
        createdAt: baseDay.add(Duration(days: i)),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportsPage(
            orders: orders,
            shifts: const [],
            settings: const CafeSettings(),
            menus: const [],
            inventory: const [],
          ),
        ),
      ),
    );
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
    shiftId: 's1',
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

  @override
  Future<String> generateNextOrderNumber([DateTime? now]) async =>
      'TRX-2911-2026-001';

  @override
  Future<OrderModel> createOrder(
    OrderModel order, {
    List<MenuItemModel> menuCatalog = const [],
  }) async {
    final saved = OrderModel(
      orderId: 'order_1',
      orderNumber: order.orderNumber,
      customerId: order.customerId,
      customerName: order.customerName,
      kasirId: order.kasirId,
      shiftId: order.shiftId,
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
  Stream<CustomerDisplayState> watchDisplayState() =>
      const Stream<CustomerDisplayState>.empty();

  @override
  Future<void> updateDisplayState(CustomerDisplayState state) async {}

  @override
  Future<void> clearDisplayState() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeStaffAuthService implements AuthService {
  _FakeStaffAuthService(this._onSignIn, {this.usersStream});
  final Future<AppUser> Function(String email, String password) _onSignIn;
  final Stream<List<AppUser>>? usersStream;

  @override
  Stream<List<AppUser>> watchAllUsers() =>
      usersStream ?? const Stream<List<AppUser>>.empty();

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) =>
      _onSignIn(email, password);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
