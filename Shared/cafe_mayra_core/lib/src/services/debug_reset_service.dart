import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/app_user.dart';
import '../models/cafe_settings.dart';
import '../models/customer_display_state.dart';
import '../models/enums.dart';
import '../models/inventory_item.dart';
import '../models/menu_item.dart';
import '../models/order_model.dart';
import '../models/promo_model.dart';
import '../utils/order_calculator.dart';
import 'auth_service.dart';
import 'settings_repository.dart';

class DebugResetResult {
  const DebugResetResult({
    this.deletedOrders = 0,
    this.deletedShifts = 0,
    this.deletedUsers = 0,
    this.resetDisplay = false,
    this.resetInventory = false,
    this.resetMenus = false,
    this.resetPromos = false,
    this.resetSettings = false,
  });

  final int deletedOrders;
  final int deletedShifts;
  final int deletedUsers;
  final bool resetDisplay;
  final bool resetInventory;
  final bool resetMenus;
  final bool resetPromos;
  final bool resetSettings;

  String toSummaryText() {
    final parts = <String>[];
    if (deletedOrders > 0) parts.add('$deletedOrders pesanan dihapus');
    if (deletedShifts > 0) parts.add('$deletedShifts shift dihapus');
    if (deletedUsers > 0) parts.add('$deletedUsers data user dihapus');
    if (resetDisplay) parts.add('layar ke-2 direset');
    if (resetInventory) parts.add('stok dihapus');
    if (resetMenus) parts.add('menu dihapus');
    if (resetPromos) parts.add('promo dihapus');
    if (resetSettings) parts.add('pengaturan direset');
    return parts.isEmpty
        ? 'Reset debug selesai (data sudah bersih).'
        : 'Reset debug berhasil: ${parts.join(', ')}.';
  }
}

/// Resets Firestore app data for debugging and QA testing.
class DebugResetService {
  DebugResetService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  /// Returns whether a document in Firestore `users` should be deleted when
  /// clearing customer user data in Debug mode. Staff roles (`admin`, `manager`,
  /// `barista`) and [keepUid] are preserved so POS authentication and admin
  /// permissions remain intact.
  static bool isDeletableCustomerUserDoc(
    String docId,
    Map<String, dynamic> data, {
    String? keepUid,
  }) {
    if (keepUid != null && docId == keepUid) return false;
    final role = (data['role'] as String?) ?? UserRole.customer.value;
    if (role == UserRole.admin.value ||
        role == UserRole.manager.value ||
        role == UserRole.barista.value) {
      return false;
    }
    return true;
  }

  Future<DebugResetResult> resetAppData({
    bool clearOrders = true,
    bool clearShifts = true,
    bool clearUsers = false,
    String? keepUid,
    bool resetCustomerDisplay = true,
    bool resetInventory = false,
    bool resetMenus = false,
    bool resetPromos = false,
    bool resetSettings = false,
  }) async {
    int deletedOrders = 0;
    int deletedShifts = 0;
    int deletedUsers = 0;

    if (clearOrders) {
      deletedOrders = await _deleteCollection('orders');
      await _deleteCollection('order_counters');
    }

    if (clearShifts) {
      deletedShifts = await _deleteCollection('shifts');
    }

    if (clearUsers) {
      deletedUsers = await deleteAllCustomerUsers(keepUid: keepUid);
    }

    if (resetCustomerDisplay) {
      await _firestore
          .collection('pos_display')
          .doc('active')
          .set(const CustomerDisplayState().toMap());
    }

    if (resetInventory) {
      await _deleteCollection('inventory');
      await _deleteCollection('stock_logs');
    }

    if (resetMenus) {
      await _deleteCollection('menus');
    }

    if (resetPromos) {
      await _deleteCollection('promos');
    }

    if (resetSettings) {
      await SettingsRepository(firestore: _firestore)
          .saveSettings(const CafeSettings());
    }

    return DebugResetResult(
      deletedOrders: deletedOrders,
      deletedShifts: deletedShifts,
      deletedUsers: deletedUsers,
      resetDisplay: resetCustomerDisplay,
      resetInventory: resetInventory,
      resetMenus: resetMenus,
      resetPromos: resetPromos,
      resetSettings: resetSettings,
    );
  }

  /// Deletes all non-staff (`customer` / `guest`) documents in Firestore
  /// `users`, returning the number of deleted documents.
  Future<int> deleteAllCustomerUsers({String? keepUid}) async {
    final snap = await _firestore.collection('users').get();
    final targets = snap.docs
        .where((d) => isDeletableCustomerUserDoc(d.id, d.data(), keepUid: keepUid))
        .toList();
    return _deleteDocs(targets);
  }

  Future<int> _deleteCollection(String collectionPath) async {
    final snap = await _firestore.collection(collectionPath).get();
    return _deleteDocs(snap.docs);
  }

