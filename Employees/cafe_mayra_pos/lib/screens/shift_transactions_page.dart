import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';
import 'shift_page.dart';
import 'transactions_page.dart';

class ShiftTransactionsPage extends StatelessWidget {
  const ShiftTransactionsPage({
    super.key,
    required this.currentUser,
    required this.openShift,
    required this.allShifts,
    required this.orders,
    this.menus = const [],
    required this.settings,
    required this.shiftRepo,
    required this.orderRepo,
  });

  final AppUser currentUser;
  final ShiftModel? openShift;
  final List<ShiftModel> allShifts;
  final List<OrderModel> orders;
  final List<MenuItemModel> menus;
  final CafeSettings settings;
  final ShiftRepository shiftRepo;
  final OrderRepository orderRepo;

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
                  icon: Icon(Icons.schedule_rounded),
                  text: 'Shift Kasir',
                ),
                Tab(
                  icon: Icon(Icons.receipt_long_rounded),
                  text: 'Riwayat Transaksi',
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                ShiftPage(
                  currentUser: currentUser,
                  openShift: openShift,
                  allShifts: allShifts,
                  shiftRepo: shiftRepo,
                ),
                TransactionsPage(
                  currentUser: currentUser,
                  orders: orders,
                  menus: menus,
                  settings: settings,
                  orderRepo: orderRepo,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
