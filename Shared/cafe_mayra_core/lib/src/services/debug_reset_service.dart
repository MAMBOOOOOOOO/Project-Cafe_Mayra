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
              menuId: 'm_caramel',
              nama: 'Caramel Macchiato Blend',
              kategori: 'Kopi Klasik',
              harga: 27000,
              deskripsi: '',
              gambarUrl: 'asset:assets/debug_menus/caramel_macchiato.jpg',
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
            ? menu.discountedPriceForVariant(pickedVariant)
            : menu.hargaSetelahDiskon;

        final selectedAddons = <String>[];
        double addonsExtra = 0;
        String pickedCupSize = pickedVariant?.nama ?? '';
        final activeGroups = settings.resolveAddonGroupsForMenu(menu);
        for (final g in activeGroups) {
          if (g.options.isEmpty) continue;
          if (!g.allowMultiple) {
            if (g.isRequired || rng.nextInt(100) < 60) {
              final opt = g.options[rng.nextInt(g.options.length)];
              selectedAddons.add(g.selectionLabelFor(opt));
              addonsExtra += opt.harga;
              final lowerGroup = g.judul.trim().toLowerCase();
              if (pickedCupSize.isEmpty &&
                  (g.groupId == 'req_ukuran' ||
                      lowerGroup.contains('ukuran') ||
                      lowerGroup.contains('size'))) {
                pickedCupSize = opt.nama;
              }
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
            cupSize: pickedCupSize,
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
      ('Beans Espresso Arabica', 'Otten Coffee', InventoryCategory.bahanBaku, 3000, 'gram', 600, 1000, 270000),
      ('Beans House Blend', 'Toffin Roastery', InventoryCategory.bahanBaku, 2500, 'gram', 500, 1000, 230000),
      ('Susu Segar UHT Full Cream', 'Greenfields', InventoryCategory.bahanBaku, 15000, 'ml', 3000, 1000, 22000),
      ('Oat Milk Barista Edition', 'Oatside', InventoryCategory.bahanBaku, 8000, 'ml', 2000, 1000, 38000),
      ('Sirup Gula Aren Organik', 'JavaGula', InventoryCategory.bahanBaku, 3000, 'ml', 500, 1000, 55000),
      ('Sirup Gula Cair (Simple Syrup)', 'Toffin', InventoryCategory.bahanBaku, 3000, 'ml', 500, 1000, 35000),
      ('Sirup Vanilla Premium', 'Monin', InventoryCategory.bahanBaku, 2000, 'ml', 400, 1000, 65000),
      ('Sirup Hazelnut', 'Dripp', InventoryCategory.bahanBaku, 2000, 'ml', 400, 760, 49400),
      ('Sirup Pandan Organik', 'Dripp', InventoryCategory.bahanBaku, 2000, 'ml', 400, 760, 49400),
      ('Saus Caramel & Butterscotch', 'Davinci', InventoryCategory.bahanBaku, 2000, 'ml', 400, 2000, 150000),
      ('Bubuk Matcha Ceremonial', 'Uji Matcha', InventoryCategory.bahanBaku, 1200, 'gram', 250, 500, 190000),
      ('Cokelat Bubuk Belgian', 'Callebaut', InventoryCategory.bahanBaku, 1800, 'gram', 350, 1000, 190000),
      ('Teh Hitam Ceylon & Earl Grey', 'Dilmah', InventoryCategory.bahanBaku, 1000, 'gram', 200, 500, 90000),
      ('Konsentrat Yuzu & Lemon', 'Sunquick', InventoryCategory.bahanBaku, 1800, 'ml', 350, 840, 79800),
      ('Whipping Cream & Foam Cheese', "Rich's", InventoryCategory.bahanBaku, 2400, 'ml', 500, 1000, 85000),
      ('Es Batu Kristal Food Grade', 'Kristal Ice', InventoryCategory.bahanBaku, 20000, 'gram', 4000, 10000, 30000),
      ('Air Mineral Galon (Panas/Dingin)', 'Aqua', InventoryCategory.bahanBaku, 38000, 'ml', 5000, 19000, 19000),
      ('Beras Jepang & Nasi Pulen', 'Sumo Rice', InventoryCategory.bahanBaku, 10000, 'gram', 2000, 10000, 160000),
      ('Fillet Ayam Crispy & Karage', 'So Good', InventoryCategory.bahanBaku, 5000, 'gram', 1000, 1000, 85000),
      ('Telur Ayam Omega', 'Indofarm', InventoryCategory.bahanBaku, 60, 'butir', 15, 12, 36000),
      ('Saus Mentai & Teriyaki', 'Kewpie', InventoryCategory.bahanBaku, 2000, 'ml', 400, 500, 65000),
      ('Pasta Spaghetti & Fettuccine', 'La Fonte', InventoryCategory.bahanBaku, 4000, 'gram', 800, 1000, 32000),
      ('Beef Slice & Smoked Beef', 'Bernardi', InventoryCategory.bahanBaku, 2500, 'gram', 500, 1000, 145000),
      ('Butter Croissant & Pastry Dough', 'Anchor Bakery', InventoryCategory.bahanBaku, 40, 'pcs', 10, 20, 160000),
      ('Kentang French Fries Shoestring', 'McCain', InventoryCategory.bahanBaku, 5000, 'gram', 1000, 2000, 78000),
      ('Keju Cheddar & Mozzarella', 'Anchor', InventoryCategory.bahanBaku, 2000, 'gram', 400, 1000, 125000),
      ('Saus Sambal & Truffle Mayo', 'Heinz', InventoryCategory.bahanBaku, 2000, 'ml', 400, 500, 52000),
      ('Cup Iced PET 16oz + Lid', 'Starindo Pack', InventoryCategory.kemasan, 350, 'pcs', 75, 50, 57500),
      ('Cup Iced PET 18oz Medium + Lid', 'Starindo Pack', InventoryCategory.kemasan, 300, 'pcs', 60, 50, 65000),
      ('Cup Iced PET 22oz Large + Lid', 'Starindo Pack', InventoryCategory.kemasan, 250, 'pcs', 50, 50, 72500),
      ('Cup Hot Paper 12oz + Sleeve', 'Starindo Pack', InventoryCategory.kemasan, 250, 'pcs', 50, 50, 65000),
      ('Cup Hot Paper 16oz Large + Sleeve', 'Starindo Pack', InventoryCategory.kemasan, 220, 'pcs', 45, 50, 75000),
      ('Paper Bowl 650ml + Lid', 'Starindo Pack', InventoryCategory.kemasan, 200, 'pcs', 40, 50, 65000),
      ('Paper Box Pastry & Snack', 'Starindo Pack', InventoryCategory.kemasan, 200, 'pcs', 40, 50, 55000),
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
      for (final kw in keywords) {
        for (final item in inventory) {
          if (item.namaBahan.toLowerCase().contains(kw)) return item;
        }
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
    final paperBox = findInv(const ['paper box', 'box pastry']);
    final esBatu = findInv(const ['es batu']);
    final airMineral = findInv(const ['air mineral', 'air']);

    List<AddonGroupTemplate> buildUnifiedRequiredGroups({
      required String name,
      required bool hasSize,
      required double upcharge,
      required List<RecipeIngredient> baseRecipe,
    }) {
      if (!hasSize) return const <AddonGroupTemplate>[];
      final isHotOnly = name.toLowerCase().contains('hot');
      final primaryIng = baseRecipe.isNotEmpty ? baseRecipe.first : null;
      double extraQty(double ratio) {
        if (primaryIng == null || primaryIng.jumlahPakai <= 0) return 0;
        final raw = primaryIng.jumlahPakai * ratio;
        return raw >= 1
            ? raw.roundToDouble()
            : double.parse(raw.toStringAsFixed(1));
      }

      final mediumUpchargeRaw = ((upcharge * 0.5) / 500).round() * 500.0;
      final mediumUpcharge =
          mediumUpchargeRaw > 0 ? mediumUpchargeRaw : 2500.0;
      final mediumExtra = extraQty(0.25);
      final largeExtra = extraQty(0.5);

      final sizeOptions = isHotOnly
          ? <MenuAddonOption>[
              const MenuAddonOption(nama: 'Regular', harga: 0),
              MenuAddonOption(
                nama: 'Large',
                harga: upcharge,
                inventoryItemId:
                    largeExtra > 0 ? (primaryIng?.inventoryItemId ?? '') : '',
                namaBahan: largeExtra > 0 ? (primaryIng?.namaBahan ?? '') : '',
                jumlahPakai: largeExtra,
              ),
            ]
          : <MenuAddonOption>[
              const MenuAddonOption(nama: 'Regular', harga: 0),
              MenuAddonOption(
                nama: 'Medium',
                harga: mediumUpcharge,
                inventoryItemId:
                    mediumExtra > 0 ? (primaryIng?.inventoryItemId ?? '') : '',
                namaBahan:
                    mediumExtra > 0 ? (primaryIng?.namaBahan ?? '') : '',
                jumlahPakai: mediumExtra,
              ),
              MenuAddonOption(
                nama: 'Large',
                harga: upcharge,
                inventoryItemId:
                    largeExtra > 0 ? (primaryIng?.inventoryItemId ?? '') : '',
                namaBahan: largeExtra > 0 ? (primaryIng?.namaBahan ?? '') : '',
                jumlahPakai: largeExtra,
              ),
            ];

      final hotOption = MenuAddonOption(
        nama: 'Hot',
        harga: 0,
        inventoryItemId: airMineral?.itemId ?? '',
        namaBahan: airMineral?.namaBahan ?? '',
        jumlahPakai: airMineral != null ? 50 : 0,
      );
      final tempOptions = isHotOnly
          ? <MenuAddonOption>[hotOption]
          : <MenuAddonOption>[
              MenuAddonOption(
                nama: 'Ice',
                harga: 0,
                inventoryItemId: esBatu?.itemId ?? '',
                namaBahan: esBatu?.namaBahan ?? '',
                jumlahPakai: esBatu != null ? 100 : 0,
              ),
              hotOption,
            ];

      return [
        AddonGroupTemplate(
          groupId: 'req_ukuran',
          judul: 'Ukuran',
          allowMultiple: false,
          isRequired: true,
          showAtTop: true,
          options: sizeOptions,
        ),
        AddonGroupTemplate(
          groupId: 'req_temperatur',
          judul: 'Temperatur',
          allowMultiple: false,
          isRequired: true,
          showAtTop: true,
          options: tempOptions,
        ),
      ];
    }

    List<RequiredCombinationPackagingRule> buildUnifiedCupRules({
      required String name,
      required bool hasSize,
    }) {
      if (!hasSize) return const <RequiredCombinationPackagingRule>[];
      final isHotOnly = name.toLowerCase().contains('hot');
      final mediumIced = cupIced18 ?? cupIced16;
      final largeIced = cupIced22 ?? cupIced18 ?? cupIced16;
      final largeHot = cupHot16 ?? cupHot12;

      RequiredCombinationPackagingRule makeRule(
        String size,
        String temp,
        InventoryItem? cup,
      ) {
        return RequiredCombinationPackagingRule(
          selections: {
            'req_ukuran': size,
            'req_temperatur': temp,
          },
          dineInPackagingInventoryItemId: cup?.itemId ?? '',
          dineInPackagingNamaBahan: cup?.namaBahan ?? '',
          dineInPackagingQty: 1,
          takeawayPackagingInventoryItemId: cup?.itemId ?? '',
          takeawayPackagingNamaBahan: cup?.namaBahan ?? '',
          takeawayPackagingQty: 1,
        );
      }

      if (isHotOnly) {
        return [
          if (cupHot12 != null) makeRule('Regular', 'Hot', cupHot12),
          if (largeHot != null) makeRule('Large', 'Hot', largeHot),
        ];
      }
      return [
        if (cupIced16 != null) makeRule('Regular', 'Ice', cupIced16),
        if (cupHot12 != null) makeRule('Regular', 'Hot', cupHot12),
        if (mediumIced != null) makeRule('Medium', 'Ice', mediumIced),
        if (cupHot12 != null) makeRule('Medium', 'Hot', cupHot12),
        if (largeIced != null) makeRule('Large', 'Ice', largeIced),
        if (largeHot != null) makeRule('Large', 'Hot', largeHot),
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
        'asset:assets/debug_menus/kopi_susu_aren.jpg',
        [(['beans', 'espresso', 'kopi'], 18), (['susu'], 150), (['aren'], 25)],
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
        'asset:assets/debug_menus/butterscotch_cheese.jpg',
        [(['beans', 'espresso', 'kopi'], 18), (['susu'], 140), (['caramel', 'butterscotch'], 25), (['cheese', 'cream'], 25)],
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
        'asset:assets/debug_menus/oat_cold_brew.jpg',
        [(['beans', 'espresso', 'kopi'], 20), (['oat'], 150), (['hazelnut'], 20)],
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
        'asset:assets/debug_menus/pandan_latte.jpg',
        [(['beans', 'espresso', 'kopi'], 18), (['susu'], 150), (['pandan'], 15), (['aren'], 15)],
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
        'asset:assets/debug_menus/iced_americano.jpg',
        [(['beans', 'espresso', 'kopi'], 16), (['air mineral', 'air'], 150)],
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
        'asset:assets/debug_menus/oat_cold_brew.jpg',
        [(['beans', 'espresso', 'kopi'], 18), (['susu'], 180)],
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
        'asset:assets/debug_menus/butterscotch_cheese.jpg',
        [(['beans', 'espresso', 'kopi'], 18), (['susu'], 150), (['vanilla'], 20)],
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
        'asset:assets/debug_menus/caramel_macchiato.jpg',
        [(['beans', 'espresso', 'kopi'], 18), (['susu'], 160), (['caramel'], 25)],
      ),
      (
        'Salted Caramel Kopi Susu',
        ['Signature Mayra', 'Kopi Klasik'],
        26000,
        'Favorit',
        true,
        5000,
        0,
        'House blend kopi susu creamy dengan saus caramel gurih manis.',
        'asset:assets/debug_menus/caramel_macchiato.jpg',
        [(['house blend', 'beans', 'kopi'], 18), (['susu'], 150), (['caramel'], 20)],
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
        'asset:assets/debug_menus/matcha_latte.jpg',
        [(['matcha'], 12), (['susu'], 180)],
      ),
      (
        'Matcha Espresso Fusion',
        ['Non-Kopi & Matcha', 'Signature Mayra'],
        29000,
        'Baru',
        true,
        5000,
        0,
        'Perpaduan ceremonial matcha pekat, susu dingin, dan shot espresso.',
        'asset:assets/debug_menus/pandan_latte.jpg',
        [(['matcha'], 10), (['beans', 'espresso', 'kopi'], 14), (['susu'], 160)],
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
        'asset:assets/debug_menus/kopi_susu_aren.jpg',
        [(['cokelat'], 22), (['susu'], 170)],
      ),
      (
        'Hazelnut Choco Latte',
        ['Non-Kopi & Matcha'],
        27000,
        '',
        true,
        5000,
        0,
        'Cokelat Belgia creamy dengan aroma sirup hazelnut panggang.',
        'asset:assets/debug_menus/oat_cold_brew.jpg',
        [(['cokelat'], 20), (['susu'], 160), (['hazelnut'], 15)],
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
        'asset:assets/debug_menus/iced_americano.jpg',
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
        'asset:assets/debug_menus/butterscotch_cheese.jpg',
        [(['teh'], 10), (['susu'], 150)],
      ),
      (
        'Chicken Katsu Mentai Rice Bowl',
        ['Makanan Berat'],
        38000,
        'Best Seller',
        false,
        0,
        0,
        'Nasi pulen hangat dengan ayam katsu renyah, saus mentai bakar, dan nori.',
        'asset:assets/debug_menus/chicken_katsu_mentai.jpg',
        [(['beras', 'nasi'], 180), (['ayam', 'katsu'], 130), (['mentai', 'teriyaki'], 35), (['telur'], 1)],
      ),
      (
        'Beef Teriyaki Donburi',
        ['Makanan Berat'],
        42000,
        'Favorit',
        false,
        0,
        0,
        'Irisan daging sapi saus teriyaki manis gurih dengan telur omega di atas nasi hangat.',
        'asset:assets/debug_menus/beef_teriyaki_bowl.jpg',
        [(['beras', 'nasi'], 180), (['beef', 'sapi'], 110), (['mentai', 'teriyaki'], 35), (['telur'], 1)],
      ),
      (
        'Creamy Smoked Beef Carbonara',
        ['Makanan Berat'],
        39000,
        'Baru',
        false,
        0,
        10,
        'Pasta creamy lembut dengan smoked beef gurih dan taburan keju pilihan.',
        'asset:assets/debug_menus/beef_carbonara.jpg',
        [(['pasta', 'spaghetti'], 150), (['beef', 'sapi'], 70), (['cream', 'cheese'], 60), (['keju'], 30)],
      ),
      (
        'Butter Croissant Classic',
        ['Snack & Pastry'],
        24000,
        'Best Seller',
        false,
        0,
        0,
        'Croissant mentega renyah berlapis dan lembut di dalam, dipanggang hangat.',
        'asset:assets/debug_menus/butter_croissant.jpg',
        [(['croissant', 'pastry'], 1)],
      ),
      (
        'Truffle Parmesan French Fries',
        ['Snack & Pastry'],
        26000,
        'Favorit',
        false,
        0,
        0,
        'Kentang goreng shoestring renyah dengan taburan keju dan cocolan truffle mayo.',
        'asset:assets/debug_menus/truffle_fries.jpg',
        [(['kentang', 'fries'], 180), (['keju'], 20), (['truffle', 'sambal'], 30)],
      ),
      (
        'Grilled Cheese Toast Smoked Beef',
        ['Snack & Pastry'],
        30000,
        'Baru',
        false,
        0,
        0,
        'Roti panggang mentega isi smoked beef dan lelehan keju cheddar mozzarella.',
        'asset:assets/debug_menus/butter_croissant.jpg',
        [(['croissant', 'pastry'], 1), (['beef', 'sapi'], 60), (['keju'], 45), (['truffle', 'sambal'], 20)],
      ),
    ];

    return [
      for (int i = 0; i < defs.length; i++)
        () {
          final isDrink = defs[i].$5;
          final primaryCat = defs[i].$2.first;
          final isHeavyFood = primaryCat == 'Makanan Berat';
          final isFood = !isDrink;
          final foodPack = isFood
              ? (isHeavyFood ? paperBowl : (paperBox ?? paperBowl))
              : null;
          final builtRecipe = buildRecipe(defs[i].$10);
          final requiredGroups = buildUnifiedRequiredGroups(
            name: defs[i].$1,
            hasSize: isDrink,
            upcharge: defs[i].$6,
            baseRecipe: builtRecipe,
          );
          final cupComboRules = buildUnifiedCupRules(
            name: defs[i].$1,
            hasSize: isDrink,
          );
          final addonGroupIds = isDrink
              ? const ['grp_gula', 'grp_topping_minuman']
              : (defs[i].$1.toLowerCase().contains('croissant') ||
                      defs[i].$1.toLowerCase().contains('carbonara')
                  ? const ['grp_topping_makanan']
                  : const ['grp_level_pedas', 'grp_topping_makanan']);
          return MenuItemModel(
            menuId: 'sample_menu_${seedOffset + i + 1}',
            nama: defs[i].$1,
            kategori: primaryCat,
            kategoriList: defs[i].$2,
            harga: defs[i].$3,
            labelVisual: defs[i].$4,
            hasSizeOption: false,
            largeUpcharge: defs[i].$6,
            variants: const [],
            requiredGroups: requiredGroups,
            requiredCombinationRules: cupComboRules,
            diskonTipe: PromoType.persen,
            diskonNilai: defs[i].$7,
            addonGroupIds: addonGroupIds,
            customAddons: const [],
            deskripsi: defs[i].$8,
            gambarUrl: defs[i].$9,
            isAvailable: true,
            resep: builtRecipe,
            takeawayPackagingInventoryItemId: foodPack?.itemId ?? '',
            takeawayPackagingNamaBahan: foodPack?.namaBahan ?? '',
            takeawayPackagingQty: 1,
            updatedAt: now,
          );
        }(),
    ];
  }

  /// Builds reusable drink & food Add-On Group Templates (`Level Gula`,
  /// `Level Es`, `Topping Minuman`, `Level Pedas`, `Topping Makanan`)
  /// linked to [inventory].
  static List<AddonGroupTemplate> buildLinkedAddonGroups(
    List<InventoryItem> inventory,
  ) {
    InventoryItem? findInv(List<String> keys) {
      for (final kw in keys) {
        for (final item in inventory) {
          if (item.namaBahan.toLowerCase().contains(kw)) return item;
        }
      }
      return null;
    }

    final gula = findInv(const ['gula cair', 'simple syrup', 'gula', 'sirup gula']);
    final esBatu = findInv(const ['es batu']);
    final kopi = findInv(const ['beans', 'espresso', 'kopi']);
    final oat = findInv(const ['oat']);
    final cream = findInv(const ['cheese', 'cream']);
    final caramel = findInv(const ['caramel']);
    final sambal = findInv(const ['sambal', 'truffle']);
    final telur = findInv(const ['telur']);
    final keju = findInv(const ['keju']);
    final mentai = findInv(const ['mentai', 'teriyaki']);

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
        groupId: 'grp_level_pedas',
        judul: 'Level Pedas',
        allowMultiple: false,
        isRequired: false,
        options: [
          const MenuAddonOption(nama: 'Tidak Pedas', harga: 0),
          MenuAddonOption(
            nama: 'Sedang',
            harga: 0,
            inventoryItemId: sambal?.itemId ?? '',
            namaBahan: sambal?.namaBahan ?? '',
            jumlahPakai: sambal != null ? 15 : 0,
          ),
          MenuAddonOption(
            nama: 'Pedas',
            harga: 0,
            inventoryItemId: sambal?.itemId ?? '',
            namaBahan: sambal?.namaBahan ?? '',
            jumlahPakai: sambal != null ? 25 : 0,
          ),
          MenuAddonOption(
            nama: 'Extra Pedas',
            harga: 2000,
            inventoryItemId: sambal?.itemId ?? '',
            namaBahan: sambal?.namaBahan ?? '',
            jumlahPakai: sambal != null ? 40 : 0,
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
            nama: 'Extra Telur Mata Sapi',
            harga: 6000,
            inventoryItemId: telur?.itemId ?? '',
            namaBahan: telur?.namaBahan ?? '',
            jumlahPakai: telur != null ? 1 : 0,
          ),
          MenuAddonOption(
            nama: 'Extra Keju Leleh',
            harga: 7000,
            inventoryItemId: keju?.itemId ?? '',
            namaBahan: keju?.namaBahan ?? '',
            jumlahPakai: keju != null ? 30 : 0,
          ),
          MenuAddonOption(
            nama: 'Extra Saus Mentai',
            harga: 5000,
            inventoryItemId: mentai?.itemId ?? '',
            namaBahan: mentai?.namaBahan ?? '',
            jumlahPakai: mentai != null ? 25 : 0,
          ),
        ],
      ),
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

    final validInvIds = inventory.map((i) => i.itemId).toSet();
    final hasBrokenAddonLinks = currentSettings.addonGroups.any(
      (g) => g.options.any(
        (o) =>
            o.inventoryItemId.trim().isNotEmpty &&
            !validInvIds.contains(o.inventoryItemId.trim()),
      ),
    );
    if (currentSettings.addonGroups.isEmpty ||
        (inventory.isNotEmpty && hasBrokenAddonLinks)) {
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
          if (lower.contains('earl grey')) {
            return menu.copyWith(
              branchId: cleanBranch,
              isAvailable: false,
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
        gambarUrl: 'asset:assets/debug_menus/iced_americano.jpg',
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
      final remappedRequiredGroups = menu.requiredGroups
          ?.map(
            (g) => g.copyWith(
              options: g.options
                  .map(
                    (o) => o.copyWith(
                      inventoryItemId:
                          idMap[o.inventoryItemId] ?? o.inventoryItemId,
                      dineInPackagingInventoryItemId:
                          idMap[o.dineInPackagingInventoryItemId] ??
                              o.dineInPackagingInventoryItemId,
                      takeawayPackagingInventoryItemId:
                          idMap[o.takeawayPackagingInventoryItemId] ??
                              o.takeawayPackagingInventoryItemId,
                    ),
                  )
                  .toList(),
            ),
          )
          .toList();
      final remappedComboRules = menu.requiredCombinationRules
          .map(
            (r) => r.copyWith(
              dineInPackagingInventoryItemId:
                  idMap[r.dineInPackagingInventoryItemId] ??
                      r.dineInPackagingInventoryItemId,
              takeawayPackagingInventoryItemId:
                  idMap[r.takeawayPackagingInventoryItemId] ??
                      r.takeawayPackagingInventoryItemId,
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
        requiredGroups: remappedRequiredGroups,
        requiredCombinationRules: remappedComboRules,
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
