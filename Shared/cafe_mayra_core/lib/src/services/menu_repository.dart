import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/cafe_settings.dart';
import '../models/enums.dart';
import '../models/menu_item.dart';
import '../models/order_model.dart';
import '../utils/relation_guards.dart';

class MenuRepository {
  MenuRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _ref =>
      _firestore.collection('menus');

  Stream<List<MenuItemModel>> watchMenus() {
    return _ref.orderBy('nama').snapshots().map(
          (snap) => snap.docs
              .map((d) => MenuItemModel.fromMap(d.data(), id: d.id))
              .toList(),
        );
  }

  Future<void> upsertMenu(MenuItemModel item) async {
    final docRef = item.menuId.isEmpty ? _ref.doc() : _ref.doc(item.menuId);
    final toSave = item.copyWith(
      menuId: docRef.id,
      updatedAt: DateTime.now(),
    );
    await docRef.set(toSave.toMap());
  }

  Future<void> toggleAvailability(String menuId, bool isAvailable) async {
    await _ref.doc(menuId).update({
      'is_available': isAvailable,
      'updated_at': Timestamp.fromDate(DateTime.now()),
    });
  }

  Future<void> deleteMenu(String menuId) async {
    final settingsSnap =
        await _firestore.collection('settings').doc('cafe_profile').get();
    final settingsData = settingsSnap.data();
    final settings = settingsSnap.exists && settingsData != null
        ? CafeSettings.fromMap(settingsData)
        : const CafeSettings();

    final orderSnap = await _firestore.collection('orders').get();
    final orders = orderSnap.docs
        .map((d) => OrderModel.fromMap(d.data(), id: d.id))
        .toList();

    final check = RelationGuards.checkMenuDelete(
      menuId: menuId,
      settings: settings,
      orders: orders,
    );
    if (check.hasRelations) {
      throw StateError(check.message);
    }
    await _ref.doc(menuId).delete();
  }

