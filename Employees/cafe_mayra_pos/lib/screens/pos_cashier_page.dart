import 'dart:async';
import 'dart:convert';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../services/thermal_printer_service.dart';
import '../theme/pos_theme.dart';
import '../widgets/pos_action_button.dart';
import '../widgets/quick_create_customer_dialog.dart';
import '../widgets/staggered_entrance.dart';

/// Represents an unfinished walk-in bill parked temporarily at POS.
class ParkedOrder {
  const ParkedOrder({
    required this.id,
    required this.label,
    required this.items,
    required this.serviceType,
    required this.customerName,
    required this.orderNote,
    required this.savedAt,
  });

  final String id;
  final String label;
  final List<OrderItem> items;
  final ServiceType serviceType;
  final String customerName;
  final String orderNote;
  final DateTime savedAt;

  int get totalQty => items.fold<int>(0, (sum, e) => sum + e.qty);
  double get subtotal => items.fold<double>(0, (sum, e) => sum + e.subtotal);
}

/// Holds in-progress walk-in POS state across sidebar tab switches.
class PosWalkInDraft {
  final List<OrderItem> cart = [];
  final List<ParkedOrder> parkedOrders = [];
  ServiceType serviceType = ServiceType.takeaway;
  String selectedCustomerId = '';
  String customerName = '';
  String orderNote = '';
  String search = '';
  String category = 'Semua';
  int activeTabIndex = 0;

  void clearOrder() {
    cart.clear();
    serviceType = ServiceType.takeaway;
    selectedCustomerId = '';
    customerName = '';
    orderNote = '';
  }

  void resetAll() {
    clearOrder();
    parkedOrders.clear();
    search = '';
    category = 'Semua';
    activeTabIndex = 0;
  }
}

class PosCashierPage extends StatefulWidget {
  const PosCashierPage({
    super.key,
    required this.currentUser,
    required this.menus,
    this.inventory = const [],
    required this.waitingOrders,
    required this.paidOrders,
    this.customers = const [],
    required this.settings,
    this.activeBranchId = '',
    required this.orderRepo,
    this.authService,
    this.onCreateCustomer,
    this.displayRepo,
    this.draft,
    this.requestedTabNonce = 0,
  });

  final AppUser currentUser;
  final List<MenuItemModel> menus;
  final List<InventoryItem> inventory;
  final List<OrderModel> waitingOrders;
  final List<OrderModel> paidOrders;
  final List<AppUser> customers;
  final CafeSettings settings;
  final String activeBranchId;
  final OrderRepository orderRepo;
  final AuthService? authService;
  final Future<AppUser> Function({
    required String nama,
    required String whatsapp,
    required String email,
  })? onCreateCustomer;
  final CustomerDisplayRepository? displayRepo;
  final PosWalkInDraft? draft;
  final int requestedTabNonce;

  @override
  State<PosCashierPage> createState() => _PosCashierPageState();
}

