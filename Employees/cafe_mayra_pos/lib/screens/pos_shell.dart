import 'dart:async';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../services/sound_alert_service.dart';
import '../services/window_launcher.dart';
import '../theme/pos_theme.dart';
import '../widgets/debug_reset_dialog.dart';
import '../widgets/operational_hours_field.dart';
import '../widgets/relation_blocked_dialog.dart';
import '../widgets/staggered_entrance.dart';
import 'addon_management_page.dart';
import 'barista_queue_page.dart';
import 'cafe_settings_page.dart';
import 'customer_accounts_page.dart';
import 'customer_app_config_page.dart';
import 'customer_display_window_page.dart';
import 'inventory_page.dart';
import 'manager_ai_chat_page.dart';
import 'media_gallery_page.dart';
import 'menu_management_page.dart';
import 'pos_cashier_page.dart';
import 'reports_page.dart';
import 'second_display_config_page.dart';
import 'staff_management_page.dart';
import 'transactions_page.dart';

enum _NavId {
  posCashier,
  baristaQueue,
  transactions,
  reports,
  aiAssistant,
  staff,
  customers,
  menuCatalog,
  addonTemplates,
  inventory,
  mediaGallery,
  customerAppConfig,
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
    this.menuRepo,
    this.orderRepo,
    this.inventoryRepo,
    this.settingsRepo,
    this.debugResetService,
  });

  final AppUser currentUser;
  final AuthService authService;
  final MenuRepository? menuRepo;
  final OrderRepository? orderRepo;
  final InventoryRepository? inventoryRepo;
  final SettingsRepository? settingsRepo;
  final DebugResetService? debugResetService;

  @override
  State<PosShell> createState() => _PosShellState();
}

class _PosShellState extends State<PosShell> {
  late final MenuRepository _menuRepo = widget.menuRepo ?? MenuRepository();
  late final OrderRepository _orderRepo = widget.orderRepo ?? OrderRepository();
  late final InventoryRepository _inventoryRepo =
      widget.inventoryRepo ?? InventoryRepository();
  late final SettingsRepository _settingsRepo =
      widget.settingsRepo ?? SettingsRepository();
  late final DebugResetService _debugResetService =
      widget.debugResetService ?? DebugResetService();
  final _posDraft = PosWalkInDraft();

  late _NavId _selectedNav;
  final Set<_NavId> _loadedNavs = {};
  int _resetVersion = 0;
  int _posCashierTabNonce = 0;
  String _selectedBranchId = '';
  bool _syncingGlobalInventory = false;
  String _lastSyncedGlobalInventorySig = '';
  final Set<String> _deductingOrderIds = {};
  bool _ordersInitialized = false;
  final Set<String> _knownMobileOrderIds = {};
  final Set<String> _dismissedMobileOrderIds = {};
  final List<OrderModel> _mobileOrderAlerts = [];

  CafeSettings _settings = const CafeSettings();
  bool _settingsLoaded = false;
  List<MenuItemModel> _menus = const [];
  List<OrderModel> _orders = const [];
  List<OrderModel> _waitingOrders = const [];
  List<OrderModel> _paidOrders = const [];
  int _baristaWaitingCount = 0;
  List<InventoryItem> _inventory = const [];
  List<StockMutationLog> _stockLogs = const [];
  int _lowStockCount = 0;
  List<AppUser> _allUsers = const [];
  List<AppUser> _customerUsers = const [];

  final List<StreamSubscription<dynamic>> _subs = [];
  bool _stockLogsBound = false;
  bool _usersBound = false;

  CafeBranch get _activeBranch => _settings.resolveBranchById(_selectedBranchId);
  String get _activeBranchId => _activeBranch.branchId;

