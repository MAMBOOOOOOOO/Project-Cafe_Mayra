import 'package:cafe_mayra/main.dart';
import 'package:cafe_mayra/screens/auth_screen.dart';
import 'package:cafe_mayra/screens/checkout_sheet.dart';
import 'package:cafe_mayra/screens/customer_shell.dart';
import 'package:cafe_mayra/screens/home_tab.dart';
import 'package:cafe_mayra/screens/menu_tab.dart';
import 'package:cafe_mayra/screens/onboarding_page.dart';
import 'package:cafe_mayra/screens/orders_tab.dart';
import 'package:cafe_mayra/screens/payment_success_page.dart';
import 'package:cafe_mayra/screens/profile_tab.dart';
import 'package:cafe_mayra/services/onboarding_preferences.dart';
import 'package:cafe_mayra/state/cart_controller.dart';
import 'package:cafe_mayra/theme/customer_theme.dart';
import 'package:cafe_mayra/widgets/menu_catalog_widgets.dart';
import 'package:cafe_mayra/widgets/promo_carousel.dart';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('CartController merges identical customized items and updates totals', () {
    final cart = CartController();
    expect(cart.isEmpty, isTrue);

    cart.addItem(
      const OrderItem(
        menuId: 'm1',
        namaMenu: 'Es Kopi Susu Mayra',
        hargaSatuan: 22000,
        qty: 1,
        sugarLevel: 'Less Sugar',
        iceLevel: 'Normal',
      ),
    );
    cart.addItem(
      const OrderItem(
        menuId: 'm1',
        namaMenu: 'Es Kopi Susu Mayra',
        hargaSatuan: 22000,
        qty: 2,
        sugarLevel: 'Less Sugar',
        iceLevel: 'Normal',
      ),
    );
    cart.addItem(
      const OrderItem(
        menuId: 'm1',
        namaMenu: 'Es Kopi Susu Mayra',
        hargaSatuan: 22000,
        qty: 1,
        sugarLevel: 'Normal',
        iceLevel: 'Less Ice',
      ),
    );

    expect(cart.items.length, 2);
    expect(cart.totalCount, 4);
    expect(cart.subtotal, 88000);

    cart.decrementAt(1);
    expect(cart.items.length, 1);
    expect(cart.totalCount, 3);
    expect(cart.subtotal, 66000);

    // Different cup size or paid add-on stays separate
    cart.addItem(
      const OrderItem(
        menuId: 'm1',
        namaMenu: 'Es Kopi Susu Mayra',
        hargaSatuan: 32000,
        qty: 1,
        cupSize: 'Large',
        sugarLevel: 'Less Sugar',
        iceLevel: 'Normal',
        selectedAddons: ['Extra Espresso Shot'],
      ),
    );
    expect(cart.items.length, 2);
    expect(cart.subtotal, 98000);
  });

  testWidgets('PromoCarousel renders showcase slides and advances manually',
      (tester) async {
    const slides = [
      ShowcaseSlideItem(
        badge: 'SIGNATURE',
        title: 'Promo Pagi 15%',
        subtitle: 'Diskon spesial pagi hari',
      ),
      ShowcaseSlideItem(
        badge: 'BARU',
        title: 'Hemat 5K',
        subtitle: 'Pilihan favorit barista',
      ),
    ];

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PromoCarousel(
            slides: slides,
            settings: CafeSettings(
              carouselAutoPlay: false,
              carouselTransition: 'fade',
            ),
          ),
        ),
      ),
    );

    expect(find.text('Promo Pagi 15%'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_left_rounded), findsNothing);
    expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
    await tester.fling(find.byType(PromoCarousel), const Offset(-500, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Hemat 5K'), findsOneWidget);
  });

  testWidgets('OrdersTab renders item completion percentage and done/pending breakdown',
      (tester) async {
    final order = OrderModel(
      orderId: 'o1',
      orderNumber: 'CM-261128-4001',
      customerId: 'c1',
      customerName: 'Rani',
      kasirId: 'k1',
      shiftId: 's1',
      tipeOrder: OrderType.appAndroid,
      tipeLayanan: ServiceType.takeaway,
      items: const [
        OrderItem(
          menuId: 'm1',
          namaMenu: 'Es Kopi Susu Mayra',
          hargaSatuan: 22000,
          qty: 1,
          doneQty: 1,
        ),
        OrderItem(
          menuId: 'm2',
          namaMenu: 'Matcha Cream Latte',
          hargaSatuan: 25000,
          qty: 1,
          doneQty: 0,
        ),
      ],
      subtotal: 47000,
      diskon: 0,
      pajak: 4700,
      biayaLayanan: 0,
      totalHarga: 51700,
      metodeBayar: PaymentMethod.qris,
      uangDiterima: 51700,
      kembalian: 0,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.diproses,
      createdAt: DateTime.now(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrdersTab(
            orders: [order],
            settings: const CafeSettings(),
            isLoading: false,
          ),
        ),
      ),
    );

    expect(find.text('Progres Pembuatan (1/2 siap)'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('Sudah dibuat: 1x Es Kopi Susu Mayra'), findsOneWidget);
    expect(find.text('Belum dibuat: 1x Matcha Cream Latte'), findsOneWidget);
  });

  testWidgets('Customer AuthScreen 1-click quick login signs in demo customer',
      (tester) async {
    String? signedEmail;
    String? signedPassword;
    final fakeAuth = _FakeCustomerAuthService((email, password) async {
      signedEmail = email;
      signedPassword = password;
      return AppUser(
        uid: 'uid_cust',
        nama: 'Customer Cafe Mayra',
        email: email,
        role: UserRole.customer,
        createdAt: DateTime(2026, 11, 29),
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: CustomerAuthScreen(authService: fakeAuth),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SegmentedButton<bool>), findsNothing);
    expect(find.byIcon(Icons.check), findsNothing);
    expect(find.textContaining('Guest'), findsNothing);
    expect(find.byIcon(Icons.login_rounded), findsAtLeastNWidgets(1));
    expect(find.byIcon(Icons.person_add_alt_1_rounded), findsOneWidget);

    await tester.tap(find.text('Daftar'));
    await tester.pumpAndSettle();
    expect(find.text('Nickname'), findsOneWidget);
    expect(find.byKey(const ValueKey('register_email')), findsOneWidget);
    expect(find.byKey(const ValueKey('login_identifier')), findsNothing);
    expect(find.text('No. Telpon'), findsNothing);

    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('login_identifier')), findsOneWidget);

    final btnFinder = find.text('Masuk Otomatis Akun Customer');
    await tester.ensureVisible(btnFinder);
    await tester.tap(btnFinder);
    await tester.pumpAndSettle();

    expect(signedEmail, 'customer@cafemayra.com');
    expect(signedPassword, 'mayra123');
  });

  testWidgets(
      'Customer registers with Email + auto verification and verifies/updates email in ProfileTab',
      (tester) async {
    String? regNama;
    String? regEmail;
    bool? regSentVerify;
    int resendVerifyCount = 0;
    bool authVerifiedState = false;
    String? changedEmail;
    String? changedEmailPassword;
    String? deletedAccountPassword;

    final fakeAuth = _FakeCustomerAuthService(
      (email, password) async => AppUser(
        uid: 'uid_cust',
        nama: 'Customer Cafe Mayra',
        email: email,
        role: UserRole.customer,
        createdAt: DateTime(2026, 11, 29),
      ),
      onRegister: ({
        required nama,
        whatsapp = '',
        email = '',
        required password,
        sendVerificationEmail = true,
      }) async {
        regNama = nama;
        regEmail = email;
        regSentVerify = sendVerificationEmail;
        return AppUser(
          uid: 'uid_email',
          nama: nama.trim(),
          email: email,
          role: UserRole.customer,
          emailVerified: false,
          createdAt: DateTime(2026, 12, 3),
        );
      },
      onSendVerification: () async {
        resendVerifyCount++;
      },
      onReloadVerification: () async => authVerifiedState,
      onRequestEmailChange: ({
        required newEmail,
        required currentPassword,
      }) async {
        changedEmail = newEmail;
        changedEmailPassword = currentPassword;
      },
      onDeleteAccount: ({required currentPassword}) async {
        deletedAccountPassword = currentPassword;
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: CustomerAuthScreen(authService: fakeAuth),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Daftar'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('register_email')), findsOneWidget);
    expect(find.text('No. Telpon'), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('register_name')),
      'Siti',
    );
    await tester.enterText(
      find.byKey(const ValueKey('register_email')),
      'siti@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kata Sandi'),
      'secret123',
    );
    await tester.tap(find.text('Daftar Akun Customer'));
    await tester.pumpAndSettle();

    expect(regNama, 'Siti');
    expect(regEmail, 'siti@example.com');
    expect(regSentVerify, isTrue);

    // Must land on EmailVerificationGatePage before entering Beranda
    expect(find.text('Verifikasi Email Anda'), findsOneWidget);
    expect(find.byKey(const ValueKey('verify_gate_check_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('verify_gate_resend_btn')), findsOneWidget);

    // Still unverified -> stays blocked on gate
    final checkBtn = find.byKey(const ValueKey('verify_gate_check_btn'));
    await tester.ensureVisible(checkBtn);
    await tester.tap(checkBtn);
    await tester.pump();
    expect(find.text('Verifikasi Email Anda'), findsOneWidget);

    // Resend verification email from gate
    final resendBtn = find.byKey(const ValueKey('verify_gate_resend_btn'));
    await tester.ensureVisible(resendBtn);
    await tester.tap(resendBtn);
    await tester.pump();
    expect(resendVerifyCount, 1);

    // Once verified -> unlocks gate
    authVerifiedState = true;
    await tester.ensureVisible(checkBtn);
    await tester.tap(checkBtn);
    await tester.pumpAndSettle();
    expect(find.text('Verifikasi Email Anda'), findsNothing);

    // Reset state to also test ProfileTab verification & email change UI
    authVerifiedState = false;
    final unverifiedUser = AppUser(
      uid: 'uid_email',
      nama: 'Siti',
      email: 'siti@example.com',
      role: UserRole.customer,
      emailVerified: false,
      createdAt: DateTime(2026, 12, 3),
    );

    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('profile_test_app'),
        home: Scaffold(
          body: ProfileTab(
            user: unverifiedUser,
            settings: const CafeSettings(),
            authService: fakeAuth,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Belum Verifikasi'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile_send_verify_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('profile_check_verify_btn')), findsOneWidget);

    // Send verification email
    await tester.tap(find.byKey(const ValueKey('profile_send_verify_btn')));
    await tester.pump();
    expect(resendVerifyCount, 2);

    // User clicks link in inbox -> Cek Status flips badge to Terverifikasi
    authVerifiedState = true;
    await tester.tap(find.byKey(const ValueKey('profile_check_verify_btn')));
    await tester.pump();
    expect(find.text('Terverifikasi'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile_send_verify_btn')), findsNothing);

    // Change email triggers Firebase verifyBeforeUpdateEmail dialog
    await tester.tap(find.byKey(const ValueKey('profile_email_tile')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(
      find.widgetWithText(TextField, 'Alamat Email'),
      'siti.baru@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Kata Sandi Saat Ini'),
      'secret123',
    );
    await tester.tap(find.text('Kirim Link Verifikasi'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(changedEmail, 'siti.baru@example.com');
    expect(changedEmailPassword, 'secret123');
    expect(find.text('siti.baru@example.com'), findsAtLeastNWidgets(1));
    expect(find.text('Belum Verifikasi'), findsOneWidget);

    // Delete own Firebase account & email from ProfileTab
    ScaffoldMessenger.of(tester.element(find.byType(ProfileTab)))
      ..clearSnackBars()
      ..removeCurrentSnackBar();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final deleteBtn = find.byKey(const ValueKey('profile_delete_account_btn'));
    await tester.scrollUntilVisible(
      deleteBtn,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(deleteBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Hapus Akun & Email'), findsWidgets);

    await tester.enterText(
      find.byKey(const ValueKey('delete_account_password_field')),
      'secret123',
    );
    await tester.tap(find.byKey(const ValueKey('delete_account_confirm_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(deletedAccountPassword, 'secret123');
  });

  testWidgets(
      'MenuTab and ProfileTab render responsively across phone, tablet, and PC sizes',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final user = AppUser(
      uid: 'uid_cust',
      nama: 'Customer Demo',
      email: 'customer@cafemayra.com',
      role: UserRole.customer,
      createdAt: DateTime(2026, 11, 29),
    );
    final authService = _FakeCustomerAuthService((e, p) async => user);
    final orderRepo = _FakeCustomerOrderRepository();

    for (final size in const [
      Size(420, 800),
      Size(800, 1100),
      Size(1280, 900),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MenuTab(
              user: user,
              cart: CartController(),
              menus: const [
                MenuItemModel(
                  menuId: 'm1',
                  nama: 'Es Kopi Susu Mayra',
                  kategori: 'Kopi',
                  harga: 22000,
                  deskripsi: 'Espresso + gula aren',
                  gambarUrl: '',
                  isAvailable: true,
                ),
                MenuItemModel(
                  menuId: 'm2',
                  nama: 'Matcha Latte',
                  kategori: 'Matcha',
                  harga: 25000,
                  deskripsi: 'Matcha Jepang',
                  gambarUrl: '',
                  isAvailable: false,
                ),
              ],
              orderRepo: orderRepo,
              settings: const CafeSettings(),
              onOrderPlaced: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MenuShowcaseTile), findsNWidgets(2));
      expect(find.text('Es Kopi Susu Mayra'), findsOneWidget);
      expect(find.text('Matcha Latte'), findsOneWidget);
      expect(find.text('Habis'), findsWidgets);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProfileTab(
              user: user,
              settings: const CafeSettings(),
              authService: authService,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Profil Pelanggan'), findsOneWidget);
      expect(find.text('Informasi Kafe'), findsNothing);
    }
  });

  testWidgets(
      'CustomerShell opens straight to Beranda without login, shows Beranda/Menu/Profil tabs, and prompts login only on Checkout',
      (tester) async {
    tester.view.physicalSize = const Size(420, 840);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final authService = _FakeCustomerAuthService(
      (e, p) async => AppUser(
        uid: 'uid_cust',
        nama: 'Customer Demo',
        email: e,
        role: UserRole.customer,
        createdAt: DateTime(2026, 11, 29),
      ),
    );
    final cart = CartController();
    addTearDown(cart.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: CustomerShell(
          user: null,
          authService: authService,
          cart: cart,
          menuRepo: _FakeCustomerMenuRepository(const [
            MenuItemModel(
              menuId: 'm1',
              nama: 'Es Kopi Susu Mayra',
              kategori: 'Kopi',
              harga: 22000,
              deskripsi: 'Espresso + gula aren',
              gambarUrl: '',
              isAvailable: true,
              labelVisual: 'Best Seller',
              resep: [
                RecipeIngredient(
                  inventoryItemId: 'inv_kopi',
                  namaBahan: 'Biji Kopi',
                  jumlahPakai: 18,
                ),
              ],
            ),
            MenuItemModel(
              menuId: 'm2',
              nama: 'Croissant Butter',
              kategori: 'Pastry',
              harga: 28000,
              deskripsi: 'Pastry renyah hangat',
              gambarUrl: '',
              isAvailable: true,
              resep: [
                RecipeIngredient(
                  inventoryItemId: 'inv_croissant',
                  namaBahan: 'Croissant',
                  jumlahPakai: 1,
                ),
              ],
            ),
          ]),
          inventoryRepo: _FakeCustomerInventoryRepository([
            InventoryItem(
              itemId: 'inv_kopi',
              namaBahan: 'Biji Kopi',
              stokSaatIni: 360,
              satuan: 'gram',
              batasMinimum: 50,
              updatedAt: DateTime(2026, 12, 5),
            ),
            InventoryItem(
              itemId: 'inv_croissant',
              namaBahan: 'Croissant',
              stokSaatIni: 12,
              satuan: 'pcs',
              batasMinimum: 3,
              updatedAt: DateTime(2026, 12, 5),
            ),
          ]),
          orderRepo: _FakeCustomerOrderRepository(),
          settingsRepo: _FakeCustomerSettingsRepository(const CafeSettings()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Opens directly to Beranda with 4 requested navigation tabs, solid background, pinned compact outlet bar & horizontal shelves
    expect(find.text('Beranda'), findsOneWidget);
    expect(find.text('Menu'), findsOneWidget);
    expect(find.text('Riwayat'), findsOneWidget);
    expect(find.text('Profil'), findsOneWidget);
    expect(find.text('Melayani'), findsNothing);
    expect(find.text('Promo Pagi 15%'), findsNothing);
    expect(find.text('Takeaway'), findsNothing);
    expect(find.text('Dine-In'), findsNothing);
    expect(find.text('Spesial Hari Ini'), findsOneWidget);
    expect(find.text('Baru!'), findsOneWidget);
    expect(find.text('Daftar atau Masuk'), findsOneWidget);

    // Greeting ("Hai, Guest") scrolls off-screen while cafe location stays pinned at top
    final pinnedHeaderFinder = find.byType(SliverPersistentHeader);
    expect(pinnedHeaderFinder, findsOneWidget);
    expect(
      tester.widget<SliverPersistentHeader>(pinnedHeaderFinder).pinned,
      isTrue,
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -180));
    await tester.pumpAndSettle();
    expect(find.textContaining('Hai, '), findsNothing);
    expect(
      find.descendant(
        of: pinnedHeaderFinder,
        matching: find.text('Cafe Mayra'),
      ),
      findsOneWidget,
    );

    // Tapping pinned branch bar opens company branch list (1 branch initially)
    await tester.tap(
      find.descendant(
        of: pinnedHeaderFinder,
        matching: find.text('Cafe Mayra'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pilih Cabang'), findsOneWidget);
    expect(find.text('1 Cabang'), findsOneWidget);
    expect(find.text('Buka'), findsWidgets);
    expect(find.text('Pilih Layanan Pesanan'), findsNothing);
    Navigator.of(tester.element(find.text('Pilih Cabang'))).pop();
    await tester.pumpAndSettle();

    // Add item from Beranda without logging in
    await tester.ensureVisible(find.text('Es Kopi Susu Mayra'));
    await tester.tap(find.text('Es Kopi Susu Mayra'));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Tambah •'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(cart.totalCount, 1);
    expect(find.text('Checkout'), findsOneWidget);

    // Tapping Checkout when signed out prompts login without wiping the cart (no Guest option)
    await tester.tap(find.text('Checkout'));
    await tester.pumpAndSettle();
    expect(find.text('Masuk untuk Melanjutkan Checkout'), findsOneWidget);
    expect(find.text('Masuk atau Daftar Akun'), findsOneWidget);
    expect(find.textContaining('Guest'), findsNothing);
    await tester.tap(find.text('Nanti Saja'));
    await tester.pumpAndSettle();
    expect(cart.totalCount, 1);

    // Switch to Menu tab (loaded lazily via LazyTabGate)
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    expect(find.text('Menu Kafe'), findsOneWidget);
    expect(find.textContaining('menu tersedia di'), findsNothing);
    expect(find.text('Croissant Butter'), findsOneWidget);
    // Mobile Menu Kafe now includes search parity + sticky branch selector with Buka status
    expect(find.byKey(const ValueKey('mobile_menu_search_field')), findsOneWidget);
    final menuPinnedHeader = find.byType(SliverPersistentHeader);
    expect(menuPinnedHeader, findsOneWidget);
    expect(
      tester.widget<SliverPersistentHeader>(menuPinnedHeader).pinned,
      isTrue,
    );
    expect(
      find.descendant(
        of: menuPinnedHeader,
        matching: find.text('Cafe Mayra'),
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: menuPinnedHeader,
        matching: find.text('Cafe Mayra'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pilih Cabang'), findsOneWidget);
    Navigator.of(tester.element(find.text('Pilih Cabang'))).pop();
    await tester.pumpAndSettle();

    // Switch to Riwayat tab (loaded lazily via LazyTabGate)
    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();
    expect(find.text('Riwayat Pesanan'), findsOneWidget);
    expect(find.text('Riwayat Pesanan Belum Tersedia'), findsOneWidget);

    // Switch to Profil tab (loaded lazily via LazyTabGate)
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('Pengunjung Cafe Mayra'), findsOneWidget);
    expect(find.text('Masuk / Daftar Akun'), findsOneWidget);
  });

  testWidgets(
      'MenuTab lazy-loads catalog items in batches of 12 and loads more on request',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final menus = List.generate(
      15,
      (i) => MenuItemModel(
        menuId: 'm_$i',
        nama: 'Menu Item ${i + 1}',
        kategori: 'Kopi',
        harga: 20000 + i * 1000,
        deskripsi: 'Menu kopi segar',
        gambarUrl: '',
        isAvailable: true,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MenuTab(
            user: null,
            cart: CartController(),
            menus: menus,
            orderRepo: _FakeCustomerOrderRepository(),
            settings: const CafeSettings(),
            onOrderPlaced: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(MenuShowcaseTile), findsNWidgets(12));
    expect(find.text('Muat lebih banyak (12/15)'), findsOneWidget);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -200));
    await tester.pumpAndSettle();

    expect(find.byType(MenuShowcaseTile), findsNWidgets(15));
  });

  testWidgets(
      'MenuTab auto-switches active category while scrolling and jumps to section on chip tap',
      (tester) async {
    tester.view.physicalSize = const Size(420, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final menus = <MenuItemModel>[
      for (var i = 0; i < 8; i++)
        MenuItemModel(
          menuId: 'k_$i',
          nama: 'Kopi ${i + 1}',
          kategori: 'Kopi',
          harga: 20000,
          deskripsi: 'Kopi',
          gambarUrl: '',
          isAvailable: true,
        ),
      for (var i = 0; i < 8; i++)
        MenuItemModel(
          menuId: 'nk_$i',
          nama: 'Non Kopi ${i + 1}',
          kategori: 'Non-Kopi',
          harga: 22000,
          deskripsi: 'Non-Kopi',
          gambarUrl: '',
          isAvailable: true,
        ),
      for (var i = 0; i < 6; i++)
        MenuItemModel(
          menuId: 'p_$i',
          nama: 'Pastry ${i + 1}',
          kategori: 'Pastry',
          harga: 25000,
          deskripsi: 'Pastry',
          gambarUrl: '',
          isAvailable: true,
        ),
    ];

    final categoryEvents = <String>[];
    const settings = CafeSettings(
      catalogCategories: [
        CatalogCategoryConfig(nama: 'Kopi'),
        CatalogCategoryConfig(nama: 'Non-Kopi'),
        CatalogCategoryConfig(nama: 'Pastry', useDrinkOptions: false),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MenuTab(
            user: null,
            cart: CartController(),
            menus: menus,
            orderRepo: _FakeCustomerOrderRepository(),
            settings: settings,
            onOrderPlaced: () {},
            onCategoryChanged: categoryEvents.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify 'Semua' tab is removed and swipe bar cleanly taps 'Pastry'
    final stickyHeader = find.byType(SliverPersistentHeader);
    expect(
      find.descendant(of: stickyHeader, matching: find.text('Semua')),
      findsNothing,
    );
    expect(find.byType(CatalogCategoryChip), findsNothing);

    final chipBarScroll = find.descendant(
      of: stickyHeader,
      matching: find.byType(SingleChildScrollView),
    );
    await tester.drag(chipBarScroll, const Offset(-120, 0));
    await tester.pumpAndSettle();

    final pastryChipFinder = find.descendant(
      of: stickyHeader,
      matching: find.text('Pastry'),
    );
    await tester.tap(pastryChipFinder);
    await tester.pumpAndSettle();

    expect(categoryEvents.last, 'Pastry');
    final pastrySectionTitle = find.text('Pastry').last;
    final pastryRect = tester.getRect(pastrySectionTitle);
    final headerRect = tester.getRect(
      find.descendant(of: stickyHeader, matching: find.byType(ColoredBox)).first,
    );
    expect(pastryRect.top, greaterThanOrEqualTo(headerRect.bottom));
    expect(pastryRect.top, lessThan(headerRect.bottom + 80));

    // Tap first category ('Kopi') to jump back to top
    await tester.drag(chipBarScroll, const Offset(120, 0));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: stickyHeader,
        matching: find.text('Kopi'),
      ),
    );
    await tester.pumpAndSettle();
    expect(categoryEvents.last, 'Kopi');

    // Scroll manually down past 'Kopi' into 'Non-Kopi' and verify scroll-spy updates active underline tab
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1000));
    await tester.pumpAndSettle();
    expect(categoryEvents.last, 'Non-Kopi');

    final activeNonKopiText = tester.widget<Text>(
      find.descendant(
        of: stickyHeader,
        matching: find.text('Non-Kopi'),
      ),
    );
    expect(activeNonKopiText.style?.color, CustomerColors.caramel);
  });

  testWidgets('HomeTab renders custom shelf titles and curated items from CafeSettings',
      (tester) async {
    tester.view.physicalSize = const Size(420, 840);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeTab(
            user: null,
            cart: CartController(),
            menus: const [
              MenuItemModel(
                menuId: 'm1',
                nama: 'Es Kopi Susu Mayra',
                kategori: 'Kopi',
                harga: 22000,
                deskripsi: '',
                gambarUrl: '',
                isAvailable: true,
              ),
              MenuItemModel(
                menuId: 'm2',
                nama: 'Croissant Butter',
                kategori: 'Pastry',
                harga: 25000,
                deskripsi: '',
                gambarUrl: '',
                isAvailable: true,
              ),
            ],
            orderRepo: _FakeCustomerOrderRepository(),
            settings: const CafeSettings(
              customerSpecialTitle: 'Rekomendasi Chef',
              customerSpecialMenuIds: ['m2'],
              customerNewTitle: 'Menu Fresh',
              customerNewMenuIds: ['m1'],
            ),
            onSelectCategory: (_) {},
            onOpenMenuTab: () {},
            onOpenOrders: () {},
            onOpenLogin: () {},
            onOrderPlaced: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rekomendasi Chef'), findsOneWidget);
    expect(find.text('Menu Fresh'), findsOneWidget);
    expect(find.text('Croissant Butter'), findsOneWidget);
    expect(find.text('Es Kopi Susu Mayra'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is ListView && w.scrollDirection == Axis.horizontal,
      ),
      findsNothing,
    );
    expect(find.byType(SliverGrid), findsNWidgets(2));
  });

  testWidgets(
      'HomeTab renders 3 dynamic customerHomeShelves and respects empty shelves when all deleted',
      (tester) async {
    tester.view.physicalSize = const Size(420, 840);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const menus = [
      MenuItemModel(
        menuId: 'm1',
        nama: 'Es Kopi Susu Mayra',
        kategori: 'Kopi',
        harga: 22000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
      ),
      MenuItemModel(
        menuId: 'm2',
        nama: 'Croissant Butter',
        kategori: 'Pastry',
        harga: 25000,
        deskripsi: '',
        gambarUrl: '',
        isAvailable: true,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeTab(
            user: null,
            cart: CartController(),
            menus: menus,
            orderRepo: _FakeCustomerOrderRepository(),
            settings: const CafeSettings(
              customerHomeShelvesCustomized: true,
              customerHomeShelves: [
                CustomerHomeShelf(
                  shelfId: 's1',
                  title: 'Favorit Pagi',
                  menuIds: ['m1'],
                ),
                CustomerHomeShelf(
                  shelfId: 's2',
                  title: 'Teman Ngopi',
                  menuIds: ['m2'],
                ),
                CustomerHomeShelf(
                  shelfId: 's3',
                  title: 'Paket Hemat',
                  menuIds: ['m1', 'm2'],
                ),
              ],
            ),
            onSelectCategory: (_) {},
            onOpenMenuTab: () {},
            onOpenOrders: () {},
            onOpenLogin: () {},
            onOrderPlaced: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Favorit Pagi'), findsOneWidget);
    expect(find.text('Teman Ngopi'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Paket Hemat'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Paket Hemat'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeTab(
            user: null,
            cart: CartController(),
            menus: menus,
            orderRepo: _FakeCustomerOrderRepository(),
            settings: const CafeSettings(
              customerHomeShelvesCustomized: true,
              customerHomeShelves: [],
            ),
            onSelectCategory: (_) {},
            onOpenMenuTab: () {},
            onOpenOrders: () {},
            onOpenLogin: () {},
            onOrderPlaced: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Spesial Hari Ini'), findsNothing);
    expect(find.text('Baru!'), findsNothing);
    expect(find.text('Favorit Pagi'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeTab(
            user: null,
            cart: CartController(),
            menus: menus,
            orderRepo: _FakeCustomerOrderRepository(),
            settings: const CafeSettings(
              customerHomeShelvesCustomized: true,
              customerHomeShelves: [
                CustomerHomeShelf(
                  shelfId: 's_off',
                  title: 'Rak Dimatikan',
                  menuIds: ['m1'],
                  isActive: false,
                ),
                CustomerHomeShelf(
                  shelfId: 's_on',
                  title: 'Rak Nyala',
                  menuIds: ['m2'],
                  isActive: true,
                ),
              ],
            ),
            onSelectCategory: (_) {},
            onOpenMenuTab: () {},
            onOpenOrders: () {},
            onOpenLogin: () {},
            onOrderPlaced: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rak Dimatikan'), findsNothing);
    expect(find.text('Rak Nyala'), findsOneWidget);
    expect(find.text('Croissant Butter'), findsOneWidget);
  });

  testWidgets(
      'showCustomizeMenuSheet shows explicit free & paid add-ons without separate sugar/ice selectors',
      (tester) async {
    tester.view.physicalSize = const Size(420, 840);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final cart = CartController();
    const coffee = MenuItemModel(
      menuId: 'm_c',
      nama: 'Kopi Tubruk Signature',
      kategori: 'Kopi Klasik',
      harga: 20000,
      deskripsi: 'Kopi pilihan',
      gambarUrl: '',
      isAvailable: true,
      customAddons: [
        MenuAddonOption(nama: 'Gula', harga: 0),
        MenuAddonOption(nama: 'Hazelnut Syrup', harga: 6000),
      ],
    );
    const settings = CafeSettings();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () => showCustomizeMenuSheet(
                context: ctx,
                menu: coffee,
                settings: settings,
                cart: cart,
              ),
              child: const Text('Buka Opsi'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Buka Opsi'));
    await tester.pumpAndSettle();

    // Verify full-screen detail page with top-left back button and full-width hero image
    final heroFinder = find.byKey(const ValueKey('customize_hero_image'));
    expect(heroFinder, findsOneWidget);
    final backBtnFinder = find.byTooltip('Kembali');
    expect(backBtnFinder, findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);

    final pageRect = tester.getRect(find.byType(Scaffold).last);
    final heroRect = tester.getRect(heroFinder);
    final backRect = tester.getRect(backBtnFinder);
    final titleRect = tester.getRect(find.text('Kopi Tubruk Signature'));
    expect(heroRect.width, pageRect.width);
    expect(heroRect.left, pageRect.left);
    expect(heroRect.top, pageRect.top);
    expect(heroRect.bottom, lessThanOrEqualTo(titleRect.top));
    expect(backRect.left, lessThan(pageRect.width * 0.25));

    // Verify back button returns cleanly
    await tester.tap(backBtnFinder);
    await tester.pumpAndSettle();
    expect(find.text('Buka Opsi'), findsOneWidget);

    // Re-open full-screen customize page and verify custom add-ons (no separate Level Gula / Es)
    await tester.tap(find.text('Buka Opsi'));
    await tester.pumpAndSettle();

    expect(find.text('Level Gula'), findsNothing);
    expect(find.text('Level Es / Suhu'), findsNothing);
    expect(find.text('Gula'), findsOneWidget);
    expect(find.text('Gratis'), findsOneWidget);
    expect(find.text('Hazelnut Syrup'), findsOneWidget);
    expect(find.text('+Rp 6.000'), findsOneWidget);

    await tester.ensureVisible(find.text('Gula'));
    await tester.tap(find.text('Gula'));
    await tester.ensureVisible(find.text('Hazelnut Syrup'));
    await tester.tap(find.text('Hazelnut Syrup'));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Tambah •'));
    await tester.pumpAndSettle();

    expect(cart.items.length, 1);
    expect(cart.items.first.sugarLevel, '-');
    expect(cart.items.first.iceLevel, '-');
    expect(cart.items.first.selectedAddons, ['Gula', 'Hazelnut Syrup']);
    expect(cart.items.first.hargaSatuan, 26000);
  });

  testWidgets('HomeTab dynamically adds bottom reserve when cart transitions from empty to non-empty',
      (tester) async {
    final cart = CartController();
    final customer = AppUser(
      uid: 'u_home',
      nama: 'Raja',
      email: 'raja@test.com',
      role: UserRole.customer,
      createdAt: DateTime(2026, 12, 3),
    );
    const menus = [
      MenuItemModel(
        menuId: 'm1',
        nama: 'Espresso Tonic',
        kategori: 'Kopi',
        harga: 24000,
        deskripsi: 'Espresso segar dengan tonic',
        gambarUrl: '',
        isAvailable: true,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Scaffold(
          body: HomeTab(
            user: customer,
            cart: cart,
            menus: menus,
            orderRepo: _FakeCustomerOrderRepository(),
            settings: const CafeSettings(),
            onSelectCategory: (_) {},
            onOpenMenuTab: () {},
            onOpenOrders: () {},
            onOpenLogin: () {},
            onOrderPlaced: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate((w) => w is SizedBox && w.height == 104.0),
      findsNothing,
    );

    cart.addItem(
      const OrderItem(
        menuId: 'm1',
        namaMenu: 'Espresso Tonic',
        hargaSatuan: 24000,
        qty: 1,
      ),
    );
    await tester.pump();

    expect(
      find.byWidgetPredicate((w) => w is SizedBox && w.height == 104.0),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('MenuTab matches categories case-insensitively and ignores extra whitespace',
      (tester) async {
    final cart = CartController();
    const menus = [
      MenuItemModel(
        menuId: 'm_kopi',
        nama: 'Tubruk Caramel',
        kategori: ' kopi ',
        harga: 19000,
        deskripsi: 'Tubruk karamel hangat',
        gambarUrl: '',
        isAvailable: true,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Scaffold(
          body: MenuTab(
            user: null,
            cart: cart,
            menus: menus,
            orderRepo: _FakeCustomerOrderRepository(),
            settings: const CafeSettings(
              catalogCategories: [
                CatalogCategoryConfig(nama: 'Kopi'),
              ],
            ),
            onOrderPlaced: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Kopi'), findsAtLeastNWidgets(1));
    expect(find.text('kopi'), findsNothing);
    expect(find.text('Tubruk Caramel'), findsOneWidget);
  });

  testWidgets('OrdersTab digital receipt handles long item names without horizontal overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final order = OrderModel(
      orderId: 'ord_long',
      orderNumber: 'TRX-0312-2026-019',
      customerId: 'c1',
      customerName: 'Pelanggan Setia Mayra',
      kasirId: '',
      shiftId: '',
      tipeOrder: OrderType.appAndroid,
      tipeLayanan: ServiceType.takeaway,
      items: const [
        OrderItem(
          menuId: 'm_long',
          namaMenu:
              'Es Kopi Susu Gula Aren Caramel Macchiato Special Reserve Extra Large Signature',
          hargaSatuan: 38000,
          qty: 2,
          cupSize: 'Large',
          sugarLevel: 'Less Sugar',
          iceLevel: 'Less Ice',
        ),
      ],
      subtotal: 76000,
      diskon: 0,
      pajak: 0,
      biayaLayanan: 0,
      totalHarga: 76000,
      metodeBayar: PaymentMethod.qris,
      uangDiterima: 76000,
      kembalian: 0,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.diproses,
      createdAt: DateTime(2026, 12, 3, 11, 0),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Scaffold(
          body: OrdersTab(
            orders: [order],
            settings: const CafeSettings(),
            isLoading: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final lihatStruk = find.text('Lihat Struk →');
    await tester.ensureVisible(lihatStruk);
    await tester.tap(lihatStruk);
    await tester.pumpAndSettle();

    expect(find.text('Struk Digital'), findsOneWidget);
    expect(find.text('Metode Bayar'), findsOneWidget);
    expect(find.text('Uang Tunai'), findsNothing);
    expect(find.text('Dibayar'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'OrdersTab aligns 3 progress steps symmetrically and shows Uang Tunai & Kembalian on cash digital receipt',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final cashOrder = OrderModel(
      orderId: 'ord_cash',
      orderNumber: 'TRX-0312-2026-041',
      customerId: 'c1',
      customerName: 'Raja',
      kasirId: 'k1',
      shiftId: 's1',
      tipeOrder: OrderType.appAndroid,
      tipeLayanan: ServiceType.takeaway,
      items: const [
        OrderItem(
          menuId: 'm1',
          namaMenu: 'Americano',
          hargaSatuan: 20000,
          qty: 2,
        ),
      ],
      subtotal: 40000,
      diskon: 5000,
      pajak: 0,
      biayaLayanan: 0,
      totalHarga: 35000,
      metodeBayar: PaymentMethod.tunai,
      uangDiterima: 50000,
      kembalian: 15000,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.menunggu,
      createdAt: DateTime(2026, 12, 3, 12, 0),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Scaffold(
          body: OrdersTab(
            orders: [cashOrder],
            settings: const CafeSettings(),
            isLoading: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final leftCenter = tester.getCenter(find.text('Menunggu')).dx;
    final midCenter = tester.getCenter(find.text('Diproses')).dx;
    final rightCenter = tester.getCenter(find.text('Siap Diambil')).dx;
    expect(((leftCenter + rightCenter) / 2 - midCenter).abs(), lessThan(2.0));
    expect((midCenter - leftCenter) - (rightCenter - midCenter),
        inInclusiveRange(-2.0, 2.0));

    final lihatStruk = find.text('Lihat Struk →');
    await tester.ensureVisible(lihatStruk);
    await tester.tap(lihatStruk);
    await tester.pumpAndSettle();

    expect(find.text('Metode Bayar'), findsOneWidget);
    expect(find.text('Tunai (Cash)'), findsOneWidget);
    expect(find.text('Uang Tunai'), findsOneWidget);
    expect(find.text('Rp 50.000'), findsOneWidget);
    expect(find.text('Kembalian'), findsOneWidget);
    expect(find.text('Rp 15.000'), findsOneWidget);
  });

  testWidgets(
      'CheckoutSheet QRIS dialog renders dynamic QrImageView with non-zero bounds and supports custom qrisImageBase64',
      (tester) async {
    tester.view.physicalSize = const Size(420, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final user = AppUser(
      uid: 'u_qris',
      nama: 'Raja',
      email: 'raja@test.com',
      role: UserRole.customer,
      createdAt: DateTime(2026, 12, 3),
    );
    final cart = CartController()
      ..addItem(
        const OrderItem(
          menuId: 'm1',
          namaMenu: 'Caramel Latte',
          hargaSatuan: 25000,
          qty: 1,
        ),
      );
    final orderRepo = _FakeCustomerOrderRepository();

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Scaffold(
          body: CheckoutSheet(
            user: user,
            cart: cart,
            orderRepo: orderRepo,
            settings: const CafeSettings(),
            menuCatalog: const [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Bayar via QRIS'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Pembayaran QRIS Dinamis'), findsOneWidget);
    final qrFinder = find.byType(QrImageView);
    expect(qrFinder, findsOneWidget);
    expect(tester.getSize(qrFinder), const Size(190, 190));
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();

    const tinyPngBase64 =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Scaffold(
          body: CheckoutSheet(
            user: user,
            cart: cart,
            orderRepo: orderRepo,
            settings: const CafeSettings(qrisImageBase64: tinyPngBase64),
            menuCatalog: const [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Bayar via QRIS'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Pembayaran QRIS Dinamis'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MenuTab renders multi-category product across all selected categories',
      (tester) async {
    final cart = CartController();
    const menus = [
      MenuItemModel(
        menuId: 'm_multi_cust',
        nama: 'Matcha Cloud Signature',
        kategori: 'Signature Mayra',
        kategoriList: ['Signature Mayra', 'Non-Kopi & Matcha'],
        harga: 29000,
        deskripsi: 'Matcha creamy dingin',
        gambarUrl: '',
        isAvailable: true,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Scaffold(
          body: MenuTab(
            user: null,
            cart: cart,
            menus: menus,
            orderRepo: _FakeCustomerOrderRepository(),
            settings: const CafeSettings(),
            onOrderPlaced: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Signature Mayra'), findsAtLeastNWidgets(1));
    expect(find.text('Non-Kopi & Matcha'), findsAtLeastNWidgets(1));
    expect(find.text('Matcha Cloud Signature'), findsNWidgets(2));
  });

  testWidgets(
      'showCustomizeMenuSheet renders description under title with right-aligned price',
      (tester) async {
    final cart = CartController();
    const menu = MenuItemModel(
      menuId: 'm_blue',
      nama: 'Bluebericano',
      kategori: 'Signature Mayra',
      harga: 19000,
      deskripsi: 'Americano dengan blueberry chunks',
      gambarUrl: '',
      isAvailable: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showCustomizeMenuSheet(
                context: context,
                menu: menu,
                settings: const CafeSettings(),
                cart: cart,
              ),
              child: const Text('Buka Bluebericano'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Buka Bluebericano'));
    await tester.pumpAndSettle();

    final titleFinder = find.text('Bluebericano');
    final descFinder = find.text('Americano dengan blueberry chunks');
    final priceFinder = find.byWidgetPredicate(
      (w) => w is Text && w.data == 'Rp 19.000' && w.style?.fontSize == 18,
    );

    expect(titleFinder, findsOneWidget);
    expect(descFinder, findsOneWidget);
    expect(priceFinder, findsOneWidget);

    final titleRect = tester.getRect(titleFinder);
    final descRect = tester.getRect(descFinder);
    final priceRect = tester.getRect(priceFinder);
    expect(descRect.top, greaterThan(titleRect.bottom));
    expect((descRect.left - titleRect.left).abs(), lessThan(2.0));
    expect(priceRect.left, greaterThan(titleRect.right));
  });

  testWidgets('MenuTab filters branch menus and CheckoutSheet shows active branch',
      (tester) async {
    final cart = CartController();
    final orderRepo = _FakeCustomerOrderRepository();
    const settings = CafeSettings(
      branches: [
        CafeBranch(branchId: 'cabang_utama', nama: 'Cabang Pusat'),
        CafeBranch(branchId: 'cabang_jkt', nama: 'Cabang Jakarta'),
      ],
    );
    const menus = [
      MenuItemModel(
        menuId: 'm_global',
        nama: 'Americano Global',
        kategori: 'Kopi',
        harga: 18000,
        deskripsi: 'Tersedia semua cabang',
        gambarUrl: '',
        isAvailable: true,
      ),
      MenuItemModel(
        menuId: 'm_jkt',
        nama: 'Kopi Jakarta',
        kategori: 'Kopi',
        harga: 24000,
        deskripsi: 'Khusus cabang Jakarta',
        gambarUrl: '',
        isAvailable: true,
        branchId: 'cabang_jkt',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Scaffold(
          body: MenuTab(
            user: null,
            cart: cart,
            menus: menus,
            orderRepo: orderRepo,
            settings: settings,
            selectedBranchId: 'cabang_utama',
            onOrderPlaced: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Americano Global'), findsOneWidget);
    expect(find.text('Kopi Jakarta'), findsNothing);
  });

  testWidgets(
      'MenuTab blocks ordering, shows labels, greys card, and converts photo to grayscale when recipe missing or stock insufficient',
      (tester) async {
    tester.view.physicalSize = const Size(420, 840);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const tinyPngDataUri =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
    final cart = CartController();
    addTearDown(cart.dispose);

    final inventory = [
      InventoryItem(
        itemId: 'inv_kopi',
        namaBahan: 'Biji Kopi',
        stokSaatIni: 5, // < 18g required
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

    const menus = [
      MenuItemModel(
        menuId: 'm_no_recipe',
        nama: 'Kopi Tanpa Resep',
        kategori: 'Kopi',
        harga: 20000,
        deskripsi: '',
        gambarUrl: tinyPngDataUri,
        isAvailable: true,
      ),
      MenuItemModel(
        menuId: 'm_low_stock',
        nama: 'Kopi Bahan Habis',
        kategori: 'Kopi',
        harga: 22000,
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
        nama: 'Teh Segar',
        kategori: 'Teh',
        harga: 16000,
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
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Scaffold(
          body: MenuTab(
            user: null,
            cart: cart,
            menus: menus,
            inventory: inventory,
            orderRepo: _FakeCustomerOrderRepository(),
            settings: const CafeSettings(),
            onOrderPlaced: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Customer app shows only "Habis" (both for missing recipe and low stock).
    expect(find.text('Habis'), findsNWidgets(2));
    expect(find.text('Belum Ada Resep'), findsNothing);
    expect(find.text('Bahan Habis'), findsNothing);

    final imageViews =
        tester.widgetList<CafeImageView>(find.byType(CafeImageView)).toList();
    expect(imageViews.length, 3);
    expect(imageViews[0].grayscale, isTrue);
    expect(imageViews[1].grayscale, isTrue);
    expect(imageViews[2].grayscale, isFalse);

    // Tapping a Habis item still opens detail sheet, but replaces Tambah with disabled "Habis" button.
    await tester.tap(find.text('Kopi Tanpa Resep'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tambah •'), findsNothing);
    final habisButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Habis'),
    );
    expect(habisButton.onPressed, isNull);
    expect(
      tester.widget<CafeImageView>(find.byType(CafeImageView)).grayscale,
      isTrue,
    );
    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();
    expect(cart.isEmpty, isTrue);

    await tester.tap(find.text('Kopi Bahan Habis'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tambah •'), findsNothing);
    expect(
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Habis')).onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();

    // Tapping ready item opens customize sheet with active Tambah button.
    await tester.tap(find.text('Teh Segar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tambah •'), findsOneWidget);
  });

  testWidgets(
      'Customer MenuTab handles cup variants, add-on stock-out, and takeaway-only bowl packaging',
      (tester) async {
    const tinyPngDataUri =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
    final now = DateTime(2026, 12, 5);
    final cart = CartController(); // defaults to ServiceType.takeaway
    addTearDown(cart.dispose);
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

    const menus = [
      MenuItemModel(
        menuId: 'm_latte',
        nama: 'Cafe Latte Varian',
        kategori: 'Kopi',
        harga: 25000,
        deskripsi: '',
        gambarUrl: tinyPngDataUri,
        isAvailable: true,
        variants: [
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
        customAddons: [
          MenuAddonOption(
            nama: 'Oat Milk',
            harga: 7000,
            inventoryItemId: 'inv_oat',
            namaBahan: 'Oat Milk',
            jumlahPakai: 60,
          ),
        ],
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_kopi',
            namaBahan: 'Biji Kopi',
            jumlahPakai: 18,
          ),
        ],
      ),
      MenuItemModel(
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

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Scaffold(
          body: MenuTab(
            user: null,
            cart: cart,
            menus: menus,
            inventory: inventory,
            orderRepo: _FakeCustomerOrderRepository(),
            settings: const CafeSettings(),
            onOrderPlaced: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // On Takeaway (default), Katsu Rice Bowl is Habis because Paper Bowl = 0.
    expect(find.text('Habis'), findsOneWidget);

    // Switching to Dine-In makes Katsu Rice Bowl orderable.
    cart.setServiceType(ServiceType.dineIn);
    await tester.pumpAndSettle();
    expect(find.text('Habis'), findsNothing);

    // Open Cafe Latte Varian: Hot 12oz cup and Oat Milk add-on show Habis.
    await tester.tap(find.text('Cafe Latte Varian'));
    await tester.pumpAndSettle();
    expect(find.text('Hot 12oz'), findsOneWidget);
    expect(find.text('Oat Milk'), findsOneWidget);
    expect(find.text('Habis'), findsNWidgets(2));
    expect(find.textContaining('Tambah •'), findsOneWidget);
  });

  testWidgets('HomeTab renders custom customerBanners and hides PromoCarousel when customerShowBanner is false', (tester) async {
    const tinyPngDataUri =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
    final cart = CartController();
    addTearDown(cart.dispose);

    const menus = [
      MenuItemModel(
        menuId: 'm1',
        nama: 'Es Kopi Mayra',
        kategori: 'Kopi',
        harga: 20000,
        deskripsi: '',
        gambarUrl: tinyPngDataUri,
        isAvailable: true,
      ),
    ];

    const customSettings = CafeSettings(
      customerShowBanner: true,
      customerBanners: [
        DisplayCustomSlide(
          id: 'cb1',
          badge: 'HEMAT 20%',
          title: 'Promo Bundling Kopi Pagi',
          subtitle: 'Khusus aplikasi Customer',
          imageUrl: tinyPngDataUri,
          isActive: true,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Scaffold(
          body: HomeTab(
            user: null,
            cart: cart,
            menus: menus,
            orderRepo: _FakeCustomerOrderRepository(),
            settings: customSettings,
            onSelectCategory: (_) {},
            onOpenMenuTab: () {},
            onOpenOrders: () {},
            onOpenLogin: () {},
            onOrderPlaced: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PromoCarousel), findsOneWidget);
    expect(find.text('Promo Bundling Kopi Pagi'), findsOneWidget);
    expect(find.text('HEMAT 20%'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Scaffold(
          body: HomeTab(
            user: null,
            cart: cart,
            menus: menus,
            orderRepo: _FakeCustomerOrderRepository(),
            settings: customSettings.copyWith(customerShowBanner: false),
            onSelectCategory: (_) {},
            onOpenMenuTab: () {},
            onOpenOrders: () {},
            onOpenLogin: () {},
            onOrderPlaced: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PromoCarousel), findsNothing);
    expect(find.text('Promo Bundling Kopi Pagi'), findsNothing);
  });

  testWidgets('OrdersTab digital receipt renders custom header, Wi-Fi, promo, and footer', (tester) async {
    tester.view.physicalSize = const Size(420, 840);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final order = OrderModel(
      orderId: 'ord_cust_rcpt',
      orderNumber: 'TRX-0612-2026-099',
      customerId: 'cust_1',
      customerName: 'Raja',
      kasirId: 'k1',
      tipeOrder: OrderType.appAndroid,
      tipeLayanan: ServiceType.dineIn,
      items: const [
        OrderItem(
          menuId: 'm1',
          namaMenu: 'Es Kopi Susu Mayra',
          hargaSatuan: 22000,
          qty: 1,
          cupSize: 'Large',
        ),
      ],
      subtotal: 22000,
      diskon: 0,
      pajak: 0,
      biayaLayanan: 0,
      totalHarga: 22000,
      metodeBayar: PaymentMethod.qris,
      uangDiterima: 22000,
      kembalian: 0,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.selesai,
      createdAt: DateTime(2026, 12, 6, 12, 0),
    );

    const customSettings = CafeSettings(
      headerStruk: 'Nikmati Hari Indah Bersama Kopi',
      footerStruk: 'Terima kasih banyak!',
      receiptShowSlogan: false,
      receiptShowCustomizations: false,
      receiptShowWifi: true,
      receiptWifiName: 'MayraCoffee_Free',
      receiptWifiPassword: 'freewifi',
      receiptPromoText: 'Diskon 15% untuk kunjungan ke-2!',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Scaffold(
          body: OrdersTab(
            orders: [order],
            settings: customSettings,
            isLoading: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final lihatStruk = find.text('Lihat Struk →');
    await tester.ensureVisible(lihatStruk);
    await tester.tap(lihatStruk);
    await tester.pumpAndSettle();

    expect(find.text('Nikmati Hari Indah Bersama Kopi'), findsOneWidget);
    expect(find.text('Wi-Fi: MayraCoffee_Free • Pass: freewifi'), findsOneWidget);
    expect(find.text('Diskon 15% untuk kunjungan ke-2!'), findsOneWidget);
    expect(find.text('Terima kasih banyak!'), findsOneWidget);
    expect(find.text('Ngopi santai, cerita panjang'), findsNothing);
  });

  testWidgets(
      'CheckoutSheet enforces inventory qty cap and blocks Takeaway when takeaway bowl is out of stock',
      (tester) async {
    final now = DateTime(2026, 12, 15);
    final cart = CartController()..setServiceType(ServiceType.dineIn);
    addTearDown(cart.dispose);

    const bowlMenu = MenuItemModel(
      menuId: 'm_bowl',
      nama: 'Beef Teriyaki Donburi',
      kategori: 'Makanan Berat',
      harga: 42000,
      deskripsi: '',
      gambarUrl: '',
      isAvailable: true,
      resep: [
        RecipeIngredient(
          inventoryItemId: 'inv_beras',
          namaBahan: 'Beras',
          jumlahPakai: 150,
        ),
      ],
      takeawayPackagingInventoryItemId: 'inv_bowl',
      takeawayPackagingNamaBahan: 'Paper Bowl',
      takeawayPackagingQty: 1,
    );
    cart.addItem(
      const OrderItem(
        menuId: 'm_bowl',
        namaMenu: 'Beef Teriyaki Donburi',
        hargaSatuan: 42000,
        qty: 2,
      ),
    );

    final inventory = [
      InventoryItem(
        itemId: 'inv_beras',
        namaBahan: 'Beras',
        stokSaatIni: 300, // exactly 2 servings max
        satuan: 'gram',
        batasMinimum: 100,
        updatedAt: now,
      ),
      InventoryItem(
        itemId: 'inv_bowl',
        namaBahan: 'Paper Bowl',
        kategori: InventoryCategory.kemasan,
        stokSaatIni: 0, // out of stock for takeaway only
        satuan: 'pcs',
        batasMinimum: 5,
        updatedAt: now,
      ),
    ];

    final user = AppUser(
      uid: 'u_cust',
      nama: 'Siti',
      email: 'siti@example.com',
      role: UserRole.customer,
      createdAt: now,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Scaffold(
          body: CheckoutSheet(
            user: user,
            cart: cart,
            orderRepo: _FakeCustomerOrderRepository(),
            settings: const CafeSettings(),
            menuCatalog: const [bowlMenu],
            inventory: inventory,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Dine-In with qty 2/2: '+' button is disabled, checkout button is enabled.
    final incButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.add_circle_outline),
    );
    expect(incButton.onPressed, isNull);
    final submitBtnDineIn = tester.widget<FilledButton>(
      find.byType(FilledButton).last,
    );
    expect(submitBtnDineIn.onPressed, isNotNull);

    // Switching to Takeaway shows warning and disables checkout because Paper Bowl = 0.
    await tester.tap(find.text('Takeaway'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('tidak tersedia untuk Takeaway'),
      findsOneWidget,
    );
    final submitBtnTakeaway = tester.widget<FilledButton>(
      find.byType(FilledButton).last,
    );
    expect(submitBtnTakeaway.onPressed, isNull);
  });

  testWidgets(
      'showCustomizeMenuSheet renders Varian at the very top above Ukuran and AddonGroupTemplate cards below',
      (tester) async {
    final cart = CartController();
    const settings = CafeSettings(
      addonGroups: [
        AddonGroupTemplate(
          groupId: 'grp_varian',
          judul: 'Varian',
          allowMultiple: false,
          isRequired: true,
          showAtTop: true,
          options: [
            MenuAddonOption(nama: 'Iced', harga: 0),
            MenuAddonOption(nama: 'Hot', harga: 0),
          ],
        ),
        AddonGroupTemplate(
          groupId: 'grp_gula',
          judul: 'Level Gula',
          allowMultiple: false,
          isRequired: true,
          options: [
            MenuAddonOption(nama: 'Normal', harga: 0),
            MenuAddonOption(nama: 'Less Sugar', harga: 0),
          ],
        ),
        AddonGroupTemplate(
          groupId: 'grp_topping',
          judul: 'Topping Minuman',
          allowMultiple: true,
          isRequired: false,
          options: [
            MenuAddonOption(nama: 'Extra Espresso Shot', harga: 5000),
          ],
        ),
      ],
    );
    const coffee = MenuItemModel(
      menuId: 'm_grp_c',
      nama: 'Cafe Latte',
      kategori: 'Kopi Klasik',
      harga: 25000,
      deskripsi: 'Espresso + susu',
      gambarUrl: '',
      isAvailable: true,
      variants: [
        MenuVariantOption(nama: 'Regular', harga: 25000),
        MenuVariantOption(nama: 'Large', harga: 30000),
      ],
      addonGroupIds: ['grp_varian', 'grp_gula', 'grp_topping'],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () => showCustomizeMenuSheet(
                context: ctx,
                menu: coffee,
                settings: settings,
                cart: cart,
              ),
              child: const Text('Buka Latte'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Buka Latte'));
    await tester.pumpAndSettle();

    // Varian MUST appear above Ukuran, and Level Gula below Ukuran
    expect(find.text('Varian'), findsOneWidget);
    expect(find.text('Ukuran'), findsOneWidget);
    expect(find.text('Ukuran / Varian'), findsNothing);
    expect(find.text('Level Gula'), findsOneWidget);
    expect(find.text('Topping Minuman'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Varian')).dy,
      lessThan(tester.getTopLeft(find.text('Ukuran')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Ukuran')).dy,
      lessThan(tester.getTopLeft(find.text('Level Gula')).dy),
    );

    await tester.ensureVisible(find.text('Hot'));
    await tester.tap(find.text('Hot'));
    await tester.ensureVisible(find.text('Less Sugar'));
    await tester.tap(find.text('Less Sugar'));
    await tester.ensureVisible(find.text('Extra Espresso Shot'));
    await tester.tap(find.text('Extra Espresso Shot'));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Tambah •'));
    await tester.pumpAndSettle();

    expect(cart.items.length, 1);
    expect(
      cart.items.first.selectedAddons,
      [
        'Varian: Hot',
        'Level Gula: Less Sugar',
        'Topping Minuman: Extra Espresso Shot',
      ],
    );
    expect(cart.items.first.hargaSatuan, 30000);
  });

  testWidgets(
      'QRIS checkout displays GoPay-style Transaksi Berhasil page and ProfileTab edits Nickname',
      (tester) async {
    PaymentSuccessPage.resetShownCache();
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final user = AppUser(
      uid: 'uid_nick',
      nama: 'Raja',
      email: 'raja@cafemayra.com',
      whatsapp: '081234567890',
      role: UserRole.customer,
      createdAt: DateTime(2026, 12, 29),
    );
    final cart = CartController()
      ..addItem(
        const OrderItem(
          menuId: 'm1',
          namaMenu: 'Caramel Latte',
          qty: 2,
          hargaSatuan: 26000,
          cupSize: 'Regular',
        ),
      );
    final orderRepo = _FakeCustomerOrderRepository();
    bool viewedOrders = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => openCustomerCheckoutFlow(
                  context: ctx,
                  user: user,
                  authService: null,
                  cart: cart,
                  orderRepo: orderRepo,
                  settings: const CafeSettings(qrisEnabled: true),
                  catalog: const [],
                  onOrderPlaced: () => viewedOrders = true,
                ),
                child: const Text('Buka Checkout'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Buka Checkout'));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Bayar via QRIS'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Pembayaran QRIS Dinamis'), findsOneWidget);

    await tester.tap(find.text('Verifikasi Pembayaran'));
    await tester.pumpAndSettle();

    // GoPay-style success page is shown immediately
    expect(find.text('Transaksi Berhasil!'), findsOneWidget);
    expect(find.text('LUNAS • QRIS DINAMIS'), findsOneWidget);
    expect(find.text('Nickname'), findsOneWidget);
    expect(find.text('Raja'), findsOneWidget);
    expect(find.text('TRX-0312-2026-077'), findsOneWidget);
    expect(find.text('Caramel Latte'), findsOneWidget);
    expect(find.byKey(const Key('payment_success_pdf_btn')), findsOneWidget);

    // Tapping Lihat Status Pesanan closes page and navigates to History
    await tester.tap(find.byKey(const Key('payment_success_done_btn')));
    await tester.pumpAndSettle();
    expect(viewedOrders, isTrue);

    // ProfileTab displays UID, Birthday, edits Nickname, and enforces 30-day cooldown
    String? savedNickname;
    DateTime? savedBirthDate;
    final fakeAuth = _FakeCustomerAuthService(
      (email, password) async => user,
      onUpdateNickname: ({required uid, required nama}) async {
        savedNickname = nama;
      },
      onUpdateBirthDate: ({required uid, required birthDate}) async {
        savedBirthDate = birthDate;
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Scaffold(
          body: ProfileTab(
            user: user.copyWith(birthDate: DateTime(2002, 5, 14)),
            settings: const CafeSettings(),
            authService: fakeAuth,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // UID Akun and Ulang Tahun are displayed cleanly
    expect(find.byKey(const ValueKey('profile_uid_tile')), findsOneWidget);
    expect(find.text('uid_nick'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile_birthday_tile')), findsOneWidget);
    expect(find.text(DateFormatter.dateOnly(DateTime(2002, 5, 14))), findsOneWidget);

    // Edit Nickname succeeds the first time
    expect(find.byKey(const ValueKey('profile_nickname_tile')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('profile_nickname_tile')));
    await tester.pumpAndSettle();
    expect(find.text('Ubah Nickname'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Raja Kopi');
    await tester.tap(find.text('Simpan Nickname'));
    await tester.pumpAndSettle();

    expect(savedNickname, 'Raja Kopi');
    expect(find.text('Raja Kopi'), findsWidgets);
    expect(find.text('30 hr'), findsOneWidget);

    // Tapping Nickname again immediately is blocked by the 30-day cooldown
    await tester.tap(find.byKey(const ValueKey('profile_nickname_tile')));
    await tester.pumpAndSettle();
    expect(find.text('Ubah Nickname'), findsNothing);
    expect(savedBirthDate, isNull);
  });

  testWidgets(
      'CustomerOnboardingPage renders Mayra Fox mascot responsively and respects Web login vs Native fresh-install rules',
      (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    tester.view.devicePixelRatio = 1.0;

    final fakeAuth = _FakeCustomerAuthService(
      (e, p) async => AppUser(
        uid: 'u1',
        nama: 'Raja',
        email: e,
        role: UserRole.customer,
        createdAt: DateTime(2026, 12, 30),
      ),
    );
    final menuRepo = _FakeCustomerMenuRepository(const []);
    final invRepo = _FakeCustomerInventoryRepository(const []);
    final orderRepo = _FakeCustomerOrderRepository();
    final settingsRepo = _FakeCustomerSettingsRepository(const CafeSettings());

    // 1. Web: Never logged in -> shows Onboarding responsively on Desktop (1280x820)
    SharedPreferences.setMockInitialValues({});
    final webPrefs = await OnboardingPreferences.load();
    tester.view.physicalSize = const Size(1280, 820);

    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('web_first_visit'),
        theme: buildCustomerTheme(),
        home: CustomerHomeRoot(
          authService: fakeAuth,
          onboardingPreferences: webPrefs,
          isWebOverride: true,
          menuRepo: menuRepo,
          inventoryRepo: invRepo,
          orderRepo: orderRepo,
          settingsRepo: settingsRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CustomerOnboardingPage), findsOneWidget);
    expect(find.byType(PageView), findsNothing); // No slide PageView; uses Fade-In/Out stage
    expect(find.byType(CafeMayraFoxMascot), findsWidgets);
    expect(find.text('Mayra Fox • Barista Guide'), findsNothing);
    expect(find.text('01 / 03'), findsNothing);
    expect(find.text('Iced Americano'), findsOneWidget);
    expect(find.text('Cabang Bekasi • Buka'), findsOneWidget);
    expect(
      find.text(
        'Pilih outlet terdekat yang sedang buka, lalu sesuaikan ukuran cup, suhu, takaran gula, hingga topping favoritmu.',
      ),
      findsOneWidget,
    );

    // Step through all 4 fade-in/fade-out scenes on wide desktop layout
    expect(find.byKey(const ValueKey('onboarding_skip_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding_prev_btn')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('onboarding_next_btn')));
    await tester.pumpAndSettle();
    expect(
      find.text('Atur ukuran cup, suhu, dan takaran gula sesukamu'),
      findsOneWidget,
    );
    expect(find.text('-15%'), findsOneWidget);
    // Skip button is at the top, Back button is at the bottom
    final skipTopY =
        tester.getTopLeft(find.byKey(const ValueKey('onboarding_skip_btn'))).dy;
    final backBottomY =
        tester.getTopLeft(find.byKey(const ValueKey('onboarding_prev_btn'))).dy;
    expect(skipTopY, lessThan(backBottomY));

    // Tap Back returns to Step 1, then advance again
    await tester.tap(find.byKey(const ValueKey('onboarding_prev_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Iced Americano'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onboarding_next_btn')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('onboarding_next_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Bayar langsung via QRIS atau di kasir'), findsOneWidget);
    expect(find.text('Transaksi Berhasil'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onboarding_next_btn')));
    await tester.pumpAndSettle();
    expect(
      find.text('Pantau progres racikan secara real-time'),
      findsOneWidget,
    );
    expect(find.text('Siap Diambil'), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding_prev_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding_skip_btn')), findsNothing);
    expect(find.byKey(const ValueKey('onboarding_finish_btn')), findsOneWidget);

    // Once user has ever logged in on Web -> reopening skips Onboarding even when logged out
    await webPrefs.recordUserLoggedIn();
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('web_returning_after_login'),
        theme: buildCustomerTheme(),
        home: CustomerHomeRoot(
          authService: fakeAuth,
          onboardingPreferences: webPrefs,
          isWebOverride: true,
          menuRepo: menuRepo,
          inventoryRepo: invRepo,
          orderRepo: orderRepo,
          settingsRepo: settingsRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CustomerOnboardingPage), findsNothing);
    expect(find.byType(CustomerShell), findsOneWidget);

    // 2. Native App (isWeb: false): Fresh install shows Onboarding on Phone (390x844)
    SharedPreferences.setMockInitialValues({});
    final freshInstallPrefs = await OnboardingPreferences.load();
    tester.view.physicalSize = const Size(390, 844);

    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('native_fresh_install_1'),
        theme: buildCustomerTheme(),
        home: CustomerHomeRoot(
          authService: fakeAuth,
          onboardingPreferences: freshInstallPrefs,
          isWebOverride: false,
          menuRepo: menuRepo,
          inventoryRepo: invRepo,
          orderRepo: orderRepo,
          settingsRepo: settingsRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CustomerOnboardingPage), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Step through all 4 fade-in/fade-out scenes on 390x844 mobile viewport
    for (int step = 0; step < 3; step++) {
      await tester.tap(find.byKey(const ValueKey('onboarding_next_btn')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    // Complete onboarding on this install -> marks nativeInstallOnboardingDone
    await tester.tap(find.byKey(const ValueKey('onboarding_finish_btn')));
    await tester.pumpAndSettle();
    expect(freshInstallPrefs.nativeInstallOnboardingDone, isTrue);
    expect(find.byType(CustomerShell), findsOneWidget);

    // Subsequent launch of the SAME install skips onboarding
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('native_same_install_relaunch'),
        theme: buildCustomerTheme(),
        home: CustomerHomeRoot(
          authService: fakeAuth,
          onboardingPreferences: freshInstallPrefs,
          isWebOverride: false,
          menuRepo: menuRepo,
          inventoryRepo: invRepo,
          orderRepo: orderRepo,
          settingsRepo: settingsRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CustomerOnboardingPage), findsNothing);

    // Fresh reinstall (wiped app preferences) shows onboarding again
    SharedPreferences.setMockInitialValues({});
    final reinstalledPrefs = await OnboardingPreferences.load();
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('native_fresh_reinstall'),
        theme: buildCustomerTheme(),
        home: CustomerHomeRoot(
          authService: fakeAuth,
          onboardingPreferences: reinstalledPrefs,
          isWebOverride: false,
          menuRepo: menuRepo,
          inventoryRepo: invRepo,
          orderRepo: orderRepo,
          settingsRepo: settingsRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CustomerOnboardingPage), findsOneWidget);
  });

  testWidgets(
      'Customer Desktop layout renders top navbar, persistent cart sidebar, dialogs, master-detail history, 2-col profile, and split auth',
      (tester) async {
    tester.view.physicalSize = const Size(1366, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final user = AppUser(
      uid: 'uid_desktop_1',
      nama: 'Raja Desktop',
      email: 'raja.desktop@cafemayra.com',
      emailVerified: true,
      role: UserRole.customer,
      createdAt: DateTime(2026, 12, 1),
    );
    final authService = _FakeCustomerAuthService((e, p) async => user);
    final cart = CartController();
    addTearDown(cart.dispose);

    final sampleOrder = OrderModel(
      orderId: 'ord_desk_1',
      orderNumber: 'CM-261230-0101',
      customerId: user.uid,
      customerName: user.nama,
      kasirId: 'kasir_1',
      tipeOrder: OrderType.appAndroid,
      tipeLayanan: ServiceType.dineIn,
      items: const [
        OrderItem(
          menuId: 'm1',
          namaMenu: 'Iced Americano',
          hargaSatuan: 19000,
          qty: 1,
          cupSize: 'Regular',
        ),
      ],
      subtotal: 19000,
      diskon: 0,
      pajak: 0,
      biayaLayanan: 0,
      totalHarga: 19000,
      metodeBayar: PaymentMethod.qris,
      uangDiterima: 19000,
      kembalian: 0,
      statusBayar: PaymentStatus.lunas,
      statusPesanan: OrderStatus.diproses,
      createdAt: DateTime(2026, 12, 30, 9, 30),
    );
    final orderRepo = _FakeCustomerOrderRepository(
      watchedOrders: [sampleOrder],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: CustomerShell(
          user: user,
          authService: authService,
          cart: cart,
          menuRepo: _FakeCustomerMenuRepository(const [
            MenuItemModel(
              menuId: 'm1',
              nama: 'Iced Americano',
              kategori: 'Kopi',
              harga: 19000,
              deskripsi: 'Espresso segar dengan es',
              gambarUrl: '',
              isAvailable: true,
              requiredGroups: [
                AddonGroupTemplate(
                  groupId: 'size',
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
              ],
              resep: [
                RecipeIngredient(
                  inventoryItemId: 'inv_kopi',
                  namaBahan: 'Biji Kopi',
                  jumlahPakai: 18,
                ),
              ],
            ),
            MenuItemModel(
              menuId: 'm2',
              nama: 'Matcha Latte',
              kategori: 'Non-Kopi',
              harga: 24000,
              deskripsi: 'Matcha susu lembut',
              gambarUrl: '',
              isAvailable: true,
              resep: [
                RecipeIngredient(
                  inventoryItemId: 'inv_matcha',
                  namaBahan: 'Bubuk Matcha',
                  jumlahPakai: 12,
                ),
              ],
            ),
          ]),
          inventoryRepo: _FakeCustomerInventoryRepository([
            InventoryItem(
              itemId: 'inv_kopi',
              namaBahan: 'Biji Kopi',
              stokSaatIni: 500,
              satuan: 'gram',
              batasMinimum: 50,
              updatedAt: DateTime(2026, 12, 30),
            ),
            InventoryItem(
              itemId: 'inv_matcha',
              namaBahan: 'Bubuk Matcha',
              stokSaatIni: 500,
              satuan: 'gram',
              batasMinimum: 50,
              updatedAt: DateTime(2026, 12, 30),
            ),
          ]),
          orderRepo: orderRepo,
          settingsRepo: _FakeCustomerSettingsRepository(const CafeSettings()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Desktop Top Bar + 2-column Hero centered in full viewport + Top-bar Cart button
    expect(find.byKey(const ValueKey('customer_desktop_topbar')), findsOneWidget);
    expect(find.byKey(const ValueKey('desktop_branch_selector')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('desktop_branch_selector')),
        matching: find.text('Cabang Utama'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('desktop_cart_toggle_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('desktop_cart_sidebar')), findsNothing);
    expect(find.byKey(const ValueKey('home_desktop_welcome_card')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Verify products & hero are truly centered horizontally in the full 1366px screen (maxWidth 1360)
    final expectedMargin = (1366 - 1360) / 2 + 24;
    final firstTileRect = tester.getRect(find.byType(MenuShowcaseTile).first);
    final welcomeRect =
        tester.getRect(find.byKey(const ValueKey('home_desktop_welcome_card')));
    expect(firstTileRect.left, closeTo(expectedMargin, 2.0));
    expect(1366 - welcomeRect.right, closeTo(expectedMargin, 2.0));

    // Verify per-size discount shows both discounted price and crossed-out original price on card
    expect(find.text('Rp 16.150'), findsAtLeastNWidgets(1));
    final originalPriceText = tester.widget<Text>(find.text('Rp 19.000').first);
    expect(originalPriceText.style?.decoration, TextDecoration.lineThrough);
    expect(find.byKey(const ValueKey('quick_add_m1')), findsNothing);

    // Clicking a menu card on Desktop opens a centered Dialog (not full-screen page)
    await tester.tap(find.text('Iced Americano').first);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    await tester.tap(find.textContaining('Tambah •'));
    await tester.pumpAndSettle();
    expect(cart.totalCount, 1);
    expect(cart.items.first.hargaSatuan, 16150);

    // Clicking Keranjang button in Top Navbar opens slide-over Cart Drawer
    await tester.tap(find.byKey(const ValueKey('desktop_cart_toggle_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('desktop_cart_sidebar')), findsOneWidget);
    expect(find.byKey(const ValueKey('desktop_checkout_btn')), findsOneWidget);
    expect(find.text('Checkout Sekarang'), findsOneWidget);
    Navigator.of(
      tester.element(find.byKey(const ValueKey('desktop_cart_sidebar'))),
    ).pop();
    await tester.pumpAndSettle();

    // Branch selector opens centered Dialog on Desktop
    await tester.tap(find.byKey(const ValueKey('desktop_branch_selector')));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Pilih Cabang'), findsOneWidget);
    Navigator.of(tester.element(find.text('Pilih Cabang'))).pop();
    await tester.pumpAndSettle();

    // Menu tab shows desktop search input, left-aligned category tabs, and filters live
    await tester.tap(find.text('Menu').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('desktop_menu_search_field')), findsOneWidget);
    final menuHeadingLeft = tester.getRect(find.text('Menu Kafe')).left;
    final firstCategoryTabLeft = tester
        .getRect(
          find.descendant(
            of: find.byType(SliverPersistentHeader),
            matching: find.byType(KeyedSubtree),
          ).first,
        )
        .left;
    expect(firstCategoryTabLeft, closeTo(menuHeadingLeft, 2.0));

    await tester.enterText(
      find.byKey(const ValueKey('desktop_menu_search_field')),
      'Matcha',
    );
    await tester.pumpAndSettle();
    expect(find.text('Matcha Latte'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Desktop navbar uses Bahasa Indonesia "Riwayat" -> History tab renders Master-Detail
    expect(find.text('History'), findsNothing);
    await tester.tap(find.text('Riwayat').first);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('orders_desktop_receipt_panel')),
      findsOneWidget,
    );
    expect(find.text('Struk Digital'), findsOneWidget);
    expect(find.text('Ditampilkan'), findsOneWidget);
    expect(find.byKey(const ValueKey('orders_filter_aktif')), findsOneWidget);
    expect(find.byKey(const ValueKey('orders_filter_selesai')), findsOneWidget);
    expect(find.byKey(const ValueKey('desktop_cart_sidebar')), findsNothing);
    expect(tester.takeException(), isNull);

    // Profil tab renders 2-column Desktop layout with UID footer and Zona Bahaya
    await tester.tap(find.text('Profil').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('profile_desktop_layout')), findsOneWidget);
    expect(find.byKey(const ValueKey('profile_order_summary_card')), findsOneWidget);
    expect(find.text('Zona Bahaya'), findsOneWidget);
    expect(find.text('Raja Desktop'), findsWidgets);
    expect(tester.takeException(), isNull);

    // Auth screen renders split Desktop card on wide screen
    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: CustomerAuthScreen(authService: authService),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('auth_desktop_split_card')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'CheckoutSheet blocks duplicate unpaid Bayar di Kasir order via anti-spam check',
      (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final user = AppUser(
      uid: 'cust_antispam',
      nama: 'Raka',
      email: 'raka@test.com',
      role: UserRole.customer,
      emailVerified: true,
      createdAt: DateTime(2026, 12, 1),
    );
    const menu = MenuItemModel(
      menuId: 'm_ame',
      nama: 'Iced Americano',
      kategori: 'Kopi Klasik',
      harga: 19000,
      deskripsi: 'Kopi hitam dingin',
      gambarUrl: '',
      isAvailable: true,
    );
    final cart = CartController()
      ..addItem(
        const OrderItem(
          menuId: 'm_ame',
          namaMenu: 'Iced Americano',
          hargaSatuan: 19000,
          qty: 1,
        ),
      );
    final existingUnpaid = OrderModel(
      orderId: 'ord_unpaid_1',
      orderNumber: 'TRX-3012-2026-055',
      customerId: 'cust_antispam',
      customerName: 'Raka',
      kasirId: '',
      tipeOrder: OrderType.appAndroid,
      tipeLayanan: ServiceType.takeaway,
      items: const [
        OrderItem(
          menuId: 'm_ame',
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
      createdAt: DateTime.now().subtract(const Duration(minutes: 2)),
    );
    final orderRepo = _FakeCustomerOrderRepository(
      watchedOrders: [existingUnpaid],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Scaffold(
          body: CheckoutSheet(
            user: user,
            cart: cart,
            orderRepo: orderRepo,
            settings: const CafeSettings(qrisEnabled: true),
            menuCatalog: const [menu],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Switch payment method to Bayar di Kasir
    await tester.ensureVisible(find.text('Bayar di Kasir'));
    await tester.tap(find.text('Bayar di Kasir'));
    await tester.pumpAndSettle();

    // Tap Kirim ke Kasir -> should be blocked by anti-spam check
    await tester.tap(find.textContaining('Kirim ke Kasir'));
    await tester.pumpAndSettle();

    expect(orderRepo.createdOrders, isEmpty);
    expect(find.textContaining('TRX-3012-2026-055'), findsOneWidget);
  });

  testWidgets(
      'CheckoutSheet blocks Bayar di Kasir with formatted duration during active spam timeout',
      (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final user = AppUser(
      uid: 'cust_timeout',
      nama: 'Bima',
      email: 'bima@test.com',
      role: UserRole.customer,
      emailVerified: true,
      createdAt: DateTime(2026, 12, 1),
    );
    const menu = MenuItemModel(
      menuId: 'm_ame',
      nama: 'Iced Americano',
      kategori: 'Kopi Klasik',
      harga: 19000,
      deskripsi: 'Kopi hitam dingin',
      gambarUrl: '',
      isAvailable: true,
    );
    final cart = CartController()
      ..addItem(
        const OrderItem(
          menuId: 'm_ame',
          namaMenu: 'Iced Americano',
          hargaSatuan: 19000,
          qty: 1,
        ),
      );
    final timedOutOrder = OrderModel(
      orderId: 'ord_timeout_1',
      orderNumber: 'TRX-3112-2026-088',
      customerId: 'cust_timeout',
      customerName: 'Bima',
      kasirId: '',
      tipeOrder: OrderType.appAndroid,
      tipeLayanan: ServiceType.takeaway,
      items: const [
        OrderItem(
          menuId: 'm_ame',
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
      statusPesanan: OrderStatus.selesai,
      voidReason: 'Terindikasi spam / iseng',
      cashTimeoutUntil: DateTime.now().add(const Duration(minutes: 25)),
      createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
      updatedAt: DateTime.now(),
    );
    final orderRepo = _FakeCustomerOrderRepository(
      watchedOrders: [timedOutOrder],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildCustomerTheme(),
        home: Scaffold(
          body: CheckoutSheet(
            user: user,
            cart: cart,
            orderRepo: orderRepo,
            settings: const CafeSettings(qrisEnabled: true),
            menuCatalog: const [menu],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Bayar di Kasir'));
    await tester.tap(find.text('Bayar di Kasir'));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Kirim ke Kasir'));
    await tester.pumpAndSettle();

    expect(orderRepo.createdOrders, isEmpty);
    expect(find.textContaining('menit'), findsAtLeastNWidgets(1));
  });
}

class _FakeCustomerInventoryRepository implements InventoryRepository {
  _FakeCustomerInventoryRepository(this._items);
  final List<InventoryItem> _items;

  @override
  Stream<List<InventoryItem>> watchInventory() => Stream.value(_items);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCustomerMenuRepository implements MenuRepository {
  _FakeCustomerMenuRepository(this._menus);
  final List<MenuItemModel> _menus;

  @override
  Stream<List<MenuItemModel>> watchMenus({int limit = 200}) =>
      Stream.value(_menus);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCustomerSettingsRepository implements SettingsRepository {
  _FakeCustomerSettingsRepository(this._settings);
  final CafeSettings _settings;

  @override
  Stream<CafeSettings> watchSettings() => Stream.value(_settings);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCustomerOrderRepository implements OrderRepository {
  _FakeCustomerOrderRepository({this.watchedOrders = const []});

  final List<OrderModel> watchedOrders;
  final List<OrderModel> createdOrders = [];

  @override
  Stream<List<OrderModel>> watchCustomerOrders(
    String customerId, {
    int limit = 40,
  }) =>
      Stream.value(watchedOrders);

  @override
  Future<CashAtCashierEligibility> checkCashAtCashierEligibility(
    String customerId, {
    Duration cancelCooldown = OrderRepository.unpaidCashCancelCooldown,
    DateTime? now,
  }) async =>
      OrderRepository.evaluateCashAtCashierEligibility(
        watchedOrders,
        cancelCooldown: cancelCooldown,
        now: now,
      );

  @override
  Future<String> generateNextOrderNumber([DateTime? now]) async =>
      'TRX-0312-2026-077';

  @override
  Future<OrderModel> createOrder(
    OrderModel order, {
    List<MenuItemModel> menuCatalog = const [],
    List<InventoryItem> inventoryCatalog = const [],
    CafeSettings? settings,
    bool deductInventory = true,
  }) async {
    createdOrders.add(order);
    return order;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCustomerAuthService implements AuthService {
  _FakeCustomerAuthService(
    this._onSignIn, {
    this.onRegister,
    this.onUpdateNickname,
    this.onUpdateBirthDate,
    this.onSendVerification,
    this.onReloadVerification,
    this.onRequestEmailChange,
    this.onDeleteAccount,
  });

  final Future<AppUser> Function(String email, String password) _onSignIn;
  final Future<AppUser> Function({
    required String nama,
    String whatsapp,
    String email,
    required String password,
    bool sendVerificationEmail,
  })? onRegister;
  final Future<void> Function({
    required String uid,
    required String nama,
  })? onUpdateNickname;
  final Future<void> Function({
    required String uid,
    required DateTime birthDate,
  })? onUpdateBirthDate;
  final Future<void> Function()? onSendVerification;
  final Future<bool> Function()? onReloadVerification;
  final Future<void> Function({
    required String newEmail,
    required String currentPassword,
  })? onRequestEmailChange;
  final Future<void> Function({
    required String currentPassword,
  })? onDeleteAccount;

  @override
  bool get isCurrentEmailVerified => false;

  @override
  Stream<User?> authStateChanges() => Stream<User?>.value(null);

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) =>
      _onSignIn(email, password);

  @override
  Future<AppUser> registerCustomer({
    required String nama,
    String whatsapp = '',
    String email = '',
    required String password,
    bool sendVerificationEmail = true,
  }) async {
    if (onRegister != null) {
      return onRegister!(
        nama: nama,
        whatsapp: whatsapp,
        email: email,
        password: password,
        sendVerificationEmail: sendVerificationEmail,
      );
    }
    return AppUser(
      uid: 'uid_registered',
      nama: nama,
      email: email,
      whatsapp: whatsapp,
      role: UserRole.customer,
      createdAt: DateTime(2026, 12, 3),
    );
  }

  @override
  Future<void> sendEmailVerification() async {
    await onSendVerification?.call();
  }

  @override
  Future<bool> reloadAndSyncEmailVerification() async {
    if (onReloadVerification != null) {
      return onReloadVerification!();
    }
    return false;
  }

  @override
  Future<void> requestEmailChangeVerification({
    required String newEmail,
    required String currentPassword,
  }) async {
    await onRequestEmailChange?.call(
      newEmail: newEmail,
      currentPassword: currentPassword,
    );
  }

  @override
  Future<void> deleteOwnCustomerAccount({
    required String currentPassword,
  }) async {
    await onDeleteAccount?.call(currentPassword: currentPassword);
  }

  @override
  Future<void> updateOwnCustomerProfile({
    required String uid,
    String? nama,
    String? email,
    String? whatsapp,
    DateTime? birthDate,
  }) async {
    if (nama != null) {
      await onUpdateNickname?.call(uid: uid, nama: nama);
    }
    if (birthDate != null) {
      await onUpdateBirthDate?.call(uid: uid, birthDate: birthDate);
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
