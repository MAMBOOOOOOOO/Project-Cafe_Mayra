import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/app_user.dart';
import '../models/cafe_settings.dart';
import '../models/customer_display_state.dart';
import '../models/enums.dart';
import '../models/inventory_item.dart';
import '../models/menu_item.dart';
import '../models/order_model.dart';
import '../utils/order_calculator.dart';
import 'auth_service.dart';
import 'inventory_repository.dart';
import 'settings_repository.dart';

class DebugResetResult {
  const DebugResetResult({
    this.deletedOrders = 0,
    this.deletedUsers = 0,
    this.resetDisplay = false,
    this.resetInventory = false,
    this.resetMenus = false,
    this.resetSettings = false,
  });

  final int deletedOrders;
  final int deletedUsers;
  final bool resetDisplay;
  final bool resetInventory;
  final bool resetMenus;
  final bool resetSettings;

  String toSummaryText() {
    final parts = <String>[];
    if (deletedOrders > 0) parts.add('$deletedOrders pesanan dihapus');
    if (deletedUsers > 0) parts.add('$deletedUsers data user dihapus');
    if (resetDisplay) parts.add('layar ke-2 direset');
    if (resetInventory) parts.add('stok dihapus');
    if (resetMenus) parts.add('menu dihapus');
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
    bool clearUsers = false,
    String? keepUid,
    bool resetCustomerDisplay = true,
    bool resetInventory = false,
    bool resetMenus = false,
    bool resetSettings = false,
  }) async {
    int deletedOrders = 0;
    int deletedUsers = 0;

    final tasks = <Future<void>>[];

    if (clearOrders) {
      tasks.add(_deleteCollection('orders').then((n) => deletedOrders = n));
      tasks.add(_deleteCollection('order_counters'));
    }

    if (clearUsers) {
      tasks.add(
        deleteAllCustomerUsers(keepUid: keepUid)
            .then((n) => deletedUsers = n),
      );
    }

    if (resetCustomerDisplay) {
      tasks.add(
        _firestore
            .collection('pos_display')
            .doc('active')
            .set(const CustomerDisplayState().toMap()),
      );
    }

    if (resetInventory) {
      tasks.add(_deleteCollection('inventory'));
      tasks.add(_deleteCollection('stock_logs'));
    }

    if (resetMenus) {
      tasks.add(_deleteCollection('menus'));
    }

    if (resetSettings) {
      tasks.add(
        SettingsRepository(firestore: _firestore)
            .saveSettings(const CafeSettings()),
      );
    }

    await Future.wait(tasks);

    return DebugResetResult(
      deletedOrders: deletedOrders,
      deletedUsers: deletedUsers,
      resetDisplay: resetCustomerDisplay,
      resetInventory: resetInventory,
      resetMenus: resetMenus,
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

  Future<int> _countCollection(String collectionPath) async {
    final agg = await _firestore.collection(collectionPath).count().get();
    return agg.count ?? 0;
  }

  Future<int> _deleteCollection(String collectionPath) async {
    final snap = await _firestore.collection(collectionPath).get();
    return _deleteDocs(snap.docs);
  }

  Future<int> _deleteDocs(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) async {
    if (docs.isEmpty) return 0;

    // Firestore batches are capped at 500 operations; commit chunks concurrently.
    const chunkSize = 400;
    final commits = <Future<void>>[];
    for (int i = 0; i < docs.length; i += chunkSize) {
      final batch = _firestore.batch();
      final end = (i + chunkSize < docs.length) ? i + chunkSize : docs.length;
      for (int j = i; j < end; j++) {
        batch.delete(docs[j].reference);
      }
      commits.add(batch.commit());
    }
    await Future.wait(commits);
    return docs.length;
  }

  /// Commits [items] to [collection] using Firestore batches (<= 400 ops/batch).
  Future<int> _commitDocsInBatches<T>(
    CollectionReference<Map<String, dynamic>> collection,
    List<T> items,
    Map<String, dynamic> Function(String docId, T item) toPayload,
  ) async {
    if (items.isEmpty) return 0;
    const chunkSize = 400;
    final commits = <Future<void>>[];
    for (int i = 0; i < items.length; i += chunkSize) {
      final batch = _firestore.batch();
      final end = (i + chunkSize < items.length) ? i + chunkSize : items.length;
      for (int j = i; j < end; j++) {
        final docRef = collection.doc();
        batch.set(docRef, toPayload(docRef.id, items[j]));
      }
      commits.add(batch.commit());
    }
    await Future.wait(commits);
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
    final branches = settings.resolveBranches();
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

      // Distribute across all configured branches (65% primary, 35% secondary)
      final String orderBranchId;
      if (branches.length <= 1) {
        orderBranchId = settings.primaryBranchId;
      } else if (rng.nextInt(100) < 65) {
        orderBranchId = branches.first.branchId;
      } else {
        orderBranchId =
            branches[1 + rng.nextInt(branches.length - 1)].branchId;
      }

      final itemCount = 1 + rng.nextInt(3);
      final items = <OrderItem>[];
      for (int j = 0; j < itemCount; j++) {
        final pickIdx = rng.nextInt(100) < 55
            ? rng.nextInt(math.min(4, catalog.length))
            : rng.nextInt(catalog.length);
        final menu = catalog[pickIdx];
        final isDrink = settings.menuUsesDrinkOptions(menu);
        final variants = menu.effectiveVariants(isDrink: isDrink);
        final pickedVariant =
            variants.isNotEmpty ? variants[rng.nextInt(variants.length)] : null;
        final basePrice = pickedVariant != null
            ? menu.discountedPriceFor(pickedVariant.harga)
            : menu.hargaSetelahDiskon;

        final selectedAddons = <String>[];
        double addonsExtra = 0;
        final activeGroups = settings.resolveAddonGroupsForMenu(menu);
        for (final g in activeGroups) {
          if (g.options.isEmpty) continue;
          if (!g.allowMultiple) {
            if (g.isRequired || rng.nextInt(100) < 60) {
              final opt = g.options[rng.nextInt(g.options.length)];
              selectedAddons.add(g.selectionLabelFor(opt));
              addonsExtra += opt.harga;
            }
          } else if (rng.nextInt(100) < 35) {
            final opt = g.options[rng.nextInt(g.options.length)];
            selectedAddons.add(g.selectionLabelFor(opt));
            addonsExtra += opt.harga;
          }
        }
        final standaloneAddons = settings.resolveAddonsForMenu(menu);
        if (standaloneAddons.isNotEmpty && rng.nextInt(100) < 30) {
          final opt = standaloneAddons[rng.nextInt(standaloneAddons.length)];
          selectedAddons.add(opt.nama);
          addonsExtra += opt.harga;
        }

        final unitPrice = basePrice + addonsExtra;
        final qty = rng.nextInt(100) < 75 ? 1 : 2;
        items.add(
          OrderItem(
            menuId: menu.menuId,
            namaMenu: menu.nama,
            hargaSatuan: unitPrice,
            qty: qty,
            doneQty: qty,
            cupSize: pickedVariant?.nama ?? '',
            sugarLevel: '-',
            iceLevel: '-',
            selectedAddons: selectedAddons,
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
          branchId: orderBranchId,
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
    List<AppUser> resolvedCustomers = customers ?? const [];
    CafeSettings effectiveSettings = settings;
    int existingOrderCount = 0;

    await Future.wait([
      if (menus.isEmpty)
        _firestore.collection('menus').get().then((snap) {
          menus = snap.docs
              .map((d) => MenuItemModel.fromMap(d.data(), id: d.id))
              .toList();
        }),
      if (resolvedCustomers.isEmpty)
        _firestore
            .collection('users')
            .where('role', isEqualTo: UserRole.customer.value)
            .limit(250)
            .get()
            .then((userSnap) {
          resolvedCustomers = userSnap.docs
              .map((d) => AppUser.fromMap(d.data(), id: d.id))
              .toList();
        }),
      if (effectiveSettings.addonGroups.isEmpty)
        SettingsRepository(firestore: _firestore).fetchSettings().then((s) {
          effectiveSettings = s;
        }),
      _countCollection('orders').then((n) => existingOrderCount = n),
    ]);

    final offset = 200 + existingOrderCount;

    final samples = buildSampleOrders(
      count: count,
      menus: menus,
      customers: resolvedCustomers,
      settings: effectiveSettings,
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
    const specs = <(
      String name,
      String brand,
      InventoryCategory category,
      double stock,
      String unit,
      double min,
      double brandQty,
      double brandPrice,
    )>[
      ('Biji Kopi Espresso Arabica', 'Otten Coffee', InventoryCategory.bahanBaku, 3000, 'gram', 600, 1000, 270000),
      ('Biji Kopi House Blend', 'Toffin Roastery', InventoryCategory.bahanBaku, 2500, 'gram', 500, 1000, 230000),
      ('Susu Segar UHT Full Cream', 'Greenfields', InventoryCategory.bahanBaku, 15000, 'ml', 3000, 1000, 22000),
      ('Oat Milk Barista Edition', 'Oatside', InventoryCategory.bahanBaku, 8000, 'ml', 2000, 1000, 38000),
      ('Sirup Gula Aren Organik', 'JavaGula', InventoryCategory.bahanBaku, 3000, 'ml', 500, 1000, 55000),
      ('Sirup Vanilla Premium', 'Monin', InventoryCategory.bahanBaku, 2000, 'ml', 400, 1000, 65000),
      ('Sirup Hazelnut', 'Dripp', InventoryCategory.bahanBaku, 2000, 'ml', 400, 760, 49400),
      ('Saus Caramel & Butterscotch', 'Davinci', InventoryCategory.bahanBaku, 2000, 'ml', 400, 2000, 150000),
      ('Bubuk Matcha Ceremonial', 'Uji Matcha', InventoryCategory.bahanBaku, 1200, 'gram', 250, 500, 190000),
      ('Cokelat Bubuk Belgian', 'Callebaut', InventoryCategory.bahanBaku, 1800, 'gram', 350, 1000, 190000),
      ('Teh Hitam Ceylon & Earl Grey', 'Dilmah', InventoryCategory.bahanBaku, 1000, 'gram', 200, 500, 90000),
      ('Konsentrat Yuzu & Lemon', 'Sunquick', InventoryCategory.bahanBaku, 1800, 'ml', 350, 840, 79800),
      ('Whipping Cream & Foam Cheese', "Rich's", InventoryCategory.bahanBaku, 2400, 'ml', 500, 1000, 85000),
      ('Butter Croissant Beku', 'Elle & Vire', InventoryCategory.bahanBaku, 60, 'pcs', 12, 20, 184000),
      ('Donat Glaze & Bomboloni', 'RichCreme Bakery', InventoryCategory.bahanBaku, 50, 'pcs', 10, 25, 170000),
      ('Beras Putih Pulen', 'Sania', InventoryCategory.bahanBaku, 10000, 'gram', 2000, 5000, 85000),
      ('Fillet Ayam Katsu Marinasi', 'So Good', InventoryCategory.bahanBaku, 55, 'pcs', 10, 10, 115000),
      ('Daging Slice Beef Teriyaki', 'BeefShop', InventoryCategory.bahanBaku, 4500, 'gram', 900, 1000, 140000),
      ('Kentang Shoestring Frozen', 'McCain', InventoryCategory.bahanBaku, 5000, 'gram', 1000, 2500, 120000),
      ('Saus Mentai & Teriyaki', 'Kewpie & Kikkoman', InventoryCategory.bahanBaku, 2000, 'ml', 400, 1000, 60000),
      ('Es Batu Kristal Food Grade', 'Kristal Ice', InventoryCategory.bahanBaku, 20000, 'gram', 4000, 10000, 30000),
      ('Air Mineral Galon (Panas/Dingin)', 'Aqua', InventoryCategory.bahanBaku, 38000, 'ml', 5000, 19000, 19000),
      ('Cup Iced PET 16oz + Lid', 'Starindo Pack', InventoryCategory.kemasan, 350, 'pcs', 75, 50, 57500),
      ('Cup Iced PET 18oz Medium + Lid', 'Starindo Pack', InventoryCategory.kemasan, 300, 'pcs', 60, 50, 65000),
      ('Cup Iced PET 22oz Large + Lid', 'Starindo Pack', InventoryCategory.kemasan, 250, 'pcs', 50, 50, 72500),
      ('Cup Hot Paper 12oz + Sleeve', 'Starindo Pack', InventoryCategory.kemasan, 250, 'pcs', 50, 50, 65000),
      ('Cup Hot Paper 16oz Large + Sleeve', 'Starindo Pack', InventoryCategory.kemasan, 220, 'pcs', 45, 50, 75000),
      ('Paper Bowl 650ml + Lid', 'EcoPack', InventoryCategory.kemasan, 180, 'pcs', 40, 50, 85000),
      ('Kotak Bento & Kantong Takeaway', 'EcoPack', InventoryCategory.kemasan, 200, 'pcs', 40, 50, 80000),
      ('Telur Ayam (Telur Mata Sapi)', 'Farm Fresh', InventoryCategory.bahanBaku, 60, 'pcs', 12, 15, 33000),
      ('Keju Cheddar & Saus Tambahan', 'Kraft & Heinz', InventoryCategory.bahanBaku, 1000, 'gram', 200, 1000, 95000),
    ];

    return [
      for (int i = 0; i < specs.length; i++)
        InventoryItem(
          itemId: 'sample_inv_${seedOffset + i + 1}',
          namaBahan: specs[i].$1,
          namaBrand: specs[i].$2,
          kategori: specs[i].$3,
          stokSaatIni: specs[i].$4,
          satuan: specs[i].$5,
          batasMinimum: specs[i].$6,
          isiPerBrand: specs[i].$7,
          hargaBeliPerBrand: specs[i].$8,
          hargaPerSatuan: InventoryItem.calculateUnitCost(
            brandPrice: specs[i].$8,
            brandQuantity: specs[i].$7,
          ),
          updatedAt: now,
        ),
    ];
  }

  /// Writes sample cafe raw ingredients into Firestore `inventory`.
  Future<int> seedSampleInventory() async {
    final existingCount = await _countCollection('inventory');
    final items = buildSampleInventory(seedOffset: existingCount);
    return _commitDocsInBatches<InventoryItem>(
      _firestore.collection('inventory'),
      items,
      (docId, item) => InventoryItem(
        itemId: docId,
        namaBahan: item.namaBahan,
        namaBrand: item.namaBrand,
        kategori: item.kategori,
        stokSaatIni: item.stokSaatIni,
        satuan: item.satuan,
        batasMinimum: item.batasMinimum,
        hargaBeliPerBrand: item.hargaBeliPerBrand,
        isiPerBrand: item.isiPerBrand,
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

    InventoryItem? findInv(List<String> keywords) {
      for (final item in inventory) {
        final lower = item.namaBahan.toLowerCase();
        if (keywords.any(lower.contains)) return item;
      }
      return null;
    }

    RecipeIngredient? findIng(List<String> keywords, double qty) {
      final found = findInv(keywords);
      if (found == null) return null;
      return RecipeIngredient(
        inventoryItemId: found.itemId,
        namaBahan: found.namaBahan,
        jumlahPakai: qty,
      );
    }

    List<RecipeIngredient> buildRecipe(List<(List<String>, double)> specs) {
      final list = <RecipeIngredient>[];
      for (final s in specs) {
        final found = findIng(s.$1, s.$2);
        if (found != null) list.add(found);
      }
      return list;
    }

    final cupIced16 = findInv(const ['16oz', 'iced pet 16']);
    final cupIced18 = findInv(const ['18oz', 'medium']);
    final cupIced22 = findInv(const ['22oz', 'iced pet 22']);
    final cupHot12 = findInv(const ['12oz', 'hot paper 12']);
    final cupHot16 = findInv(const ['hot paper 16', '16oz large']);
    final paperBowl = findInv(const ['paper bowl', 'bowl']);
    final kotakBento = findInv(const ['kotak bento', 'bento']);
    final esBatu = findInv(const ['es batu']);

    List<RecipeIngredient> buildExtraRecipe(
      List<RecipeIngredient> baseRecipe,
      double ratio,
    ) {
      if (baseRecipe.isEmpty || ratio <= 0) return const [];
      final extras = <RecipeIngredient>[];
      for (final ing in baseRecipe) {
        if (ing.inventoryItemId.trim().isEmpty || ing.jumlahPakai <= 0) {
          continue;
        }
        final raw = ing.jumlahPakai * ratio;
        final double rounded;
        if (raw >= 20) {
          rounded = (raw / 5).round() * 5.0;
        } else if (raw >= 1) {
          rounded = raw.roundToDouble();
        } else {
          rounded = ((raw * 10).round() / 10.0).clamp(0.1, 1.0);
        }
        if (rounded > 0) {
          extras.add(
            RecipeIngredient(
              inventoryItemId: ing.inventoryItemId,
              namaBahan: ing.namaBahan,
              jumlahPakai: rounded,
            ),
          );
        }
      }
      return extras;
    }

    List<MenuVariantOption>? buildCupVariants({
      required String name,
      required bool hasSize,
      required double price,
      required double upcharge,
      required List<RecipeIngredient> baseRecipe,
    }) {
      if (!hasSize) return null;
      final lower = name.toLowerCase();
      if (lower.contains('hot')) {
        final largeHotCup = cupHot16 ?? cupHot12;
        return [
          MenuVariantOption(
            nama: 'Regular',
            harga: price,
            dineInPackagingInventoryItemId: cupHot12?.itemId ?? '',
            dineInPackagingNamaBahan: cupHot12?.namaBahan ?? '',
            dineInPackagingQty: 1,
            takeawayPackagingInventoryItemId: cupHot12?.itemId ?? '',
            takeawayPackagingNamaBahan: cupHot12?.namaBahan ?? '',
            takeawayPackagingQty: 1,
          ),
          MenuVariantOption(
            nama: 'Large',
            harga: price + upcharge,
            dineInPackagingInventoryItemId: largeHotCup?.itemId ?? '',
            dineInPackagingNamaBahan: largeHotCup?.namaBahan ?? '',
            dineInPackagingQty: 1,
            takeawayPackagingInventoryItemId: largeHotCup?.itemId ?? '',
            takeawayPackagingNamaBahan: largeHotCup?.namaBahan ?? '',
            takeawayPackagingQty: 1,
            extraResep: buildExtraRecipe(baseRecipe, 0.4),
          ),
        ];
      }
      final mediumCup = cupIced18 ?? cupIced16;
      final largeCup = cupIced22 ?? cupIced18 ?? cupIced16;
      final mediumUpcharge = ((upcharge * 0.5) / 500).round() * 500.0;
      return [
        MenuVariantOption(
          nama: 'Regular',
          harga: price,
          dineInPackagingInventoryItemId: cupIced16?.itemId ?? '',
          dineInPackagingNamaBahan: cupIced16?.namaBahan ?? '',
          dineInPackagingQty: 1,
          takeawayPackagingInventoryItemId: cupIced16?.itemId ?? '',
          takeawayPackagingNamaBahan: cupIced16?.namaBahan ?? '',
          takeawayPackagingQty: 1,
        ),
        MenuVariantOption(
          nama: 'Medium',
          harga: price + (mediumUpcharge > 0 ? mediumUpcharge : 2500),
          dineInPackagingInventoryItemId: mediumCup?.itemId ?? '',
          dineInPackagingNamaBahan: mediumCup?.namaBahan ?? '',
          dineInPackagingQty: 1,
          takeawayPackagingInventoryItemId: mediumCup?.itemId ?? '',
          takeawayPackagingNamaBahan: mediumCup?.namaBahan ?? '',
          takeawayPackagingQty: 1,
          extraResep: buildExtraRecipe(baseRecipe, 0.25),
        ),
        MenuVariantOption(
          nama: 'Large',
          harga: price + upcharge,
          dineInPackagingInventoryItemId: largeCup?.itemId ?? '',
          dineInPackagingNamaBahan: largeCup?.namaBahan ?? '',
          dineInPackagingQty: 1,
          takeawayPackagingInventoryItemId: largeCup?.itemId ?? '',
          takeawayPackagingNamaBahan: largeCup?.namaBahan ?? '',
          takeawayPackagingQty: 1,
          extraResep: buildExtraRecipe(baseRecipe, 0.5),
        ),
      ];
    }

    final defs = <(
      String name,
      List<String> categories,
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
        ['Signature Mayra', 'Kopi Klasik'],
        23000,
        'Best Seller',
        true,
        5000,
        0,
        'Espresso arabica blend, susu creamy, dan gula aren organik.',
        'https://images.unsplash.com/photo-1461023058943-07fcbe16d735?auto=format&fit=crop&w=900&h=750&q=80',
        [(['kopi'], 18), (['susu'], 150), (['aren'], 25)],
      ),
      (
        'Butterscotch Cheese Cream Latte',
        ['Signature Mayra'],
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
        ['Signature Mayra', 'Kopi Klasik'],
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
        ['Signature Mayra'],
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
        'Americano Espresso',
        ['Kopi Klasik', 'Signature Mayra'],
        19000,
        'Favorit',
        true,
        4000,
        0,
        'Double shot espresso arabica segar dengan air mineral panas atau dingin.',
        'https://images.unsplash.com/photo-1514432324607-a09d9b4aefdd?auto=format&fit=crop&w=900&h=750&q=80',
        [(['kopi'], 16), (['air mineral', 'air'], 150), (['es batu'], 100)],
      ),
      (
        'Hot Caffe Latte',
        ['Kopi Klasik'],
        24000,
        'Favorit',
        true,
        4000,
        0,
        'Single espresso dengan microfoam susu hangat yang halus.',
        'https://images.unsplash.com/photo-1534778101976-62847782c213?auto=format&fit=crop&w=900&h=750&q=80',
        [(['kopi'], 18), (['susu'], 180)],
      ),
      (
        'Vanilla Cappuccino Iced',
        ['Kopi Klasik'],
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
        ['Kopi Klasik'],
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
        ['Non-Kopi & Matcha'],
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
        ['Non-Kopi & Matcha'],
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
        ['Non-Kopi & Matcha'],
        22000,
        'Baru',
        true,
        4000,
        0,
        'Teh hitam Ceylon dipadukan konsentrat yuzu segar.',
        'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=900&h=750&q=80',
        [(['teh'], 8), (['yuzu'], 30), (['air mineral', 'air'], 150)],
      ),
      (
        'Earl Grey Milk Tea',
        ['Non-Kopi & Matcha'],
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
        ['Pastry & Snack'],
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
        ['Pastry & Snack'],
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
        ['Pastry & Snack'],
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
        ['Pastry & Snack'],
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
        ['Makanan Berat'],
        36000,
        'Best Seller',
        false,
        0,
        0,
        'Nasi hangat dengan ayam katsu krispi dan saus mentai panggang.',
        'https://images.unsplash.com/photo-1569058242253-92a9c755a0ec?auto=format&fit=crop&w=900&h=750&q=80',
        [(['beras'], 180), (['katsu'], 1), (['mentai'], 30)],
      ),
      (
        'Beef Teriyaki Donburi',
        ['Makanan Berat'],
        42000,
        'Rekomendasi Barista',
        false,
        0,
        0,
        'Irisan daging sapi tumis saus teriyaki gurih di atas nasi pulen.',
        'https://images.unsplash.com/photo-1546069901-ba9599a7e63c?auto=format&fit=crop&w=900&h=750&q=80',
        [(['beras'], 180), (['beef'], 110), (['mentai', 'teriyaki'], 25)],
      ),
      (
        'Honey Soy Chicken Bowl',
        ['Makanan Berat'],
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
        ['Makanan Berat'],
        35000,
        'Favorit',
        false,
        0,
        0,
        'Ayam renyah dengan sambal matah segar khas Bali dan nasi pulen.',
        'https://images.unsplash.com/photo-1604908176997-125f25cc6f3d?auto=format&fit=crop&w=900&h=750&q=80',
        [(['beras'], 180), (['katsu'], 1)],
      ),
      (
        'Paket Bundling Kopi Susu + Katsu Bowl',
        ['Paket Bundling', 'Signature Mayra'],
        48000,
        'Best Seller',
        false,
        0,
        10,
        'Paket hemat Es Kopi Susu Mayra 16oz + Chicken Katsu Rice Bowl lengkap (paket tetap tanpa custom add-on).',
        'https://images.unsplash.com/photo-1504674900247-0877df9cc836?auto=format&fit=crop&w=900&h=750&q=80',
        [
          (['kopi'], 18),
          (['susu uht'], 150),
          (['gula aren'], 20),
          (['beras'], 180),
          (['katsu'], 1),
        ],
      ),
    ];

    return [
      for (int i = 0; i < defs.length; i++)
        () {
          final isBundling =
              defs[i].$2.any((c) => c.toLowerCase().contains('bundling'));
          final isFoodBowl =
              defs[i].$2.any((c) => c.toLowerCase().contains('makanan'));
          final isPastrySnack = defs[i].$2.any(
            (c) =>
                c.toLowerCase().contains('pastry') ||
                c.toLowerCase().contains('snack'),
          );
          final builtRecipe = buildRecipe(defs[i].$10);
          final takeawayPack = (isFoodBowl || isBundling)
              ? paperBowl
              : (isPastrySnack ? kotakBento : null);
          final builtVariants = buildCupVariants(
            name: defs[i].$1,
            hasSize: defs[i].$5,
            price: defs[i].$3,
            upcharge: defs[i].$6,
            baseRecipe: builtRecipe,
          );
          final effectiveVariants = builtVariants ??
              (takeawayPack != null
                  ? [
                      MenuVariantOption(
                        nama: 'Regular',
                        harga: defs[i].$3,
                        dineInPackagingInventoryItemId:
                            isBundling ? (cupIced16?.itemId ?? '') : '',
                        dineInPackagingNamaBahan:
                            isBundling ? (cupIced16?.namaBahan ?? '') : '',
                        dineInPackagingQty: 1,
                        takeawayPackagingInventoryItemId: takeawayPack.itemId,
                        takeawayPackagingNamaBahan: takeawayPack.namaBahan,
                        takeawayPackagingQty: 1,
                      ),
                    ]
                  : null);
          final isHotOnly = defs[i].$1.toLowerCase().contains('hot');
          final requiredGroups = (!isBundling && defs[i].$5)
              ? [
                  AddonGroupTemplate(
                    groupId: 'req_temperatur',
                    judul: 'Temperatur',
                    allowMultiple: false,
                    isRequired: true,
                    showAtTop: true,
                    options: isHotOnly
                        ? const [MenuAddonOption(nama: 'Hot', harga: 0)]
                        : [
                            MenuAddonOption(
                              nama: 'Ice',
                              harga: 0,
                              inventoryItemId: esBatu?.itemId ?? '',
                              namaBahan: esBatu?.namaBahan ?? '',
                              jumlahPakai: esBatu != null ? 100 : 0,
                            ),
                            const MenuAddonOption(nama: 'Hot', harga: 0),
                          ],
                  ),
                ]
              : const <AddonGroupTemplate>[];
          final addonGroupIds = isBundling
              ? const <String>[]
              : (defs[i].$5
                  ? const ['grp_gula', 'grp_topping_minuman']
                  : (isFoodBowl
                      ? const ['grp_topping_makanan']
                      : const <String>[]));
          return MenuItemModel(
            menuId: 'sample_menu_${seedOffset + i + 1}',
            nama: defs[i].$1,
            kategori: defs[i].$2.first,
            kategoriList: defs[i].$2,
            harga: defs[i].$3,
            labelVisual: defs[i].$4,
            hasSizeOption: defs[i].$5,
            largeUpcharge: defs[i].$6,
            variants: effectiveVariants,
            requiredGroups: requiredGroups,
            diskonTipe: PromoType.persen,
            diskonNilai: defs[i].$7,
            addonGroupIds: addonGroupIds,
            customAddons: const [],
            deskripsi: defs[i].$8,
            gambarUrl: defs[i].$9,
            isAvailable: true,
            resep: builtRecipe,
            takeawayPackagingInventoryItemId: '',
            takeawayPackagingNamaBahan: '',
            takeawayPackagingQty: 1,
            updatedAt: now,
          );
        }(),
    ];
  }

  /// Links drink add-on templates (including Gula & Es Batu) to matching [inventory] items.
  static List<MenuAddonOption> buildLinkedDrinkAddons(
    List<InventoryItem> inventory,
  ) {
    InventoryItem? findInv(List<String> keys) {
      for (final item in inventory) {
        final lower = item.namaBahan.toLowerCase();
        if (keys.any(lower.contains)) return item;
      }
      return null;
    }

    final gula = findInv(const ['gula', 'sirup gula']);
    final esBatu = findInv(const ['es batu']);
    final kopi = findInv(const ['espresso', 'kopi']);
    final oat = findInv(const ['oat']);
    final cream = findInv(const ['cheese', 'cream']);
    final caramel = findInv(const ['caramel']);

    return [
      MenuAddonOption(
        nama: 'Gula',
        harga: 0,
        inventoryItemId: gula?.itemId ?? '',
        namaBahan: gula?.namaBahan ?? '',
        jumlahPakai: gula != null ? 15 : 0,
      ),
      MenuAddonOption(
        nama: 'Es Batu',
        harga: 0,
        inventoryItemId: esBatu?.itemId ?? '',
        namaBahan: esBatu?.namaBahan ?? '',
        jumlahPakai: esBatu != null ? 100 : 0,
      ),
      MenuAddonOption(
        nama: 'Extra Espresso Shot',
        harga: 5000,
        inventoryItemId: kopi?.itemId ?? '',
        namaBahan: kopi?.namaBahan ?? '',
        jumlahPakai: kopi != null ? 18 : 0,
      ),
      MenuAddonOption(
        nama: 'Oat Milk',
        harga: 7000,
        inventoryItemId: oat?.itemId ?? '',
        namaBahan: oat?.namaBahan ?? '',
        jumlahPakai: oat != null ? 60 : 0,
      ),
      MenuAddonOption(
        nama: 'Cheese Foam',
        harga: 4000,
        inventoryItemId: cream?.itemId ?? '',
        namaBahan: cream?.namaBahan ?? '',
        jumlahPakai: cream != null ? 30 : 0,
      ),
      MenuAddonOption(
        nama: 'Caramel Drizzle',
        harga: 4000,
        inventoryItemId: caramel?.itemId ?? '',
        namaBahan: caramel?.namaBahan ?? '',
        jumlahPakai: caramel != null ? 20 : 0,
      ),
    ];
  }

  /// Links food add-on templates to matching [inventory] items.
  static List<MenuAddonOption> buildLinkedFoodAddons(
    List<InventoryItem> inventory,
  ) {
    InventoryItem? findInv(List<String> keys) {
      for (final item in inventory) {
        final lower = item.namaBahan.toLowerCase();
        if (keys.any(lower.contains)) return item;
      }
      return null;
    }

    final telur = findInv(const ['telur']);
    final keju = findInv(const ['keju']);

    return [
      MenuAddonOption(
        nama: 'Telur Mata Sapi',
        harga: 5000,
        inventoryItemId: telur?.itemId ?? '',
        namaBahan: telur?.namaBahan ?? '',
        jumlahPakai: telur != null ? 1 : 0,
      ),
      MenuAddonOption(
        nama: 'Extra Keju / Saus',
        harga: 4000,
        inventoryItemId: keju?.itemId ?? '',
        namaBahan: keju?.namaBahan ?? '',
        jumlahPakai: keju != null ? 25 : 0,
      ),
    ];
  }

  /// Builds reusable Add-On Group Templates (`Level Gula`, `Level Es`,
  /// `Topping Minuman`, `Topping Makanan`) linked to [inventory].
  static List<AddonGroupTemplate> buildLinkedAddonGroups(
    List<InventoryItem> inventory,
  ) {
    InventoryItem? findInv(List<String> keys) {
      for (final item in inventory) {
        final lower = item.namaBahan.toLowerCase();
        if (keys.any(lower.contains)) return item;
      }
      return null;
    }

    final gula = findInv(const ['gula', 'sirup gula']);
    final esBatu = findInv(const ['es batu']);
    final kopi = findInv(const ['espresso', 'kopi']);
    final oat = findInv(const ['oat']);
    final cream = findInv(const ['cheese', 'cream']);
    final caramel = findInv(const ['caramel']);
    final telur = findInv(const ['telur']);
    final keju = findInv(const ['keju']);

    return [
      AddonGroupTemplate(
        groupId: 'grp_gula',
        judul: 'Level Gula',
        allowMultiple: false,
        isRequired: true,
        options: [
          MenuAddonOption(
            nama: 'Normal',
            harga: 0,
            inventoryItemId: gula?.itemId ?? '',
            namaBahan: gula?.namaBahan ?? '',
            jumlahPakai: gula != null ? 15 : 0,
          ),
          MenuAddonOption(
            nama: 'Less Sugar',
            harga: 0,
            inventoryItemId: gula?.itemId ?? '',
            namaBahan: gula?.namaBahan ?? '',
            jumlahPakai: gula != null ? 8 : 0,
          ),
          const MenuAddonOption(nama: 'No Sugar', harga: 0),
          MenuAddonOption(
            nama: 'Extra Sugar',
            harga: 2000,
            inventoryItemId: gula?.itemId ?? '',
            namaBahan: gula?.namaBahan ?? '',
            jumlahPakai: gula != null ? 25 : 0,
          ),
        ],
      ),
      AddonGroupTemplate(
        groupId: 'grp_es',
        judul: 'Level Es',
        allowMultiple: false,
        isRequired: false,
        options: [
          MenuAddonOption(
            nama: 'Normal Ice',
            harga: 0,
            inventoryItemId: esBatu?.itemId ?? '',
            namaBahan: esBatu?.namaBahan ?? '',
            jumlahPakai: esBatu != null ? 100 : 0,
          ),
          MenuAddonOption(
            nama: 'Less Ice',
            harga: 0,
            inventoryItemId: esBatu?.itemId ?? '',
            namaBahan: esBatu?.namaBahan ?? '',
            jumlahPakai: esBatu != null ? 50 : 0,
          ),
          const MenuAddonOption(nama: 'No Ice', harga: 0),
        ],
      ),
      AddonGroupTemplate(
        groupId: 'grp_topping_minuman',
        judul: 'Topping Minuman',
        allowMultiple: true,
        isRequired: false,
        options: [
          MenuAddonOption(
            nama: 'Extra Espresso Shot',
            harga: 5000,
            inventoryItemId: kopi?.itemId ?? '',
            namaBahan: kopi?.namaBahan ?? '',
            jumlahPakai: kopi != null ? 18 : 0,
          ),
          MenuAddonOption(
            nama: 'Oat Milk',
            harga: 7000,
            inventoryItemId: oat?.itemId ?? '',
            namaBahan: oat?.namaBahan ?? '',
            jumlahPakai: oat != null ? 60 : 0,
          ),
          MenuAddonOption(
            nama: 'Cheese Foam',
            harga: 4000,
            inventoryItemId: cream?.itemId ?? '',
            namaBahan: cream?.namaBahan ?? '',
            jumlahPakai: cream != null ? 30 : 0,
          ),
          MenuAddonOption(
            nama: 'Caramel Drizzle',
            harga: 4000,
            inventoryItemId: caramel?.itemId ?? '',
            namaBahan: caramel?.namaBahan ?? '',
            jumlahPakai: caramel != null ? 20 : 0,
          ),
        ],
      ),
      AddonGroupTemplate(
        groupId: 'grp_topping_makanan',
        judul: 'Topping Makanan',
        allowMultiple: true,
        isRequired: false,
        options: [
          MenuAddonOption(
            nama: 'Telur Mata Sapi',
            harga: 5000,
            inventoryItemId: telur?.itemId ?? '',
            namaBahan: telur?.namaBahan ?? '',
            jumlahPakai: telur != null ? 1 : 0,
          ),
          MenuAddonOption(
            nama: 'Extra Keju / Saus',
            harga: 4000,
            inventoryItemId: keju?.itemId ?? '',
            namaBahan: keju?.namaBahan ?? '',
            jumlahPakai: keju != null ? 25 : 0,
          ),
        ],
      ),
    ];
  }

  /// Builds the full reusable add-on template list linked to [inventory].
  static List<MenuAddonOption> buildLinkedAddonTemplates(
    List<InventoryItem> inventory,
  ) {
    return [
      ...buildLinkedDrinkAddons(inventory),
      ...buildLinkedFoodAddons(inventory),
    ];
  }

  /// Writes reusable linked Add-On Group Templates (`Level Gula`, `Es / Suhu`,
  /// `Topping Minuman`, `Topping Makanan`) into `settings/cafe_profile`.
  Future<int> seedAddonGroups({
    List<InventoryItem>? inventoryCatalog,
    String branchId = '',
    String defaultBranchId = '',
  }) async {
    List<InventoryItem> inventory = inventoryCatalog ?? const [];
    if (inventory.isEmpty) {
      final invSnap = await _firestore.collection('inventory').get();
      inventory = invSnap.docs
          .map((d) => InventoryItem.fromMap(d.data(), id: d.id))
          .toList();
    }
    final cleanBranch = branchId.trim();
    final effectiveDefault = defaultBranchId.trim().isEmpty
        ? 'cabang_utama'
        : defaultBranchId.trim();
    final scoped = cleanBranch.isEmpty
        ? inventory
        : inventory
            .where(
              (inv) => inv.belongsToBranch(
                cleanBranch,
                defaultBranchId: effectiveDefault,
              ),
            )
            .toList();
    final targetInventory = scoped.isNotEmpty ? scoped : inventory;
    final groups = buildLinkedAddonGroups(targetInventory);
    await _firestore.collection('settings').doc('cafe_profile').set(
      {
        'addon_groups': groups.map((g) => g.toMap()).toList(),
        'addon_templates': const <Map<String, dynamic>>[],
        'preset_drink_addons': const <Map<String, dynamic>>[],
        'preset_food_addons': const <Map<String, dynamic>>[],
      },
      SetOptions(merge: true),
    );
    return groups.length;
  }

  /// Writes realistic sample cafe menu products into Firestore `menus`.
  /// Fetches existing `inventory` so recipe links populate HPP automatically,
  /// and seeds `addon_groups` if not yet configured.
  Future<int> seedSampleMenus({List<InventoryItem>? inventoryCatalog}) async {
    List<InventoryItem> inventory = inventoryCatalog ?? const [];
    int existingMenuCount = 0;
    CafeSettings currentSettings = const CafeSettings();

    await Future.wait([
      if (inventory.isEmpty)
        _firestore.collection('inventory').get().then((invSnap) {
          inventory = invSnap.docs
              .map((d) => InventoryItem.fromMap(d.data(), id: d.id))
              .toList();
        }),
      SettingsRepository(firestore: _firestore).fetchSettings().then((s) {
        currentSettings = s;
      }),
      _countCollection('menus').then((n) => existingMenuCount = n),
    ]);

    if (currentSettings.addonGroups.isEmpty) {
      await seedAddonGroups(inventoryCatalog: inventory);
    }

    final samples = buildSampleMenus(
      inventory: inventory,
      seedOffset: existingMenuCount,
    );
    return _commitDocsInBatches<MenuItemModel>(
      _firestore.collection('menus'),
      samples,
      (docId, menu) => menu.copyWith(menuId: docId).toMap(),
    );
  }

  /// Builds a fully linked [InventoryItem] + [MenuItemModel] debug bundle in
  /// one shot: most items are ready with HPP recipes, while intentionally
  /// including low/out-of-stock ingredients (`BAHAN HABIS`), manually disabled
  /// items (`HABIS`), and items without recipes (`BELUM ADA RESEP`).
  static ({List<InventoryItem> inventory, List<MenuItemModel> menus})
      buildIntegratedStockAndMenuBundle({
    DateTime? nowOverride,
    String branchId = '',
  }) {
    final now = nowOverride ?? DateTime.now();
    final cleanBranch = branchId.trim();

    final baseInventory = buildSampleInventory(nowOverride: now);
    final inventory = <InventoryItem>[
      for (final item in baseInventory)
        () {
          final lower = item.namaBahan.toLowerCase();
          double adjustedStock = item.stokSaatIni;
          if (lower.contains('oat milk') || lower.contains('matcha')) {
            adjustedStock = 0;
          } else if (lower.contains('kentang')) {
            // Recipe uses 200g; 80g is insufficient for 1 serving.
            adjustedStock = 80;
          }
          return item.copyWith(
            stokSaatIni: adjustedStock,
            branchId: cleanBranch,
            updatedAt: now,
          );
        }(),
    ];

    final baseMenus = buildSampleMenus(
      inventory: inventory,
      nowOverride: now,
    );

    final menus = <MenuItemModel>[
      for (final menu in baseMenus)
        () {
          final lower = menu.nama.toLowerCase();
          if (lower.contains('bomboloni')) {
            return menu.copyWith(
              branchId: cleanBranch,
              isAvailable: false,
            );
          }
          if (lower.contains('cinnamon sugar puff') ||
              lower.contains('honey soy chicken bowl')) {
            return menu.copyWith(
              branchId: cleanBranch,
              isAvailable: true,
              resep: const [],
            );
          }
          return menu.copyWith(branchId: cleanBranch);
        }(),
      MenuItemModel(
        menuId: 'sample_menu_${baseMenus.length + 1}',
        nama: 'Manual Brew V60 Single Origin',
        kategori: 'Kopi Klasik',
        kategoriList: const ['Kopi Klasik'],
        harga: 28000,
        labelVisual: 'Baru',
        hasSizeOption: false,
        deskripsi: 'Kopi seduh manual seasonal (resep belum dihubungkan).',
        gambarUrl:
            'https://images.unsplash.com/photo-1495474472287-4d71bcdd2085?auto=format&fit=crop&w=900&h=750&q=80',
        isAvailable: true,
        resep: const [],
        branchId: cleanBranch,
        updatedAt: now,
      ),
    ];

    return (inventory: inventory, menus: menus);
  }

  /// Replaces catalog & stock for [branchId] (or all when empty) with an
  /// integrated sample bundle so recipes, HPP, Add-On Groups, Packaging,
  /// Multi-Branch Global Auto-Copy (qty 0), stock-out, and missing-recipe
  /// labels work immediately end-to-end across POS and Customer apps.
  Future<({int inventoryCount, int menuCount, int addonGroupCount})>
      seedIntegratedStockAndMenus({
    String branchId = '',
    String defaultBranchId = '',
    bool replaceExisting = true,
  }) async {
    final cleanBranch = branchId.trim();
    final currentSettings =
        await SettingsRepository(firestore: _firestore).fetchSettings();
    final resolvedDefault = defaultBranchId.trim().isNotEmpty
        ? defaultBranchId.trim()
        : currentSettings.primaryBranchId;
    final seedMenusAsGlobal =
        cleanBranch.isEmpty || cleanBranch == resolvedDefault;

    if (replaceExisting) {
      final invSnap = await _firestore.collection('inventory').get();
      final menuSnap = await _firestore.collection('menus').get();
      if (cleanBranch.isEmpty) {
        await Future.wait([
          _deleteDocs(invSnap.docs),
          _deleteDocs(menuSnap.docs),
        ]);
      } else {
        final branchInvDocs = invSnap.docs.where((d) {
          final item = InventoryItem.fromMap(d.data(), id: d.id);
          return item.belongsToBranch(
            cleanBranch,
            defaultBranchId: resolvedDefault,
          );
        }).toList();
        final branchMenuDocs = menuSnap.docs.where((d) {
          final menu = MenuItemModel.fromMap(d.data(), id: d.id);
          return menu.isAvailableInBranch(cleanBranch);
        }).toList();
        await Future.wait([
          _deleteDocs(branchInvDocs),
          _deleteDocs(branchMenuDocs),
        ]);
      }
    }

    final bundle = buildIntegratedStockAndMenuBundle(branchId: cleanBranch);
    final invCol = _firestore.collection('inventory');
    final menuCol = _firestore.collection('menus');
    final idMap = <String, String>{};
    final invPayloads = <(DocumentReference<Map<String, dynamic>>, Map<String, dynamic>)>[];

    final invMap = <String, InventoryItem>{};
    for (final item in bundle.inventory) {
      final docRef = invCol.doc();
      idMap[item.itemId] = docRef.id;
      final savedInv = InventoryItem(
        itemId: docRef.id,
        namaBahan: item.namaBahan,
        namaBrand: item.namaBrand,
        kategori: item.kategori,
        stokSaatIni: item.stokSaatIni,
        satuan: item.satuan,
        batasMinimum: item.batasMinimum,
        hargaBeliPerBrand: item.hargaBeliPerBrand,
        isiPerBrand: item.isiPerBrand,
        hargaPerSatuan: item.hargaPerSatuan,
        branchId: item.branchId,
        updatedAt: item.updatedAt,
      );
      invMap[docRef.id] = savedInv;
      invPayloads.add((docRef, savedInv.toMap()));
    }

    final savedMenus = <MenuItemModel>[];
    final menuPayloads = <(DocumentReference<Map<String, dynamic>>, Map<String, dynamic>)>[];
    for (final menu in bundle.menus) {
      final docRef = menuCol.doc();
      final remappedRecipe = menu.resep
          .map(
            (ing) => RecipeIngredient(
              inventoryItemId: idMap[ing.inventoryItemId] ?? ing.inventoryItemId,
              namaBahan: ing.namaBahan,
              jumlahPakai: ing.jumlahPakai,
            ),
          )
          .toList();
      final remappedVariants = menu.variants
          ?.map(
            (v) => v.copyWith(
              packagingInventoryItemId: idMap[v.packagingInventoryItemId] ??
                  v.packagingInventoryItemId,
              dineInPackagingInventoryItemId:
                  idMap[v.dineInPackagingInventoryItemId] ??
                      v.dineInPackagingInventoryItemId,
              takeawayPackagingInventoryItemId:
                  idMap[v.takeawayPackagingInventoryItemId] ??
                      v.takeawayPackagingInventoryItemId,
              extraResep: v.extraResep
                  .map(
                    (ing) => RecipeIngredient(
                      inventoryItemId:
                          idMap[ing.inventoryItemId] ?? ing.inventoryItemId,
                      namaBahan: ing.namaBahan,
                      jumlahPakai: ing.jumlahPakai,
                    ),
                  )
                  .toList(),
            ),
          )
          .toList();
      final remappedAddons = menu.customAddons
          ?.map(
            (a) => a.copyWith(
              inventoryItemId: idMap[a.inventoryItemId] ?? a.inventoryItemId,
            ),
          )
          .toList();
      final remappedTakeawayInv =
          idMap[menu.takeawayPackagingInventoryItemId] ??
              menu.takeawayPackagingInventoryItemId;
      final savedMenu = menu.copyWith(
        menuId: docRef.id,
        branchId: seedMenusAsGlobal ? '' : cleanBranch,
        resep: remappedRecipe,
        variants: remappedVariants,
        customAddons: remappedAddons,
        takeawayPackagingInventoryItemId: remappedTakeawayInv,
      );
      savedMenus.add(savedMenu);
      menuPayloads.add((docRef, savedMenu.toMap()));
    }

    final savedInventoryList = invMap.values.toList();
    final linkedGroups = buildLinkedAddonGroups(savedInventoryList);
    await _firestore.collection('settings').doc('cafe_profile').set(
      {
        'addon_groups': linkedGroups.map((g) => g.toMap()).toList(),
        'addon_templates': const <Map<String, dynamic>>[],
        'preset_drink_addons': const <Map<String, dynamic>>[],
        'preset_food_addons': const <Map<String, dynamic>>[],
      },
      SetOptions(merge: true),
    );

    const chunkSize = 400;
    final allWrites = [
      ...invPayloads,
      ...menuPayloads,
    ];
    final commits = <Future<void>>[];
    for (int i = 0; i < allWrites.length; i += chunkSize) {
      final batch = _firestore.batch();
      final end =
          (i + chunkSize < allWrites.length) ? i + chunkSize : allWrites.length;
      for (int j = i; j < end; j++) {
        batch.set(allWrites[j].$1, allWrites[j].$2);
      }
      commits.add(batch.commit());
    }
    await Future.wait(commits);

    // If multiple branches exist and global menus were seeded, clone missing
    // ingredients/packaging/add-on stocks to secondary branches with qty = 0.
    if (seedMenusAsGlobal && currentSettings.resolveBranches().length > 1) {
      final allInvSnap = await _firestore.collection('inventory').get();
      final allInventory = allInvSnap.docs
          .map((d) => InventoryItem.fromMap(d.data(), id: d.id))
          .toList();
      await InventoryRepository(firestore: _firestore)
          .syncGlobalMenuIngredientsToBranches(
        menus: savedMenus,
        inventory: allInventory,
        settings: currentSettings.copyWith(addonGroups: linkedGroups),
      );
    }

    return (
      inventoryCount: bundle.inventory.length,
      menuCount: bundle.menus.length,
      addonGroupCount: linkedGroups.length,
    );
  }
}