  Future<int> _deleteDocs(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) async {
    if (docs.isEmpty) return 0;

    // Firestore batches are capped at 500 operations.
    const chunkSize = 400;
    for (int i = 0; i < docs.length; i += chunkSize) {
      final batch = _firestore.batch();
      final end = (i + chunkSize < docs.length) ? i + chunkSize : docs.length;
      for (int j = i; j < end; j++) {
        batch.delete(docs[j].reference);
      }
      await batch.commit();
    }
    return docs.length;
  }

  /// Commits [items] to [collection] using Firestore batches (<= 400 ops/batch).
  Future<int> _commitDocsInBatches<T>(
    CollectionReference<Map<String, dynamic>> collection,
    List<T> items,
    Map<String, dynamic> Function(String docId, T item) toPayload,
  ) async {
    const chunkSize = 400;
    for (int i = 0; i < items.length; i += chunkSize) {
      final batch = _firestore.batch();
      final end = (i + chunkSize < items.length) ? i + chunkSize : items.length;
      for (int j = i; j < end; j++) {
        final docRef = collection.doc();
        batch.set(docRef, toPayload(docRef.id, items[j]));
      }
      await batch.commit();
    }
    return items.length;
  }

  /// Generates [count] realistic paid sample orders spread over recent months
  /// for sales reporting, charts, and HPP analytics testing.
  static List<OrderModel> buildSampleOrders({
    int count = 100,
    required List<MenuItemModel> menus,
    List<AppUser> customers = const [],
    CafeSettings settings = const CafeSettings(),
    String staffUid = 'demo_staff',
    int orderNumberOffset = 200,
    DateTime? nowOverride,
  }) {
    final catalog = menus.isNotEmpty
        ? menus
        : const [
            MenuItemModel(
              menuId: 'm_kopi_susu',
              nama: 'Es Kopi Susu Mayra',
              kategori: 'Signature Mayra',
              harga: 22000,
              deskripsi: '',
              gambarUrl: '',
              isAvailable: true,
            ),
            MenuItemModel(
              menuId: 'm_americano',
              nama: 'Iced Americano',
              kategori: 'Kopi Klasik',
              harga: 18000,
              deskripsi: '',
              gambarUrl: '',
              isAvailable: true,
            ),
            MenuItemModel(
              menuId: 'm_matcha',
              nama: 'Matcha Cream Latte',
              kategori: 'Non-Kopi & Matcha',
              harga: 26000,
              deskripsi: '',
              gambarUrl: '',
              isAvailable: true,
            ),
            MenuItemModel(
              menuId: 'm_katsu',
              nama: 'Rice Bowl Chicken Katsu',
              kategori: 'Makanan Berat',
              harga: 35000,
              deskripsi: '',
              gambarUrl: '',
              isAvailable: true,
            ),
          ];

    final registeredCustomers = customers
        .where((u) => u.role == UserRole.customer && !u.isGuest)
        .toList();
    final now = nowOverride ?? DateTime.now();
    final rng = math.Random(20261129 + orderNumberOffset);
    const guestNames = [
      'Pelanggan Umum',
      'Andi Pratama',
      'Ratu Salsabila',
      'Dimas Wijaya',
      'Siti Nurhaliza',
      'Budi Santoso',
      'Nadia Putri',
      'Rizky Ramadhan',
      'Desi Fitriani',
      'Maya Anggraini',
    ];
    const sugarOpts = ['Normal', 'Less Sugar', 'No Sugar'];
    const iceOpts = ['Normal', 'Less Ice', 'No Ice', 'Hot'];

    final Map<String, int> dailyQueue = {};
    final generated = <OrderModel>[];

    for (int i = 0; i < count; i++) {
      // Distribute across today (12%), last 7 days (20%), this month (28%), last 5 months (40%)
      final int daysAgo;
      if (i < (count * 0.12).ceil()) {
        daysAgo = 0;
      } else if (i < (count * 0.32).ceil()) {
        daysAgo = 1 + rng.nextInt(6);
      } else if (i < (count * 0.60).ceil()) {
        daysAgo = rng.nextInt(math.max(1, now.day));
      } else {
        daysAgo = 1 + rng.nextInt(175);
      }

      final baseDay = now.subtract(Duration(days: daysAgo));
      final hour = 8 + rng.nextInt(13); // 08:00 - 20:59
      final minute = rng.nextInt(60);
      final createdAt = DateTime(
        baseDay.year,
        baseDay.month,
        baseDay.day,
        hour,
        minute,
      );

      final itemCount = 1 + rng.nextInt(3);
      final items = <OrderItem>[];
      for (int j = 0; j < itemCount; j++) {
        final pickIdx = rng.nextInt(100) < 55
            ? rng.nextInt(math.min(4, catalog.length))
            : rng.nextInt(catalog.length);
        final menu = catalog[pickIdx];
        final isDrink = settings.categoryUsesDrinkOptions(menu.kategori);
        final variants = menu.effectiveVariants(isDrink: isDrink);
        final pickedVariant =
            variants.isNotEmpty ? variants[rng.nextInt(variants.length)] : null;
        final unitPrice = pickedVariant != null
            ? menu.discountedPriceFor(pickedVariant.harga)
            : menu.hargaSetelahDiskon;
        final qty = rng.nextInt(100) < 75 ? 1 : 2;
        items.add(
          OrderItem(
            menuId: menu.menuId,
            namaMenu: menu.nama,
            hargaSatuan: unitPrice,
            qty: qty,
            doneQty: qty,
            cupSize: pickedVariant?.nama ?? '',
            sugarLevel: isDrink ? sugarOpts[rng.nextInt(sugarOpts.length)] : '-',
            iceLevel: isDrink ? iceOpts[rng.nextInt(iceOpts.length)] : '-',
          ),
        );
      }

      final isApp = rng.nextInt(100) < 35;
      final tipeOrder = isApp ? OrderType.appAndroid : OrderType.posWeb;
      final tipeLayanan =
          rng.nextBool() ? ServiceType.dineIn : ServiceType.takeaway;

      final methodRoll = rng.nextInt(100);
      final metodeBayar = methodRoll < 50
          ? PaymentMethod.tunai
          : methodRoll < 85
              ? PaymentMethod.qris
              : PaymentMethod.debit;

      final rawSubtotal =
          items.fold<double>(0, (sum, item) => sum + item.subtotal);
      double diskon = 0;
      String? promoName;
      if (isApp && rawSubtotal >= 40000 && rng.nextInt(100) < 40) {
        diskon = ((rawSubtotal * 0.15) / 500).round() * 500.0;
        if (diskon > 15000) diskon = 15000;
        promoName = 'Promo Mayra 15%';
      }

      final totals = OrderCalculator.calculateTotals(
        items: items,
        settings: settings,
        diskon: diskon,
      );
      final finalTotal = metodeBayar == PaymentMethod.tunai
          ? OrderCalculator.roundCashTotal(totals.totalHarga)
          : totals.totalHarga;
      final pembulatan = finalTotal - totals.totalHarga;

      double received = finalTotal;
      double change = 0;
      if (metodeBayar == PaymentMethod.tunai) {
        final suggestions = OrderCalculator.smartCashSuggestions(finalTotal);
        received = suggestions[rng.nextInt(math.min(2, suggestions.length))]
            .toDouble();
        change = OrderCalculator.calculateChange(
          totalHarga: finalTotal,
          uangDiterima: received,
        );
      }

      final dayKey =
          '${createdAt.year}-${createdAt.month.toString().padLeft(2, '0')}-${createdAt.day.toString().padLeft(2, '0')}';
      final nextQueue = (dailyQueue[dayKey] ?? 0) + 1;
      dailyQueue[dayKey] = nextQueue;
      final orderNumber = OrderCalculator.generateOrderNumber(
        createdAt,
        nextQueue + orderNumberOffset,
      );

      final String resolvedCustomerId;
      final String resolvedCustomerName;
      if (isApp && registeredCustomers.isNotEmpty) {
        final picked =
            registeredCustomers[rng.nextInt(registeredCustomers.length)];
        resolvedCustomerId = picked.uid;
        resolvedCustomerName = picked.nama;
      } else if (isApp) {
        resolvedCustomerId = 'cust_demo';
        resolvedCustomerName = guestNames[1 + rng.nextInt(guestNames.length - 1)];
      } else {
        resolvedCustomerId = '';
        resolvedCustomerName =
            '${guestNames[rng.nextInt(guestNames.length)]} (Guest)';
      }

      generated.add(
        OrderModel(
          orderId: 'sample_ord_${i + 1}',
          orderNumber: orderNumber,
          customerId: resolvedCustomerId,
          customerName: resolvedCustomerName,
          kasirId: staffUid,
          shiftId: '',
          tipeOrder: tipeOrder,
          tipeLayanan: tipeLayanan,
          items: items,
          subtotal: totals.subtotal,
          diskon: totals.diskon,
          pajak: totals.pajak,
          biayaLayanan: totals.biayaLayanan,
          pembulatan: pembulatan,
          totalHarga: finalTotal,
          metodeBayar: metodeBayar,
          uangDiterima: received,
          kembalian: change,
          statusBayar: PaymentStatus.lunas,
          statusPesanan: OrderStatus.selesai,
          promoName: promoName,
          createdAt: createdAt,
          updatedAt: createdAt.add(const Duration(minutes: 6)),
        ),
      );
    }

    return generated;
  }

