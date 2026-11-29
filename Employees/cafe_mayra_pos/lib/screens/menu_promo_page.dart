import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';
import 'menu_management_page.dart';
import 'promo_management_page.dart';

class MenuPromoPage extends StatelessWidget {
  const MenuPromoPage({
    super.key,
    required this.menus,
    required this.inventory,
    required this.promos,
    this.settings = const CafeSettings(),
    required this.menuRepo,
    required this.inventoryRepo,
    required this.promoRepo,
    this.settingsRepo,
  });

  final List<MenuItemModel> menus;
  final List<InventoryItem> inventory;
  final List<PromoModel> promos;
  final CafeSettings settings;
  final MenuRepository menuRepo;
  final InventoryRepository inventoryRepo;
  final PromoRepository promoRepo;
  final SettingsRepository? settingsRepo;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Material(
            color: PosColors.surface,
            child: const TabBar(
              labelColor: PosColors.espresso,
              indicatorColor: PosColors.caramel,
              tabs: [
                Tab(
                  icon: Icon(Icons.restaurant_menu_rounded),
                  text: 'Kelola Menu',
                ),
                Tab(
                  icon: Icon(Icons.local_offer_rounded),
                  text: 'Promo Aplikasi Customer',
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                MenuManagementPage(
                  menus: menus,
                  inventory: inventory,
                  settings: settings,
                  menuRepo: menuRepo,
                  inventoryRepo: inventoryRepo,
                  settingsRepo: settingsRepo,
                ),
                PromoManagementPage(
                  promos: promos,
                  promoRepo: promoRepo,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
