import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../services/window_launcher.dart';
import '../theme/pos_theme.dart';
import '../widgets/debug_reset_dialog.dart';
import 'barista_queue_page.dart';
import 'cafe_settings_page.dart';
import 'customer_accounts_page.dart';
import 'customer_display_window_page.dart';
import 'inventory_page.dart';
import 'menu_management_page.dart';
import 'pos_cashier_page.dart';
import 'promo_management_page.dart';
import 'reports_page.dart';
import 'second_display_config_page.dart';
import 'staff_management_page.dart';
import 'transactions_page.dart';

enum _NavId {
  posCashier,
  baristaQueue,
  transactions,
  reports,
  staff,
  customers,
  menuCatalog,
  promos,
  inventory,
  secondDisplayConfig,
  settings,
}

class _NavItem {
  const _NavItem({
    required this.id,
    required this.label,
    required this.icon,
  });

  final _NavId id;
  final String label;
  final IconData icon;
}

class _NavGroup {
  const _NavGroup({
    required this.keyId,
    required this.label,
    required this.icon,
    required this.children,
  });

  final String keyId;
  final String label;
  final IconData icon;
  final List<_NavItem> children;
}

class PosShell extends StatefulWidget {
  const PosShell({
    super.key,
    required this.currentUser,
    required this.authService,
  });

  final AppUser currentUser;
  final AuthService authService;

  @override
  State<PosShell> createState() => _PosShellState();
}

class _PosShellState extends State<PosShell> {
  final _menuRepo = MenuRepository();
  final _promoRepo = PromoRepository();
  final _orderRepo = OrderRepository();
  final _inventoryRepo = InventoryRepository();
  final _shiftRepo = ShiftRepository();
  final _settingsRepo = SettingsRepository();
  final _debugResetService = DebugResetService();
  final _posDraft = PosWalkInDraft();

  late _NavId _selectedNav;
  int _resetVersion = 0;

  CafeSettings _settings = const CafeSettings();
  List<MenuItemModel> _menus = const [];
  List<OrderModel> _orders = const [];
  List<OrderModel> _waitingOrders = const [];
  List<OrderModel> _paidOrders = const [];
  int _baristaWaitingCount = 0;
  List<InventoryItem> _inventory = const [];
  List<StockMutationLog> _stockLogs = const [];
  int _lowStockCount = 0;
  List<PromoModel> _promos = const [];
  List<ShiftModel> _allShifts = const [];
  List<AppUser> _allUsers = const [];
  ShiftModel? _openShift;

  final List<StreamSubscription<dynamic>> _subs = [];
  bool _stockLogsBound = false;
  bool _promosBound = false;
  bool _shiftsBound = false;
  bool _usersBound = false;

  @override
  void initState() {
    super.initState();
    _selectedNav = _defaultNavForRole(widget.currentUser.role);
    _bindCoreStreams();
    _ensureStreamsForNav(_selectedNav);
  }

  bool _navUses(Set<_NavId> pages) => pages.contains(_selectedNav);

  void _selectNav(_NavId id) {
    _ensureStreamsForNav(id);
    if (_selectedNav == id) return;
    setState(() => _selectedNav = id);
  }