  /// Writes [count] sample completed transactions into Firestore `orders`
  /// without touching inventory balances.
  Future<int> seedSampleOrders({
    int count = 100,
    List<MenuItemModel>? menuCatalog,
    List<AppUser>? customers,
    CafeSettings settings = const CafeSettings(),
    String staffUid = 'demo_staff',
  }) async {
    List<MenuItemModel> menus = menuCatalog ?? const [];
    if (menus.isEmpty) {
      final snap = await _firestore.collection('menus').get();
      menus = snap.docs
          .map((d) => MenuItemModel.fromMap(d.data(), id: d.id))
          .toList();
    }

    List<AppUser> resolvedCustomers = customers ?? const [];
    if (resolvedCustomers.isEmpty) {
      final userSnap = await _firestore
          .collection('users')
          .where('role', isEqualTo: UserRole.customer.value)
          .get();
      resolvedCustomers = userSnap.docs
          .map((d) => AppUser.fromMap(d.data(), id: d.id))
          .toList();
    }

    final existingSnap = await _firestore.collection('orders').get();
    final offset = 200 + existingSnap.docs.length;

    final samples = buildSampleOrders(
      count: count,
      menus: menus,
      customers: resolvedCustomers,
      settings: settings,
      staffUid: staffUid,
      orderNumberOffset: offset,
    );

    return _commitDocsInBatches<OrderModel>(
      _firestore.collection('orders'),
      samples,
      (docId, order) => OrderModel(
        orderId: docId,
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
        promoName: order.promoName,
        catatan: order.catatan,
        createdAt: order.createdAt,
        updatedAt: order.updatedAt,
      ).toMap(),
    );
  }