  void _recomputeBranchBadges() {
    final branchId = _activeBranchId;
    final defaultBranchId = _settings.primaryBranchId;
    _waitingOrders = _orders
        .where(
          (o) =>
              o.statusBayar == PaymentStatus.belumBayar &&
              o.belongsToBranch(branchId, defaultBranchId: defaultBranchId),
        )
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    _paidOrders = _orders
        .where(
          (o) =>
              o.statusBayar == PaymentStatus.lunas &&
              o.belongsToBranch(branchId, defaultBranchId: defaultBranchId),
        )
        .toList();
    _baristaWaitingCount = _paidOrders
        .where((o) => o.statusPesanan == OrderStatus.menunggu)
        .length;
    _lowStockCount = _inventory
        .where(
          (i) =>
              i.isLowStock &&
              i.belongsToBranch(branchId, defaultBranchId: defaultBranchId),
        )
        .length;
  }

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
        final displayToggleChanged =
            s.enableSecondDisplay != _settings.enableSecondDisplay;
        final branchListChanged =
            s.branches.length != _settings.branches.length;
        final rolePermsChanged =
            s.roleFeaturePermissions.toString() !=
                _settings.roleFeaturePermissions.toString();
        _settings = s;
        _settingsLoaded = true;
        if (_selectedBranchId.isNotEmpty) {
          _selectedBranchId = s.resolveBranchById(_selectedBranchId).branchId;
        }
        _recomputeBranchBadges();
        final allowedNavs = _navGroupsForRole(widget.currentUser.role)
            .expand((g) => g.children)
            .map((c) => c.id)
            .toList();
        if (allowedNavs.isNotEmpty && !allowedNavs.contains(_selectedNav)) {
          _selectedNav = allowedNavs.first;
          _ensureStreamsForNav(_selectedNav);
        }
        if (!mounted) return;
        if (nameChanged ||
            displayToggleChanged ||
            branchListChanged ||
            rolePermsChanged ||
            _navUses(const {
              _NavId.posCashier,
              _NavId.baristaQueue,
              _NavId.transactions,
              _NavId.reports,
              _NavId.aiAssistant,
              _NavId.staff,
              _NavId.menuCatalog,
              _NavId.addonTemplates,
              _NavId.inventory,
              _NavId.customerAppConfig,
              _NavId.secondDisplayConfig,
              _NavId.settings,
            })) {
          setState(() {});
        }
        _scheduleGlobalInventorySync(
          targetBranchId: branchListChanged ? null : _activeBranchId,
        );
        _schedulePendingCustomerStockDeductions();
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
          _NavId.aiAssistant,
          _NavId.menuCatalog,
          _NavId.addonTemplates,
          _NavId.customerAppConfig,
          _NavId.secondDisplayConfig,
        })) {
          setState(() {});
        }
        _scheduleGlobalInventorySync(targetBranchId: _activeBranchId);
        _schedulePendingCustomerStockDeductions();
      }),
    );
    _subs.add(
      _orderRepo.watchAllOrders().listen((orders) {
        if (!mounted) return;
        final prevWaitingCount = _waitingOrders.length;
        final prevBaristaCount = _baristaWaitingCount;
        final prevAlertSig = _mobileOrderAlerts
            .map((e) => '${e.orderId}:${e.statusBayar.value}:${e.statusPesanan.value}')
            .join('|');
        _orders = orders;
        _recomputeBranchBadges();
        _syncMobileOrderAlerts(orders);
        final nextAlertSig = _mobileOrderAlerts
            .map((e) => '${e.orderId}:${e.statusBayar.value}:${e.statusPesanan.value}')
            .join('|');
        final badgeChanged = _waitingOrders.length != prevWaitingCount ||
            _baristaWaitingCount != prevBaristaCount ||
            prevAlertSig != nextAlertSig;
        if (badgeChanged ||
            _navUses(const {
              _NavId.posCashier,
              _NavId.baristaQueue,
              _NavId.transactions,
              _NavId.reports,
              _NavId.aiAssistant,
              _NavId.customers,
            })) {
          setState(() {});
        }
        _schedulePendingCustomerStockDeductions();
      }),
    );
    _subs.add(
      _inventoryRepo.watchInventory().listen((inv) {
        if (!mounted) return;
        final prevLowCount = _lowStockCount;
        _inventory = inv;
        _recomputeBranchBadges();
        final badgeChanged = _lowStockCount != prevLowCount;
        if (badgeChanged ||
            _navUses(const {
              _NavId.posCashier,
              _NavId.baristaQueue,
              _NavId.reports,
              _NavId.aiAssistant,
              _NavId.menuCatalog,
              _NavId.addonTemplates,
              _NavId.inventory,
            })) {
          setState(() {});
        }
        _scheduleGlobalInventorySync(targetBranchId: _activeBranchId);
        _schedulePendingCustomerStockDeductions();
      }),
    );
  }

  bool _isActionableMobileOrder(OrderModel order) {
    if (order.tipeOrder != OrderType.appAndroid) return false;
    if (order.statusBayar == PaymentStatus.voided) return false;
    if (order.statusPesanan == OrderStatus.selesai) return false;
    return order.belongsToBranch(
      _activeBranchId,
      defaultBranchId: _settings.primaryBranchId,
    );
  }

  void _syncMobileOrderAlerts(List<OrderModel> orders) {
    final byId = {for (final o in orders) o.orderId: o};
    final refreshed = <OrderModel>[];
    for (final existing in _mobileOrderAlerts) {
      final latest = byId[existing.orderId];
      if (latest == null) continue;
      if (!_isActionableMobileOrder(latest)) continue;
      // If a Bayar di Kasir order has since been paid, clear the cashier alert.
      if (existing.statusBayar == PaymentStatus.belumBayar &&
          latest.statusBayar == PaymentStatus.lunas) {
        continue;
      }
      refreshed.add(latest);
    }
    _mobileOrderAlerts
      ..clear()
      ..addAll(refreshed);

    final mobileOrders = orders.where(_isActionableMobileOrder).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    if (!_ordersInitialized) {
      _ordersInitialized = true;
      for (final o in orders) {
        if (o.tipeOrder == OrderType.appAndroid) {
          _knownMobileOrderIds.add(o.orderId);
        }
      }
      final now = DateTime.now();
      for (final o in mobileOrders) {
        if (o.statusBayar == PaymentStatus.belumBayar &&
            !_dismissedMobileOrderIds.contains(o.orderId) &&
            now.difference(o.createdAt) <=
                OrderRepository.unpaidCashExpiryWarning) {
          _mobileOrderAlerts.add(o);
        }
      }
      return;
    }

    final newlyArrived = <OrderModel>[];
    for (final o in mobileOrders) {
      if (!_knownMobileOrderIds.contains(o.orderId) &&
          !_dismissedMobileOrderIds.contains(o.orderId)) {
        newlyArrived.add(o);
      }
    }
    for (final o in orders) {
      if (o.tipeOrder == OrderType.appAndroid) {
        _knownMobileOrderIds.add(o.orderId);
      }
    }
    if (newlyArrived.isEmpty) return;

    for (final o in newlyArrived.reversed) {
      _mobileOrderAlerts.removeWhere((e) => e.orderId == o.orderId);
      _mobileOrderAlerts.insert(0, o);
    }
    SoundAlertService.playNewOrderChime();
  }

  void _dismissMobileOrderAlert(String orderId) {
    setState(() {
      _dismissedMobileOrderIds.add(orderId);
      _mobileOrderAlerts.removeWhere((o) => o.orderId == orderId);
    });
  }

  void _openMobileOrderAlert(OrderModel order) {
    final role = widget.currentUser.role;
    final canCashier =
        _settings.roleCanAccessFeature(role, PosFeatureKey.posCashier);
    final canQueue =
        _settings.roleCanAccessFeature(role, PosFeatureKey.baristaQueue);

    setState(() {
      _dismissedMobileOrderIds.add(order.orderId);
      _mobileOrderAlerts.removeWhere((o) => o.orderId == order.orderId);
      if (order.statusBayar == PaymentStatus.belumBayar && canCashier) {
        _posDraft.activeTabIndex = 1;
        _posCashierTabNonce++;
        _ensureStreamsForNav(_NavId.posCashier);
        _selectedNav = _NavId.posCashier;
      } else if (canQueue) {
        _ensureStreamsForNav(_NavId.baristaQueue);
        _selectedNav = _NavId.baristaQueue;
      } else if (canCashier) {
        _ensureStreamsForNav(_NavId.posCashier);
        _selectedNav = _NavId.posCashier;
      }
    });
  }

  /// Automatically deducts raw materials & packaging (cups/bowls) for paid
  /// Customer App orders (e.g. QRIS) that could not write to `inventory`
  /// directly under `firestore.rules`. Idempotent via `inventory_deducted`.
  Future<void> _schedulePendingCustomerStockDeductions() async {
    if (!_settingsLoaded ||
        _menus.isEmpty ||
        _inventory.isEmpty ||
        _orders.isEmpty) {
      return;
    }
    final pending = _orders.where(
      (o) =>
          o.orderId.trim().isNotEmpty &&
          o.statusBayar == PaymentStatus.lunas &&
          !o.inventoryDeducted &&
          !_deductingOrderIds.contains(o.orderId),
    ).toList();
    if (pending.isEmpty) return;

    for (final order in pending) {
      _deductingOrderIds.add(order.orderId);
      try {
        await _orderRepo.deductInventoryForOrderIfNeeded(
          order,
          menuCatalog: _menus,
          inventoryCatalog: _inventory,
          settings: _settings,
        );
      } catch (_) {
        // Ignore best-effort failures (e.g. offline or fake test repos).
      } finally {
        _deductingOrderIds.remove(order.orderId);
      }
    }
  }

  Future<void> _scheduleGlobalInventorySync({
    String? targetBranchId,
    bool showNotice = false,
  }) async {
    if (_syncingGlobalInventory) return;
    if (_menus.isEmpty || _inventory.isEmpty) return;

    final missing = InventoryRepository.buildMissingGlobalBranchCopies(
      menus: _menus,
      inventory: _inventory,
      settings: _settings,
      targetBranchId: targetBranchId,
    );
    if (missing.isEmpty) return;

    final sortedIds = missing.map((m) => m.itemId).toList()..sort();
    final sig = '${targetBranchId ?? 'all'}::${sortedIds.join('|')}';
    if (sig == _lastSyncedGlobalInventorySig) return;

    _syncingGlobalInventory = true;
    try {
      final created = await _inventoryRepo.syncGlobalMenuIngredientsToBranches(
        menus: _menus,
        inventory: _inventory,
        settings: _settings,
        targetBranchId: targetBranchId,
      );
      _lastSyncedGlobalInventorySig = sig;
      if (showNotice && created.isNotEmpty && mounted) {
        final branchLabel = targetBranchId != null && targetBranchId.isNotEmpty
            ? _settings.resolveBranchById(targetBranchId).nama
            : 'cabang terkait';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: PosColors.sage,
            content: Text(
              '${created.length} bahan/kemasan menu global otomatis disalin ke $branchLabel dengan stok awal 0.',
            ),
          ),
        );
      }
    } catch (_) {
      // Ignore best-effort sync failures (e.g. offline or fake test repos).
    } finally {
      _syncingGlobalInventory = false;
    }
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

    if (!_usersBound &&
        (nav == _NavId.posCashier ||
            nav == _NavId.customers ||
            nav == _NavId.reports ||
            nav == _NavId.aiAssistant)) {
      _usersBound = true;
      _subs.add(
        widget.authService.watchAllUsers().listen((users) {
          _allUsers = users;
          _customerUsers = users
              .where((u) => u.role == UserRole.customer && !u.isGuest)
              .toList(growable: false);
          if (!mounted) return;
          if (_navUses(const {
            _NavId.posCashier,
            _NavId.customers,
            _NavId.reports,
            _NavId.aiAssistant,
          })) {
            setState(() {});
          }
        }),
      );
    }
  }

  @override
  void didUpdateWidget(covariant PosShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentUser.role != oldWidget.currentUser.role) {
      final navGroups = _navGroupsForRole(widget.currentUser.role);
      final allNavIds = navGroups.expand((g) => g.children).map((c) => c.id);
      if (allNavIds.isNotEmpty && !allNavIds.contains(_selectedNav)) {
        _selectedNav = allNavIds.first;
        _ensureStreamsForNav(_selectedNav);
      }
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
    if (!_settings.enableSecondDisplay) return;
    final branchId = _activeBranchId;
    final opened = WindowLauncher.openCustomerDisplayWindow(branchId: branchId);
    if (!opened && mounted) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) =>
              CustomerDisplayWindowPage(initialBranchId: branchId),
        ),
      );
    }
  }

  Future<({CafeBranch branch, bool copyFromPrimary})?>
      _showBranchEditorDialog([CafeBranch? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.nama ?? '');
    final addressCtrl = TextEditingController(text: existing?.alamat ?? '');
    final phoneCtrl = TextEditingController(text: existing?.telepon ?? '');
    var hours = existing?.jamOperasional.trim().isNotEmpty == true
        ? existing!.jamOperasional.trim()
        : '08.00 - 22.00 WIB';
    var isOpen = existing?.isOpen ?? true;
    var copyFromPrimary = true;
    String? error;

    final saved = await showDialog<({CafeBranch branch, bool copyFromPrimary})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'Tambah Cabang Baru' : 'Edit Cabang'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameCtrl,
                    inputFormatters: InputValidators.maxLength(80),
                    decoration: InputDecoration(
                      labelText: 'Nama Cabang',
                      hintText: 'Contoh: Cafe Mayra - Kemang',
                      errorText: error,
                    ),
                    onChanged: (_) {
                      if (error != null) setDlg(() => error = null);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: addressCtrl,
                    inputFormatters: InputValidators.maxLength(160),
                    decoration: const InputDecoration(
                      labelText: 'Alamat Cabang',
                      hintText: 'Alamat singkat cabang',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    inputFormatters: InputValidators.phone(),
                    onChanged: (_) {
                      if (error != null) setDlg(() => error = null);
                    },
                    decoration: const InputDecoration(
                      labelText: 'No. Telepon / WhatsApp Cabang',
                      hintText: 'Mis. 0812-xxxx-xxxx',
                    ),
                  ),
                  const SizedBox(height: 10),
                  OperationalHoursField(
                    value: hours,
                    onChanged: (v) => setDlg(() => hours = v),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: isOpen,
                    onChanged: (v) => setDlg(() => isOpen = v),
                    title: const Text(
                      'Status Cabang Buka',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                    ),
                  ),
                  if (existing == null) ...[
                    const SizedBox(height: 6),
                    Material(
                      color: PosColors.softCream,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: PosColors.border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: SwitchListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        value: copyFromPrimary,
                        activeTrackColor: PosColors.caramel,
                        onChanged: (v) => setDlg(() => copyFromPrimary = v),
                        title: const Text(
                          'Samakan menu & bahan baku dengan cabang utama?',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: PosColors.espresso,
                          ),
                        ),
                        subtitle: Text(
                          copyFromPrimary
                              ? 'Semua menu cabang utama & seluruh stok bahan baku/kemasan akan disalin ke cabang ini (stok awal 0).'
                              : 'Cabang baru mulai kosong (hanya menu Global yang tetap tampil).',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: PosColors.mutedText,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                final nameError = InputValidators.validateText(
                  nameCtrl.text,
                  label: 'Nama cabang',
                  minLength: 2,
                  maxLength: 80,
                );
                if (nameError != null) {
                  setDlg(() => error = nameError);
                  return;
                }
                final phoneError = InputValidators.validatePhone(
                  phoneCtrl.text,
                  required: false,
                  label: 'No. Telepon Cabang',
                );
                if (phoneError != null) {
                  setDlg(() => error = phoneError);
                  return;
                }
                final cleanName = nameCtrl.text.trim();
                final generatedId =
                    existing?.branchId ??
                    'cabang_${DateTime.now().millisecondsSinceEpoch}';
                Navigator.pop(
                  ctx,
                  (
                    branch: CafeBranch(
                      branchId: generatedId,
                      nama: cleanName,
                      alamat: addressCtrl.text.trim(),
                      telepon: phoneCtrl.text.trim(),
                      jamOperasional: hours.trim().isEmpty
                          ? '08.00 - 22.00 WIB'
                          : hours.trim(),
                      isOpen: isOpen,
                    ),
                    copyFromPrimary: existing == null && copyFromPrimary,
                  ),
                );
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      nameCtrl.dispose();
      addressCtrl.dispose();
      phoneCtrl.dispose();
    });
    return saved;
  }

  Future<void> _saveBranches(
    List<CafeBranch> updatedBranches, {
    CafeBranch? newlyAddedBranch,
    bool copyFromPrimary = false,
  }) async {
    final nextSettings = _settings.copyWith(branches: updatedBranches);
    setState(() {
      _settings = nextSettings;
      _selectedBranchId = nextSettings
          .resolveBranchById(_selectedBranchId)
          .branchId;
      _recomputeBranchBadges();
    });
    await _settingsRepo.saveSettings(nextSettings);

    if (newlyAddedBranch != null && copyFromPrimary) {
      try {
        final cloned = await _inventoryRepo.clonePrimaryBranchCatalogAndStock(
          targetBranchId: newlyAddedBranch.branchId,
          inventory: _inventory,
          menus: _menus,
          settings: nextSettings,
        );
        if (mounted &&
            (cloned.inventoryCount > 0 || cloned.menuCount > 0)) {
          final parts = <String>[
            if (cloned.inventoryCount > 0)
              '${cloned.inventoryCount} stok bahan/kemasan (stok awal 0)',
            if (cloned.menuCount > 0) '${cloned.menuCount} menu cabang',
          ];
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: PosColors.sage,
              content: Text(
                'Cabang "${newlyAddedBranch.nama}" disamakan dengan cabang utama: ${parts.join(' & ')} disalin.',
              ),
            ),
          );
        }
      } catch (_) {}
      return;
    }

    if (newlyAddedBranch == null) {
      await _scheduleGlobalInventorySync(showNotice: true);
    }
  }

  Future<void> _openBranchSwitcherDialog() async {
    final role = widget.currentUser.role;
    final canManageBranches =
        role.canManageCatalogAndStock || role.canManageCafeSettings;
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final branches = _settings.resolveBranches();
          final activeId = _activeBranchId;
          return AlertDialog(
            title: const Row(
              children: [
                Icon(
                  Icons.store_mall_directory_outlined,
                  color: PosColors.caramel,
                ),
                SizedBox(width: 10),
                Expanded(child: Text('Pindah & Kelola Cabang')),
              ],
            ),
            content: SizedBox(
              width: 520,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Pilih cabang operasional aktif untuk Kasir, Antrean, Menu, Stok, Riwayat, dan Laporan.',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: PosColors.mutedText,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: branches.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final branch = branches[idx];
                          final isActive = branch.branchId == activeId;
                          return Material(
                            color: isActive
                                ? PosColors.softCream
                                : Colors.white,
                            clipBehavior: Clip.antiAlias,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: isActive
                                    ? PosColors.caramel
                                    : PosColors.border,
                                width: isActive ? 1.5 : 1,
                              ),
                            ),
                            child: ListTile(
                              onTap: () {
                                setState(() {
                                  _selectedBranchId = branch.branchId;
                                  _recomputeBranchBadges();
                                });
                                Navigator.pop(dialogCtx);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Cabang aktif dipindah ke ${branch.nama}',
                                    ),
                                  ),
                                );
                                _scheduleGlobalInventorySync(
                                  targetBranchId: branch.branchId,
                                  showNotice: true,
                                );
                              },
                              leading: CircleAvatar(
                                radius: 18,
                                backgroundColor: isActive
                                    ? PosColors.caramel
                                    : PosColors.softCream,
                                child: Icon(
                                  isActive
                                      ? Icons.check_rounded
                                      : Icons.storefront_outlined,
                                  size: 18,
                                  color: isActive
                                      ? Colors.white
                                      : PosColors.espresso,
                                ),
                              ),
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      branch.nama,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: branch.isOpen
                                          ? PosColors.sage.withValues(
                                              alpha: 0.14,
                                            )
                                          : PosColors.danger.withValues(
                                              alpha: 0.12,
                                            ),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      branch.isOpen ? 'Buka' : 'Tutup',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: branch.isOpen
                                            ? PosColors.sage
                                            : PosColors.danger,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              subtitle: branch.alamat.trim().isNotEmpty
                                  ? Text(
                                      branch.alamat,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12),
                                    )
                                  : null,
                              trailing: canManageBranches
                                  ? Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Switch(
                                          value: branch.isOpen,
                                          onChanged: (nextOpen) async {
                                            final nextList = [
                                              for (final item in branches)
                                                if (item.branchId ==
                                                    branch.branchId)
                                                  CafeBranch(
                                                    branchId: item.branchId,
                                                    nama: item.nama,
                                                    alamat: item.alamat,
                                                    telepon: item.telepon,
                                                    jamOperasional:
                                                        item.jamOperasional,
                                                    isOpen: nextOpen,
                                                  )
                                                else
                                                  item,
                                            ];
                                            await _saveBranches(nextList);
                                            if (ctx.mounted) setDlg(() {});
                                          },
                                        ),
                                        IconButton(
                                          tooltip: 'Edit Cabang',
                                          icon: const Icon(
                                            Icons.edit_outlined,
                                            size: 18,
                                          ),
                                          onPressed: () async {
                                            final edited =
                                                await _showBranchEditorDialog(
                                              branch,
                                            );
                                            if (edited == null) return;
                                            final nextList = [
                                              for (final item in branches)
                                                if (item.branchId ==
                                                    branch.branchId)
                                                  edited.branch
                                                else
                                                  item,
                                            ];
                                            await _saveBranches(nextList);
                                            if (ctx.mounted) setDlg(() {});
                                          },
                                        ),
                                        IconButton(
                                          tooltip: 'Hapus Cabang',
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            size: 18,
                                            color: PosColors.danger,
                                          ),
                                          onPressed: () async {
                                            final check =
                                                RelationGuards.checkBranchDelete(
                                              branchId: branch.branchId,
                                              branchName: branch.nama,
                                              branches: branches,
                                              menus: _menus,
                                              inventory: _inventory,
                                              orders: _orders,
                                              defaultBranchId:
                                                  _settings.primaryBranchId,
                                            );
                                            if (check.hasRelations) {
                                              await showRelationBlockedDialog(
                                                ctx,
                                                title:
                                                    'Cabang Tidak Dapat Dihapus',
                                                message: check.message,
                                              );
                                              return;
                                            }
                                            final nextList = branches
                                                .where(
                                                  (item) =>
                                                      item.branchId !=
                                                      branch.branchId,
                                                )
                                                .toList();
                                            await _saveBranches(nextList);
                                            if (ctx.mounted) setDlg(() {});
                                          },
                                        ),
                                      ],
                                    )
                                  : isActive
                                  ? const Text(
                                      'Aktif',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: PosColors.caramel,
                                      ),
                                    )
                                  : null,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              if (canManageBranches)
                OutlinedButton.icon(
                  onPressed: () async {
                    final created = await _showBranchEditorDialog();
                    if (created == null) return;
                    final nextList = [...branches, created.branch];
                    await _saveBranches(
                      nextList,
                      newlyAddedBranch: created.branch,
                      copyFromPrimary: created.copyFromPrimary,
                    );
                    if (ctx.mounted) setDlg(() {});
                  },
                  icon: const Icon(Icons.add_business_outlined, size: 17),
                  label: const Text('Tambah Cabang'),
                ),
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Tutup'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openDebugResetDialog() async {
    final role = widget.currentUser.role;
    final result = await showDialog<DebugResetResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DebugResetDialog(
        canResetCatalog: role.canManageCatalogAndStock,
        canResetUsers: role.canManageStaffAndSettings,
        onOpenSecondDisplay:
            _settings.enableSecondDisplay ? _openSecondDisplay : null,
        onConfirmReset: ({
          required clearOrders,
          required clearUsers,
          required resetCustomerDisplay,
          required resetInventory,
          required resetMenus,
          required resetSettings,
        }) =>
            _debugResetService.resetAppData(
          clearOrders: clearOrders,
          clearUsers: clearUsers,
          keepUid: widget.currentUser.uid,
          resetCustomerDisplay: resetCustomerDisplay,
          resetInventory: resetInventory,
          resetMenus: resetMenus,
          resetSettings: resetSettings,
        ),
        onSeedSampleOrders: () => _debugResetService.seedSampleOrders(
          count: 100,
          menuCatalog: _menus,
          customers: _allUsers,
          settings: _settings,
          staffUid: widget.currentUser.uid,
        ),
        onSeedSampleCustomers: role.canViewAndRegisterStaff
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
        onSeedAddonGroups: role.canManageCatalogAndStock
            ? () => _debugResetService.seedAddonGroups(
                  inventoryCatalog: _inventory,
                  branchId: _activeBranchId,
                  defaultBranchId: _settings.primaryBranchId,
                )
            : null,
        onSeedIntegratedStockAndMenus: role.canManageCatalogAndStock
            ? () => _debugResetService.seedIntegratedStockAndMenus(
                  branchId: _activeBranchId,
                  defaultBranchId: _settings.primaryBranchId,
                )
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

  List<_NavGroup> _navGroupsForRole(UserRole role) => _buildNavGroupsForRole(
        role,
        enableSecondDisplay: _settings.enableSecondDisplay,
        settings: _settings,
      );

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
      case _NavId.aiAssistant:
        return 'Asisten AI';
      case _NavId.staff:
        return 'Staff';
      case _NavId.customers:
        return 'Customer';
      case _NavId.menuCatalog:
        return 'Katalog Menu';
      case _NavId.addonTemplates:
        return 'Add-On';
      case _NavId.inventory:
        return 'Stok';
      case _NavId.mediaGallery:
        return 'Lihat Foto';
      case _NavId.customerAppConfig:
        return 'Aplikasi Customer';
      case _NavId.secondDisplayConfig:
        return 'Layar ke-2 Kasir';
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
          customers: _customerUsers,
          settings: _settings,
          activeBranchId: _activeBranchId,
          orderRepo: _orderRepo,
          authService: widget.authService,
          draft: _posDraft,
          requestedTabNonce: _posCashierTabNonce,
        );
      case _NavId.baristaQueue:
        return BaristaQueuePage(
          paidOrders: _paidOrders,
          settings: _settings,
          menus: _menus,
          inventory: _inventory,
          activeBranchId: _activeBranchId,
          orderRepo: _orderRepo,
        );
      case _NavId.transactions:
        return TransactionsPage(
          currentUser: widget.currentUser,
          orders: _orders,
          menus: _menus,
          activeBranchId: _activeBranchId,
          settings: _settings,
          orderRepo: _orderRepo,
        );
      case _NavId.reports:
        return ReportsPage(
          orders: _orders,
          settings: _settings,
          menus: _menus,
          inventory: _inventory,
          users: _allUsers,
          activeBranchId: _activeBranchId,
        );
      case _NavId.aiAssistant:
        return ManagerAiChatPage(
          currentUser: widget.currentUser,
          orders: _orders,
          menus: _menus,
          inventory: _inventory,
          users: _allUsers,
          settings: _settings,
          activeBranchId: _activeBranchId,
        );
      case _NavId.staff:
        return StaffManagementPage(
          currentUser: widget.currentUser,
          authService: widget.authService,
          settings: _settings,
          settingsRepo: _settingsRepo,
        );
      case _NavId.customers:
        return CustomerAccountsPage(
          orders: _orders,
          users: _allUsers,
          currentUser: widget.currentUser,
          authService: widget.authService,
          settings: _settings,
        );
      case _NavId.menuCatalog:
        return MenuManagementPage(
          menus: _menus,
          inventory: _inventory,
          orders: _orders,
          settings: _settings,
          activeBranchId: _activeBranchId,
          menuRepo: _menuRepo,
          inventoryRepo: _inventoryRepo,
          settingsRepo: _settingsRepo,
        );
      case _NavId.addonTemplates:
        return AddonManagementPage(
          settings: _settings,
          inventory: _inventory,
          menus: _menus,
          activeBranchId: _activeBranchId,
          settingsRepo: _settingsRepo,
        );
      case _NavId.inventory:
        return InventoryPage(
          inventory: _inventory,
          menus: _menus,
          stockLogs: _stockLogs,
          settings: _settings,
          activeBranchId: _activeBranchId,
          inventoryRepo: _inventoryRepo,
          settingsRepo: _settingsRepo,
        );
      case _NavId.mediaGallery:
        return MediaGalleryPage(
          settings: _settings,
          menus: _menus,
          activeBranchId: _activeBranchId,
        );
      case _NavId.customerAppConfig:
        return CustomerAppConfigPage(
          settings: _settings,
          menus: _menus,
          inventory: _inventory,
          orders: _orders,
          activeBranchId: _activeBranchId,
          settingsRepo: _settingsRepo,
          inventoryRepo: _inventoryRepo,
        );
      case _NavId.secondDisplayConfig:
        return SecondDisplayConfigPage(
          settings: _settings,
          menus: _menus,
          activeBranchId: _activeBranchId,
          settingsRepo: _settingsRepo,
        );
      case _NavId.settings:
        return CafeSettingsPage(
          settings: _settings,
          settingsRepo: _settingsRepo,
          orders: _orders,
          menus: _menus,
          inventory: _inventory,
          onOpenReports: _settings.roleCanAccessFeature(
            widget.currentUser.role,
            PosFeatureKey.reports,
          )
              ? () => _selectNav(_NavId.reports)
              : null,
          onOpenDebugReset: _openDebugResetDialog,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final navGroups = _navGroupsForRole(widget.currentUser.role);
    final allNavIds =
        navGroups.expand((g) => g.children).map((c) => c.id).toList();
    final hasAnyNav = allNavIds.isNotEmpty;
    final effectiveNav = hasAnyNav
        ? (allNavIds.contains(_selectedNav) ? _selectedNav : allNavIds.first)
        : _NavId.posCashier;

    final hasInternalStagger = const {
      _NavId.posCashier,
      _NavId.transactions,
      _NavId.reports,
      _NavId.menuCatalog,
      _NavId.inventory,
      _NavId.customers,
      _NavId.staff,
    }.contains(effectiveNav);
    final alreadyLoaded = _loadedNavs.contains(effectiveNav);

    final body = hasAnyNav
        ? LazyMenuGate(
            key: ValueKey('lazy_nav_${effectiveNav.name}'),
            label: _navLabelFor(effectiveNav),
            animateContainer: !hasInternalStagger,
            animateEntrance: true,
            skipPlaceholder: alreadyLoaded,
            onLoaded: () => _loadedNavs.add(effectiveNav),
            builder: (ctx) => _buildNavPage(ctx, effectiveNav),
          )
        : const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Belum ada fitur yang diaktifkan untuk peran ini. Hubungi Admin.',
                textAlign: TextAlign.center,
                style: TextStyle(color: PosColors.mutedText),
              ),
            ),
          );

    final sidebar = _Sidebar(
      cafeName: _settings.namaKafe,
      activeBranchName: _activeBranch.nama,
      user: widget.currentUser,
      navGroups: navGroups,
      selectedNav: effectiveNav,
      waitingPayCount: _waitingOrders.length,
      baristaQueueCount: _baristaWaitingCount,
      lowStockCount: _lowStockCount,
      onSelect: _selectNav,
      onSwitchBranch: _openBranchSwitcherDialog,
      onDebugReset: _openDebugResetDialog,
      onLogout: () => widget.authService.signOut(),
    );

    final themedBody = ColoredBox(
      color: PosColors.canvas,
      child: Stack(
        children: [
          Positioned.fill(child: body),
          if (_mobileOrderAlerts.isNotEmpty)
            Positioned(
              left: 16,
              bottom: 16,
              child: _MobileOrderNotificationCard(
                key: ValueKey(
                  'mobile_order_alert_${_mobileOrderAlerts.first.orderId}',
                ),
                order: _mobileOrderAlerts.first,
                extraCount: _mobileOrderAlerts.length - 1,
                onTap: () => _openMobileOrderAlert(_mobileOrderAlerts.first),
                onTimeout: () =>
                    _dismissMobileOrderAlert(_mobileOrderAlerts.first.orderId),
              ),
            ),
        ],
      ),
    );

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
                  activeBranchName: _activeBranch.nama,
                  user: widget.currentUser,
                  navGroups: navGroups,
                  selectedNav: effectiveNav,
                  waitingPayCount: _waitingOrders.length,
                  baristaQueueCount: _baristaWaitingCount,
                  lowStockCount: _lowStockCount,
                  onSelect: _selectNav,
                  onSwitchBranch: _openBranchSwitcherDialog,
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
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CafeMayraLogo.employees(size: 28),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    _settings.namaKafe,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Pindah Cabang (${_activeBranch.nama})',
                onPressed: _openBranchSwitcherDialog,
                icon: const Icon(Icons.store_mall_directory_outlined),
              ),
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
    required this.activeBranchName,
    required this.user,
    required this.navGroups,
    required this.selectedNav,
    required this.waitingPayCount,
    required this.baristaQueueCount,
    required this.lowStockCount,
    required this.onSelect,
    required this.onSwitchBranch,
    required this.onDebugReset,
    required this.onLogout,
  });

  final String cafeName;
  final String activeBranchName;
  final AppUser user;
  final List<_NavGroup> navGroups;
  final _NavId selectedNav;
  final int waitingPayCount;
  final int baristaQueueCount;
  final int lowStockCount;
  final ValueChanged<_NavId> onSelect;
  final VoidCallback onSwitchBranch;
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
                      const CafeMayraLogo.employees(size: 38),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          cafeName,
                          style: const TextStyle(
                            color: PosColors.espresso,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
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
                  const SizedBox(height: 8),
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: onSwitchBranch,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: PosColors.border),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.store_mall_directory_outlined,
                              size: 16,
                              color: PosColors.caramel,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                activeBranchName,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: PosColors.espresso,
                                ),
                              ),
                            ),
                            const Text(
                              'Pindah',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: PosColors.caramel,
                              ),
                            ),
                            const SizedBox(width: 2),
                            const Icon(
                              Icons.swap_horiz_rounded,
                              size: 15,
                              color: PosColors.caramel,
                            ),
                          ],
                        ),
                      ),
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
                              fontWeight: FontWeight.w700,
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
    required this.activeBranchName,
    required this.user,
    required this.navGroups,
    required this.selectedNav,
    required this.waitingPayCount,
    required this.baristaQueueCount,
    required this.lowStockCount,
    required this.onSelect,
    required this.onSwitchBranch,
    required this.onDebugReset,
    required this.onLogout,
  });

  final String cafeName;
  final String activeBranchName;
  final AppUser user;
  final List<_NavGroup> navGroups;
  final _NavId selectedNav;
  final int waitingPayCount;
  final int baristaQueueCount;
  final int lowStockCount;
  final ValueChanged<_NavId> onSelect;
  final VoidCallback onSwitchBranch;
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
      case _NavId.aiAssistant:
        return 'AI Chat';
      case _NavId.menuCatalog:
        return 'Menu';
      case _NavId.addonTemplates:
        return 'Add-On';
      case _NavId.inventory:
        return 'Stok';
      case _NavId.mediaGallery:
        return 'Foto';
      case _NavId.customerAppConfig:
        return 'App Cust';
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
                  padding: EdgeInsets.zero,
                  icon: const CafeMayraLogo.employees(size: 38),
                ),
              ),
              const SizedBox(height: 6),
              Tooltip(
                message: 'Pindah Cabang ($activeBranchName)',
                child: IconButton(
                  onPressed: onSwitchBranch,
                  icon: const Icon(
                    Icons.store_mall_directory_outlined,
                    size: 20,
                    color: PosColors.espresso,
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
                                              ? FontWeight.w700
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

/// Defers heavy destination-page tree construction by one frame when switching
/// to a newly opened menu so sidebar/drawer transitions remain responsive,
/// then smoothly fades the page in.
class LazyMenuGate extends StatefulWidget {
  const LazyMenuGate({
    super.key,
    required this.label,
    required this.builder,
    this.animateContainer = true,
    this.animateEntrance = true,
    this.skipPlaceholder = false,
    this.onLoaded,
  });

  final String label;
  final WidgetBuilder builder;
  final bool animateContainer;
  final bool animateEntrance;
  final bool skipPlaceholder;
  final VoidCallback? onLoaded;

  @override
  State<LazyMenuGate> createState() => _LazyMenuGateState();
}

class _LazyMenuGateState extends State<LazyMenuGate> {
  late bool _ready;
  late final bool _shouldAnimate;
  DateTime _entranceStartedAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    _shouldAnimate = widget.animateEntrance;
    _ready = widget.skipPlaceholder;
    if (_ready) {
      _entranceStartedAt = DateTime.now();
    } else {
      _scheduleLoad();
    }
  }

  void _scheduleLoad() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_ready) {
        widget.onLoaded?.call();
        setState(() {
          _entranceStartedAt = DateTime.now();
          _ready = true;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) {
      final page = widget.builder(context);
      final wrapped = widget.animateContainer && _shouldAnimate
          ? StaggeredFadeSlideIn(
              order: 0,
              duration: const Duration(milliseconds: 300),
              slideOffsetY: -22,
              child: page,
            )
          : page;
      return StaggeredEntranceScope(
        enabled: _shouldAnimate,
        startedAt: _entranceStartedAt,
        child: wrapped,
      );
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

List<String> posNavGroupLabelsForRole(
  UserRole role, {
  bool enableSecondDisplay = true,
  CafeSettings settings = const CafeSettings(),
}) =>
    _buildNavGroupsForRole(
      role,
      enableSecondDisplay: enableSecondDisplay,
      settings: settings,
    ).map((g) => g.label).toList();

List<String> posNavItemLabelsForRole(
  UserRole role, {
  bool enableSecondDisplay = true,
  CafeSettings settings = const CafeSettings(),
}) =>
    _buildNavGroupsForRole(
      role,
      enableSecondDisplay: enableSecondDisplay,
      settings: settings,
    ).expand((g) => g.children).map((c) => c.label).toList();

List<_NavGroup> _buildNavGroupsForRole(
  UserRole role, {
  bool enableSecondDisplay = true,
  CafeSettings settings = const CafeSettings(),
}) {
  bool can(String key) => settings.roleCanAccessFeature(role, key);
  final groups = <_NavGroup>[];

  final opChildren = <_NavItem>[
    if (can(PosFeatureKey.posCashier))
      const _NavItem(
        id: _NavId.posCashier,
        label: 'Kasir POS',
        icon: Icons.point_of_sale_outlined,
      ),
    if (can(PosFeatureKey.baristaQueue))
      const _NavItem(
        id: _NavId.baristaQueue,
        label: 'Antrean Customer',
        icon: Icons.format_list_numbered_rounded,
      ),
  ];
  if (opChildren.isNotEmpty) {
    groups.add(
      _NavGroup(
        keyId: 'operations',
        label: 'Operasional',
        icon: Icons.storefront_outlined,
        children: opChildren,
      ),
    );
  }

  final productChildren = <_NavItem>[
    if (can(PosFeatureKey.menuCatalog))
      const _NavItem(
        id: _NavId.menuCatalog,
        label: 'Katalog Menu',
        icon: Icons.menu_book_outlined,
      ),
    if (can(PosFeatureKey.addonTemplates))
      const _NavItem(
        id: _NavId.addonTemplates,
        label: 'Add-On',
        icon: Icons.tune_rounded,
      ),
    if (can(PosFeatureKey.inventory))
      const _NavItem(
        id: _NavId.inventory,
        label: 'Stok',
        icon: Icons.inventory_2_outlined,
      ),
    if (can(PosFeatureKey.mediaGallery))
      const _NavItem(
        id: _NavId.mediaGallery,
        label: 'Lihat Foto',
        icon: Icons.photo_library_outlined,
      ),
  ];
  if (productChildren.isNotEmpty) {
    groups.add(
      _NavGroup(
        keyId: 'products',
        label: 'Menu & Stok',
        icon: Icons.menu_book_outlined,
        children: productChildren,
      ),
    );
  }

  final financeChildren = <_NavItem>[
    if (can(PosFeatureKey.transactions))
      const _NavItem(
        id: _NavId.transactions,
        label: 'Riwayat Transaksi',
        icon: Icons.receipt_long_outlined,
      ),
    if (can(PosFeatureKey.reports))
      const _NavItem(
        id: _NavId.reports,
        label: 'Laporan & HPP',
        icon: Icons.bar_chart_rounded,
      ),
    if (can(PosFeatureKey.aiAssistant))
      const _NavItem(
        id: _NavId.aiAssistant,
        label: 'Asisten AI',
        icon: Icons.auto_awesome_outlined,
      ),
  ];
  if (financeChildren.isNotEmpty) {
    groups.add(
      _NavGroup(
        keyId: 'finance',
        label: 'Keuangan',
        icon: Icons.account_balance_wallet_outlined,
        children: financeChildren,
      ),
    );
  }

  final accountChildren = <_NavItem>[
    if (can(PosFeatureKey.staff))
      const _NavItem(
        id: _NavId.staff,
        label: 'Staff',
        icon: Icons.manage_accounts_outlined,
      ),
    if (can(PosFeatureKey.customers))
      const _NavItem(
        id: _NavId.customers,
        label: 'Customer',
        icon: Icons.people_outline_rounded,
      ),
  ];
  if (accountChildren.isNotEmpty) {
    groups.add(
      _NavGroup(
        keyId: 'accounts',
        label: 'Akun',
        icon: Icons.people_outline_rounded,
        children: accountChildren,
      ),
    );
  }

  final settingsChildren = <_NavItem>[
    if (can(PosFeatureKey.customerAppConfig))
      const _NavItem(
        id: _NavId.customerAppConfig,
        label: 'Aplikasi Customer',
        icon: Icons.phone_iphone_rounded,
      ),
    if (enableSecondDisplay && can(PosFeatureKey.secondDisplayConfig))
      const _NavItem(
        id: _NavId.secondDisplayConfig,
        label: 'Layar ke-2 Kasir',
        icon: Icons.monitor_outlined,
      ),
    if (can(PosFeatureKey.settings))
      const _NavItem(
        id: _NavId.settings,
        label: 'Pengaturan Kafe',
        icon: Icons.tune_outlined,
      ),
  ];
  if (settingsChildren.isNotEmpty) {
    groups.add(
      _NavGroup(
        keyId: 'settings_group',
        label: 'Pengaturan',
        icon: Icons.settings_outlined,
        children: settingsChildren,
      ),
    );
  }

  return groups;
}

class _MobileOrderNotificationCard extends StatefulWidget {
  const _MobileOrderNotificationCard({
    super.key,
    required this.order,
    required this.extraCount,
    required this.onTap,
    required this.onTimeout,
  });

  static const Duration autoDismissDuration = Duration(seconds: 5);

  final OrderModel order;
  final int extraCount;
  final VoidCallback onTap;
  final VoidCallback onTimeout;

  @override
  State<_MobileOrderNotificationCard> createState() =>
      _MobileOrderNotificationCardState();
}

class _MobileOrderNotificationCardState
    extends State<_MobileOrderNotificationCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _timerCtrl;
  bool _timedOut = false;

  @override
  void initState() {
    super.initState();
    _timerCtrl = AnimationController(
      vsync: this,
      duration: _MobileOrderNotificationCard.autoDismissDuration,
    )
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && !_timedOut && mounted) {
          _timedOut = true;
          widget.onTimeout();
        }
      })
      ..forward();
  }

  @override
  void dispose() {
    _timerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final isCashAtCashier = order.statusBayar == PaymentStatus.belumBayar;
    final statusColor = isCashAtCashier ? PosColors.amber : PosColors.sage;
    final statusLabel = isCashAtCashier ? 'Bayar di Kasir' : 'QRIS Lunas';
    final itemsPreview = order.items
        .take(2)
        .map((i) => '${i.qty}x ${i.namaMenu}')
        .join(', ');
    final moreItemsCount = order.items.length > 2 ? order.items.length - 2 : 0;
    final maxWidth =
        (MediaQuery.sizeOf(context).width - 48).clamp(240.0, 340.0);

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 16),
          child: child,
        ),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Material(
          color: Colors.white,
          elevation: 10,
          shadowColor: PosColors.espresso.withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: statusColor.withValues(alpha: 0.55),
                  width: 1.4,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(width: 5, color: statusColor),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 30,
                                      height: 30,
                                      decoration: BoxDecoration(
                                        color:
                                            statusColor.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(9),
                                      ),
                                      child: Icon(
                                        Icons.phone_android_rounded,
                                        size: 17,
                                        color: statusColor,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              const Flexible(
                                                child: Text(
                                                  'Pesanan Baru dari HP',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w800,
                                                    color: PosColors.espresso,
                                                  ),
                                                ),
                                              ),
                                              if (widget.extraCount > 0) ...[
                                                const SizedBox(width: 5),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 6,
                                                    vertical: 1.5,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: PosColors.espresso,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            999),
                                                  ),
                                                  child: Text(
                                                    '+${widget.extraCount} lagi',
                                                    style: const TextStyle(
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(height: 1),
                                          Text(
                                            '${order.orderNumber} • ${DateFormatter.timeOnly(order.createdAt)}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: PosColors.mutedText,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            statusColor.withValues(alpha: 0.14),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        statusLabel,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: statusColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        order.customerName.trim().isNotEmpty
                                            ? order.customerName.trim()
                                            : 'Pelanggan Aplikasi',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: PosColors.espresso,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      CurrencyFormatter.formatIdr(
                                          order.totalHarga),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: PosColors.caramel,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  moreItemsCount > 0
                                      ? '$itemsPreview +$moreItemsCount item lainnya'
                                      : itemsPreview,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: PosColors.mutedText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  AnimatedBuilder(
                    animation: _timerCtrl,
                    builder: (context, _) {
                      final remaining =
                          (1.0 - _timerCtrl.value).clamp(0.0, 1.0);
                      return LinearProgressIndicator(
                        key: const ValueKey('mobile_order_alert_timer_line'),
                        value: remaining,
                        minHeight: 4,
                        backgroundColor: statusColor.withValues(alpha: 0.14),
                        valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