class _PosCashierPageState extends State<PosCashierPage>
    with SingleTickerProviderStateMixin {
  final DateTime _mountedAt = DateTime.now();
  late final TabController _tabCtrl;
  late final PosWalkInDraft _draft;
  late final CustomerDisplayRepository _displayRepo =
      widget.displayRepo ?? CustomerDisplayRepository();
  final _searchFocusNode = FocusNode();
  final ScrollController _catalogScrollCtrl = SmoothScrollController();
  final ScrollController _cartScrollCtrl = SmoothScrollController();
  late final TextEditingController _searchCtrl;
  late final TextEditingController _customerNameCtrl;
  late final TextEditingController _noteCtrl;
  Timer? _paidDisplayResetTimer;
  Timer? _waitingAgeTimer;
  bool _processingPayment = false;
  final Set<String> _cancelingOrderIds = {};
  final List<AppUser> _locallyCreatedCustomers = [];

  List<AppUser> get _allCustomers {
    if (_locallyCreatedCustomers.isEmpty) return widget.customers;
    final seen = <String>{};
    final merged = <AppUser>[];
    for (final c in _locallyCreatedCustomers) {
      if (seen.add(c.uid)) merged.add(c);
    }
    for (final c in widget.customers) {
      if (seen.add(c.uid)) merged.add(c);
    }
    return merged;
  }

  bool get _canQuickCreateCustomer =>
      widget.authService != null || widget.onCreateCustomer != null;

  List<OrderItem> get _cart => _draft.cart;
  String get _search => _draft.search;
  set _search(String v) => _draft.search = v;
  String get _category => _draft.category;
  set _category(String v) => _draft.category = v;
  ServiceType get _serviceType => _draft.serviceType;
  set _serviceType(ServiceType v) => _draft.serviceType = v;

  @override
  void initState() {
    super.initState();
    _draft = widget.draft ?? PosWalkInDraft();
    _tabCtrl = TabController(
      length: 2,
      vsync: this,
      initialIndex: _draft.activeTabIndex.clamp(0, 1),
    )..addListener(() {
        _draft.activeTabIndex = _tabCtrl.index;
      });
    _searchCtrl = TextEditingController(text: _draft.search);
    _customerNameCtrl = TextEditingController(text: _draft.customerName);
    _noteCtrl = TextEditingController(text: _draft.orderNote);
    _waitingAgeTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _tabCtrl.index == 1 && _branchWaitingOrders.isNotEmpty) {
        setState(() {});
      }
    });
  }

  @override
  void didUpdateWidget(covariant PosCashierPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.requestedTabNonce != oldWidget.requestedTabNonce) {
      final target = _draft.activeTabIndex.clamp(0, 1);
      if (_tabCtrl.index != target) {
        _tabCtrl.animateTo(target);
      }
    }
  }

  @override
  void dispose() {
    _paidDisplayResetTimer?.cancel();
    _waitingAgeTimer?.cancel();
    _tabCtrl.dispose();
    _searchFocusNode.dispose();
    _catalogScrollCtrl.dispose();
    _cartScrollCtrl.dispose();
    _searchCtrl.dispose();
    _customerNameCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  KeyEventResult _handlePosKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (ModalRoute.of(context)?.isCurrent == false) {
      return KeyEventResult.ignored;
    }
    if (_tabCtrl.index != 0) return KeyEventResult.ignored;

    final isCtrl = HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final primaryCtx = FocusManager.instance.primaryFocus?.context;
    final isEditingText = primaryCtx?.widget is EditableText ||
        primaryCtx?.findAncestorStateOfType<EditableTextState>() != null;

    if ((isCtrl && event.logicalKey == LogicalKeyboardKey.keyF) ||
        (!isEditingText &&
            !isCtrl &&
            !HardwareKeyboard.instance.isShiftPressed &&
            event.logicalKey == LogicalKeyboardKey.slash)) {
      _searchFocusNode.requestFocus();
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.f8 ||
        (isCtrl && event.logicalKey == LogicalKeyboardKey.keyH)) {
      if (_cart.isNotEmpty) {
        _holdCurrentOrder();
        return KeyEventResult.handled;
      }
      if (_draft.parkedOrders.isNotEmpty) {
        _openParkedOrdersDialog();
        return KeyEventResult.handled;
      }
    }

    if (event.logicalKey == LogicalKeyboardKey.f9 ||
        (isCtrl &&
            (event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter))) {
      if (_cart.isNotEmpty) {
        _processWalkInPayment();
        return KeyEventResult.handled;
      }
    }

    if (event.logicalKey == LogicalKeyboardKey.escape && _search.isNotEmpty) {
      setState(() {
        _searchCtrl.clear();
        _search = '';
      });
      _searchFocusNode.unfocus();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  void _holdCurrentOrder() {
    if (_cart.isEmpty) return;
    final rawName = _customerNameCtrl.text.trim();
    final label = rawName.isNotEmpty
        ? rawName
        : 'Open Bill #${_draft.parkedOrders.length + 1}';

    setState(() {
      _draft.parkedOrders.insert(
        0,
        ParkedOrder(
          id: 'hold_${DateTime.now().microsecondsSinceEpoch}',
          label: label,
          items: List<OrderItem>.from(_cart),
          serviceType: _serviceType,
          customerName: rawName,
          orderNote: _noteCtrl.text.trim(),
          savedAt: DateTime.now(),
        ),
      );
      _draft.clearOrder();
      _customerNameCtrl.clear();
      _noteCtrl.clear();
    });
    _syncCustomerDisplay();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Pesanan "$label" disimpan sementara (Hold).'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _resumeParkedOrder(int index) {
    if (index < 0 || index >= _draft.parkedOrders.length) return;
    setState(() {
      final target = _draft.parkedOrders.removeAt(index);
      if (_cart.isNotEmpty) {
        final activeName = _customerNameCtrl.text.trim();
        _draft.parkedOrders.insert(
          0,
          ParkedOrder(
            id: 'hold_${DateTime.now().microsecondsSinceEpoch}',
            label: activeName.isNotEmpty
                ? activeName
                : 'Open Bill #${_draft.parkedOrders.length + 1}',
            items: List<OrderItem>.from(_cart),
            serviceType: _serviceType,
            customerName: activeName,
            orderNote: _noteCtrl.text.trim(),
            savedAt: DateTime.now(),
          ),
        );
      }
      _cart
        ..clear()
        ..addAll(target.items);
      _serviceType = target.serviceType;
      _draft.customerName = target.customerName;
      _draft.orderNote = target.orderNote;
      _customerNameCtrl.text = target.customerName;
      _noteCtrl.text = target.orderNote;
    });
    _syncCustomerDisplay();
  }

  Future<void> _openParkedOrdersDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final list = _draft.parkedOrders;
          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.pause_circle_outline_rounded,
                    color: PosColors.caramel),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Pesanan Tersimpan / Hold (${list.length})'),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SizedBox(
                width: double.maxFinite,
                child: list.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'Tidak ada pesanan yang sedang disimpan sementara.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: PosColors.mutedText),
                        ),
                      )
                    : ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 420),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: list.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final parked = list[idx];
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: PosColors.softCream,
                                borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: PosColors.border),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 6,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            parked.label,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14.5,
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              border: Border.all(
                                                  color: PosColors.border),
                                            ),
                                            child: Text(
                                              '${parked.serviceType.label} • ${DateFormatter.timeOnly(parked.savedAt)}',
                                              style: const TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                                color: PosColors.mutedText,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        parked.items
                                            .map((i) =>
                                                '${i.qty}x ${i.namaMenu}')
                                            .join(', '),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: PosColors.espresso,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${parked.totalQty} item • Subtotal ${CurrencyFormatter.formatIdr(parked.subtotal)}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: PosColors.caramel,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    FilledButton.tonalIcon(
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        _resumeParkedOrder(idx);
                                      },
                                      icon: const Icon(
                                          Icons.play_arrow_rounded,
                                          size: 18),
                                      label: const Text('Lanjutkan'),
                                    ),
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        foregroundColor: PosColors.danger,
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _draft.parkedOrders.removeAt(idx);
                                        });
                                        setDialogState(() {});
                                      },
                                      child: const Text('Hapus'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Tutup'),
              ),
            ],
          );
        },
      ),
    );
  }

  String get _defaultBranchId => widget.settings.primaryBranchId;

  CafeBranch get _activeBranch => widget.settings.resolveBranchById(
        widget.activeBranchId.trim().isNotEmpty
            ? widget.activeBranchId
            : _defaultBranchId,
      );

  String get _resolvedBranchId => widget.activeBranchId.trim().isNotEmpty
      ? _activeBranch.branchId
      : _defaultBranchId;

  List<MenuItemModel> get _branchMenus {
    if (widget.activeBranchId.trim().isEmpty) return widget.menus;
    return widget.menus
        .where((m) => m.isAvailableInBranch(_activeBranch.branchId))
        .toList();
  }

  List<InventoryItem> get _branchInventory {
    if (widget.activeBranchId.trim().isEmpty) return widget.inventory;
    final branchId = _activeBranch.branchId;
    return widget.inventory
        .where(
          (item) =>
              item.belongsToBranch(branchId, defaultBranchId: _defaultBranchId),
        )
        .toList();
  }

  List<OrderModel> get _branchWaitingOrders {
    if (widget.activeBranchId.trim().isEmpty) return widget.waitingOrders;
    final branchId = _activeBranch.branchId;
    return widget.waitingOrders
        .where(
          (order) => order.belongsToBranch(
            branchId,
            defaultBranchId: _defaultBranchId,
          ),
        )
        .toList();
  }

  void _syncCustomerDisplay({
    String? overrideMode,
    String orderNumber = '',
    String qrisPayload = '',
    OrderModel? paidOrder,
    OrderModel? overrideOrder,
  }) {
    _paidDisplayResetTimer?.cancel();
    _paidDisplayResetTimer = null;
    final displayBranchId = widget.activeBranchId.trim();

    if (paidOrder != null) {
      _displayRepo
          .updateDisplayState(
            CustomerDisplayState(
              items: paidOrder.items,
              subtotal: paidOrder.subtotal,
              diskon: paidOrder.diskon,
              pajak: paidOrder.pajak,
              biayaLayanan: paidOrder.biayaLayanan,
              pembulatan: paidOrder.pembulatan,
              totalHarga: paidOrder.totalHarga,
              promoName: paidOrder.promoName,
              orderNumber: paidOrder.orderNumber,
              customerName: paidOrder.customerName,
              paymentMode: 'paid',
              updatedAt: DateTime.now(),
            ),
            branchId: displayBranchId,
          )
          .catchError((_) {});
      _paidDisplayResetTimer = Timer(const Duration(seconds: 5), () {
        if (!mounted || _cart.isNotEmpty) return;
        _syncCustomerDisplay();
      });
      return;
    }

    final items = overrideOrder?.items ?? _cart;
    final totals = overrideOrder != null
        ? null
        : OrderCalculator.calculateTotals(
            items: _cart,
            settings: widget.settings,
          );
    final subtotal = overrideOrder?.subtotal ?? totals!.subtotal;
    final diskon = overrideOrder?.diskon ?? totals!.diskon;
    final pajak = overrideOrder?.pajak ?? totals!.pajak;
    final biayaLayanan = overrideOrder?.biayaLayanan ?? totals!.biayaLayanan;
    final baseTotal = overrideOrder?.totalHarga ?? totals!.totalHarga;
    final mode = overrideMode ?? (items.isEmpty ? 'idle' : 'cart');
    final applyRounding = mode != 'qris';
    final displayTotal =
        applyRounding ? OrderCalculator.roundCashTotal(baseTotal) : baseTotal;
    final displayPembulatan = displayTotal - baseTotal;
    final displayCustomerName = overrideOrder != null
        ? (overrideOrder.customerName.trim().isEmpty
            ? 'Pelanggan'
            : overrideOrder.customerName)
        : (_customerNameCtrl.text.trim().isEmpty
            ? 'Pelanggan'
            : _customerNameCtrl.text.trim());
    _displayRepo
        .updateDisplayState(
          CustomerDisplayState(
            items: List<OrderItem>.from(items),
            subtotal: subtotal,
            diskon: diskon,
            pajak: pajak,
            biayaLayanan: biayaLayanan,
            pembulatan: displayPembulatan,
            totalHarga: displayTotal,
            promoName: overrideOrder?.promoName,
            orderNumber: orderNumber,
            customerName: displayCustomerName,
            paymentMode: mode,
            qrisPayload: qrisPayload,
            updatedAt: DateTime.now(),
          ),
          branchId: displayBranchId,
        )
        .catchError((_) {});
  }

  void _addMenuToCart(
    MenuItemModel menu, {
    int qty = 1,
    String cupSize = '',
    String sugar = '-',
    String ice = '-',
    List<String> selectedAddons = const [],
    double? unitPriceOverride,
    String note = '',
  }) {
    if (!menu.isOrderableWithInventory(
          _branchInventory,
          serviceType: _serviceType,
          variantName: cupSize,
        ) ||
        qty <= 0) {
      return;
    }
    final newItem = OrderItem(
      menuId: menu.menuId,
      namaMenu: menu.nama,
      hargaSatuan: unitPriceOverride ?? menu.hargaSetelahDiskon,
      qty: qty,
      cupSize: cupSize,
      sugarLevel: sugar,
      iceLevel: ice,
      selectedAddons: selectedAddons,
      catatan: note.trim(),
    );
    setState(() {
      final idx = _cart.indexWhere((e) => e.hasSameCustomization(newItem));
      if (idx >= 0) {
        _cart[idx] = _cart[idx].copyWith(qty: _cart[idx].qty + qty);
      } else {
        _cart.add(newItem);
      }
    });
    _syncCustomerDisplay();
  }

  Future<void> _openCustomizeDialog(MenuItemModel menu) async {
    if (!menu.isOrderableWithInventory(
      _branchInventory,
      serviceType: _serviceType,
    )) {
      return;
    }
    int qty = 1;
    final noteCtrl = TextEditingController();
    final isDrink = widget.settings.menuUsesDrinkOptions(menu);
    final availableVariants = menu.effectiveVariants(isDrink: isDrink);
    final availableAddonGroups =
        widget.settings.resolveAddonGroupsForMenu(menu);
    final availableAddons = widget.settings.resolveAddonsForMenu(menu);
    final invById = InventoryItem.buildLookupMap(_branchInventory);
    final orderableVariant = availableVariants.cast<MenuVariantOption?>().firstWhere(
          (v) => v!.isAvailableWithInventory(
            _branchInventory,
            inventoryById: invById,
            serviceType: _serviceType,
            baseResep: menu.resep,
          ),
          orElse: () => availableVariants.isNotEmpty ? availableVariants.first : null,
        );
    String selectedVariantName = orderableVariant?.nama ?? '';
    final Map<String, Set<String>> chosenGroupOptionNames = {};
    for (final group in availableAddonGroups) {
      final selectedSet = <String>{};
      if (!group.allowMultiple && group.isRequired && group.options.isNotEmpty) {
        final firstAvail = group.options.cast<MenuAddonOption?>().firstWhere(
              (o) => o!.isAvailableWithInventory(
                _branchInventory,
                inventoryById: invById,
                serviceType: _serviceType,
              ),
              orElse: () => null,
            );
        if (firstAvail != null) {
          selectedSet.add(firstAvail.nama);
        }
      }
      chosenGroupOptionNames[group.groupId] = selectedSet;
    }
    final Set<String> chosenAddonNames = {};

    final quickNotes = widget.settings.quickNotePresets;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => _OwnedControllersHost(
        controllers: [noteCtrl],
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) {
          MenuVariantOption? selectedVariant;
          for (final v in availableVariants) {
            if (v.nama == selectedVariantName) {
              selectedVariant = v;
              break;
            }
          }
          final selectedReqOpts = <MenuAddonOption>[];
          for (final g in menu.requiredGroups ?? const <AddonGroupTemplate>[]) {
            final chosen = chosenGroupOptionNames[g.groupId] ?? const <String>{};
            for (final opt in g.options) {
              if (chosen.contains(opt.nama)) {
                selectedReqOpts.add(opt);
              }
            }
          }
          final basePricing = menu.computeSelectionBasePricing(
            selectedVariant: selectedVariant,
            selectedRequiredOptions: selectedReqOpts,
          );
          final basePrice = basePricing.discountedBase;
          final discountedReqOpt = selectedVariant == null
              ? selectedReqOpts.where((o) => o.hasOptionDiscount).firstOrNull
              : null;
          MenuAddonOption? selectedSizeOpt;
          for (final g in menu.requiredGroups ?? const <AddonGroupTemplate>[]) {
            final isSize = g.groupId.trim().toLowerCase() == 'req_ukuran' ||
                g.judul.trim().toLowerCase().contains('ukuran') ||
                g.judul.trim().toLowerCase().contains('size');
            if (!isSize) continue;
            final chosen = chosenGroupOptionNames[g.groupId] ?? const <String>{};
            for (final opt in g.options) {
              if (chosen.contains(opt.nama)) {
                selectedSizeOpt = opt;
                break;
              }
            }
            if (selectedSizeOpt != null) break;
          }
          final headerSizeExtra = (selectedVariant == null &&
                  discountedReqOpt == null &&
                  selectedSizeOpt != null)
              ? selectedSizeOpt.harga
              : 0.0;
          final headerOriginalPrice =
              basePricing.originalBase + headerSizeExtra;
          final headerDiscountedPrice =
              basePricing.discountedBase + headerSizeExtra;
          double groupAddonsExtra = 0;
          for (final g in availableAddonGroups) {
            final chosen = chosenGroupOptionNames[g.groupId] ?? const <String>{};
            for (final opt in g.options) {
              if (chosen.contains(opt.nama)) {
                if (discountedReqOpt != null &&
                    identical(opt, discountedReqOpt)) {
                  continue;
                }
                groupAddonsExtra += opt.harga;
              }
            }
          }
          final addonsExtra = groupAddonsExtra +
              availableAddons
                  .where((a) => chosenAddonNames.contains(a.nama))
                  .fold<double>(0, (sum, a) => sum + a.harga);
          final unitPrice = basePrice + addonsExtra;
          final selectedLabelsForStock = <String>[
            for (final g in availableAddonGroups)
              for (final opt in g.options)
                if ((chosenGroupOptionNames[g.groupId] ?? const <String>{})
                    .contains(opt.nama))
                  g.selectionLabelFor(opt),
            ...chosenAddonNames,
          ];
          final maxServings = menu.maxServingsForSelection(
            inventory: _branchInventory,
            inventoryById: invById,
            serviceType: _serviceType,
            variantName: selectedVariantName,
            selectedAddons: selectedLabelsForStock,
            addonGroups: availableAddonGroups,
          );
          final canSubmitSelection = maxServings == null || maxServings > 0;
          final topAddonGroups =
              availableAddonGroups.where((g) => g.isTopGroup).toList();
          final otherAddonGroups =
              availableAddonGroups.where((g) => !g.isTopGroup).toList();

          List<Widget> buildAddonGroupWidgets(AddonGroupTemplate group) {
            return [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    group.judul,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: PosColors.espresso,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    group.ruleBadgeLabel,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: PosColors.mutedText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (group.allowMultiple)
                ...group.options.map((opt) {
                  final optAvailable = opt.isAvailableWithInventory(
                    _branchInventory,
                    inventoryById: invById,
                    serviceType: _serviceType,
                  );
                  final chosenSet =
                      chosenGroupOptionNames[group.groupId] ?? <String>{};
                  final selected = optAvailable && chosenSet.contains(opt.nama);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: optAvailable
                          ? () {
                              setDialogState(() {
                                final set = chosenGroupOptionNames.putIfAbsent(
                                  group.groupId,
                                  () => <String>{},
                                );
                                if (selected) {
                                  set.remove(opt.nama);
                                } else {
                                  set.add(opt.nama);
                                }
                              });
                            }
                          : null,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: !optAvailable
                              ? Colors.grey.shade200
                              : (selected ? Colors.white : PosColors.softCream),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: !optAvailable
                                ? Colors.grey.shade300
                                : (selected
                                    ? PosColors.caramel
                                    : PosColors.border),
                            width: selected ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                opt.nama,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  color: !optAvailable
                                      ? Colors.grey.shade500
                                      : PosColors.espresso,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              optAvailable ? opt.formattedPriceLabel : 'Habis',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: selected || !optAvailable
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: !optAvailable
                                    ? PosColors.danger
                                    : (selected
                                        ? PosColors.caramel
                                        : PosColors.mutedText),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              selected
                                  ? Icons.check_box_rounded
                                  : Icons.check_box_outline_blank_rounded,
                              size: 20,
                              color: !optAvailable
                                  ? Colors.grey.shade400
                                  : (selected
                                      ? PosColors.caramel
                                      : PosColors.mutedText),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                })
              else
                Builder(
                  builder: (context) {
                    final currentReqSelections = <String, String>{
                      for (final rg
                          in menu.requiredGroups ?? const <AddonGroupTemplate>[])
                        if ((chosenGroupOptionNames[rg.groupId] ?? const <String>{})
                            .isNotEmpty)
                          rg.groupId: chosenGroupOptionNames[rg.groupId]!.first,
                    };
                    final isRequiredGroup = (menu.requiredGroups ?? const [])
                        .any((rg) => rg.groupId == group.groupId);
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: group.options.map((opt) {
                        final check = isRequiredGroup
                            ? menu.checkRequiredOptionAvailability(
                                group: group,
                                option: opt,
                                currentSelectionsByGroupId:
                                    currentReqSelections,
                                inventory: _branchInventory,
                                inventoryById: invById,
                                serviceType: _serviceType,
                              )
                            : (
                                available: opt.isAvailableWithInventory(
                                  _branchInventory,
                                  inventoryById: invById,
                                  serviceType: _serviceType,
                                ),
                                unavailableLabel: 'Habis',
                              );
                        final optAvailable = check.available;
                        final chosenSet =
                            chosenGroupOptionNames[group.groupId] ?? <String>{};
                        final selected =
                            optAvailable && chosenSet.contains(opt.nama);
                        return InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: optAvailable
                              ? () {
                                  setDialogState(() {
                                    final set =
                                        chosenGroupOptionNames.putIfAbsent(
                                      group.groupId,
                                      () => <String>{},
                                    );
                                    if (!group.allowMultiple) {
                                      if (selected && !group.isRequired) {
                                        set.remove(opt.nama);
                                      } else {
                                        set
                                          ..clear()
                                          ..add(opt.nama);
                                      }
                                    } else {
                                      if (selected) {
                                        set.remove(opt.nama);
                                      } else {
                                        set.add(opt.nama);
                                      }
                                    }
                                  });
                                }
                              : null,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            constraints: const BoxConstraints(minWidth: 108),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: !optAvailable
                                  ? Colors.grey.shade200
                                  : (selected
                                      ? Colors.white
                                      : PosColors.softCream),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: !optAvailable
                                    ? Colors.grey.shade300
                                    : (selected
                                        ? PosColors.caramel
                                        : Colors.transparent),
                                width: selected ? 1.8 : 1,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  opt.nama,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: !optAvailable
                                        ? Colors.grey.shade500
                                        : (selected
                                            ? PosColors.espresso
                                            : PosColors.mutedText),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                if (!optAvailable)
                                  Text(
                                    check.unavailableLabel ?? 'Habis',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: PosColors.danger,
                                    ),
                                  )
                                else if (isRequiredGroup &&
                                    (opt.hasOptionDiscount ||
                                        ((group.groupId.trim().toLowerCase() ==
                                                    'req_ukuran' ||
                                                group.judul
                                                    .trim()
                                                    .toLowerCase()
                                                    .contains('ukuran') ||
                                                group.judul
                                                    .trim()
                                                    .toLowerCase()
                                                    .contains('size')) &&
                                            menu.hasDiscount))) ...[
                                  () {
                                    final originalTotal =
                                        menu.harga + opt.harga;
                                    final finalTotal = opt.hasOptionDiscount
                                        ? opt.discountedPriceFor(originalTotal)
                                        : menu.hargaSetelahDiskon + opt.harga;
                                    final badgeLabel = opt.hasOptionDiscount
                                        ? opt.discountBadgeLabelFor(
                                            originalTotal,
                                          )
                                        : menu.discountBadgeLabel;
                                    return Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Wrap(
                                          alignment: WrapAlignment.center,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          spacing: 4,
                                          runSpacing: 2,
                                          children: [
                                            Text(
                                              CurrencyFormatter.formatIdr(
                                                finalTotal,
                                              ),
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color: PosColors.danger,
                                              ),
                                            ),
                                            if (badgeLabel.isNotEmpty)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 4,
                                                  vertical: 1,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: PosColors.danger
                                                      .withValues(alpha: 0.12),
                                                  borderRadius:
                                                      BorderRadius.circular(5),
                                                ),
                                                child: Text(
                                                  badgeLabel,
                                                  style: const TextStyle(
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: PosColors.danger,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        Text(
                                          CurrencyFormatter.formatIdr(
                                            originalTotal,
                                          ),
                                          style: const TextStyle(
                                            fontSize: 10,
                                            decoration:
                                                TextDecoration.lineThrough,
                                            color: PosColors.mutedText,
                                          ),
                                        ),
                                      ],
                                    );
                                  }(),
                                ] else
                                  Text(
                                    (isRequiredGroup &&
                                            (group.groupId
                                                        .trim()
                                                        .toLowerCase() ==
                                                    'req_ukuran' ||
                                                group.judul
                                                    .trim()
                                                    .toLowerCase()
                                                    .contains('ukuran') ||
                                                group.judul
                                                    .trim()
                                                    .toLowerCase()
                                                    .contains('size')))
                                        ? CurrencyFormatter.formatIdr(
                                            menu.harga + opt.harga,
                                          )
                                        : opt.formattedPriceLabel,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: selected
                                          ? PosColors.caramel
                                          : PosColors.mutedText,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              const SizedBox(height: 12),
            ];
          }

          Widget quickNoteChip(String tag) {
            final selected = noteCtrl.text.contains(tag);
            return InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () {
                setDialogState(() {
                  final current = noteCtrl.text
                      .split(',')
                      .map((e) => e.trim())
                      .where((e) => e.isNotEmpty)
                      .toList();
                  if (!selected && !current.contains(tag)) {
                    current.add(tag);
                  } else if (selected) {
                    current.remove(tag);
                  }
                  noteCtrl.text = current.join(', ');
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? PosColors.caramel.withValues(alpha: 0.14)
                      : PosColors.canvas,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: selected ? PosColors.caramel : PosColors.border,
                  ),
                ),
                child: Text(
                  tag,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? PosColors.caramel : PosColors.espresso,
                  ),
                ),
              ),
            );
          }

          return Dialog(
            backgroundColor: PosColors.surface,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 20,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Uncropped Framed Product Showcase Header
                  Container(
                    padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
                    decoration: const BoxDecoration(
                      color: Color(0xFFFAF7F2),
                      border: Border(
                        bottom: BorderSide(color: PosColors.border),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 108,
                          height: 108,
                          padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: PosColors.border),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: menu.gambarUrl.isNotEmpty
                                  ? CafeImageView(
                                      source: menu.gambarUrl,
                                      fit: BoxFit.contain,
                                      cacheWidth: 260,
                                      fallback: Icon(
                                        _iconForCategory(menu.kategori),
                                        color: widget.settings
                                            .colorForCategory(menu.kategori),
                                        size: 40,
                                      ),
                                    )
                                : Icon(
                                    _iconForCategory(menu.kategori),
                                    color: widget.settings
                                        .colorForCategory(menu.kategori),
                                    size: 40,
                                  ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: [
                                            CatalogCategoryBadge(
                                              label: menu.kategori.toUpperCase(),
                                              icon: _iconForCategory(
                                                menu.kategori,
                                              ),
                                              color: widget.settings
                                                  .colorForCategory(
                                                menu.kategori,
                                              ),
                                              fontSize: 10,
                                            ),
                                            if (menu.labelVisual.isNotEmpty)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: _visualLabelColor(
                                                          menu.labelVisual)
                                                      .withValues(alpha: 0.16),
                                                  borderRadius:
                                                      BorderRadius.circular(20),
                                                ),
                                                child: Text(
                                                  menu.labelVisual,
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w700,
                                                    color: _visualLabelColor(
                                                        menu.labelVisual),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      PosIconActionButton.close(
                                        size: 32,
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                      ),
                                    ],
                                  ),
                              const SizedBox(height: 6),
                              Text(
                                menu.nama,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: PosColors.espresso,
                                  height: 1.15,
                                ),
                              ),
                              if (menu.deskripsi.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  menu.deskripsi,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: PosColors.mutedText,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 6),
                              if (headerDiscountedPrice < headerOriginalPrice)
                                Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  children: [
                                    Text(
                                      CurrencyFormatter.formatIdr(
                                          headerOriginalPrice),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        decoration: TextDecoration.lineThrough,
                                        color: PosColors.mutedText,
                                      ),
                                    ),
                                    Text(
                                      CurrencyFormatter.formatIdr(
                                          headerDiscountedPrice),
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: PosColors.danger,
                                      ),
                                    ),
                                    if (basePricing.discountBadge.isNotEmpty)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: PosColors.danger
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          basePricing.discountBadge,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: PosColors.danger,
                                          ),
                                        ),
                                      ),
                                  ],
                                )
                              else
                                Text(
                                  CurrencyFormatter.formatIdr(
                                      headerOriginalPrice),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: PosColors.caramel,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Body Options (scrollable when modifiers expand height)
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                              for (final group in topAddonGroups)
                                ...buildAddonGroupWidgets(group),
                              if (availableVariants.isNotEmpty) ...[
                                const Row(
                                  crossAxisAlignment: CrossAxisAlignment.baseline,
                                  textBaseline: TextBaseline.alphabetic,
                                  children: [
                                    Text(
                                      'Ukuran',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                        color: PosColors.espresso,
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      'Pilih 1',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: PosColors.mutedText,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: availableVariants.map((variant) {
                                    final discountedVariantPrice =
                                        menu.discountedPriceForVariant(variant);
                                    final variantHasDiscount =
                                        discountedVariantPrice < variant.harga;
                                    final variantBadge =
                                        menu.discountBadgeForVariant(variant);
                                    final variantAvailable =
                                        variant.isAvailableWithInventory(
                                      _branchInventory,
                                      inventoryById: invById,
                                      serviceType: _serviceType,
                                      baseResep: menu.resep,
                                    );
                                    final selected = variantAvailable &&
                                        selectedVariantName == variant.nama;
                                    return InkWell(
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: variantAvailable
                                          ? () => setDialogState(() {
                                                selectedVariantName =
                                                    variant.nama;
                                                final nextMax =
                                                    menu.maxServingsFromInventory(
                                                  _branchInventory,
                                                  inventoryById: invById,
                                                  serviceType: _serviceType,
                                                  variantName: variant.nama,
                                                );
                                                if (nextMax != null &&
                                                    nextMax > 0 &&
                                                    qty > nextMax) {
                                                  qty = nextMax;
                                                }
                                              })
                                          : null,
                                      child: AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 150),
                                        constraints: const BoxConstraints(
                                          minWidth: 108,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: !variantAvailable
                                              ? Colors.grey.shade200
                                              : (selected
                                                  ? Colors.white
                                                  : PosColors.softCream),
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                            color: !variantAvailable
                                                ? Colors.grey.shade300
                                                : (selected
                                                    ? PosColors.caramel
                                                    : Colors.transparent),
                                            width: selected ? 1.8 : 1,
                                          ),
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  variant.nama,
                                                  textAlign: TextAlign.center,
                                                  style: TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: selected
                                                        ? FontWeight.w700
                                                        : FontWeight.w600,
                                                    color: !variantAvailable
                                                        ? Colors.grey.shade500
                                                        : (selected
                                                            ? PosColors.espresso
                                                            : PosColors
                                                                .mutedText),
                                                  ),
                                                ),
                                                if (variantAvailable &&
                                                    variantHasDiscount &&
                                                    variantBadge
                                                        .isNotEmpty) ...[
                                                  const SizedBox(width: 4),
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 4,
                                                      vertical: 1,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: PosColors.danger
                                                          .withValues(
                                                              alpha: 0.12),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              5),
                                                    ),
                                                    child: Text(
                                                      variantBadge,
                                                      style: const TextStyle(
                                                        fontSize: 9.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: PosColors.danger,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 2),
                                            if (!variantAvailable)
                                              const Text(
                                                'Habis',
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: PosColors.danger,
                                                ),
                                              )
                                            else if (variantHasDiscount)
                                              Wrap(
                                                alignment: WrapAlignment.center,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                spacing: 4,
                                                children: [
                                                  Text(
                                                    CurrencyFormatter.formatIdr(
                                                      variant.harga,
                                                    ),
                                                    style: const TextStyle(
                                                      fontSize: 10,
                                                      decoration: TextDecoration
                                                          .lineThrough,
                                                      color:
                                                          PosColors.mutedText,
                                                    ),
                                                  ),
                                                  Text(
                                                    CurrencyFormatter.formatIdr(
                                                      discountedVariantPrice,
                                                    ),
                                                    style: const TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: PosColors.danger,
                                                    ),
                                                  ),
                                                ],
                                              )
                                            else
                                              Text(
                                                CurrencyFormatter.formatIdr(
                                                  discountedVariantPrice,
                                                ),
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: selected
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                  color: selected
                                                      ? PosColors.caramel
                                                      : PosColors.mutedText,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                                const SizedBox(height: 12),
                              ],
                              for (final group in otherAddonGroups)
                                ...buildAddonGroupWidgets(group),
                              if (availableAddons.isNotEmpty) ...[
                                const Row(
                                  children: [
                                    Icon(Icons.add_circle_outline_rounded,
                                        size: 16, color: PosColors.caramel),
                                    SizedBox(width: 6),
                                    Text(
                                      'Add-On / Topping',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 7),
                                ...availableAddons.map((addon) {
                                  final addonAvailable =
                                      addon.isAvailableWithInventory(
                                    _branchInventory,
                                    inventoryById: invById,
                                  );
                                  final selected = addonAvailable &&
                                      chosenAddonNames.contains(addon.nama);
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: addonAvailable
                                          ? () {
                                              setDialogState(() {
                                                if (selected) {
                                                  chosenAddonNames
                                                      .remove(addon.nama);
                                                } else {
                                                  chosenAddonNames
                                                      .add(addon.nama);
                                                }
                                              });
                                            }
                                          : null,
                                      child: AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 150),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: !addonAvailable
                                              ? Colors.grey.shade200
                                              : (selected
                                                  ? Colors.white
                                                  : PosColors.softCream),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: !addonAvailable
                                                ? Colors.grey.shade300
                                                : (selected
                                                    ? PosColors.caramel
                                                    : PosColors.border),
                                            width: selected ? 1.5 : 1,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                addon.nama,
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: selected
                                                      ? FontWeight.w700
                                                      : FontWeight.w600,
                                                  color: !addonAvailable
                                                      ? Colors.grey.shade500
                                                      : PosColors.espresso,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              addonAvailable
                                                  ? addon.formattedPriceLabel
                                                  : 'Habis',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight:
                                                    selected || !addonAvailable
                                                        ? FontWeight.w700
                                                        : FontWeight.w600,
                                                color: !addonAvailable
                                                    ? PosColors.danger
                                                    : (selected
                                                        ? PosColors.caramel
                                                        : PosColors.mutedText),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Icon(
                                              selected
                                                  ? Icons.check_box_rounded
                                                  : Icons
                                                      .check_box_outline_blank_rounded,
                                              size: 20,
                                              color: !addonAvailable
                                                  ? Colors.grey.shade400
                                                  : (selected
                                                      ? PosColors.caramel
                                                      : PosColors.mutedText),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                                const SizedBox(height: 12),
                              ],
                              const Row(
                                children: [
                                  Icon(Icons.edit_note_rounded,
                                      size: 17, color: PosColors.caramel),
                                  SizedBox(width: 6),
                                  Text(
                                    'Catatan Khusus',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ],
                              ),
                              if (quickNotes.isNotEmpty) ...[
                                const SizedBox(height: 7),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children:
                                      quickNotes.map(quickNoteChip).toList(),
                                ),
                              ],
                              const SizedBox(height: 10),
                              TextField(
                                controller: noteCtrl,
                                inputFormatters:
                                    InputValidators.maxLength(150),
                                onChanged: (_) => setDialogState(() {}),
                                decoration: const InputDecoration(
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 11,
                                  ),
                                  hintText:
                                      'Tulis catatan tambahan (opsional)...',
                                  prefixIcon:
                                      Icon(Icons.note_alt_outlined, size: 18),
                                ),
                              ),
                            ],
                          ),
                    ),
                  ),

                  // Bottom Stepper + CTA Bar
                  Container(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
                    decoration: const BoxDecoration(
                      color: PosColors.surface,
                      border: Border(top: BorderSide(color: PosColors.border)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            color: PosColors.softCream,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: PosColors.border),
                          ),
                          child: Row(
                            children: [
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: qty > 1
                                    ? () => setDialogState(() => qty--)
                                    : null,
                                icon: const Icon(Icons.remove_rounded),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6),
                                child: Text(
                                  '$qty',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: maxServings != null &&
                                        qty >= maxServings
                                    ? null
                                    : () => setDialogState(() => qty++),
                                icon: const Icon(Icons.add_rounded),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: canSubmitSelection
                                ? () => Navigator.pop(ctx, true)
                                : null,
                            style: FilledButton.styleFrom(
                              backgroundColor: PosColors.caramel,
                              minimumSize: const Size.fromHeight(46),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: const Icon(Icons.add_shopping_cart_rounded,
                                size: 18),
                            label: Text(
                              canSubmitSelection
                                  ? 'Tambah • ${CurrencyFormatter.formatIdr(unitPrice * qty)}'
                                  : 'Stok Habis',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      ),
    );
    if (!mounted) return;
    if (ok == true) {
      MenuVariantOption? selectedVariant;
      for (final v in availableVariants) {
        if (v.nama == selectedVariantName) {
          selectedVariant = v;
          break;
        }
      }
      final selectedReqOpts = <MenuAddonOption>[];
      for (final g in menu.requiredGroups ?? const <AddonGroupTemplate>[]) {
        final chosen = chosenGroupOptionNames[g.groupId] ?? const <String>{};
        for (final opt in g.options) {
          if (chosen.contains(opt.nama)) {
            selectedReqOpts.add(opt);
          }
        }
      }
      final basePricing = menu.computeSelectionBasePricing(
        selectedVariant: selectedVariant,
        selectedRequiredOptions: selectedReqOpts,
      );
      final basePrice = basePricing.discountedBase;
      final discountedReqOpt = selectedVariant == null
          ? selectedReqOpts.where((o) => o.hasOptionDiscount).firstOrNull
          : null;
      final selectedLabels = <String>[];
      double addonsExtra = 0;
      for (final g in availableAddonGroups) {
        final chosen = chosenGroupOptionNames[g.groupId] ?? const <String>{};
        for (final opt in g.options) {
          if (chosen.contains(opt.nama)) {
            selectedLabels.add(g.selectionLabelFor(opt));
            if (discountedReqOpt != null && identical(opt, discountedReqOpt)) {
              continue;
            }
            addonsExtra += opt.harga;
          }
        }
      }
      final selectedList = availableAddons
          .where((a) => chosenAddonNames.contains(a.nama))
          .toList();
      for (final a in selectedList) {
        selectedLabels.add(a.nama);
        addonsExtra += a.harga;
      }
      _addMenuToCart(
        menu,
        qty: qty,
        cupSize: availableVariants.isNotEmpty ? selectedVariantName : '',
        sugar: '-',
        ice: '-',
        selectedAddons: selectedLabels,
        unitPriceOverride: basePrice + addonsExtra,
        note: noteCtrl.text.trim(),
      );
    }
  }

  Future<AppUser?> _openQuickCreateCustomer({
    String initialName = '',
    bool assignToDraft = true,
  }) async {
    final created = await showQuickCreateCustomerDialog(
      context: context,
      existingUsers: _allCustomers,
      authService: widget.authService,
      onCreateCustomer: widget.onCreateCustomer,
      initialName: initialName,
    );
    if (created == null || !mounted) return null;
    setState(() {
      _locallyCreatedCustomers.removeWhere((u) => u.uid == created.uid);
      _locallyCreatedCustomers.insert(0, created);
      if (assignToDraft) {
        _draft.selectedCustomerId = created.uid;
        _draft.customerName = created.nama;
        _customerNameCtrl.text = created.nama;
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: PosColors.sage,
        content: Text(
          assignToDraft
              ? 'Akun customer "${created.nama}" berhasil dibuat & dipilih untuk transaksi.'
              : 'Akun customer "${created.nama}" berhasil dibuat.',
        ),
      ),
    );
    return created;
  }

  Future<void> _processWalkInPayment({PaymentMethod? initialMethod}) async {
    if (_cart.isEmpty || _processingPayment) return;
    _processingPayment = true;
    try {
      final totals = OrderCalculator.calculateTotals(
        items: _cart,
        settings: widget.settings,
      );
      final itemCount = _cart.fold<int>(0, (sum, i) => sum + i.qty);
      final orderNumber = await widget.orderRepo.generateNextOrderNumber();
      if (!mounted) return;

      final payment = await _showPaymentModal(
        orderNumber: orderNumber,
        subtotal: totals.subtotal,
        pajak: totals.pajak,
        biayaLayanan: totals.biayaLayanan,
        totalHarga: totals.totalHarga,
        itemCount: itemCount,
        initialCustomerId: _draft.selectedCustomerId,
        initialCustomerName: _customerNameCtrl.text.trim(),
        initialNote: _noteCtrl.text.trim(),
        initialMethod: initialMethod,
      );
      if (!mounted || payment == null) return;

      final order = OrderModel(
        orderId: '',
        orderNumber: orderNumber,
        customerId: payment.customerId,
        customerName: payment.customerName,
        kasirId: widget.currentUser.uid,
        branchId: _resolvedBranchId,
        tipeOrder: OrderType.posWeb,
        tipeLayanan: _serviceType,
        items: List<OrderItem>.from(_cart),
        subtotal: totals.subtotal,
        diskon: totals.diskon,
        pajak: totals.pajak,
        biayaLayanan: totals.biayaLayanan,
        pembulatan: payment.pembulatan,
        totalHarga: payment.finalTotalHarga,
        metodeBayar: payment.method,
        uangDiterima: payment.received,
        kembalian: payment.change,
        statusBayar: PaymentStatus.lunas,
        statusPesanan: OrderStatus.menunggu,
        catatan: payment.catatan,
        createdAt: DateTime.now(),
      );

      final saved = await widget.orderRepo.createOrder(
        order,
        menuCatalog: widget.menus,
        inventoryCatalog: widget.inventory,
        settings: widget.settings,
      );

      // Always clear the cart once the order has been committed.
      _draft.clearOrder();
      if (mounted) {
        _customerNameCtrl.clear();
        _noteCtrl.clear();
        setState(() {});
      }
      _syncCustomerDisplay(paidOrder: saved);

      if (!mounted) return;
      await _showPostPaymentDialog(saved);
    } finally {
      _processingPayment = false;
    }
  }

  Future<void> _confirmAndroidWaitingOrder(OrderModel order) async {
    if (_processingPayment) return;
    _processingPayment = true;
    try {
      final payment = await _showPaymentModal(
        orderNumber: order.orderNumber,
        subtotal: order.subtotal,
        pajak: order.pajak,
        biayaLayanan: order.biayaLayanan,
        totalHarga: order.totalHarga,
        itemCount: order.totalItemsCount,
        initialCustomerId: order.customerId,
        initialCustomerName: order.customerName,
        initialNote: order.catatan,
        overrideOrder: order,
      );
      if (!mounted || payment == null) return;

      await widget.orderRepo.confirmCashierPayment(
        order: order,
        kasirId: widget.currentUser.uid,
        customerId: payment.customerId,
        customerName: payment.customerName,
        catatan: payment.catatan,
        metodeBayar: payment.method,
        uangDiterima: payment.received,
        kembalian: payment.change,
        finalTotalHarga: payment.finalTotalHarga,
        pembulatan: payment.pembulatan,
        menuCatalog: widget.menus,
        inventoryCatalog: widget.inventory,
        settings: widget.settings,
      );

      final updated = OrderModel(
        orderId: order.orderId,
        orderNumber: order.orderNumber,
        customerId: payment.customerId,
        customerName: payment.customerName,
        kasirId: widget.currentUser.uid,
        branchId: order.branchId.trim().isNotEmpty
            ? order.branchId
            : _resolvedBranchId,
        promoId: order.promoId,
        promoName: order.promoName,
        tipeOrder: order.tipeOrder,
        tipeLayanan: order.tipeLayanan,
        items: order.items,
        subtotal: order.subtotal,
        diskon: order.diskon,
        pajak: order.pajak,
        biayaLayanan: order.biayaLayanan,
        pembulatan: payment.pembulatan,
        totalHarga: payment.finalTotalHarga,
        metodeBayar: payment.method,
        uangDiterima: payment.received,
        kembalian: payment.change,
        statusBayar: PaymentStatus.lunas,
        statusPesanan: OrderStatus.menunggu,
        catatan: payment.catatan,
        createdAt: order.createdAt,
      );

      _syncCustomerDisplay(paidOrder: updated);

      if (!mounted) return;
      await _showPostPaymentDialog(updated);
    } finally {
      _processingPayment = false;
    }
  }

  Future<_PaymentResult?> _showPaymentModal({
    required String orderNumber,
    required double totalHarga,
    double? subtotal,
    double pajak = 0,
    double biayaLayanan = 0,
    int itemCount = 1,
    String initialCustomerId = '',
    String initialCustomerName = '',
    String initialNote = '',
    PaymentMethod? initialMethod,
    OrderModel? overrideOrder,
  }) async {
    final availableMethods = <PaymentMethod>[
      if (widget.settings.tunaiEnabled) PaymentMethod.tunai,
      if (widget.settings.qrisEnabled) PaymentMethod.qris,
      if (widget.settings.debitEnabled) PaymentMethod.debit,
    ];
    if (availableMethods.isEmpty) {
      availableMethods.add(PaymentMethod.tunai);
    }

    Uint8List? customQrisBytes;
    if (widget.settings.qrisImageBase64.isNotEmpty) {
      try {
        customQrisBytes = base64Decode(widget.settings.qrisImageBase64);
      } catch (_) {}
    }

    PaymentMethod selectedMethod =
        (initialMethod != null && availableMethods.contains(initialMethod))
            ? initialMethod
            : availableMethods.first;
    final initialPayableTotal = selectedMethod == PaymentMethod.tunai
        ? OrderCalculator.roundCashTotal(totalHarga)
        : totalHarga;

    final cashCtrl = TextEditingController(
      text: initialPayableTotal.round().toString(),
    );
    bool isCustomerAccountMode = initialCustomerId.isNotEmpty;
    final guestNameCtrl = TextEditingController(
      text: initialCustomerId.isEmpty ? initialCustomerName : '',
    );
    final customerCtrl = TextEditingController(
      text: initialCustomerId.isNotEmpty ? initialCustomerName : '',
    );
    final noteInputCtrl = TextEditingController(text: initialNote);
    String selectedCustomerId = initialCustomerId;
    bool showCustomerSuggestions = false;

    String formatGuestDisplayName(String raw) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return 'Pelanggan Umum (Guest)';
      if (trimmed.toLowerCase().endsWith('(guest)')) return trimmed;
      return '$trimmed (Guest)';
    }

    ({String customerId, String customerName}) resolveCustomerSelection() {
      if (isCustomerAccountMode) {
        final chosenName = customerCtrl.text.trim().isEmpty
            ? 'Pelanggan Umum'
            : customerCtrl.text.trim();
        return (
          customerId: selectedCustomerId,
          customerName: chosenName,
        );
      }
      return (
        customerId: '',
        customerName: formatGuestDisplayName(guestNameCtrl.text),
      );
    }

    final txTime = DateTime.now();
    final effectiveSubtotal = subtotal ?? totalHarga;
    final qrisPayload = OrderCalculator.buildQrisPayload(
      merchantId: widget.settings.qrisMerchantId,
      orderNumber: orderNumber,
      totalHarga: totalHarga,
    );
    if (selectedMethod == PaymentMethod.qris) {
      _syncCustomerDisplay(
        overrideMode: 'qris',
        orderNumber: orderNumber,
        qrisPayload: qrisPayload,
        overrideOrder: overrideOrder,
      );
    }

    StreamSubscription<CustomerDisplayState>? displaySub;
    var dialogClosed = false;

    try {
      final result = await showDialog<_PaymentResult>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          displaySub ??= _displayRepo
              .watchDisplayState(branchId: widget.activeBranchId.trim())
              .listen((displayState) {
            if (dialogClosed || !ctx.mounted) return;
            if (displayState.paymentMode == 'qris_confirmed' &&
                displayState.orderNumber == orderNumber) {
              dialogClosed = true;
              final resolvedCustomer = resolveCustomerSelection();
              Navigator.pop(
                ctx,
                _PaymentResult(
                  method: PaymentMethod.qris,
                  received: totalHarga,
                  change: 0,
                  finalTotalHarga: totalHarga,
                  pembulatan: 0,
                  customerId: resolvedCustomer.customerId,
                  customerName: resolvedCustomer.customerName,
                  catatan: noteInputCtrl.text.trim(),
                ),
              );
            }
          });
          return _OwnedControllersHost(
            controllers: [
              cashCtrl,
              guestNameCtrl,
              customerCtrl,
              noteInputCtrl,
            ],
            builder: (ctx) => StatefulBuilder(
              builder: (ctx, setDialogState) {
              final isCash = selectedMethod == PaymentMethod.tunai;
              final payableTotal = isCash
                  ? OrderCalculator.roundCashTotal(totalHarga)
                  : totalHarga;
              final roundingDelta = payableTotal - totalHarga;
              final received = isCash
                  ? (InputValidators.parseRupiah(cashCtrl.text) ?? 0)
                  : payableTotal;
              final rawChange = OrderCalculator.calculateRawChange(
                totalHarga: payableTotal,
                uangDiterima: received,
              );
              final change = OrderCalculator.calculateChange(
                totalHarga: payableTotal,
                uangDiterima: received,
              );
              final cashEnough = !isCash || received >= payableTotal;
              final hasValidCustomerSelection =
                  !isCustomerAccountMode || selectedCustomerId.isNotEmpty;
              final canConfirm = cashEnough && hasValidCustomerSelection;
              final quickSuggestions =
                  OrderCalculator.smartCashSuggestions(payableTotal);

              final qCust = customerCtrl.text.trim().toLowerCase();
              final allCustomers = _allCustomers;
              final matchedCustomers = allCustomers.where((c) {
                if (c.isGuest) return false;
                if (qCust.isEmpty) return true;
                return c.nama.toLowerCase().contains(qCust) ||
                    c.whatsapp.toLowerCase().contains(qCust) ||
                    c.email.toLowerCase().contains(qCust);
              }).take(8).toList();
              AppUser? selectedCustomerObj;
              if (selectedCustomerId.isNotEmpty) {
                for (final c in allCustomers) {
                  if (c.uid == selectedCustomerId) {
                    selectedCustomerObj = c;
                    break;
                  }
                }
              }

              return Dialog(
                insetPadding: const EdgeInsets.all(20),
                backgroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 490, maxHeight: 760),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Pembayaran',
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                  color: PosColors.espresso,
                                ),
                              ),
                            ),
                            PosIconActionButton.close(
                              onPressed: () {
                                dialogClosed = true;
                                Navigator.pop(ctx);
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Flexible(
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                RepaintBoundary(
                                  child: CustomPaint(
                                    painter: _PaymentDashedRectPainter(
                                      color: const Color(0xFFD6A84E),
                                      radius: 10,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 9,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFFBEB),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        'Pesanan kasir • tanggal transaksi: ${DateFormatter.dateTime(txTime)}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF8A5A10),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                        const SizedBox(height: 16),
                        const Text(
                          'PILIHAN PELANGGAN',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                            color: PosColors.mutedText,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: _customerModeButton(
                                label: 'Akun Guest',
                                icon: Icons.person_outline_rounded,
                                selected: !isCustomerAccountMode,
                                onTap: () => setDialogState(() {
                                  isCustomerAccountMode = false;
                                  showCustomerSuggestions = false;
                                }),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _customerModeButton(
                                label: 'Akun Customer',
                                icon: Icons.badge_outlined,
                                selected: isCustomerAccountMode,
                                onTap: () => setDialogState(() {
                                  isCustomerAccountMode = true;
                                  if (selectedCustomerId.isEmpty) {
                                    showCustomerSuggestions = true;
                                  }
                                }),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (!isCustomerAccountMode) ...[
                          TextField(
                            key: const ValueKey('payment_guest_name'),
                            controller: guestNameCtrl,
                            inputFormatters: InputValidators.maxLength(80),
                            onChanged: (_) => setDialogState(() {}),
                            decoration: InputDecoration(
                              hintText: 'Masukkan nama guest (opsional)',
                              prefixIcon: const Icon(
                                Icons.person_outline_rounded,
                                size: 19,
                                color: PosColors.mutedText,
                              ),
                              suffixIcon: guestNameCtrl.text.isNotEmpty
                                  ? Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: Center(
                                        widthFactor: 1,
                                        child: PosIconActionButton.clear(
                                          tooltip: 'Hapus nama',
                                          onPressed: () => setDialogState(
                                            () => guestNameCtrl.clear(),
                                          ),
                                        ),
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                          const SizedBox(height: 5),
                          const Text(
                            'Kosongkan untuk "Pelanggan Umum (Guest)" • otomatis ditandai (Guest)',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: PosColors.sage,
                            ),
                          ),
                        ] else ...[
                          TextField(
                            key: const ValueKey('payment_customer_search'),
                            controller: customerCtrl,
                            inputFormatters: InputValidators.searchQuery(maxLength: 80),
                            onTap: () => setDialogState(
                              () => showCustomerSuggestions = true,
                            ),
                            onChanged: (_) => setDialogState(() {
                              selectedCustomerId = '';
                              showCustomerSuggestions = true;
                            }),
                            decoration: InputDecoration(
                              hintText: 'Input nama / no telpon',
                              prefixIcon: const Icon(
                                Icons.person_search_outlined,
                                size: 19,
                                color: PosColors.mutedText,
                              ),
                              suffixIcon: customerCtrl.text.isNotEmpty
                                  ? Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: Center(
                                        widthFactor: 1,
                                        child: PosIconActionButton.clear(
                                          tooltip: 'Hapus pencarian',
                                          onPressed: () => setDialogState(() {
                                            customerCtrl.clear();
                                            selectedCustomerId = '';
                                            showCustomerSuggestions = true;
                                          }),
                                        ),
                                      ),
                                    )
                                  : (allCustomers.isNotEmpty
                                      ? IconButton(
                                          icon: Icon(
                                            showCustomerSuggestions
                                                ? Icons.expand_less_rounded
                                                : Icons.expand_more_rounded,
                                          ),
                                          onPressed: () => setDialogState(() =>
                                              showCustomerSuggestions =
                                                  !showCustomerSuggestions),
                                        )
                                      : null),
                            ),
                          ),
                          if (_canQuickCreateCustomer) ...[
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                key: const ValueKey(
                                  'payment_quick_create_customer_btn',
                                ),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  foregroundColor: PosColors.caramel,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                ),
                                onPressed: () async {
                                  final created =
                                      await _openQuickCreateCustomer(
                                    initialName: customerCtrl.text.trim(),
                                    assignToDraft: false,
                                  );
                                  if (created == null || !ctx.mounted) return;
                                  setDialogState(() {
                                    selectedCustomerId = created.uid;
                                    customerCtrl.text = created.nama;
                                    showCustomerSuggestions = false;
                                  });
                                },
                                icon: const Icon(
                                  Icons.person_add_alt_1_rounded,
                                  size: 16,
                                ),
                                label: const Text(
                                  '+ Buat Akun Customer Baru',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          if (showCustomerSuggestions) ...[
                            const SizedBox(height: 6),
                            Material(
                              color: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: const BorderSide(color: PosColors.border),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: matchedCustomers.isEmpty
                                  ? Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 12,
                                      ),
                                      child: Text(
                                        allCustomers.isEmpty
                                            ? 'Belum ada akun customer terdaftar.'
                                            : 'Akun customer tidak ditemukan.',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: PosColors.mutedText,
                                        ),
                                      ),
                                    )
                                  : ConstrainedBox(
                                      constraints:
                                          const BoxConstraints(maxHeight: 176),
                                      child: SingleChildScrollView(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 4,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            for (int idx = 0;
                                                idx < matchedCustomers.length;
                                                idx++) ...[
                                              if (idx > 0)
                                                const Divider(height: 1),
                                              Builder(
                                                builder: (_) {
                                                  final cust =
                                                      matchedCustomers[idx];
                                                  final isPicked =
                                                      selectedCustomerId ==
                                                          cust.uid;
                                                  final contact = cust
                                                          .whatsapp.isNotEmpty
                                                      ? cust.whatsapp
                                                      : (cust.email.isNotEmpty
                                                          ? cust.email
                                                          : 'Akun terdaftar');
                                                  return ListTile(
                                                    dense: true,
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    selected: isPicked,
                                                    selectedTileColor:
                                                        PosColors.softCream,
                                                    leading: UserProfileAvatar(
                                                      name: cust.nama,
                                                      photoUrl:
                                                          cust.effectivePhotoUrl,
                                                      radius: 16,
                                                      backgroundColor:
                                                          PosColors.softCream,
                                                      foregroundColor:
                                                          PosColors.espresso,
                                                    ),
                                                    title: Text(
                                                      cust.nama,
                                                      style: const TextStyle(
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                    subtitle: Text(
                                                      '$contact • ${cust.customerSegment}',
                                                      style: const TextStyle(
                                                        fontSize: 11.5,
                                                      ),
                                                    ),
                                                    trailing: isPicked
                                                        ? const Icon(
                                                            Icons.check_circle,
                                                            size: 17,
                                                            color:
                                                                PosColors.sage,
                                                          )
                                                        : null,
                                                    onTap: () =>
                                                        setDialogState(() {
                                                      selectedCustomerId =
                                                          cust.uid;
                                                      customerCtrl.text =
                                                          cust.nama;
                                                      showCustomerSuggestions =
                                                          false;
                                                    }),
                                                  );
                                                },
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                            ),
                          ],
                          const SizedBox(height: 5),
                          Text(
                            selectedCustomerId.isNotEmpty
                                ? (selectedCustomerObj != null &&
                                        selectedCustomerObj
                                            .whatsapp.isNotEmpty
                                    ? 'Akun terpilih: ${selectedCustomerObj.nama} (${selectedCustomerObj.whatsapp})'
                                    : 'Akun terpilih: ${customerCtrl.text.trim()}')
                                : 'Ketik nama/no. telpon lalu pilih akun customer dari daftar',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: selectedCustomerId.isNotEmpty
                                  ? PosColors.sage
                                  : PosColors.danger,
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        const Text(
                          'CATATAN',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                            color: PosColors.mutedText,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: noteInputCtrl,
                          inputFormatters: InputValidators.maxLength(160),
                          decoration: const InputDecoration(
                            hintText: 'opsional (mis. less ice, extra shot)',
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'CARA BAYAR',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                            color: PosColors.mutedText,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            for (int i = 0; i < availableMethods.length; i++) ...[
                              if (i > 0) const SizedBox(width: 8),
                              Expanded(
                                child: _paymentMethodCard(
                                  method: availableMethods[i],
                                  selected:
                                      selectedMethod == availableMethods[i],
                                  onTap: () {
                                    final m = availableMethods[i];
                                    setDialogState(() {
                                      selectedMethod = m;
                                      if (m == PaymentMethod.tunai) {
                                        cashCtrl.text = OrderCalculator
                                            .roundCashTotal(totalHarga)
                                            .round()
                                            .toString();
                                      }
                                    });
                                    if (m == PaymentMethod.qris) {
                                      _syncCustomerDisplay(
                                        overrideMode: 'qris',
                                        orderNumber: orderNumber,
                                        qrisPayload: qrisPayload,
                                        overrideOrder: overrideOrder,
                                      );
                                    } else {
                                      _syncCustomerDisplay(
                                        overrideMode: overrideOrder != null
                                            ? 'cart'
                                            : (_cart.isEmpty ? 'idle' : 'cart'),
                                        orderNumber: orderNumber,
                                        overrideOrder: overrideOrder,
                                      );
                                    }
                                  },
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (isCash) ...[
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: PosColors.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                TextField(
                                  controller: cashCtrl,
                                  inputFormatters:
                                      InputValidators.integerOnly(),
                                  keyboardType: TextInputType.number,
                                  onChanged: (_) => setDialogState(() {}),
                                  decoration: const InputDecoration(
                                    labelText: 'Uang Diterima (Rp)',
                                    prefixText: 'Rp ',
                                    isDense: true,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: quickSuggestions.map((nominal) {
                                    return ActionChip(
                                      label: Text(
                                        nominal == payableTotal.round()
                                            ? 'Uang Pas'
                                            : CurrencyFormatter.formatIdr(
                                                nominal),
                                      ),
                                      onPressed: () {
                                        cashCtrl.text = nominal.toString();
                                        setDialogState(() {});
                                      },
                                    );
                                  }).toList(),
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: cashEnough
                                        ? PosColors.sage.withValues(alpha: 0.1)
                                        : PosColors.danger
                                            .withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        cashEnough
                                            ? (rawChange != change
                                                ? 'Kembalian (Bulat 500)'
                                                : 'Kembalian')
                                            : 'Uang Kurang',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: cashEnough
                                              ? PosColors.sage
                                              : PosColors.danger,
                                        ),
                                      ),
                                      Text(
                                        cashEnough
                                            ? CurrencyFormatter.formatIdr(
                                                change)
                                            : CurrencyFormatter.formatIdr(
                                                payableTotal - received),
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: cashEnough
                                              ? PosColors.sage
                                              : PosColors.danger,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else if (selectedMethod == PaymentMethod.qris) ...[
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: PosColors.border),
                            ),
                            child: Column(
                              children: [
                                customQrisBytes != null
                                    ? ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: Image.memory(
                                          customQrisBytes,
                                          width: 190,
                                          height: 210,
                                          fit: BoxFit.contain,
                                        ),
                                      )
                                    : QrImageView(
                                        data: qrisPayload,
                                        size: 165,
                                        backgroundColor: Colors.white,
                                      ),
                                const SizedBox(height: 6),
                                const Text(
                                  'Pelanggan dapat scan QRIS di atas lalu tekan Simpan Transaksi.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: PosColors.mutedText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 16,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: PosColors.border),
                            ),
                            child: Column(
                              children: [
                                const Text(
                                  'Transfer ke',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: PosColors.mutedText,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                if (widget.settings.transferAccounts.isEmpty)
                                  const Text(
                                    'Rekening Transfer Toko',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: PosColors.espresso,
                                    ),
                                  )
                                else
                                  ...widget.settings.transferAccounts.map(
                                    (acc) => Padding(
                                      padding: const EdgeInsets.only(bottom: 4),
                                      child: Column(
                                        children: [
                                          Text(
                                            '${acc.bankName} ${acc.accountNumber}',
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w700,
                                              color: PosColors.espresso,
                                            ),
                                          ),
                                          if (acc.accountHolder.isNotEmpty)
                                            Text(
                                              'a.n. ${acc.accountHolder}',
                                              textAlign: TextAlign.center,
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
                        ],
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: PosColors.canvas,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: PosColors.border),
                          ),
                          child: Column(
                            children: [
                              _totalRow(
                                'Sub Total ($itemCount item)',
                                CurrencyFormatter.formatIdr(effectiveSubtotal),
                              ),
                              if (pajak > 0)
                                _totalRow(
                                  'Pajak (${widget.settings.pajakPersen.toStringAsFixed(0)}%)',
                                  CurrencyFormatter.formatIdr(pajak),
                                ),
                              if (biayaLayanan > 0)
                                _totalRow(
                                  'Biaya Layanan',
                                  CurrencyFormatter.formatIdr(biayaLayanan),
                                ),
                              if (isCash && roundingDelta != 0)
                                _totalRow(
                                  'Pembulatan Tunai',
                                  '${roundingDelta > 0 ? '+' : '-'}${CurrencyFormatter.formatIdr(roundingDelta.abs())}',
                                ),
                              const SizedBox(height: 6),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'Total',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: PosColors.espresso,
                                    ),
                                  ),
                                  Text(
                                    CurrencyFormatter.formatIdr(payableTotal),
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: PosColors.espresso,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: canConfirm
                              ? () {
                                  dialogClosed = true;
                                  final resolvedCustomer =
                                      resolveCustomerSelection();
                                  Navigator.pop(
                                    ctx,
                                    _PaymentResult(
                                      method: selectedMethod,
                                      received: received,
                                      change: change,
                                      finalTotalHarga: payableTotal,
                                      pembulatan: roundingDelta,
                                      customerId: resolvedCustomer.customerId,
                                      customerName:
                                          resolvedCustomer.customerName,
                                      catatan: noteInputCtrl.text.trim(),
                                    ),
                                  );
                                }
                              : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF6B855C),
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.check_rounded, size: 19),
                          label: const Text(
                            'Simpan Transaksi',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          );
        },
      );
      dialogClosed = true;
      if (result == null) {
        _syncCustomerDisplay();
      }
      return result;
    } finally {
      displaySub?.cancel().ignore();
    }
  }

  Widget _customerModeButton({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: selected
              ? PosColors.espresso.withValues(alpha: 0.08)
              : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? PosColors.espresso : PosColors.border,
            width: selected ? 1.6 : 1.0,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 17,
              color: selected ? PosColors.espresso : PosColors.mutedText,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? PosColors.espresso : PosColors.mutedText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _paymentMethodCard({
    required PaymentMethod method,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final IconData icon;
    final String shortLabel;
    switch (method) {
      case PaymentMethod.tunai:
        icon = Icons.payments_outlined;
        shortLabel = 'Tunai';
        break;
      case PaymentMethod.qris:
        icon = Icons.qr_code_2_rounded;
        shortLabel = 'QRIS';
        break;
      case PaymentMethod.debit:
        icon = Icons.account_balance_outlined;
        shortLabel = 'Transfer';
        break;
      case PaymentMethod.kredit:
        icon = Icons.credit_card_outlined;
        shortLabel = 'Kredit';
        break;
    }
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: selected
              ? PosColors.sage.withValues(alpha: 0.08)
              : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? PosColors.sage : PosColors.border,
            width: selected ? 1.7 : 1.0,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 20,
              color: selected ? PosColors.espresso : PosColors.mutedText,
            ),
            const SizedBox(height: 5),
            Text(
              shortLabel,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? PosColors.espresso : PosColors.mutedText,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showPostPaymentDialog(OrderModel order) async {
    if (widget.settings.autoPrintReceipt) {
      ThermalPrinterService.printReceiptAndKitchenTicket(
        order,
        widget.settings,
        menus: _branchMenus,
        inventory: _branchInventory,
      ).catchError((_) {}).ignore();
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: PosColors.sage),
            SizedBox(width: 8),
            Text('Transaksi Berhasil'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Order: ${order.orderNumber}',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('Total: ${CurrencyFormatter.formatIdr(order.totalHarga)}'),
            if (order.metodeBayar == PaymentMethod.tunai) ...[
              Text(
                'Uang Tunai: ${CurrencyFormatter.formatIdr(order.uangDiterima)}',
              ),
              Text(
                'Kembalian: ${CurrencyFormatter.formatIdr(order.kembalian)}',
                style: const TextStyle(
                  color: PosColors.sage,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 8),
            const Text(
              'Pesanan otomatis diteruskan ke layar Antrean Customer.',
              style: TextStyle(fontSize: 12, color: PosColors.mutedText),
            ),
            const SizedBox(height: 4),
            Text(
              widget.settings.autoPrintReceipt
                  ? 'Struk (${widget.settings.paperSizeMm}mm) & Tiket Barista langsung dicetak.'
                  : 'Cetak otomatis dinonaktifkan. Tekan Cetak Struk bila diperlukan.',
              style: const TextStyle(
                fontSize: 12,
                color: PosColors.caramel,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        actions: [
          if (!widget.settings.autoPrintReceipt)
            OutlinedButton.icon(
              onPressed: () {
                ThermalPrinterService.printReceiptAndKitchenTicket(
                  order,
                  widget.settings,
                  menus: _branchMenus,
                  inventory: _branchInventory,
                ).catchError((_) {});
              },
              icon: const Icon(Icons.print_outlined, size: 17),
              label: const Text('Cetak Struk'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final branchMenus = _branchMenus;
    final branchWaitingOrders = _branchWaitingOrders;
    final customCategories = widget.settings.resolveCatalogCategories(
      branchMenus.expand((m) => m.resolvedCategories),
    );
    final discountCount = branchMenus.where((m) => m.hasAnyDiscount).length;
    final categories = <String>[
      'Semua',
      if (discountCount > 0) 'Diskon',
      ...customCategories,
    ];
    final activeCategory =
        categories.contains(_category) ? _category : 'Semua';

    final filteredMenus = branchMenus.where((m) {
      final matchCat = switch (activeCategory) {
        'Semua' => true,
        'Diskon' => m.hasAnyDiscount,
        _ => m.hasCategory(activeCategory),
      };
      final q = _search.trim().toLowerCase();
      final matchQ = q.isEmpty || m.nama.toLowerCase().contains(q);
      return matchCat && matchQ;
    }).toList();

    return Focus(
      autofocus: true,
      onKeyEvent: _handlePosKeyEvent,
      child: Column(
        children: [
          Material(
            color: PosColors.surface,
            child: TabBar(
              controller: _tabCtrl,
              labelColor: PosColors.espresso,
              indicatorColor: PosColors.caramel,
              tabs: [
                const Tab(
                  icon: Icon(Icons.point_of_sale_rounded),
                  text: 'Kasir Walk-In',
                ),
                Tab(
                  icon: Badge(
                    isLabelVisible: branchWaitingOrders.isNotEmpty,
                    label: Text('${branchWaitingOrders.length}'),
                    child: const Icon(Icons.phone_android_rounded),
                  ),
                  text: 'Bayar di Kasir',
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabCtrl,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final sideBySide = constraints.maxWidth >= 680;
                    final cartWidth = constraints.maxWidth >= 1040
                        ? 390.0
                        : (constraints.maxWidth * 0.37).clamp(280.0, 350.0);
                    final catalogPaneWidth = sideBySide
                        ? constraints.maxWidth - cartWidth - 1
                        : constraints.maxWidth;
                    final catalogWidget = _buildCatalogPane(
                      categories: categories,
                      activeCategory: activeCategory,
                      discountCount: discountCount,
                      filteredMenus: filteredMenus,
                      paneWidth: catalogPaneWidth,
                    );
                    final cartWidget = _buildCartPane(
                      isSideBySide: sideBySide,
                    );
                    if (sideBySide) {
                      return Row(
                        children: [
                          Expanded(flex: 6, child: catalogWidget),
                          const VerticalDivider(width: 1),
                          SizedBox(width: cartWidth, child: cartWidget),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        Expanded(flex: 5, child: catalogWidget),
                        const Divider(height: 1),
                        Expanded(flex: 4, child: cartWidget),
                      ],
                    );
                  },
                ),
                _buildWaitingAndroidOrdersTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogPane({
    required List<String> categories,
    required String activeCategory,
    required int discountCount,
    required List<MenuItemModel> filteredMenus,
    required double paneWidth,
  }) {
    final compactPane = paneWidth < 460;
    final branchInventory = _branchInventory;
    final invById = InventoryItem.buildLookupMap(branchInventory);
    final gridExtent = paneWidth >= 820
        ? 215.0
        : paneWidth >= 520
            ? 195.0
            : 170.0;
    return Padding(
      padding: EdgeInsets.all(compactPane ? 10 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  focusNode: _searchFocusNode,
                  controller: _searchCtrl,
                  inputFormatters: InputValidators.searchQuery(maxLength: 80),
                  onChanged: (v) => setState(() => _search = v.trim()),
                  decoration: InputDecoration(
                    hintText: 'Cari menu cepat... (Tekan / atau Ctrl+F)',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _search.isNotEmpty
                        ? Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Center(
                              widthFactor: 1,
                              child: PosIconActionButton.clear(
                                tooltip: 'Bersihkan pencarian (Esc)',
                                onPressed: () {
                                  setState(() {
                                    _searchCtrl.clear();
                                    _search = '';
                                  });
                                },
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
              ),
              if (_canQuickCreateCustomer) ...[
                const SizedBox(width: 10),
                Tooltip(
                  message: 'Buat Akun Customer Cepat',
                  child: OutlinedButton.icon(
                    key: const ValueKey('pos_quick_create_customer_btn'),
                    onPressed: () => _openQuickCreateCustomer(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: PosColors.espresso,
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: PosColors.border),
                      padding: EdgeInsets.symmetric(
                        horizontal: compactPane ? 10 : 14,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(
                      Icons.person_add_alt_1_rounded,
                      size: 18,
                      color: PosColors.caramel,
                    ),
                    label: Text(
                      compactPane ? 'Akun' : 'Buat Akun',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final c = categories[idx];
                if (c == 'Diskon') {
                  return CatalogCategoryChip(
                    label: 'Diskon',
                    icon: Icons.local_offer_rounded,
                    accentColor: PosColors.danger,
                    badgeCount: discountCount,
                    selected: activeCategory == c,
                    onTap: () => setState(() => _category = c),
                  );
                }
                if (c == 'Semua') {
                  return CatalogCategoryChip(
                    label: 'Semua',
                    accentColor: PosColors.caramel,
                    selected: activeCategory == c,
                    onTap: () => setState(() => _category = c),
                  );
                }
                return CatalogCategoryChip(
                  label: c,
                  icon: widget.settings.iconForCategory(c),
                  accentColor: widget.settings.colorForCategory(c),
                  selected: activeCategory == c,
                  onTap: () => setState(() => _category = c),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: filteredMenus.isEmpty
                ? const Center(
                    child: Text('Menu belum tersedia. Tambahkan di Kelola Menu.'),
                  )
                : GridView.builder(
                    controller: _catalogScrollCtrl,
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: gridExtent,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 0.78,
                    ),
                    itemCount: filteredMenus.length,
                    itemBuilder: (_, idx) {
                      final menu = filteredMenus[idx];
                      final unavailableLabel = menu.unavailableBadgeLabel(
                        branchInventory,
                        inventoryById: invById,
                        serviceType: _serviceType,
                        uppercase: true,
                      );
                      final canOrder = unavailableLabel == null;
                      final isMissingRecipe =
                          menu.isAvailable && !menu.hasRecipe;
                      final servings = menu.maxServingsFromInventory(
                        branchInventory,
                        inventoryById: invById,
                        serviceType: _serviceType,
                      );
                      final card = Card(
                        color: canOrder ? null : const Color(0xFFEEEEEE),
                        shape: canOrder
                            ? null
                            : RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: BorderSide(color: Colors.grey.shade300),
                              ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: canOrder
                              ? () => _openCustomizeDialog(menu)
                              : null,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    8,
                                    8,
                                    8,
                                    0,
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        Container(
                                          color: canOrder
                                              ? widget.settings
                                                  .colorForCategory(
                                                      menu.kategori)
                                                  .withValues(alpha: 0.14)
                                              : Colors.grey.shade300,
                                          child: menu.gambarUrl.isNotEmpty
                                              ? CafeImageView(
                                                  source: menu.gambarUrl,
                                                  fit: BoxFit.cover,
                                                  cacheWidth: 360,
                                                  grayscale: !canOrder,
                                                  fallback: Icon(
                                                    _iconForCategory(
                                                      menu.kategori,
                                                    ),
                                                    color: canOrder
                                                        ? widget.settings
                                                            .colorForCategory(
                                                            menu.kategori,
                                                          )
                                                        : Colors.grey.shade500,
                                                    size: 34,
                                                  ),
                                                )
                                              : Icon(
                                                  _iconForCategory(
                                                    menu.kategori,
                                                  ),
                                                  color: canOrder
                                                      ? widget.settings
                                                          .colorForCategory(
                                                          menu.kategori)
                                                      : Colors.grey.shade500,
                                                  size: 34,
                                                ),
                                        ),
                                          if (menu.labelVisual.isNotEmpty ||
                                              !canOrder ||
                                              menu.hasAnyDiscount)
                                            Positioned(
                                              top: 6,
                                              left: 6,
                                              right: 6,
                                              child: Wrap(
                                                spacing: 4,
                                                runSpacing: 4,
                                                children: [
                                                  if (!canOrder)
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 7,
                                                        vertical: 2.5,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: isMissingRecipe
                                                            ? const Color(
                                                                0xFFFACC15)
                                                            : PosColors.danger,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(8),
                                                      ),
                                                      child: Text(
                                                        unavailableLabel,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          color: isMissingRecipe
                                                              ? PosColors
                                                                  .espresso
                                                              : Colors.white,
                                                          fontSize: 9.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                    )
                                                  else if (menu.hasAnyDiscount)
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 7,
                                                        vertical: 2.5,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: PosColors.danger,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(8),
                                                      ),
                                                      child: Text(
                                                        menu.effectiveDiscountBadgeLabel,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 9.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                    ),
                                                  if (menu
                                                      .labelVisual.isNotEmpty)
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 7,
                                                        vertical: 2.5,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: Colors.white
                                                            .withValues(
                                                                alpha: 0.94),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(8),
                                                      ),
                                                      child: Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          Icon(
                                                            Icons
                                                                .favorite_rounded,
                                                            size: 10,
                                                            color: canOrder
                                                                ? _visualLabelColor(
                                                                    menu
                                                                        .labelVisual,
                                                                  )
                                                                : Colors.grey
                                                                    .shade500,
                                                          ),
                                                          const SizedBox(
                                                              width: 3),
                                                          Flexible(
                                                            child: Text(
                                                              menu.labelVisual,
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: TextStyle(
                                                                color: canOrder
                                                                    ? PosColors
                                                                        .espresso
                                                                    : Colors
                                                                        .grey
                                                                        .shade600,
                                                                fontSize: 9.5,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                          if (canOrder &&
                                              servings != null &&
                                              servings <= 5)
                                            Positioned(
                                              bottom: 6,
                                              left: 6,
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 7,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: PosColors.espresso
                                                      .withValues(alpha: 0.85),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  'Sisa $servings porsi',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        menu.nama,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                          height: 1.2,
                                          color: canOrder
                                              ? PosColors.espresso
                                              : Colors.grey.shade600,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      if (menu.hasDiscount)
                                        Wrap(
                                          spacing: 6,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              CurrencyFormatter.formatIdr(
                                                  menu.hargaSetelahDiskon),
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                color: canOrder
                                                    ? PosColors.danger
                                                    : Colors.grey.shade600,
                                                fontSize: 14,
                                              ),
                                            ),
                                            Text(
                                              CurrencyFormatter.formatIdr(
                                                  menu.harga),
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                decoration:
                                                    TextDecoration.lineThrough,
                                                color: canOrder
                                                    ? PosColors.mutedText
                                                    : Colors.grey.shade500,
                                              ),
                                            ),
                                          ],
                                        )
                                      else
                                        Text(
                                          CurrencyFormatter.formatIdr(
                                              menu.harga),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: canOrder
                                                ? PosColors.caramel
                                                : Colors.grey.shade600,
                                            fontSize: 14,
                                          ),
                                        ),
                                      const SizedBox(height: 2),
                                      Text(
                                        menu.kategori,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: canOrder
                                              ? PosColors.mutedText
                                              : Colors.grey.shade500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      final animateCard = idx < 24 &&
                          DateTime.now().difference(_mountedAt).inMilliseconds <
                              450;
                      if (!animateCard) return card;
                      return StaggeredFadeSlideIn(
                        order: (idx ~/ 4) + (idx % 4) + 1,
                        stepDelay: const Duration(milliseconds: 35),
                        duration: const Duration(milliseconds: 280),
                        slideOffsetY: -18,
                        maxOrder: 24,
                        child: card,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCartPane({required bool isSideBySide}) {
    final totals = OrderCalculator.calculateTotals(
      items: _cart,
      settings: widget.settings,
    );
    final roundedTotal = OrderCalculator.roundCashTotal(totals.totalHarga);
    final pembulatan = roundedTotal - totals.totalHarga;

    return Container(
      margin: isSideBySide
          ? const EdgeInsets.fromLTRB(0, 14, 14, 14)
          : const EdgeInsets.fromLTRB(10, 6, 10, 10),
      decoration: BoxDecoration(
        color: PosColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PosColors.border),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: EdgeInsets.all(isSideBySide ? 14 : 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Keranjang POS',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              if (_draft.parkedOrders.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: ActionChip(
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(
                      Icons.folder_open_rounded,
                      size: 15,
                      color: PosColors.caramel,
                    ),
                    label: Text(
                      'Hold (${_draft.parkedOrders.length})',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: PosColors.espresso,
                      ),
                    ),
                    onPressed: _openParkedOrdersDialog,
                  ),
                ),
              if (_cart.isNotEmpty) ...[
                IconButton(
                  tooltip: 'Simpan Sementara / Hold Pesanan (F8)',
                  visualDensity: VisualDensity.compact,
                  onPressed: _holdCurrentOrder,
                  icon: const Icon(
                    Icons.pause_circle_outline_rounded,
                    color: PosColors.caramel,
                    size: 21,
                  ),
                ),
                IconButton(
                  tooltip: 'Kosongkan Keranjang',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    setState(() => _cart.clear());
                    _syncCustomerDisplay();
                  },
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: PosColors.danger,
                    size: 20,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          if (_draft.selectedCustomerId.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: PosColors.sage.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: PosColors.sage.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.badge_outlined,
                    size: 16,
                    color: PosColors.sage,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Customer: ${_draft.customerName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: PosColors.espresso,
                      ),
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => setState(() {
                      _draft.selectedCustomerId = '';
                      _draft.customerName = '';
                      _customerNameCtrl.clear();
                    }),
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(
                        Icons.close_rounded,
                        size: 15,
                        color: PosColors.mutedText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
          ],
          Expanded(
            child: _cart.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.shopping_cart_outlined,
                          size: 40,
                          color: PosColors.mutedText.withValues(alpha: 0.45),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Ketuk menu untuk menambahkan',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: PosColors.mutedText),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    controller: _cartScrollCtrl,
                    itemCount: _cart.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final item = _cart[i];
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          item.namaMenu,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${item.customizationSummary}\n${CurrencyFormatter.formatIdr(item.subtotal)}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () {
                                setState(() {
                                  if (item.qty <= 1) {
                                    _cart.removeAt(i);
                                  } else {
                                    _cart[i] = item.copyWith(qty: item.qty - 1);
                                  }
                                });
                                _syncCustomerDisplay();
                              },
                              icon: const Icon(Icons.remove_circle_outline),
                            ),
                            Text('${item.qty}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () {
                                setState(() {
                                  _cart[i] = item.copyWith(qty: item.qty + 1);
                                });
                                _syncCustomerDisplay();
                              },
                              icon: const Icon(Icons.add_circle_outline),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          const Divider(),
          SegmentedButton<ServiceType>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: ServiceType.dineIn, label: Text('Dine-In')),
              ButtonSegment(
                  value: ServiceType.takeaway, label: Text('Takeaway')),
            ],
            selected: {_serviceType},
            onSelectionChanged: (v) =>
                setState(() => _serviceType = v.first),
          ),
          const SizedBox(height: 8),
          _totalRow('Subtotal', CurrencyFormatter.formatIdr(totals.subtotal)),
          if (totals.pajak > 0)
            _totalRow(
                'Pajak (${widget.settings.pajakPersen.toStringAsFixed(0)}%)',
                CurrencyFormatter.formatIdr(totals.pajak)),
          if (totals.biayaLayanan > 0)
            _totalRow(
                'Service (${widget.settings.servicePersen.toStringAsFixed(0)}%)',
                CurrencyFormatter.formatIdr(totals.biayaLayanan)),
          if (pembulatan != 0)
            _totalRow(
              'Pembulatan',
              '${pembulatan > 0 ? '+' : '-'}${CurrencyFormatter.formatIdr(pembulatan.abs())}',
            ),
          const SizedBox(height: 4),
          _totalRow(
            'TOTAL',
            CurrencyFormatter.formatIdr(roundedTotal),
            bold: true,
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _cart.isEmpty ? null : () => _processWalkInPayment(),
            style: FilledButton.styleFrom(
              backgroundColor: PosColors.caramel,
              minimumSize: const Size.fromHeight(50),
            ),
            icon: const Icon(Icons.payments_rounded),
              label: Text(
                'BAYAR (F9) • ${CurrencyFormatter.formatIdr(roundedTotal)}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Future<void> _cancelAndroidWaitingOrder(OrderModel order) async {
    if (_cancelingOrderIds.contains(order.orderId)) return;

    const normalReasons = [
      'Salah pesan / ingin ganti menu',
      'Pelanggan batal / tidak jadi pesan',
      'Pesanan duplikat',
    ];
    final timeoutOptions = OrderRepository.allowedCashTimeoutOptionsForRole(
      widget.currentUser.role,
    );
    final isManagerOrAdmin = widget.currentUser.role == UserRole.manager ||
        widget.currentUser.role == UserRole.admin;

    bool applyTimeout = false;
    String selectedNormalReason = normalReasons.first;
    Duration selectedTimeout = timeoutOptions.isNotEmpty
        ? timeoutOptions.first
        : const Duration(minutes: 15);
    final customNoteCtrl = TextEditingController();

    final confirmed = await showDialog<({String reason, Duration timeout})>(
      context: context,
      builder: (ctx) => _OwnedControllersHost(
        controllers: [customNoteCtrl],
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.cancel_outlined, color: PosColors.danger),
                SizedBox(width: 8),
                Expanded(child: Text('Batalkan Pesanan Bayar di Kasir')),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: PosColors.softCream,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${order.orderNumber} • ${order.customerName}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: PosColors.espresso,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${order.items.map((i) => '${i.qty}x ${i.namaMenu}').join(', ')} • ${CurrencyFormatter.formatIdr(order.totalHarga)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: PosColors.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Pilih jenis pembatalan:',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: PosColors.espresso,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            key: const ValueKey('cancel_mode_normal'),
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => setDlg(() => applyTimeout = false),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: !applyTimeout
                                    ? PosColors.espresso.withValues(alpha: 0.08)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: !applyTimeout
                                      ? PosColors.espresso
                                      : PosColors.border,
                                  width: !applyTimeout ? 1.6 : 1,
                                ),
                              ),
                              child: const Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.edit_note_rounded,
                                        size: 16,
                                        color: PosColors.espresso,
                                      ),
                                      SizedBox(width: 5),
                                      Expanded(
                                        child: Text(
                                          'Salah Pesan',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: PosColors.espresso,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: 3),
                                  Text(
                                    'Tanpa timeout • boleh langsung pesan ulang',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: PosColors.mutedText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: InkWell(
                            key: const ValueKey('cancel_mode_timeout'),
                            borderRadius: BorderRadius.circular(12),
                            onTap: timeoutOptions.isEmpty
                                ? null
                                : () => setDlg(() => applyTimeout = true),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: applyTimeout
                                    ? PosColors.danger.withValues(alpha: 0.08)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: applyTimeout
                                      ? PosColors.danger
                                      : PosColors.border,
                                  width: applyTimeout ? 1.6 : 1,
                                ),
                              ),
                              child: const Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.timer_off_outlined,
                                        size: 16,
                                        color: PosColors.danger,
                                      ),
                                      SizedBox(width: 5),
                                      Expanded(
                                        child: Text(
                                          'Spam / Timeout',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: PosColors.danger,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: 3),
                                  Text(
                                    'Kunci Bayar di Kasir sementara pada akun ini',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: PosColors.mutedText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (!applyTimeout) ...[
                      const Text(
                        'Alasan pembatalan:',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: PosColors.espresso,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: normalReasons.map((reason) {
                          final isSelected = selectedNormalReason == reason;
                          return ChoiceChip(
                            label: Text(
                              reason,
                              style: const TextStyle(fontSize: 12),
                            ),
                            selected: isSelected,
                            onSelected: (_) =>
                                setDlg(() => selectedNormalReason = reason),
                          );
                        }).toList(),
                      ),
                    ] else ...[
                      const Text(
                        'Durasi Timeout Bayar di Kasir:',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: PosColors.danger,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: timeoutOptions.map((dur) {
                          final isSelected = selectedTimeout == dur;
                          return ChoiceChip(
                            key: ValueKey('timeout_dur_${dur.inMinutes}m'),
                            label: Text(
                              OrderRepository.formatTimeoutOptionLabel(dur),
                              style: const TextStyle(fontSize: 12),
                            ),
                            selected: isSelected,
                            onSelected: (_) =>
                                setDlg(() => selectedTimeout = dur),
                          );
                        }).toList(),
                      ),
                      if (!isManagerOrAdmin) ...[
                        const SizedBox(height: 6),
                        const Text(
                          'Barista dapat memberi timeout cepat 15–30 menit. Timeout panjang (1–24 jam) khusus Manager / Admin.',
                          style: TextStyle(
                            fontSize: 11,
                            color: PosColors.mutedText,
                          ),
                        ),
                      ],
                    ],
                    const SizedBox(height: 10),
                    TextField(
                      controller: customNoteCtrl,
                      inputFormatters: InputValidators.maxLength(120),
                      decoration: const InputDecoration(
                        labelText: 'Catatan tambahan (opsional)',
                        hintText: 'Contoh: sudah ditunggu >15 menit',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      applyTimeout
                          ? 'Stok tidak terpotong. Akun pelanggan akan dibatasi dari Bayar di Kasir selama ${OrderRepository.formatTimeoutOptionLabel(selectedTimeout)} (tetap boleh bayar QRIS).'
                          : 'Stok tidak terpotong. Pelanggan tidak terkena timeout dan bisa langsung memesan ulang.',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: PosColors.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Kembali'),
              ),
              FilledButton.icon(
                key: const ValueKey('confirm_cancel_waiting_order_btn'),
                style: FilledButton.styleFrom(
                  backgroundColor:
                      applyTimeout ? PosColors.danger : PosColors.espresso,
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  final extra = customNoteCtrl.text.trim();
                  final baseReason = applyTimeout
                      ? 'Indikasi spam / iseng (Timeout ${OrderRepository.formatTimeoutOptionLabel(selectedTimeout)})'
                      : selectedNormalReason;
                  final finalReason =
                      extra.isEmpty ? baseReason : '$baseReason ($extra)';
                  Navigator.pop(
                    ctx,
                    (
                      reason: finalReason,
                      timeout: applyTimeout ? selectedTimeout : Duration.zero,
                    ),
                  );
                },
                icon: Icon(
                  applyTimeout
                      ? Icons.timer_off_outlined
                      : Icons.cancel_outlined,
                  size: 17,
                ),
                label: Text(
                  applyTimeout
                      ? 'Batalkan & Timeout (${OrderRepository.formatTimeoutOptionLabel(selectedTimeout)})'
                      : 'Batalkan Tanpa Timeout',
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || confirmed == null) return;

    setState(() => _cancelingOrderIds.add(order.orderId));
    try {
      final canceled = await widget.orderRepo.cancelWaitingOrder(
        order: order,
        authorizedBy: widget.currentUser.nama.trim().isNotEmpty
            ? widget.currentUser.nama.trim()
            : widget.currentUser.uid,
        reason: confirmed.reason,
        timeoutDuration: confirmed.timeout,
      );
      if (!mounted) return;
      final timeoutNote = confirmed.timeout > Duration.zero
          ? ' + Timeout ${OrderRepository.formatTimeoutOptionLabel(confirmed.timeout)}'
          : ' (tanpa timeout)';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: canceled
              ? (confirmed.timeout > Duration.zero
                  ? PosColors.danger
                  : PosColors.espresso)
              : PosColors.amber,
          content: Text(
            canceled
                ? 'Pesanan ${order.orderNumber} dibatalkan$timeoutNote.'
                : 'Pesanan ${order.orderNumber} sudah diproses atau dibatalkan sebelumnya.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: PosColors.danger,
          content: Text('Gagal membatalkan pesanan: $e'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _cancelingOrderIds.remove(order.orderId));
      }
    }
  }

  Widget _buildWaitingAndroidOrdersTab() {
    final waitingOrders = _branchWaitingOrders;
    if (waitingOrders.isEmpty) {
      return const Center(
        child: Text(
          'Tidak ada pesanan Android yang menunggu pembayaran di kasir.',
          style: TextStyle(color: PosColors.mutedText),
        ),
      );
    }
    final fifoWaiting = List<OrderModel>.from(waitingOrders)
      ..sort((a, b) {
        final cmp = a.createdAt.compareTo(b.createdAt);
        return cmp != 0 ? cmp : a.orderNumber.compareTo(b.orderNumber);
      });
    final now = DateTime.now();
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: fifoWaiting.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, idx) {
        final order = fifoWaiting[idx];
        final queuePos = idx + 1;
        final waitMinutes =
            now.difference(order.createdAt).inMinutes.clamp(0, 9999);
        final isStale = waitMinutes >=
            OrderRepository.unpaidCashExpiryWarning.inMinutes;
        final isCanceling = _cancelingOrderIds.contains(order.orderId);
        return Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: isStale
                  ? PosColors.danger.withValues(alpha: 0.5)
                  : PosColors.border,
              width: isStale ? 1.4 : 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: LayoutBuilder(
              builder: (context, cardConstraints) {
                final stacked = cardConstraints.maxWidth < 560;
                final details = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: queuePos == 1
                                ? PosColors.caramel
                                : PosColors.softCream,
                            borderRadius: BorderRadius.circular(12),
                            border: queuePos == 1
                                ? null
                                : Border.all(color: PosColors.border),
                          ),
                          child: Text(
                            queuePos == 1 ? '#1 FIFO' : '#$queuePos',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: queuePos == 1
                                  ? Colors.white
                                  : PosColors.mutedText,
                            ),
                          ),
                        ),
                        Text(
                          order.orderNumber,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        Chip(
                          label: Text(order.tipeLayanan.label),
                          visualDensity: VisualDensity.compact,
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: (isStale ? PosColors.danger : PosColors.amber)
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: (isStale
                                      ? PosColors.danger
                                      : PosColors.amber)
                                  .withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isStale
                                    ? Icons.warning_amber_rounded
                                    : Icons.schedule_rounded,
                                size: 12,
                                color: isStale
                                    ? PosColors.danger
                                    : PosColors.amber,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                isStale
                                    ? 'Lewat $waitMinutes mnt • Potensi Batal'
                                    : 'Menunggu $waitMinutes mnt',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: isStale
                                      ? PosColors.danger
                                      : PosColors.amber,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Pelanggan: ${order.customerName} • ${DateFormatter.timeOnly(order.createdAt)}',
                      style: const TextStyle(color: PosColors.mutedText),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      order.items
                          .map((i) => '${i.qty}x ${i.namaMenu}')
                          .join(', '),
                    ),
                  ],
                );
                final actions = Column(
                  crossAxisAlignment: stacked
                      ? CrossAxisAlignment.stretch
                      : CrossAxisAlignment.end,
                  children: [
                    Text(
                      CurrencyFormatter.formatIdr(order.totalHarga),
                      textAlign: stacked ? TextAlign.left : TextAlign.right,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: PosColors.caramel,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment:
                          stacked ? WrapAlignment.start : WrapAlignment.end,
                      children: [
                        OutlinedButton.icon(
                          key: ValueKey('cancel_waiting_${order.orderId}'),
                          onPressed: isCanceling
                              ? null
                              : () => _cancelAndroidWaitingOrder(order),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: PosColors.danger,
                            side: BorderSide(
                              color: PosColors.danger.withValues(alpha: 0.55),
                            ),
                          ),
                          icon: isCanceling
                              ? const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: PosColors.danger,
                                  ),
                                )
                              : const Icon(Icons.cancel_outlined, size: 17),
                          label: const Text('Cancel'),
                        ),
                        FilledButton.icon(
                          onPressed: isCanceling
                              ? null
                              : () => _confirmAndroidWaitingOrder(order),
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Proses Pembayaran'),
                        ),
                      ],
                    ),
                  ],
                );
                if (stacked) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      details,
                      const SizedBox(height: 12),
                      actions,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: details),
                    const SizedBox(width: 12),
                    actions,
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Color _visualLabelColor(String label) {
    final lower = label.toLowerCase();
    if (lower.contains('baru')) return PosColors.sage;
    if (lower.contains('best')) return const Color(0xFFC87D20);
    if (lower.contains('barista')) return PosColors.espresso;
    return PosColors.caramel;
  }

  IconData _iconForCategory(String kategori) {
    return widget.settings.iconForCategory(kategori);
  }

  Widget _totalRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              fontSize: bold ? 15 : 13,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
              fontSize: bold ? 17 : 13,
              color: bold ? PosColors.caramel : PosColors.espresso,
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentResult {
  const _PaymentResult({
    required this.method,
    required this.received,
    required this.change,
    required this.finalTotalHarga,
    this.pembulatan = 0,
    this.customerId = '',
    this.customerName = 'Pelanggan Umum',
    this.catatan = '',
  });

  final PaymentMethod method;
  final double received;
  final double change;
  final double finalTotalHarga;
  final double pembulatan;
  final String customerId;
  final String customerName;
  final String catatan;
}

class _PaymentDashedRectPainter extends CustomPainter {
  _PaymentDashedRectPainter({
    required this.color,
    required this.radius,
  });

  final Color color;
  final double radius;

  Size? _cachedSize;
  double? _cachedRadius;
  Path? _cachedDashPath;

  Path _dashPathFor(Size size) {
    if (_cachedSize == size &&
        _cachedRadius == radius &&
        _cachedDashPath != null) {
      return _cachedDashPath!;
    }
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final source = Path()..addRRect(rrect);
    final dashed = Path();
    const dashWidth = 5.0;
    const dashSpace = 4.0;
    for (final metric in source.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + dashWidth).clamp(0.0, metric.length);
        dashed.addPath(metric.extractPath(distance, next), Offset.zero);
        distance = next + dashSpace;
      }
    }
    _cachedSize = size;
    _cachedRadius = radius;
    _cachedDashPath = dashed;
    return dashed;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawPath(_dashPathFor(size), paint);
  }

  @override
  bool shouldRepaint(covariant _PaymentDashedRectPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

class _OwnedControllersHost extends StatefulWidget {
  const _OwnedControllersHost({
    required this.controllers,
    required this.builder,
  });

  final List<TextEditingController> controllers;
  final WidgetBuilder builder;

  @override
  State<_OwnedControllersHost> createState() => _OwnedControllersHostState();
}

class _OwnedControllersHostState extends State<_OwnedControllersHost> {
  @override
  void dispose() {
    for (final c in widget.controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