  /// Builds [count] synthetic registered customer profiles for QA and reporting.
  /// Guarantees unique phone numbers and emails (while names may repeat).
  static List<AppUser> buildSampleCustomers({
    int count = 100,
    DateTime? nowOverride,
    int seedOffset = 0,
    Iterable<AppUser> existingUsers = const [],
  }) {
    const firstNames = [
      'Adi',
      'Agus',
      'Alya',
      'Andi',
      'Anisa',
      'Arief',
      'Ayu',
      'Bagas',
      'Bayu',
      'Bima',
      'Citra',
      'Daffa',
      'Dewi',
      'Dian',
      'Dimas',
      'Eka',
      'Fajar',
      'Farhan',
      'Fitri',
      'Galih',
      'Gita',
      'Hana',
      'Hendra',
      'Ilham',
      'Indah',
      'Intan',
      'Kevin',
      'Laras',
      'Luthfi',
      'Maya',
      'Nabila',
      'Nadia',
      'Naufal',
      'Putri',
      'Rafi',
      'Rahma',
      'Raka',
      'Rani',
      'Ratu',
      'Reza',
      'Rina',
      'Rizky',
      'Salma',
      'Siti',
      'Tari',
      'Tiara',
      'Vina',
      'Wahyu',
      'Yogi',
      'Zahra',
    ];
    const lastNames = [
      'Pratama',
      'Wijaya',
      'Santoso',
      'Putri',
      'Ramadhan',
      'Kusuma',
      'Saputra',
      'Hidayat',
      'Nugroho',
      'Lestari',
      'Permata',
      'Anggraini',
      'Mahendra',
      'Setiawan',
      'Purnama',
      'Maharani',
      'Wibowo',
      'Kurniawan',
      'Fadillah',
      'Salsabila',
    ];
    const orgNames = [
      'Kantor Kelurahan',
      'Studio Desain',
      'Komunitas Lari',
      'Tim Event',
      'PT Karya Maju',
      'Reseller Kopi',
    ];
    const segments = [
      'Individu',
      'Individu',
      'Individu',
      'Kantor/Instansi',
      'Bazar/Event',
      'Reseller',
    ];

    final usedPhones = <String>{
      for (final u in existingUsers)
        if (AuthService.normalizePhone(u.whatsapp).isNotEmpty)
          AuthService.normalizePhone(u.whatsapp),
    };
    final usedEmails = <String>{
      for (final u in existingUsers)
        if (AuthService.normalizeEmail(u.email).isNotEmpty)
          AuthService.normalizeEmail(u.email),
    };

    final now = nowOverride ?? DateTime.now();
    final rng = math.Random(9001 + seedOffset);
    final result = <AppUser>[];
    int seq = seedOffset + 1;

    for (int i = 0; i < count; i++) {
      final seg = segments[i % segments.length];
      final numSuffix = seq;
      final String name;
      if (seg == 'Individu') {
        final fn = firstNames[i % firstNames.length];
        final ln = lastNames[(i * 7 + rng.nextInt(5)) % lastNames.length];
        name = '$fn $ln';
      } else {
        final prefix = orgNames[i % orgNames.length];
        name = '$prefix #$numSuffix';
      }

      final slug = name
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '.')
          .replaceAll(RegExp(r'^\.+|\.+$'), '');

      String email;
      int emailAttempt = numSuffix;
      do {
        email = '$slug.$emailAttempt@example.com';
        emailAttempt++;
      } while (!usedEmails.add(email));

      String phone;
      do {
        final phoneBody = (81200000000 + seq).toString().padLeft(11, '0');
        phone = '0$phoneBody';
        seq++;
      } while (!usedPhones.add(phone));

      final createdAt = now.subtract(Duration(days: rng.nextInt(120)));

      result.add(
        AppUser(
          uid: 'sample_cust_$numSuffix',
          nama: name,
          email: email,
          role: UserRole.customer,
          whatsapp: phone,
          customerSegment: seg,
          photoUrl: AppUser.pickRandomPhotoUrl('$name-$numSuffix'),
          isActive: true,
          isGuest: false,
          createdAt: createdAt,
        ),
      );
    }