  Future<void> seedDefaultMenusIfEmpty() async {
    final existing = await _ref.limit(1).get();
    if (existing.docs.isNotEmpty) return;

    final defaults = <MenuItemModel>[
      // 1. Signature Mayra
      const MenuItemModel(
        menuId: 'menu_kopi_susu_mayra',
        nama: 'Es Kopi Susu Mayra',
        kategori: 'Signature Mayra',
        harga: 22000,
        labelVisual: 'Best Seller',
        hasSizeOption: true,
        largeUpcharge: 5000,
        customAddons: MenuAddonOption.defaultDrinkAddons,
        deskripsi:
            'Signature espresso house blend dengan susu segar dan gula aren pilihan.',
        gambarUrl:
            'https://images.unsplash.com/photo-1461023058943-07fcbe16d735?auto=format&fit=crop&w=900&h=750&q=80',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_biji_kopi',
            namaBahan: 'Biji Kopi Espresso',
            jumlahPakai: 18,
          ),
          RecipeIngredient(
            inventoryItemId: 'inv_susu_uht',
            namaBahan: 'Susu Segar UHT',
            jumlahPakai: 150,
          ),
          RecipeIngredient(
            inventoryItemId: 'inv_gula_aren',
            namaBahan: 'Sirup Gula Aren & Butterscotch',
            jumlahPakai: 25,
          ),
        ],
      ),
      const MenuItemModel(
        menuId: 'menu_butterscotch_latte',
        nama: 'Butterscotch Sea Salt Latte',
        kategori: 'Signature Mayra',
        harga: 27000,
        labelVisual: 'Baru',
        hasSizeOption: true,
        largeUpcharge: 5000,
        customAddons: MenuAddonOption.defaultDrinkAddons,
        deskripsi:
            'Espresso lembut berpadu saus butterscotch gurih dan sea salt cream.',
        gambarUrl:
            'https://images.unsplash.com/photo-1517701550927-30cf4ba1dba5?auto=format&fit=crop&w=900&h=750&q=80',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_biji_kopi',
            namaBahan: 'Biji Kopi Espresso',
            jumlahPakai: 18,
          ),
          RecipeIngredient(
            inventoryItemId: 'inv_susu_uht',
            namaBahan: 'Susu Segar UHT',
            jumlahPakai: 160,
          ),
          RecipeIngredient(
            inventoryItemId: 'inv_gula_aren',
            namaBahan: 'Sirup Gula Aren & Butterscotch',
            jumlahPakai: 30,
          ),
        ],
      ),

      // 2. Kopi Klasik
      const MenuItemModel(
        menuId: 'menu_americano',
        nama: 'Iced Americano',
        kategori: 'Kopi Klasik',
        harga: 18000,
        hasSizeOption: true,
        largeUpcharge: 4000,
        customAddons: [
          MenuAddonOption(nama: 'Extra Espresso Shot', harga: 5000),
          MenuAddonOption(nama: 'Caramel Drizzle', harga: 4000),
        ],
        deskripsi: 'Double shot espresso arabica dengan air dingin yang segar.',
        gambarUrl:
            'https://images.unsplash.com/photo-1514432324607-a09d9b4aefdd?auto=format&fit=crop&w=900&h=750&q=80',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_biji_kopi',
            namaBahan: 'Biji Kopi Espresso',
            jumlahPakai: 18,
          ),
        ],
      ),
      const MenuItemModel(
        menuId: 'menu_caramel_latte',
        nama: 'Caramel Macchiato',
        kategori: 'Kopi Klasik',
        harga: 26000,
        labelVisual: 'Favorit',
        hasSizeOption: true,
        largeUpcharge: 5000,
        customAddons: MenuAddonOption.defaultDrinkAddons,
        deskripsi: 'Espresso, susu creamy, dan saus karamel manis gurih.',
        gambarUrl:
            'https://images.unsplash.com/photo-1517701550927-30cf4ba1dba5?auto=format&fit=crop&w=900&h=750&q=80',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_biji_kopi',
            namaBahan: 'Biji Kopi Espresso',
            jumlahPakai: 18,
          ),
          RecipeIngredient(
            inventoryItemId: 'inv_susu_uht',
            namaBahan: 'Susu Segar UHT',
            jumlahPakai: 180,
          ),
        ],
      ),
      const MenuItemModel(
        menuId: 'menu_hazelnut_latte',
        nama: 'Hazelnut Latte',
        kategori: 'Kopi Klasik',
        harga: 25000,
        hasSizeOption: true,
        largeUpcharge: 5000,
        customAddons: MenuAddonOption.defaultDrinkAddons,
        deskripsi:
            'Paduan espresso lembut dengan sirup hazelnut panggang aromatik.',
        gambarUrl:
            'https://images.unsplash.com/photo-1534778101976-62847782c213?auto=format&fit=crop&w=900&h=750&q=80',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_biji_kopi',
            namaBahan: 'Biji Kopi Espresso',
            jumlahPakai: 18,
          ),
          RecipeIngredient(
            inventoryItemId: 'inv_susu_uht',
            namaBahan: 'Susu Segar UHT',
            jumlahPakai: 180,
          ),
        ],
      ),

      // 3. Non-Kopi & Matcha
      const MenuItemModel(
        menuId: 'menu_matcha_latte',
        nama: 'Matcha Cream Latte',
        kategori: 'Non-Kopi & Matcha',
        harga: 25000,
        labelVisual: 'Best Seller',
        hasSizeOption: true,
        largeUpcharge: 5000,
        customAddons: [
          MenuAddonOption(nama: 'Oat Milk', harga: 7000),
          MenuAddonOption(nama: 'Cheese Foam', harga: 4000),
          MenuAddonOption(nama: 'Extra Espresso Shot', harga: 5000),
        ],
        deskripsi: 'Bubuk matcha Uji Jepang dengan susu creamy segar.',
        gambarUrl:
            'https://images.unsplash.com/photo-1766426910014-63a302fa137e?auto=format&fit=crop&w=900&h=750&q=80',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_matcha',
            namaBahan: 'Bubuk Matcha',
            jumlahPakai: 15,
          ),
          RecipeIngredient(
            inventoryItemId: 'inv_susu_uht',
            namaBahan: 'Susu Segar UHT',
            jumlahPakai: 180,
          ),
        ],
      ),
      const MenuItemModel(
        menuId: 'menu_dark_chocolate',
        nama: 'Dark Chocolate Signature',
        kategori: 'Non-Kopi & Matcha',
        harga: 24000,
        labelVisual: 'Rekomendasi Barista',
        hasSizeOption: true,
        largeUpcharge: 5000,
        customAddons: [
          MenuAddonOption(nama: 'Oat Milk', harga: 7000),
          MenuAddonOption(nama: 'Cheese Foam', harga: 4000),
          MenuAddonOption(nama: 'Caramel Drizzle', harga: 4000),
        ],
        deskripsi: 'Cokelat Belgia pekat berpadu dengan susu dingin lembut.',
        gambarUrl:
            'https://images.unsplash.com/photo-1653085315536-1379bc836161?auto=format&fit=crop&w=900&h=750&q=80',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_cokelat',
            namaBahan: 'Bubuk Cokelat Belgia',
            jumlahPakai: 30,
          ),
          RecipeIngredient(
            inventoryItemId: 'inv_susu_uht',
            namaBahan: 'Susu Segar UHT',
            jumlahPakai: 180,
          ),
        ],
      ),

      // 4. Tea & Refresher
      const MenuItemModel(
        menuId: 'menu_lemon_tea',
        nama: 'Iced Lemon Tea',
        kategori: 'Tea & Refresher',
        harga: 18000,
        hasSizeOption: true,
        largeUpcharge: 4000,
        customAddons: [
          MenuAddonOption(nama: 'Cheese Foam', harga: 4000),
        ],
        deskripsi: 'Teh hitam seduh segar dengan perasan lemon dan es batu.',
        gambarUrl:
            'https://images.unsplash.com/photo-1681974913878-1c446bac7cf5?auto=format&fit=crop&w=900&h=750&q=80',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_teh_lemon',
            namaBahan: 'Teh Hitam & Sirup Lemon',
            jumlahPakai: 220,
          ),
        ],
      ),
      const MenuItemModel(
        menuId: 'menu_lime_mint_refresher',
        nama: 'Lime Mint Tea Refresher',
        kategori: 'Tea & Refresher',
        harga: 21000,
        labelVisual: 'Baru',
        hasSizeOption: true,
        largeUpcharge: 4000,
        customAddons: const [],
        deskripsi:
            'Infusi teh dingin segar dengan perasan jeruk nipis dan daun mint.',
        gambarUrl:
            'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=900&h=750&q=80',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_teh_lemon',
            namaBahan: 'Teh Hitam & Sirup Lemon',
            jumlahPakai: 150,
          ),
          RecipeIngredient(
            inventoryItemId: 'inv_sirup_buah',
            namaBahan: 'Sirup Lime & Mint Segar',
            jumlahPakai: 35,
          ),
        ],
      ),

      // 5. Makanan Berat
      const MenuItemModel(
        menuId: 'menu_chicken_katsu',
        nama: 'Rice Bowl Chicken Katsu',
        kategori: 'Makanan Berat',
        harga: 35000,
        labelVisual: 'Best Seller',
        hasSizeOption: false,
        customAddons: MenuAddonOption.defaultFoodAddons,
        deskripsi: 'Nasi hangat, ayam katsu renyah, saus spesial & salad.',
        gambarUrl:
            'https://images.unsplash.com/photo-1608039733145-603c07cad096?auto=format&fit=crop&w=900&h=750&q=80',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_chicken_katsu',
            namaBahan: 'Paket Nasi & Chicken Katsu',
            jumlahPakai: 1,
          ),
        ],
      ),
      const MenuItemModel(
        menuId: 'menu_beef_carbonara',
        nama: 'Creamy Beef Carbonara',
        kategori: 'Makanan Berat',
        harga: 38000,
        labelVisual: 'Rekomendasi Barista',
        hasSizeOption: false,
        customAddons: MenuAddonOption.defaultFoodAddons,
        deskripsi:
            'Spaghetti saus krim keju parmesan gurih dengan smoked beef renyah.',
        gambarUrl:
            'https://images.unsplash.com/photo-1608756687911-aa1599ab3bd9?auto=format&fit=crop&w=900&h=750&q=80',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_pasta_carbonara',
            namaBahan: 'Paket Pasta & Beef Carbonara',
            jumlahPakai: 1,
          ),
        ],
      ),

      // 6. Snack & Pastry
      const MenuItemModel(
        menuId: 'menu_croissant',
        nama: 'Butter Croissant',
        kategori: 'Snack & Pastry',
        harga: 24000,
        labelVisual: 'Favorit',
        hasSizeOption: false,
        customAddons: [
          MenuAddonOption(nama: 'Caramel Drizzle', harga: 4000),
          MenuAddonOption(nama: 'Extra Keju / Saus', harga: 4000),
        ],
        deskripsi:
            'Pastry renyah berlapis mentega Prancis, dipanggang hangat setiap hari.',
        gambarUrl:
            'https://images.unsplash.com/photo-1736173985657-a08ba56d5a28?auto=format&fit=crop&w=900&h=750&q=80',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_croissant',
            namaBahan: 'Croissant Frozen Bake',
            jumlahPakai: 1,
          ),
        ],
      ),
      const MenuItemModel(
        menuId: 'menu_choco_brownies',
        nama: 'Fudgy Choco Brownies',
        kategori: 'Snack & Pastry',
        harga: 21000,
        hasSizeOption: false,
        customAddons: [
          MenuAddonOption(nama: 'Caramel Drizzle', harga: 4000),
        ],
        deskripsi: 'Brownies cokelat panggang bertekstur fudgy dan manis pas.',
        gambarUrl:
            'https://images.unsplash.com/photo-1649946818197-eef428feb811?auto=format&fit=crop&w=900&h=750&q=80',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_brownies',
            namaBahan: 'Fudgy Choco Brownies',
            jumlahPakai: 1,
          ),
        ],
      ),

      // 7. Paket Bundling
      const MenuItemModel(
        menuId: 'menu_bundling_pagi',
        nama: 'Bundling Pagi (Kopi Susu + Croissant)',
        kategori: 'Paket Bundling',
        harga: 46000,
        diskonTipe: PromoType.nominal,
        diskonNilai: 7000,
        labelVisual: 'Best Seller',
        hasSizeOption: true,
        largeUpcharge: 5000,
        customAddons: MenuAddonOption.defaultDrinkAddons,
        deskripsi:
            'Paket hemat Es Kopi Susu Mayra + Butter Croissant hangat (Hemat Rp 7.000).',
        gambarUrl:
            'https://images.unsplash.com/photo-1763647872237-c76e660cf38b?auto=format&fit=crop&w=900&h=750&q=80',
        isAvailable: true,
        resep: [
          RecipeIngredient(
            inventoryItemId: 'inv_biji_kopi',
            namaBahan: 'Biji Kopi Espresso',
            jumlahPakai: 18,
          ),
          RecipeIngredient(
            inventoryItemId: 'inv_susu_uht',
            namaBahan: 'Susu Segar UHT',
            jumlahPakai: 150,
          ),
          RecipeIngredient(
            inventoryItemId: 'inv_gula_aren',
            namaBahan: 'Sirup Gula Aren & Butterscotch',
            jumlahPakai: 25,
          ),
          RecipeIngredient(
            inventoryItemId: 'inv_croissant',
            namaBahan: 'Croissant Frozen Bake',
            jumlahPakai: 1,
          ),
        ],
      ),
    ];

    final batch = _firestore.batch();
    for (final item in defaults) {
      batch.set(_ref.doc(item.menuId), item.toMap());
    }
    await batch.commit();
  }
}