  void _bindCoreStreams() {
    _subs.add(
      _settingsRepo.watchSettings().listen((s) {
        final nameChanged = s.namaKafe != _settings.namaKafe;
        _settings = s;
        if (!mounted) return;
        if (nameChanged ||
            _navUses(const {
              _NavId.posCashier,
              _NavId.baristaQueue,
              _NavId.transactions,
              _NavId.reports,
              _NavId.menuCatalog,
              _NavId.secondDisplayConfig,
              _NavId.settings,
            })) {
          setState(() {});
        }
      }),
    );
    _subs.add(
      _menuRepo.watchMenus().listen((list) {
        _menus = list;
        if (!mounted) return;
        if (_navUses(const {
          _NavId.posCashier,
          _NavId.baristaQueue,
          _NavId.transactions,
          _NavId.reports,
          _NavId.menuCatalog,
          _NavId.promos,
          _NavId.secondDisplayConfig,
        })) {
          setState(() {});
        }
      }),
    );
    _subs.add(
      _orderRepo.watchAllOrders().listen((orders) {
        if (!mounted) return;
        final waiting = orders
            .where((o) => o.statusBayar == PaymentStatus.belumBayar)
            .toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        final paid = orders
            .where((o) => o.statusBayar == PaymentStatus.lunas)
            .toList();
        final baristaWaiting = paid
            .where((o) => o.statusPesanan == OrderStatus.menunggu)
            .length;
        final badgeChanged = waiting.length != _waitingOrders.length ||
            baristaWaiting != _baristaWaitingCount;
        _orders = orders;
        _waitingOrders = waiting;
        _paidOrders = paid;
        _baristaWaitingCount = baristaWaiting;
        if (badgeChanged ||
            _navUses(const {
              _NavId.posCashier,
              _NavId.baristaQueue,
              _NavId.transactions,
              _NavId.reports,
              _NavId.customers,
            })) {
          setState(() {});
        }
      }),
    );
    _subs.add(
      _inventoryRepo.watchInventory().listen((inv) {
        if (!mounted) return;
        final lowCount = inv.where((i) => i.isLowStock).length;
        final badgeChanged = lowCount != _lowStockCount;
        _inventory = inv;
        _lowStockCount = lowCount;
        if (badgeChanged ||
            _navUses(const {
              _NavId.posCashier,
              _NavId.baristaQueue,
              _NavId.reports,
              _NavId.menuCatalog,
              _NavId.inventory,
            })) {
          setState(() {});
        }
      }),
    );
  }