    return result;
  }

  /// Writes [count] sample registered customer accounts into Firestore `users`.
  Future<int> seedSampleCustomers({int count = 100}) async {
    final existingSnap = await _firestore.collection('users').get();
    final existingUsers =
        existingSnap.docs.map((d) => AppUser.fromMap(d.data(), id: d.id)).toList();
    final samples = buildSampleCustomers(
      count: count,
      seedOffset: existingUsers.length,
      existingUsers: existingUsers,
    );
    return _commitDocsInBatches<AppUser>(
      _firestore.collection('users'),
      samples,
      (docId, user) => AppUser(
        uid: docId,
        nama: user.nama,
        email: user.email,
        role: user.role,
        whatsapp: user.whatsapp,
        customerSegment: user.customerSegment,
        photoUrl: user.photoUrl,
        isActive: user.isActive,
        isGuest: false,
        createdAt: user.createdAt,
      ).toMap(),
    );
  }

  /// Builds sample raw materials / inventory items for cafe HPP & stock testing.
  static List<InventoryItem> buildSampleInventory({
    DateTime? nowOverride,
    int seedOffset = 0,
  }) {
    final now = nowOverride ?? DateTime.now();
    const specs = <(String name, double stock, String unit, double min, double unitCost)>[
      ('Biji Kopi Espresso Arabica', 3000, 'gram', 600, 270),
      ('Biji Kopi House Blend', 2500, 'gram', 500, 230),
      ('Susu Segar UHT Full Cream', 15000, 'ml', 3000, 22),
      ('Oat Milk Barista Edition', 8000, 'ml', 2000, 38),
      ('Sirup Gula Aren Organik', 3000, 'ml', 500, 55),
      ('Sirup Vanilla Premium', 2000, 'ml', 400, 65),
      ('Sirup Hazelnut', 2000, 'ml', 400, 65),
      ('Saus Caramel & Butterscotch', 2000, 'ml', 400, 75),
      ('Bubuk Matcha Ceremonial', 1200, 'gram', 250, 380),
      ('Cokelat Bubuk Belgian', 1800, 'gram', 350, 190),
      ('Teh Hitam Ceylon & Earl Grey', 1000, 'gram', 200, 180),
      ('Konsentrat Yuzu & Lemon', 1800, 'ml', 350, 95),
      ('Whipping Cream & Foam Cheese', 2400, 'ml', 500, 85),
      ('Butter Croissant Beku', 60, 'pcs', 12, 9200),
      ('Donat Glaze & Bomboloni', 50, 'pcs', 10, 6800),
      ('Beras Putih Pulen', 10000, 'gram', 2000, 17),
      ('Fillet Ayam Katsu Marinasi', 55, 'pcs', 10, 11500),
      ('Daging Slice Beef Teriyaki', 4500, 'gram', 900, 140),
      ('Kentang Shoestring Frozen', 5000, 'gram', 1000, 48),
      ('Saus Mentai & Teriyaki', 2000, 'ml', 400, 60),
      ('Es Batu Kristal Food Grade', 20000, 'gram', 4000, 3),
      ('Cup Iced PET 16oz + Lid', 350, 'pcs', 75, 1150),
      ('Cup Hot Paper 12oz + Sleeve', 250, 'pcs', 50, 1300),
      ('Kotak Bento & Kantong Takeaway', 200, 'pcs', 40, 1600),
    ];

    return [
      for (int i = 0; i < specs.length; i++)
        InventoryItem(
          itemId: 'sample_inv_${seedOffset + i + 1}',
          namaBahan: specs[i].$1,
          stokSaatIni: specs[i].$2,
          satuan: specs[i].$3,
          batasMinimum: specs[i].$4,
          hargaPerSatuan: specs[i].$5,
          updatedAt: now,
        ),
    ];
  }

  /// Writes sample cafe raw ingredients into Firestore `inventory`.
  Future<int> seedSampleInventory() async {
    final existingSnap = await _firestore.collection('inventory').get();
    final items = buildSampleInventory(seedOffset: existingSnap.docs.length);
    return _commitDocsInBatches<InventoryItem>(
      _firestore.collection('inventory'),
      items,
      (docId, item) => InventoryItem(
        itemId: docId,
        namaBahan: item.namaBahan,
        stokSaatIni: item.stokSaatIni,
        satuan: item.satuan,
        batasMinimum: item.batasMinimum,
        hargaPerSatuan: item.hargaPerSatuan,
        updatedAt: item.updatedAt,
      ).toMap(),
    );
  }

  /// Builds realistic sample cafe menu products, linking recipes to matching [inventory] items.
  static List<MenuItemModel> buildSampleMenus({
    List<InventoryItem> inventory = const [],
    DateTime? nowOverride,
    int seedOffset = 0,
  }) {
    final now = nowOverride ?? DateTime.now();

    RecipeIngredient? findIng(List<String> keywords, double qty) {
      for (final item in inventory) {
        final lower = item.namaBahan.toLowerCase();
        if (keywords.any(lower.contains)) {
          return RecipeIngredient(
            inventoryItemId: item.itemId,
            namaBahan: item.namaBahan,
            jumlahPakai: qty,
          );
        }
      }
      return null;
    }

    List<RecipeIngredient> buildRecipe(List<(List<String>, double)> specs) {
      final list = <RecipeIngredient>[];
      for (final s in specs) {
        final found = findIng(s.$1, s.$2);
        if (found != null) list.add(found);
      }
      return list;
    }

    final defs = <(
      String name,
      String category,
      double price,
      String visualLabel,
      bool hasSize,
      double upcharge,
      double discountPercent,
      String desc,
      String imageUrl,
      List<(List<String>, double)> recipeSpecs,
    )>[
      (
        'Es Kopi Susu Gula Aren Signature',
        'Signature Mayra',
        23000,
        'Best Seller',
        true,
        5000,
        0,
        'Espresso arabica blend, susu creamy, dan gula aren organik.',
        'https://images.unsplash.com/photo-1461023058943-07fcbe16d735?auto=format&fit=crop&w=900&h=750&q=80',
        [(['kopi'], 18), (['susu'], 150), (['aren'], 25), (['16oz', 'iced'], 1)],
      ),
      (
        'Butterscotch Cheese Cream Latte',
        'Signature Mayra',
        28000,
        'Baru',
        true,
        5000,
        0,
        'Kopi susu lembut dengan saus butterscotch dan foam keju gurih.',
        'https://images.unsplash.com/photo-1517701550927-30cf4ba1dba5?auto=format&fit=crop&w=900&h=750&q=80',
        [(['kopi'], 18), (['susu'], 140), (['caramel', 'butterscotch'], 25), (['cheese', 'cream'], 25)],
      ),
      (
        'Oat Hazelnut Cold Brew',
        'Signature Mayra',
        29000,
        'Rekomendasi Barista',
        true,
        5000,
        10,
        'Seduhan kopi dingin berpadu oat milk lembut dan sirup hazelnut.',
        'https://images.unsplash.com/photo-1514432324607-a09d9b4aefdd?auto=format&fit=crop&w=900&h=750&q=80',
        [(['kopi'], 20), (['oat'], 150), (['hazelnut'], 20)],
      ),
      (
        'Kopi Pandan Aren Latte',
        'Signature Mayra',
        25000,
        '',
        true,
        5000,
        0,
        'Espresso seimbang dengan susu segar dan aroma pandan gula aren.',
        'https://images.unsplash.com/photo-1509042239860-f550ce710b93?auto=format&fit=crop&w=900&h=750&q=80',
        [(['kopi'], 18), (['susu'], 150), (['aren'], 20)],
      ),
      (
        'Iced Long Black Arabica',
        'Kopi Klasik',
        19000,
        '',
        true,
        4000,
        0,
        'Double shot espresso arabica segar tanpa pemanis tambahan.',
        'https://images.unsplash.com/photo-1514432324607-a09d9b4aefdd?auto=format&fit=crop&w=900&h=750&q=80',
        [(['kopi'], 18), (['es batu'], 120)],
      ),
      (
        'Hot Caffe Latte',
        'Kopi Klasik',
        24000,
        'Favorit',
        true,
        4000,
        0,
        'Single espresso dengan microfoam susu hangat yang halus.',
        'https://images.unsplash.com/photo-1534778101976-62847782c213?auto=format&fit=crop&w=900&h=750&q=80',
        [(['kopi'], 18), (['susu'], 180), (['12oz', 'hot'], 1)],
      ),
      (
        'Vanilla Cappuccino Iced',
        'Kopi Klasik',
        26000,
        '',
        true,
        5000,
        0,
        'Espresso, busa susu tebal, dan sentuhan sirup vanilla.',
        'https://images.unsplash.com/photo-1572442388796-11668a67e53d?auto=format&fit=crop&w=900&h=750&q=80',
        [(['kopi'], 18), (['susu'], 150), (['vanilla'], 20)],
      ),
      (
        'Caramel Macchiato Blend',
        'Kopi Klasik',
        27000,
        'Best Seller',
        true,
        5000,
        0,
        'Lapisan espresso dan susu dingin dengan caramel drizzle.',
        'https://images.unsplash.com/photo-1517701550927-30cf4ba1dba5?auto=format&fit=crop&w=900&h=750&q=80',
        [(['kopi'], 18), (['susu'], 160), (['caramel'], 25)],
      ),
      (
        'Ceremonial Matcha Latte',
        'Non-Kopi & Matcha',
        27000,
        'Best Seller',
        true,
        5000,
        0,
        'Matcha murni dikocok lembut bersama susu UHT dingin.',
        'https://images.unsplash.com/photo-1515823064-d6e0c04616a7?auto=format&fit=crop&w=900&h=750&q=80',
        [(['matcha'], 12), (['susu'], 180)],
      ),
      (
        'Belgian Dark Chocolate Iced',
        'Non-Kopi & Matcha',
        26000,
        'Favorit',
        true,
        5000,
        10,
        'Cokelat Belgia pekat manis pas, creamy dan menyegarkan.',
        'https://images.unsplash.com/photo-1542990253-0d0f5be5f0ed?auto=format&fit=crop&w=900&h=750&q=80',
        [(['cokelat'], 22), (['susu'], 170)],
      ),
      (
        'Yuzu Sparkle Honey Tea',
        'Non-Kopi & Matcha',
        22000,
        'Baru',
        true,
        4000,
        0,
        'Teh hitam Ceylon dipadukan konsentrat yuzu segar.',
        'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=900&h=750&q=80',
        [(['teh'], 8), (['yuzu'], 30)],
      ),
      (
        'Earl Grey Milk Tea',
        'Non-Kopi & Matcha',
        23000,
        '',
        true,
        4000,
        0,
        'Aroma bergamot teh Earl Grey dengan susu segar.',
        'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=900&h=750&q=80',
        [(['teh'], 10), (['susu'], 150)],
      ),
      (
        'Almond Butter Croissant',
        'Pastry & Snack',
        25000,
        'Favorit',
        false,
        0,
        0,
        'Croissant mentega renyah dipanggang hangat dengan taburan almond.',
        'https://images.unsplash.com/photo-1555507036-ab1f4038808a?auto=format&fit=crop&w=900&h=750&q=80',
        [(['croissant'], 1)],
      ),
      (
        'Bomboloni Vanilla Cream',
        'Pastry & Snack',
        18000,
        'Baru',
        false,
        0,
        0,
        'Donat empuk isi krim custard vanilla yang lembut.',
        'https://images.unsplash.com/photo-1551024601-bec78aea704b?auto=format&fit=crop&w=900&h=750&q=80',
        [(['donat'], 1)],
      ),
      (
        'Truffle French Fries',
        'Pastry & Snack',
        22000,
        '',
        false,
        0,
        0,
        'Kentang goreng renyah porsi berbagi dengan bumbu gurih.',
        'https://images.unsplash.com/photo-1573080496219-bb080dd4f877?auto=format&fit=crop&w=900&h=750&q=80',
        [(['kentang'], 200)],
      ),
      (
        'Cinnamon Sugar Puff',
        'Pastry & Snack',
        20000,
        '',
        false,
        0,
        0,
        'Pastry lapis manis aroma kayu manis, cocok teman ngopi.',
        'https://images.unsplash.com/photo-1509440159596-0249088772ff?auto=format&fit=crop&w=900&h=750&q=80',
        [(['croissant'], 1)],
      ),
      (
        'Chicken Katsu Mentai Rice',
        'Makanan Berat',
        36000,
        'Best Seller',
        false,
        0,
        0,
        'Nasi hangat dengan ayam katsu krispi dan saus mentai panggang.',
        'https://images.unsplash.com/photo-1569058242253-92a9c755a0ec?auto=format&fit=crop&w=900&h=750&q=80',
        [(['beras'], 180), (['katsu'], 1), (['mentai'], 30), (['bento'], 1)],
      ),
      (
        'Beef Teriyaki Donburi',
        'Makanan Berat',
        42000,
        'Rekomendasi Barista',
        false,
        0,
        0,
        'Irisan daging sapi tumis saus teriyaki gurih di atas nasi pulen.',
        'https://images.unsplash.com/photo-1546069901-ba9599a7e63c?auto=format&fit=crop&w=900&h=750&q=80',
        [(['beras'], 180), (['beef'], 110), (['mentai', 'teriyaki'], 25), (['bento'], 1)],
      ),
      (
        'Honey Soy Chicken Bowl',
        'Makanan Berat',
        34000,
        '',
        false,
        0,
        0,
        'Ayam krispi dengan saus kecap madu gurih dan nasi hangat.',
        'https://images.unsplash.com/photo-1512058564366-18510be2db19?auto=format&fit=crop&w=900&h=750&q=80',
        [(['beras'], 180), (['katsu'], 1)],
      ),
      (
        'Crispy Chicken Sambal Matah',
        'Makanan Berat',
        35000,
        'Favorit',
        false,
        0,
        0,
        'Ayam renyah dengan sambal matah segar khas Bali dan nasi pulen.',
        'https://images.unsplash.com/photo-1604908176997-125f25cc6f3d?auto=format&fit=crop&w=900&h=750&q=80',
        [(['beras'], 180), (['katsu'], 1), (['bento'], 1)],
      ),
    ];

    return [
      for (int i = 0; i < defs.length; i++)
        MenuItemModel(
          menuId: 'sample_menu_${seedOffset + i + 1}',
          nama: defs[i].$1,
          kategori: defs[i].$2,
          harga: defs[i].$3,
          labelVisual: defs[i].$4,
          hasSizeOption: defs[i].$5,
          largeUpcharge: defs[i].$6,
          diskonTipe: PromoType.persen,
          diskonNilai: defs[i].$7,
          customAddons:
              defs[i].$5 ? MenuAddonOption.defaultDrinkAddons : const [],
          deskripsi: defs[i].$8,
          gambarUrl: defs[i].$9,
          isAvailable: true,
          resep: buildRecipe(defs[i].$10),
          updatedAt: now,
        ),
    ];
  }

  /// Writes realistic sample cafe menu products into Firestore `menus`.
  /// Fetches existing `inventory` so recipe links populate HPP automatically.
  Future<int> seedSampleMenus({List<InventoryItem>? inventoryCatalog}) async {
    List<InventoryItem> inventory = inventoryCatalog ?? const [];
    if (inventory.isEmpty) {
      final invSnap = await _firestore.collection('inventory').get();
      inventory = invSnap.docs
          .map((d) => InventoryItem.fromMap(d.data(), id: d.id))
          .toList();
    }
    final menuSnap = await _firestore.collection('menus').get();
    final samples = buildSampleMenus(
      inventory: inventory,
      seedOffset: menuSnap.docs.length,
    );
    return _commitDocsInBatches<MenuItemModel>(
      _firestore.collection('menus'),
      samples,
      (docId, menu) => menu.copyWith(menuId: docId).toMap(),
    );
  }

  /// Builds realistic cafe promos for promotional banners & checkout testing.
  static List<PromoModel> buildSamplePromos({
    DateTime? nowOverride,
    int seedOffset = 0,
  }) {
    final now = nowOverride ?? DateTime.now();
    const defs = <(
      String name,
      String code,
      PromoType type,
      double value,
      double minSpend,
      double maxDiscount,
      String bannerUrl,
    )>[
      (
        'Promo Mayra Pagi 15%',
        'MAYRA15',
        PromoType.persen,
        15,
        30000,
        12000,
        'https://images.unsplash.com/photo-1510586909270-7b3ba37fd565?auto=format&fit=crop&w=1200&h=720&q=80',
      ),
      (
        'Potongan Hemat Rp 5.000',
        'HEMAT5K',
        PromoType.nominal,
        5000,
        40000,
        0,
        'https://images.unsplash.com/photo-1763647872237-c76e660cf38b?auto=format&fit=crop&w=1200&h=720&q=80',
      ),
      (
        'Diskon Signature 20%',
        'SIGNATURE20',
        PromoType.persen,
        20,
        50000,
        18000,
        'https://images.unsplash.com/photo-1461023058943-07fcbe16d735?auto=format&fit=crop&w=1200&h=720&q=80',
      ),
      (
        'Matcha Treat Rp 4.000',
        'MATCHA4K',
        PromoType.nominal,
        4000,
        32000,
        0,
        'https://images.unsplash.com/photo-1515823064-d6e0c04616a7?auto=format&fit=crop&w=1200&h=720&q=80',
      ),
      (
        'Ngopi Bareng 10%',
        'NGOPI10',
        PromoType.persen,
        10,
        25000,
        10000,
        'https://images.unsplash.com/photo-1509042239860-f550ce710b93?auto=format&fit=crop&w=1200&h=720&q=80',
      ),
      (
        'Hemat Ramean Rp 10.000',
        'RAME10K',
        PromoType.nominal,
        10000,
        85000,
        0,
        'https://images.unsplash.com/photo-1555507036-ab1f4038808a?auto=format&fit=crop&w=1200&h=720&q=80',
      ),
    ];

    return [
      for (int i = 0; i < defs.length; i++)
        PromoModel(
          promoId: 'sample_promo_${seedOffset + i + 1}',
          nama: defs[i].$1,
          kode: seedOffset == 0 ? defs[i].$2 : '${defs[i].$2}_${seedOffset + i + 1}',
          tipe: defs[i].$3,
          nilai: defs[i].$4,
          minBelanja: defs[i].$5,
          maksDiskon: defs[i].$6,
          bannerImageUrl: defs[i].$7,
          isActive: true,
          updatedAt: now,
        ),
    ];
  }

  /// Writes realistic sample promos into Firestore `promos`.
  Future<int> seedSamplePromos() async {
    final existingSnap = await _firestore.collection('promos').get();
    final samples = buildSamplePromos(seedOffset: existingSnap.docs.length);
    return _commitDocsInBatches<PromoModel>(
      _firestore.collection('promos'),
      samples,
      (docId, promo) => promo.copyWith(promoId: docId).toMap(),
    );
  }
}
