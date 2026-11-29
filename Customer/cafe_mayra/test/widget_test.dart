import 'package:cafe_mayra/screens/auth_screen.dart';
import 'package:cafe_mayra/screens/menu_tab.dart';
import 'package:cafe_mayra/screens/orders_tab.dart';
import 'package:cafe_mayra/screens/profile_tab.dart';
import 'package:cafe_mayra/state/cart_controller.dart';
import 'package:cafe_mayra/widgets/promo_carousel.dart';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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

  testWidgets('PromoCarousel renders promo slides and advances manually',
      (tester) async {
    const promos = [
      PromoModel(
        promoId: 'p1',
        nama: 'Promo Pagi 15%',
        kode: 'MAYRA15',
        tipe: PromoType.persen,
        nilai: 15,
      ),
      PromoModel(
        promoId: 'p2',
        nama: 'Hemat 5K',
        kode: 'HEMAT5K',
        tipe: PromoType.nominal,
        nilai: 5000,
      ),
    ];

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PromoCarousel(
            promos: promos,
            settings: CafeSettings(
              carouselAutoPlay: false,
              carouselTransition: 'fade',
            ),
          ),
        ),
      ),
    );

    expect(find.text('Promo Pagi 15%'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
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

    final btnFinder = find.text('Masuk Otomatis Akun Customer');
    await tester.ensureVisible(btnFinder);
    await tester.tap(btnFinder);
    await tester.pumpAndSettle();

    expect(signedEmail, 'customer@cafemayra.com');
    expect(signedPassword, 'mayra123');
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
              promos: const [],
              settings: const CafeSettings(),
              onOrderPlaced: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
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
    }
  });
}

class _FakeCustomerOrderRepository implements OrderRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCustomerAuthService implements AuthService {
  _FakeCustomerAuthService(this._onSignIn);
  final Future<AppUser> Function(String email, String password) _onSignIn;

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) =>
      _onSignIn(email, password);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