  /// Lazily attaches non-badge Firestore streams only when the user opens a
  /// menu that consumes them.
  void _ensureStreamsForNav(_NavId nav) {
    if (!_stockLogsBound && nav == _NavId.inventory) {
      _stockLogsBound = true;
      _subs.add(
        _inventoryRepo.watchStockLogs().listen((logs) {
          _stockLogs = logs;
          if (!mounted) return;
          if (_selectedNav == _NavId.inventory) {
            setState(() {});
          }
        }),
      );
    }

    if (!_promosBound &&
        (nav == _NavId.promos ||
            nav == _NavId.secondDisplayConfig ||
            nav == _NavId.settings)) {
      _promosBound = true;
      _subs.add(
        _promoRepo.watchPromos().listen((promos) {
          _promos = promos;
          if (!mounted) return;
          if (_navUses(const {
            _NavId.promos,
            _NavId.secondDisplayConfig,
            _NavId.settings,
          })) {
            setState(() {});
          }
        }),
      );
    }

    if (!_shiftsBound &&
        (nav == _NavId.posCashier ||
            nav == _NavId.reports ||
            nav == _NavId.settings)) {
      _shiftsBound = true;
      _subs.add(
        _shiftRepo.watchAllShifts().listen((shifts) {
          if (!mounted) return;
          ShiftModel? active;
          for (final s in shifts) {
            if (s.kasirId == widget.currentUser.uid &&
                s.statusShift == ShiftStatus.open) {
              active = s;
              break;
            }
          }
          _allShifts = shifts;
          _openShift = active;
          if (_navUses(const {_NavId.reports, _NavId.posCashier})) {
            setState(() {});
          }
        }),
      );
    }

    if (!_usersBound &&
        (nav == _NavId.posCashier || nav == _NavId.customers)) {
      _usersBound = true;
      _subs.add(
        widget.authService.watchAllUsers().listen((users) {
          _allUsers = users;
          if (!mounted) return;
          if (_navUses(const {_NavId.posCashier, _NavId.customers})) {
            setState(() {});
          }
        }),
      );
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  void _openSecondDisplay() {
    final opened = WindowLauncher.openCustomerDisplayWindow();
    if (!opened && mounted) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => const CustomerDisplayWindowPage(),
        ),
      );
    }
  }

  Future<void> _openDebugResetDialog() async {
    final role = widget.currentUser.role;
    final result = await showDialog<DebugResetResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DebugResetDialog(
        canResetCatalog: role.canManageCatalogAndStock,
        canResetUsers: role.canManageStaffAndSettings,
        onOpenSecondDisplay: _openSecondDisplay,
        onConfirmReset: ({
          required clearOrders,
          required clearShifts,
          required clearUsers,
          required resetCustomerDisplay,
          required resetInventory,
          required resetMenus,
          required resetPromos,
          required resetSettings,
        }) =>
            _debugResetService.resetAppData(
          clearOrders: clearOrders,
          clearShifts: clearShifts,
          clearUsers: clearUsers,
          keepUid: widget.currentUser.uid,
          resetCustomerDisplay: resetCustomerDisplay,
          resetInventory: resetInventory,
          resetMenus: resetMenus,
          resetPromos: resetPromos,
          resetSettings: resetSettings,
        ),
        onSeedSampleOrders: () => _debugResetService.seedSampleOrders(
          count: 100,
          menuCatalog: _menus,
          customers: _allUsers,
          settings: _settings,
          staffUid: widget.currentUser.uid,
        ),
        onSeedSampleCustomers: role.canManageStaffAndSettings
            ? () => _debugResetService.seedSampleCustomers(count: 100)
            : null,
        onSeedSampleInventory: role.canManageCatalogAndStock
            ? () => _debugResetService.seedSampleInventory()
            : null,
        onSeedSampleMenus: role.canManageCatalogAndStock
            ? () => _debugResetService.seedSampleMenus(
                  inventoryCatalog: _inventory,
                )
            : null,
        onSeedSamplePromos: role.canManageCatalogAndStock
            ? () => _debugResetService.seedSamplePromos()
            : null,
        onClearCustomerUsers: role.canManageStaffAndSettings
            ? () => _debugResetService.deleteAllCustomerUsers(
                  keepUid: widget.currentUser.uid,
                )
            : null,
      ),
    );
    if (result == null || !mounted) return;
    _posDraft.resetAll();
    setState(() {
      _resetVersion++;
      _selectedNav = _defaultNavForRole(widget.currentUser.role);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: PosColors.sage,
        content: Text(result.toSummaryText()),
      ),
    );
  }

  _NavId _defaultNavForRole(UserRole role) {
    switch (role) {
      case UserRole.barista:
        return _NavId.posCashier;
      case UserRole.manager:
      case UserRole.admin:
        return _NavId.reports;
      case UserRole.customer:
        return _NavId.posCashier;
    }
  }

  List<_NavGroup> _navGroupsForRole(UserRole role) {
    final groups = <_NavGroup>[];

    if (role.canOperatePos || role.canOperateBarista) {
      groups.add(
        _NavGroup(
          keyId: 'operations',
          label: 'Operasional',
          icon: Icons.storefront_outlined,
          children: [
            if (role.canOperatePos)
              const _NavItem(
                id: _NavId.posCashier,
                label: 'Kasir POS',
                icon: Icons.point_of_sale_outlined,
              ),
            if (role.canOperateBarista)
              const _NavItem(
                id: _NavId.baristaQueue,
                label: 'Antrean Customer',
                icon: Icons.format_list_numbered_rounded,
              ),
          ],
        ),
      );
    }

    if (role.canOperatePos || role.canOperateBarista || role.canViewReports) {
      groups.add(
        _NavGroup(
          keyId: 'finance',
          label: 'Keuangan',
          icon: Icons.account_balance_wallet_outlined,
          children: [
            const _NavItem(
              id: _NavId.transactions,
              label: 'Riwayat Transaksi',
              icon: Icons.receipt_long_outlined,
            ),
            if (role.canViewReports)
              const _NavItem(
                id: _NavId.reports,
                label: 'Laporan & HPP',
                icon: Icons.bar_chart_rounded,
              ),
          ],
        ),
      );
    }

    if (role.canManageStaffAndSettings || role.canOperatePos) {
      groups.add(
        _NavGroup(
          keyId: 'accounts',
          label: 'Akun',
          icon: Icons.people_outline_rounded,
          children: [
            if (role.canManageStaffAndSettings)
              const _NavItem(
                id: _NavId.staff,
                label: 'Staff',
                icon: Icons.manage_accounts_outlined,
              ),
            if (role.canOperatePos)
              const _NavItem(
                id: _NavId.customers,
                label: 'Customer',
                icon: Icons.people_outline_rounded,
              ),
          ],
        ),
      );
    }

    if (role.canManageCatalogAndStock) {
      groups.add(
        const _NavGroup(
          keyId: 'products',
          label: 'Menu & Promo',
          icon: Icons.menu_book_outlined,
          children: [
            _NavItem(
              id: _NavId.menuCatalog,
              label: 'Katalog Menu',
              icon: Icons.menu_book_outlined,
            ),
            _NavItem(
              id: _NavId.promos,
              label: 'Promo Customer',
              icon: Icons.local_offer_outlined,
            ),
            _NavItem(
              id: _NavId.inventory,
              label: 'Stok Bahan Baku',
              icon: Icons.inventory_2_outlined,
            ),
          ],
        ),
      );
    }

    if (role.canManageCatalogAndStock || role.canManageStaffAndSettings) {
      groups.add(
        _NavGroup(
          keyId: 'settings_group',
          label: 'Pengaturan',
          icon: Icons.settings_outlined,
          children: [
            const _NavItem(
              id: _NavId.secondDisplayConfig,
              label: 'Layar Pelanggan',
              icon: Icons.monitor_outlined,
            ),
            if (role.canManageStaffAndSettings)
              const _NavItem(
                id: _NavId.settings,
                label: 'Pengaturan Kafe',
                icon: Icons.tune_outlined,
              ),
          ],
        ),
      );
    }

    return groups;
  }

  String _navLabelFor(_NavId id) {
    switch (id) {
      case _NavId.posCashier:
        return 'Kasir POS';
      case _NavId.baristaQueue:
        return 'Antrean Customer';
      case _NavId.transactions:
        return 'Riwayat Transaksi';
      case _NavId.reports:
        return 'Laporan & HPP';
      case _NavId.staff:
        return 'Staff';
      case _NavId.customers:
        return 'Customer';
      case _NavId.menuCatalog:
        return 'Katalog Menu';
      case _NavId.promos:
        return 'Promo Customer';
      case _NavId.inventory:
        return 'Stok Bahan Baku';
      case _NavId.secondDisplayConfig:
        return 'Layar Pelanggan';
      case _NavId.settings:
        return 'Pengaturan Kafe';
    }
  }

  Widget _buildNavPage(BuildContext context, _NavId nav) {
    switch (nav) {
      case _NavId.posCashier:
        return PosCashierPage(
          key: ValueKey('pos_cashier_$_resetVersion'),
          currentUser: widget.currentUser,
          menus: _menus,
          inventory: _inventory,
          waitingOrders: _waitingOrders,
          paidOrders: _paidOrders,
          customers: _allUsers
              .where((u) => u.role == UserRole.customer)
              .toList(),
          openShift: _openShift,
          settings: _settings,
          orderRepo: _orderRepo,
          shiftRepo: _shiftRepo,
          draft: _posDraft,
        );
      case _NavId.baristaQueue:
        return BaristaQueuePage(
          paidOrders: _paidOrders,
          settings: _settings,
          menus: _menus,
          inventory: _inventory,
          orderRepo: _orderRepo,
        );
      case _NavId.transactions:
        return TransactionsPage(
          currentUser: widget.currentUser,
          orders: _orders,
          menus: _menus,
          settings: _settings,
          orderRepo: _orderRepo,
        );
      case _NavId.reports:
        return ReportsPage(
          orders: _orders,
          shifts: _allShifts,
          settings: _settings,
          menus: _menus,
          inventory: _inventory,
        );
      case _NavId.staff:
        return StaffManagementPage(
          currentUser: widget.currentUser,
          authService: widget.authService,
        );
      case _NavId.customers:
        return CustomerAccountsPage(
          orders: _orders,
          users: _allUsers,
          authService: widget.authService,
        );
      case _NavId.menuCatalog:
        return MenuManagementPage(
          menus: _menus,
          inventory: _inventory,
          settings: _settings,
          menuRepo: _menuRepo,
          inventoryRepo: _inventoryRepo,
          settingsRepo: _settingsRepo,
        );
      case _NavId.promos:
        return PromoManagementPage(
          promos: _promos,
          promoRepo: _promoRepo,
        );
      case _NavId.inventory:
        return InventoryPage(
          inventory: _inventory,
          stockLogs: _stockLogs,
          inventoryRepo: _inventoryRepo,
        );
      case _NavId.secondDisplayConfig:
        return SecondDisplayConfigPage(
          settings: _settings,
          promos: _promos,
          menus: _menus,
          settingsRepo: _settingsRepo,
        );
      case _NavId.settings:
        return CafeSettingsPage(
          settings: _settings,
          settingsRepo: _settingsRepo,
          orders: _orders,
          menus: _menus,
          inventory: _inventory,
          promos: _promos,
          shifts: _allShifts,
          onOpenReports: widget.currentUser.role.canViewReports
              ? () => _selectNav(_NavId.reports)
              : null,
          onOpenDebugReset: _openDebugResetDialog,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final navGroups = _navGroupsForRole(widget.currentUser.role);
    final allNavIds = navGroups.expand((g) => g.children).map((c) => c.id);
    if (!allNavIds.contains(_selectedNav)) {
      _selectedNav = navGroups.first.children.first.id;
      _ensureStreamsForNav(_selectedNav);
    }

    final body = LazyMenuGate(
      key: ValueKey('lazy_nav_${_selectedNav.name}'),
      label: _navLabelFor(_selectedNav),
      builder: (ctx) => _buildNavPage(ctx, _selectedNav),
    );

    final sidebar = _Sidebar(
      cafeName: _settings.namaKafe,
      user: widget.currentUser,
      navGroups: navGroups,
      selectedNav: _selectedNav,
      waitingPayCount: _waitingOrders.length,
      baristaQueueCount: _baristaWaitingCount,
      lowStockCount: _lowStockCount,
      onSelect: _selectNav,
      onDebugReset: _openDebugResetDialog,
      onLogout: () => widget.authService.signOut(),
    );

    final themedBody = _WarmDotCanvas(child: body);

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 1120) {
          return Scaffold(
            body: Row(
              children: [
                SizedBox(
                  width: 256,
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: const BoxDecoration(
                      border: Border(
                        right: BorderSide(color: PosColors.border),
                      ),
                    ),
                    child: sidebar,
                  ),
                ),
                Expanded(child: themedBody),
              ],
            ),
          );
        }
        if (constraints.maxWidth >= 700) {
          return Scaffold(
            drawer: Drawer(child: sidebar),
            body: Row(
              children: [
                _CompactNavRail(
                  cafeName: _settings.namaKafe,
                  user: widget.currentUser,
                  navGroups: navGroups,
                  selectedNav: _selectedNav,
                  waitingPayCount: _waitingOrders.length,
                  baristaQueueCount: _baristaWaitingCount,
                  lowStockCount: _lowStockCount,
                  onSelect: _selectNav,
                  onDebugReset: _openDebugResetDialog,
                  onLogout: () => widget.authService.signOut(),
                ),
                const VerticalDivider(width: 1, color: PosColors.border),
                Expanded(child: themedBody),
              ],
            ),
          );
        }
        return Scaffold(
          appBar: AppBar(
            backgroundColor: PosColors.caramel,
            foregroundColor: Colors.white,
            title: Text(
              _settings.namaKafe,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Center(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      widget.currentUser.role.label,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          drawer: Drawer(child: sidebar),
          body: themedBody,
        );
      },
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.cafeName,
    required this.user,
    required this.navGroups,
    required this.selectedNav,
    required this.waitingPayCount,
    required this.baristaQueueCount,
    required this.lowStockCount,
    required this.onSelect,
    required this.onDebugReset,
    required this.onLogout,
  });

  final String cafeName;
  final AppUser user;
  final List<_NavGroup> navGroups;
  final _NavId selectedNav;
  final int waitingPayCount;
  final int baristaQueueCount;
  final int lowStockCount;
  final ValueChanged<_NavId> onSelect;
  final VoidCallback onDebugReset;
  final VoidCallback onLogout;

  int _badgeForItem(_NavId id) {
    switch (id) {
      case _NavId.posCashier:
        return waitingPayCount;
      case _NavId.baristaQueue:
        return baristaQueueCount;
      case _NavId.inventory:
        return lowStockCount;
      default:
        return 0;
    }
  }

  Color _badgeColorForItem(_NavId id) {
    return id == _NavId.inventory ? PosColors.danger : PosColors.caramel;
  }

  Widget _buildNavItemTile(BuildContext context, _NavItem item) {
    final selected = item.id == selectedNav;
    final badgeCount = _badgeForItem(item.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: selected ? PosColors.sidebarActive : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          dense: true,
          visualDensity: VisualDensity.compact,
          selected: selected,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          leading: Icon(
            item.icon,
            size: 19,
            color: selected ? PosColors.caramel : PosColors.mutedText,
          ),
          title: Text(
            item.label,
            style: TextStyle(
              color: selected ? PosColors.caramel : PosColors.espresso,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              fontSize: 13.5,
            ),
          ),
          trailing: badgeCount > 0
              ? CircleAvatar(
                  radius: 10,
                  backgroundColor: _badgeColorForItem(item.id),
                  child: Text(
                    '$badgeCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              : null,
          onTap: () {
            onSelect(item.id);
            if (Scaffold.maybeOf(context)?.isDrawerOpen == true) {
              Navigator.pop(context);
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: PosColors.sidebar,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const CircleAvatar(
                        backgroundColor: PosColors.caramel,
                        child: Icon(Icons.local_cafe, color: Colors.white),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          cafeName,
                          style: const TextStyle(
                            color: PosColors.espresso,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: PosColors.softCream,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: PosColors.border),
                    ),
                    child: Row(
                      children: [
                        UserProfileAvatar(
                          name: user.nama,
                          photoUrl: user.effectivePhotoUrl,
                          radius: 14,
                          backgroundColor: PosColors.caramel,
                          foregroundColor: Colors.white,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            user.nama,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: PosColors.espresso,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: PosColors.caramel,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            user.role.label,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(color: PosColors.border, height: 1),
            Expanded(
              child: ClipRect(
                child: Material(
                  color: PosColors.sidebar,
                  clipBehavior: Clip.hardEdge,
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                        vertical: 12, horizontal: 10),
                    children: [
                      for (int gIdx = 0; gIdx < navGroups.length; gIdx++) ...[
                        if (gIdx > 0) const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                          child: Text(
                            navGroups[gIdx].label.toUpperCase(),
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.9,
                              color: PosColors.mutedText,
                            ),
                          ),
                        ),
                        ...navGroups[gIdx]
                            .children
                            .map((item) => _buildNavItemTile(context, item)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const Divider(color: PosColors.border, height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: OutlinedButton.icon(
                onPressed: () {
                  if (Scaffold.maybeOf(context)?.isDrawerOpen == true) {
                    Navigator.pop(context);
                  }
                  onDebugReset();
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: PosColors.espresso,
                  side: const BorderSide(color: PosColors.border),
                  backgroundColor: PosColors.softCream,
                  minimumSize: const Size.fromHeight(42),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(
                  Icons.bug_report_outlined,
                  color: PosColors.caramel,
                  size: 18,
                ),
                label: const Text(
                  'Debug',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
              child: TextButton.icon(
                onPressed: onLogout,
                style: TextButton.styleFrom(
                  foregroundColor: PosColors.danger,
                ),
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Keluar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactNavRail extends StatelessWidget {
  const _CompactNavRail({
    required this.cafeName,
    required this.user,
    required this.navGroups,
    required this.selectedNav,
    required this.waitingPayCount,
    required this.baristaQueueCount,
    required this.lowStockCount,
    required this.onSelect,
    required this.onDebugReset,
    required this.onLogout,
  });

  final String cafeName;
  final AppUser user;
  final List<_NavGroup> navGroups;
  final _NavId selectedNav;
  final int waitingPayCount;
  final int baristaQueueCount;
  final int lowStockCount;
  final ValueChanged<_NavId> onSelect;
  final VoidCallback onDebugReset;
  final VoidCallback onLogout;

  int _badgeForItem(_NavId id) {
    switch (id) {
      case _NavId.posCashier:
        return waitingPayCount;
      case _NavId.baristaQueue:
        return baristaQueueCount;
      case _NavId.inventory:
        return lowStockCount;
      default:
        return 0;
    }
  }

  String _shortLabel(_NavItem item) {
    switch (item.id) {
      case _NavId.posCashier:
        return 'Kasir';
      case _NavId.baristaQueue:
        return 'Antrean';
      case _NavId.transactions:
        return 'Transaksi';
      case _NavId.reports:
        return 'Laporan';
      case _NavId.menuCatalog:
        return 'Menu';
      case _NavId.inventory:
        return 'Stok';
      case _NavId.promos:
        return 'Promo';
      case _NavId.secondDisplayConfig:
        return 'Layar 2';
      case _NavId.settings:
        return 'Setelan';
      case _NavId.staff:
        return 'Staff';
      case _NavId.customers:
        return 'Customer';
    }
  }

  @override
  Widget build(BuildContext context) {
    final allItems = navGroups.expand((g) => g.children).toList();
    return Material(
      color: PosColors.sidebar,
      child: SafeArea(
        child: SizedBox(
          width: 82,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Tooltip(
                message: '$cafeName • Buka Menu Lengkap',
                child: IconButton(
                  onPressed: () => Scaffold.maybeOf(context)?.openDrawer(),
                  icon: const CircleAvatar(
                    radius: 18,
                    backgroundColor: PosColors.caramel,
                    child: Icon(Icons.menu_rounded, color: Colors.white, size: 18),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              const Divider(color: PosColors.border, height: 1),
              Expanded(
                child: ClipRect(
                  child: Material(
                    color: PosColors.sidebar,
                    clipBehavior: Clip.hardEdge,
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(
                          vertical: 8, horizontal: 6),
                      itemCount: allItems.length,
                      itemBuilder: (context, idx) {
                        final item = allItems[idx];
                        final selected = item.id == selectedNav;
                        final badge = _badgeForItem(item.id);
                        final badgeColor = item.id == _NavId.inventory
                            ? PosColors.danger
                            : PosColors.caramel;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Tooltip(
                            message: item.label,
                            child: Material(
                              color: selected
                                  ? PosColors.sidebarActive
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => onSelect(item.id),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                    horizontal: 4,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Badge(
                                        isLabelVisible: badge > 0,
                                        backgroundColor: badgeColor,
                                        label: Text('$badge'),
                                        child: Icon(
                                          item.icon,
                                          size: 20,
                                          color: selected
                                              ? PosColors.caramel
                                              : PosColors.mutedText,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        _shortLabel(item),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: selected
                                              ? FontWeight.w800
                                              : FontWeight.w500,
                                          color: selected
                                              ? PosColors.caramel
                                              : PosColors.espresso,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              const Divider(color: PosColors.border, height: 1),
              IconButton(
                tooltip: 'Debug',
                onPressed: onDebugReset,
                icon: const Icon(
                  Icons.bug_report_outlined,
                  color: PosColors.caramel,
                  size: 20,
                ),
              ),
              const SizedBox(height: 4),
              Tooltip(
                message: '${user.nama} (${user.role.label})',
                child: UserProfileAvatar(
                  name: user.nama,
                  photoUrl: user.effectivePhotoUrl,
                  radius: 15,
                  backgroundColor: PosColors.caramel,
                  foregroundColor: Colors.white,
                  borderColor: PosColors.border,
                ),
              ),
              const SizedBox(height: 2),
              IconButton(
                tooltip: 'Keluar (${user.nama})',
                onPressed: onLogout,
                icon: const Icon(
                  Icons.logout_rounded,
                  color: PosColors.danger,
                  size: 20,
                ),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }
}

class _WarmDotCanvas extends StatelessWidget {
  const _WarmDotCanvas({required this.child});

  final Widget child;

  static const Widget _backdrop = IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(painter: _WarmDotPainter()),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: PosColors.canvas),
        _backdrop,
        child,
      ],
    );
  }
}

class _WarmDotPainter extends CustomPainter {
  const _WarmDotPainter();

  static Size? _cachedSize;
  static Float32List? _cachedPoints;
  static final Paint _dotPaint = Paint()
    ..color = PosColors.dot
    ..strokeWidth = 2.4
    ..strokeCap = StrokeCap.round;

  static Float32List _pointsFor(Size size) {
    if (_cachedSize == size && _cachedPoints != null) {
      return _cachedPoints!;
    }
    const step = 28.0;
    final cols = ((size.width - 14) / step).floor().clamp(0, 200) + 1;
    final rows = ((size.height - 14) / step).floor().clamp(0, 200) + 1;
    final pts = Float32List(cols * rows * 2);
    int idx = 0;
    for (int r = 0; r < rows; r++) {
      final y = 14.0 + r * step;
      if (y >= size.height) break;
      for (int c = 0; c < cols; c++) {
        final x = 14.0 + c * step;
        if (x >= size.width) break;
        pts[idx++] = x;
        pts[idx++] = y;
      }
    }
    final trimmed = idx == pts.length ? pts : pts.sublist(0, idx);
    _cachedSize = size;
    _cachedPoints = trimmed;
    return trimmed;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final points = _pointsFor(size);
    if (points.isNotEmpty) {
      canvas.drawRawPoints(ui.PointMode.points, points, _dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Defers heavy destination-page tree construction by one frame when switching
/// to a newly opened menu so sidebar/drawer transitions remain responsive.
class LazyMenuGate extends StatefulWidget {
  const LazyMenuGate({
    super.key,
    required this.label,
    required this.builder,
  });

  final String label;
  final WidgetBuilder builder;

  @override
  State<LazyMenuGate> createState() => _LazyMenuGateState();
}

class _LazyMenuGateState extends State<LazyMenuGate> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _scheduleLoad();
  }

  void _scheduleLoad() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_ready) {
        setState(() => _ready = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) {
      return widget.builder(context);
    }
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        decoration: BoxDecoration(
          color: PosColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: PosColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(height: 12),
            Text(
              'Memuat ${widget.label}...',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: PosColors.espresso,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
