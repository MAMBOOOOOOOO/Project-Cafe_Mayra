import 'dart:async';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../services/sound_alert_service.dart';
import '../services/thermal_printer_service.dart';
import '../theme/pos_theme.dart';

class BaristaQueuePage extends StatefulWidget {
  const BaristaQueuePage({
    super.key,
    required this.paidOrders,
    required this.settings,
    this.menus = const [],
    this.inventory = const [],
    this.activeBranchId = '',
    this.orderRepo,
    this.onChecklistSave,
    this.onStatusChange,
  });

  final List<OrderModel> paidOrders;
  final CafeSettings settings;
  final List<MenuItemModel> menus;
  final List<InventoryItem> inventory;
  final String activeBranchId;
  final OrderRepository? orderRepo;
  final Future<void> Function(OrderModel order, List<OrderItem> updatedItems)?
      onChecklistSave;
  final Future<void> Function(OrderModel order, OrderStatus nextStatus)?
      onStatusChange;

  @override
  State<BaristaQueuePage> createState() => _BaristaQueuePageState();
}

class _BaristaQueuePageState extends State<BaristaQueuePage> {
  bool _soundEnabled = true;
  Set<String> _knownOrderIds = {};
  final Set<String> _updatingOrderIds = {};
  final Map<String, List<OrderItem>> _optimisticItems = {};
  Timer? _slaTickTimer;

  @override
  void initState() {
    super.initState();
    _knownOrderIds = widget.paidOrders
        .where((o) => o.statusPesanan == OrderStatus.menunggu)
        .map((o) => o.orderId)
        .toSet();
    _slaTickTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _slaTickTimer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant BaristaQueuePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final incomingIds = widget.paidOrders.map((o) => o.orderId).toSet();
    _optimisticItems.removeWhere((id, _) => !incomingIds.contains(id));

    for (final o in widget.paidOrders) {
      final opt = _optimisticItems[o.orderId];
      if (opt != null && _itemsDoneMatch(opt, o.items)) {
        _optimisticItems.remove(o.orderId);
      }
    }

    final currentWaitingIds = widget.paidOrders
        .where((o) => o.statusPesanan == OrderStatus.menunggu)
        .map((o) => o.orderId)
        .toSet();

    final newlyArrived = currentWaitingIds.difference(_knownOrderIds);
    if (newlyArrived.isNotEmpty) {
      if (_soundEnabled) {
        SoundAlertService.playNewOrderChime();
      }
      final arrivedCount = newlyArrived.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: PosColors.caramel,
            content: Text(
              'Pesanan baru masuk ($arrivedCount) ke antrean Customer!',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        );
      });
    }
    _knownOrderIds = currentWaitingIds;
  }

  bool _itemsDoneMatch(List<OrderItem> a, List<OrderItem> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].clampedDoneQty != b[i].clampedDoneQty) return false;
    }
    return true;
  }

  Future<void> _updateItemDoneQty(
    OrderModel order,
    int itemIndex,
    int nextDoneQty,
  ) async {
    if (order.statusPesanan != OrderStatus.diproses) return;
    final baseItems = _optimisticItems[order.orderId] ?? order.items;
    if (itemIndex < 0 || itemIndex >= baseItems.length) return;
    final target = baseItems[itemIndex];
    final clamped = nextDoneQty.clamp(0, target.qty);
    if (clamped == target.clampedDoneQty) return;

    final updated = List<OrderItem>.from(baseItems);
    updated[itemIndex] = target.copyWith(doneQty: clamped);

    setState(() {
      _optimisticItems[order.orderId] = updated;
    });

    try {
      if (widget.onChecklistSave != null) {
        await widget.onChecklistSave!(order, updated);
      } else {
        await widget.orderRepo?.updateOrderItemsChecklist(
          order.orderId,
          updated,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _optimisticItems.remove(order.orderId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: PosColors.danger,
          content: Text('Gagal menyimpan checklist item: $e'),
        ),
      );
    }
  }

  Future<void> _checkAllItems(OrderModel order) async {
    if (order.statusPesanan != OrderStatus.diproses) return;
    final baseItems = _optimisticItems[order.orderId] ?? order.items;
    if (baseItems.every((item) => item.remainingQty == 0)) return;

    final updated = baseItems
        .map((item) => item.copyWith(doneQty: item.qty))
        .toList();

    setState(() {
      _optimisticItems[order.orderId] = updated;
    });

    try {
      if (widget.onChecklistSave != null) {
        await widget.onChecklistSave!(order, updated);
      } else {
        await widget.orderRepo?.updateOrderItemsChecklist(
          order.orderId,
          updated,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _optimisticItems.remove(order.orderId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: PosColors.danger,
          content: Text('Gagal menceklis semua item: $e'),
        ),
      );
    }
  }

  Future<void> _advanceOrderStatus(
    OrderModel order,
    OrderStatus nextStatus,
  ) async {
    if (_updatingOrderIds.contains(order.orderId)) return;
    final effectiveItems = _optimisticItems[order.orderId] ?? order.items;
    if (nextStatus == OrderStatus.selesai) {
      final prepared = order.copyWith(items: effectiveItems).isAllItemsPrepared;
      if (!prepared) return;
      setState(() {
        _optimisticItems[order.orderId] =
            effectiveItems.map((e) => e.copyWith(doneQty: e.qty)).toList();
      });
    }
    _updatingOrderIds.add(order.orderId);
    try {
      if (widget.onStatusChange != null) {
        await widget.onStatusChange!(order, nextStatus);
      } else {
        if (!order.inventoryDeducted &&
            order.statusBayar == PaymentStatus.lunas &&
            widget.menus.isNotEmpty) {
          try {
            await widget.orderRepo?.deductInventoryForOrderIfNeeded(
              order,
              menuCatalog: widget.menus,
              inventoryCatalog: widget.inventory,
              settings: widget.settings,
            );
          } catch (_) {}
        }
        await widget.orderRepo?.updateOrderStatus(
          order.orderId,
          nextStatus,
          items: effectiveItems,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _optimisticItems.remove(order.orderId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: PosColors.danger,
          content: Text('Gagal memperbarui status pesanan: $e'),
        ),
      );
    } finally {
      _updatingOrderIds.remove(order.orderId);
    }
  }

  int _compareFifo(OrderModel a, OrderModel b) {
    final cmp = a.createdAt.compareTo(b.createdAt);
    return cmp != 0 ? cmp : a.orderNumber.compareTo(b.orderNumber);
  }

  @override
  Widget build(BuildContext context) {
    final defaultBranchId = widget.settings.primaryBranchId;
    final branchId = widget.activeBranchId.trim();
    final branchInventory = branchId.isEmpty
        ? widget.inventory
        : widget.inventory
            .where((i) => i.belongsToBranch(branchId, defaultBranchId: defaultBranchId))
            .toList();
    final effectiveOrders = widget.paidOrders
        .where(
          (o) => branchId.isEmpty ||
              o.belongsToBranch(branchId, defaultBranchId: defaultBranchId),
        )
        .map((o) {
      final opt = _optimisticItems[o.orderId];
      return opt != null ? o.copyWith(items: opt) : o;
    }).toList();

    final waiting = effectiveOrders
        .where((o) => o.statusPesanan == OrderStatus.menunggu)
        .toList()
      ..sort(_compareFifo);
    final processing = effectiveOrders
        .where((o) => o.statusPesanan == OrderStatus.diproses)
        .toList()
      ..sort(_compareFifo);
    final doneToday = (effectiveOrders
            .where((o) {
              if (o.statusPesanan != OrderStatus.selesai) return false;
              final now = DateTime.now();
              return o.createdAt.year == now.year &&
                  o.createdAt.month == now.month &&
                  o.createdAt.day == now.day;
            })
            .toList()
          ..sort((a, b) => (b.updatedAt ?? b.createdAt)
              .compareTo(a.updatedAt ?? a.createdAt)))
        .take(15)
        .toList();
    final menuById = <String, MenuItemModel>{
      for (final m in widget.menus)
        if (m.menuId.isNotEmpty) m.menuId: m,
    };
    final menuByLowerName = <String, MenuItemModel>{
      for (final m in widget.menus)
        if (m.nama.trim().isNotEmpty) m.nama.trim().toLowerCase(): m,
    };

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Antrean Pesanan Customer (Real-Time • FIFO)',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'Sistem FIFO: pesanan terlama (#1) diproses lebih dulu • Centang item saat Diproses (0% - 100%)',
                    style: TextStyle(color: PosColors.mutedText),
                  ),
                ],
              ),
              FilterChip(
                showCheckmark: false,
                selectedColor: PosColors.espresso,
                backgroundColor: PosColors.surface,
                side: BorderSide(
                  color: _soundEnabled
                      ? PosColors.espresso
                      : PosColors.border,
                ),
                shape: const StadiumBorder(),
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _soundEnabled ? Icons.volume_up : Icons.volume_off,
                      size: 18,
                      color: _soundEnabled ? Colors.white : PosColors.espresso,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _soundEnabled ? 'Suara Aktif' : 'Suara Muted',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            _soundEnabled ? FontWeight.w700 : FontWeight.w600,
                        color:
                            _soundEnabled ? Colors.white : PosColors.espresso,
                      ),
                    ),
                  ],
                ),
                selected: _soundEnabled,
                onSelected: (v) {
                  setState(() => _soundEnabled = v);
                  if (v) SoundAlertService.playNewOrderChime();
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth >= 900) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _QueueColumn(
                          title: 'Menunggu (${waiting.length})',
                          accent: PosColors.amber,
                          orders: waiting,
                          actionLabel: 'Mulai Proses',
                          nextStatus: OrderStatus.diproses,
                          settings: widget.settings,
                          menus: widget.menus,
                          menuById: menuById,
                          menuByLowerName: menuByLowerName,
                          inventory: branchInventory,
                          interactiveChecklist: false,
                          showFifoBadges: true,
                          enforceFifoStart: true,
                          onUpdateItemDone: _updateItemDoneQty,
                          onCheckAllItems: _checkAllItems,
                          onAdvanceStatus: _advanceOrderStatus,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: _QueueColumn(
                          title: 'Diproses (${processing.length})',
                          accent: PosColors.caramel,
                          orders: processing,
                          actionLabel: 'Siap Diambil',
                          nextStatus: OrderStatus.selesai,
                          settings: widget.settings,
                          menus: widget.menus,
                          menuById: menuById,
                          menuByLowerName: menuByLowerName,
                          inventory: branchInventory,
                          interactiveChecklist: true,
                          showFifoBadges: true,
                          enforceFifoStart: false,
                          onUpdateItemDone: _updateItemDoneQty,
                          onCheckAllItems: _checkAllItems,
                          onAdvanceStatus: _advanceOrderStatus,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: _QueueColumn(
                          title: 'Selesai Hari Ini (${doneToday.length})',
                          accent: PosColors.sage,
                          orders: doneToday,
                          actionLabel: null,
                          nextStatus: null,
                          settings: widget.settings,
                          menus: widget.menus,
                          menuById: menuById,
                          menuByLowerName: menuByLowerName,
                          inventory: branchInventory,
                          interactiveChecklist: false,
                          showFifoBadges: false,
                          enforceFifoStart: false,
                          onUpdateItemDone: _updateItemDoneQty,
                          onCheckAllItems: _checkAllItems,
                          onAdvanceStatus: _advanceOrderStatus,
                        ),
                      ),
                    ],
                  );
                }

                return DefaultTabController(
                  length: 3,
                  child: Column(
                    children: [
                      TabBar(
                        tabs: [
                          Tab(text: 'Menunggu (${waiting.length})'),
                          Tab(text: 'Diproses (${processing.length})'),
                          Tab(text: 'Selesai (${doneToday.length})'),
                        ],
                      ),
                      Expanded(
                        child: TabBarView(
                          children: [
                            _QueueColumn(
                              title: 'Menunggu',
                              accent: PosColors.amber,
                              orders: waiting,
                              actionLabel: 'Mulai Proses',
                              nextStatus: OrderStatus.diproses,
                              settings: widget.settings,
                              menus: widget.menus,
                              menuById: menuById,
                              menuByLowerName: menuByLowerName,
                              inventory: branchInventory,
                              interactiveChecklist: false,
                              showFifoBadges: true,
                              enforceFifoStart: true,
                              onUpdateItemDone: _updateItemDoneQty,
                              onCheckAllItems: _checkAllItems,
                              onAdvanceStatus: _advanceOrderStatus,
                            ),
                            _QueueColumn(
                              title: 'Diproses',
                              accent: PosColors.caramel,
                              orders: processing,
                              actionLabel: 'Siap Diambil',
                              nextStatus: OrderStatus.selesai,
                              settings: widget.settings,
                              menus: widget.menus,
                              menuById: menuById,
                              menuByLowerName: menuByLowerName,
                              inventory: branchInventory,
                              interactiveChecklist: true,
                              showFifoBadges: true,
                              enforceFifoStart: false,
                              onUpdateItemDone: _updateItemDoneQty,
                              onCheckAllItems: _checkAllItems,
                              onAdvanceStatus: _advanceOrderStatus,
                            ),
                            _QueueColumn(
                              title: 'Selesai',
                              accent: PosColors.sage,
                              orders: doneToday,
                              actionLabel: null,
                              nextStatus: null,
                              settings: widget.settings,
                              menus: widget.menus,
                              menuById: menuById,
                              menuByLowerName: menuByLowerName,
                              inventory: branchInventory,
                              interactiveChecklist: false,
                              showFifoBadges: false,
                              enforceFifoStart: false,
                              onUpdateItemDone: _updateItemDoneQty,
                              onCheckAllItems: _checkAllItems,
                              onAdvanceStatus: _advanceOrderStatus,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _QueueColumn extends StatelessWidget {
  const _QueueColumn({
    required this.title,
    required this.accent,
    required this.orders,
    required this.actionLabel,
    required this.nextStatus,
    required this.settings,
    required this.menus,
    required this.menuById,
    required this.menuByLowerName,
    required this.inventory,
    required this.interactiveChecklist,
    required this.showFifoBadges,
    required this.enforceFifoStart,
    required this.onUpdateItemDone,
    required this.onCheckAllItems,
    required this.onAdvanceStatus,
  });

  final String title;
  final Color accent;
  final List<OrderModel> orders;
  final String? actionLabel;
  final OrderStatus? nextStatus;
  final CafeSettings settings;
  final List<MenuItemModel> menus;
  final Map<String, MenuItemModel> menuById;
  final Map<String, MenuItemModel> menuByLowerName;
  final List<InventoryItem> inventory;
  final bool interactiveChecklist;
  final bool showFifoBadges;
  final bool enforceFifoStart;
  final Future<void> Function(OrderModel order, int itemIndex, int nextDoneQty)
      onUpdateItemDone;
  final Future<void> Function(OrderModel order) onCheckAllItems;
  final Future<void> Function(OrderModel order, OrderStatus nextStatus)
      onAdvanceStatus;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: PosColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(15)),
            ),
            child: Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: accent,
                fontSize: 15,
              ),
            ),
          ),
          Expanded(
            child: orders.isEmpty
                ? const Center(
                    child: Text(
                      'Antrean kosong',
                      style: TextStyle(color: PosColors.mutedText),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: orders.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, idx) {
                      final o = orders[idx];
                      final queuePos = showFifoBadges ? idx + 1 : null;
                      return _BaristaOrderCard(
                        order: o,
                        accent: accent,
                        actionLabel: actionLabel,
                        nextStatus: nextStatus,
                        settings: settings,
                        menus: menus,
                        menuById: menuById,
                        menuByLowerName: menuByLowerName,
                        inventory: inventory,
                        interactiveChecklist: interactiveChecklist,
                        queuePosition: queuePos,
                        enforceFifoStart: enforceFifoStart,
                        onUpdateItemDone: onUpdateItemDone,
                        onCheckAllItems: onCheckAllItems,
                        onAdvanceStatus: onAdvanceStatus,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _BaristaOrderCard extends StatelessWidget {
  const _BaristaOrderCard({
    required this.order,
    required this.accent,
    required this.actionLabel,
    required this.nextStatus,
    required this.settings,
    required this.menus,
    required this.menuById,
    required this.menuByLowerName,
    required this.inventory,
    required this.interactiveChecklist,
    required this.queuePosition,
    required this.enforceFifoStart,
    required this.onUpdateItemDone,
    required this.onCheckAllItems,
    required this.onAdvanceStatus,
  });

  final OrderModel order;
  final Color accent;
  final String? actionLabel;
  final OrderStatus? nextStatus;
  final CafeSettings settings;
  final List<MenuItemModel> menus;
  final Map<String, MenuItemModel> menuById;
  final Map<String, MenuItemModel> menuByLowerName;
  final List<InventoryItem> inventory;
  final bool interactiveChecklist;
  final int? queuePosition;
  final bool enforceFifoStart;
  final Future<void> Function(OrderModel order, int itemIndex, int nextDoneQty)
      onUpdateItemDone;
  final Future<void> Function(OrderModel order) onCheckAllItems;
  final Future<void> Function(OrderModel order, OrderStatus nextStatus)
      onAdvanceStatus;

  MenuItemModel? _findMenu(OrderItem item) {
    if (item.menuId.isNotEmpty) {
      final byId = menuById[item.menuId];
      if (byId != null) return byId;
    }
    return menuByLowerName[item.namaMenu.trim().toLowerCase()];
  }

  String _itemDescriptionText(OrderItem item) {
    final menu = _findMenu(item);
    final custom = item.customizationSummary;
    if (custom.isNotEmpty) {
      return custom;
    }
    final parts = <String>[
      if (menu != null && menu.categoriesLabel.trim().isNotEmpty)
        menu.categoriesLabel.trim(),
      if (menu != null && menu.deskripsi.trim().isNotEmpty)
        menu.deskripsi.trim(),
    ];
    if (parts.isEmpty) {
      return 'Siap saji';
    }
    return parts.join(' • ');
  }

  Widget _buildItemCheckbox({required bool checked, required bool locked}) {
    if (locked) {
      return Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: PosColors.softCream,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: PosColors.border, width: 1.4),
        ),
        alignment: Alignment.center,
        child: const Icon(
          Icons.lock_outline_rounded,
          size: 14,
          color: PosColors.mutedText,
        ),
      );
    }
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: checked ? PosColors.sage : Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: checked ? PosColors.sage : PosColors.caramel,
          width: 1.8,
        ),
      ),
      alignment: Alignment.center,
      child: checked
          ? const Icon(
              Icons.check_rounded,
              size: 15,
              color: Colors.white,
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pct = order.completionPercentage;
    final isComplete = order.isAllItemsPrepared;
    final progressColor = isComplete
        ? PosColors.sage
        : pct > 0
            ? PosColors.caramel
            : PosColors.amber;

    final pendingEntries = <({int index, OrderItem item})>[];
    final doneEntries = <({int index, OrderItem item})>[];

    for (int i = 0; i < order.items.length; i++) {
      final item = order.items[i];
      if (item.remainingQty > 0 && order.statusPesanan != OrderStatus.selesai) {
        pendingEntries.add((index: i, item: item));
      }
      if (item.clampedDoneQty > 0 || order.statusPesanan == OrderStatus.selesai) {
        doneEntries.add((index: i, item: item));
      }
    }

    final isActiveQueue = order.statusPesanan != OrderStatus.selesai;
    final waitMinutes = DateTime.now()
        .difference(order.createdAt)
        .inMinutes
        .clamp(0, 9999);
    final Color slaColor = waitMinutes >= 12
        ? PosColors.danger
        : waitMinutes >= 7
            ? PosColors.amber
            : PosColors.sage;
    final String slaLabel = waitMinutes >= 12
        ? '$waitMinutes mnt • Terlambat'
        : waitMinutes >= 7
            ? '$waitMinutes mnt • Segera'
            : '$waitMinutes mnt';

    return Card(
      color: PosColors.canvas,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isActiveQueue && waitMinutes >= 12
              ? PosColors.danger.withValues(alpha: 0.65)
              : isActiveQueue && waitMinutes >= 7
                  ? PosColors.amber.withValues(alpha: 0.65)
                  : PosColors.border,
          width: isActiveQueue && waitMinutes >= 7 ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (queuePosition != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: queuePosition == 1 ? accent : PosColors.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: queuePosition == 1
                          ? null
                          : Border.all(color: PosColors.border),
                    ),
                    child: Text(
                      queuePosition == 1 ? '#1 FIFO' : '#$queuePosition',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: queuePosition == 1
                            ? Colors.white
                            : PosColors.mutedText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    order.orderNumber,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: progressColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: progressColor.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isComplete) ...[
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 13,
                          color: PosColors.sage,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        '$pct%',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: progressColor,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  DateFormatter.timeOnly(order.createdAt),
                  style: const TextStyle(
                    fontSize: 12,
                    color: PosColors.mutedText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${order.customerName} • ${order.tipeLayanan.label} • ${order.tipeOrder.label}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: PosColors.mutedText,
                    ),
                  ),
                ),
                if (isActiveQueue) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: slaColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: slaColor.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          waitMinutes >= 12
                              ? Icons.warning_amber_rounded
                              : Icons.schedule_rounded,
                          size: 12,
                          color: slaColor,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          slaLabel,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: slaColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            // Preparation Progress Bar
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: order.completionProgress,
                      minHeight: 7,
                      backgroundColor: PosColors.border,
                      valueColor: AlwaysStoppedAnimation<Color>(progressColor),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${order.completedUnitsCount}/${order.totalItemsCount} siap',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: progressColor,
                  ),
                ),
              ],
            ),
            const Divider(height: 16),

            // Section 1: Belum Dibuat
            if (pendingEntries.isNotEmpty) ...[
              Row(
                children: [
                  const Icon(
                    Icons.pending_actions_rounded,
                    size: 14,
                    color: PosColors.amber,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      'Belum Dibuat (${order.remainingUnitsCount})',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: PosColors.espresso,
                      ),
                    ),
                  ),
                  if (interactiveChecklist)
                    TextButton.icon(
                      key: ValueKey('check_all_items_${order.orderId}'),
                      onPressed: () => onCheckAllItems(order),
                      style: TextButton.styleFrom(
                        foregroundColor: PosColors.caramel,
                        backgroundColor:
                            PosColors.caramel.withValues(alpha: 0.1),
                        side: BorderSide(
                          color: PosColors.caramel.withValues(alpha: 0.35),
                        ),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      icon: const Icon(Icons.done_all_rounded, size: 13.5),
                      label: const Text(
                        'Ceklis Semua',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              ...pendingEntries.map((entry) {
                final item = entry.item;
                final rem = item.remainingQty;
                final desc = _itemDescriptionText(item);
                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    color: PosColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: PosColors.border),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: interactiveChecklist
                          ? () => onUpdateItemDone(
                                order,
                                entry.index,
                                item.clampedDoneQty + 1,
                              )
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            _buildItemCheckbox(
                              checked: false,
                              locked: !interactiveChecklist,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${rem}x ${item.namaMenu}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                      color: PosColors.espresso,
                                    ),
                                  ),
                                  if (desc.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      desc,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: PosColors.mutedText,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (interactiveChecklist && rem > 1) ...[
                              const SizedBox(width: 8),
                              Tooltip(
                                message: 'Tandai semua $rem porsi selesai',
                                child: TextButton.icon(
                                  style: TextButton.styleFrom(
                                    foregroundColor: PosColors.espresso,
                                    backgroundColor: PosColors.softCream,
                                    side: BorderSide(
                                      color: PosColors.caramel
                                          .withValues(alpha: 0.45),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                  onPressed: () => onUpdateItemDone(
                                    order,
                                    entry.index,
                                    item.qty,
                                  ),
                                  icon: const Icon(
                                    Icons.done_all_rounded,
                                    size: 13,
                                    color: PosColors.caramel,
                                  ),
                                  label: const Text(
                                    'Semua',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ],

            // Section 2: Sudah Dibuat
            if (doneEntries.isNotEmpty) ...[
              if (pendingEntries.isNotEmpty) const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 14,
                    color: PosColors.sage,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Sudah Dibuat (${order.completedUnitsCount})',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: PosColors.sage,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ...doneEntries.map((entry) {
                final item = entry.item;
                final doneCount = order.statusPesanan == OrderStatus.selesai
                    ? item.qty
                    : item.clampedDoneQty;
                final desc = _itemDescriptionText(item);
                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    color: PosColors.sage.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: PosColors.sage.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: interactiveChecklist
                          ? () => onUpdateItemDone(
                                order,
                                entry.index,
                                item.clampedDoneQty - 1,
                              )
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            _buildItemCheckbox(
                              checked: true,
                              locked: false,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${doneCount}x ${item.namaMenu}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                      color: PosColors.espresso,
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                                  if (desc.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      desc,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: PosColors.mutedText,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: PosColors.sage.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                'Siap',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: PosColors.sage,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ],

            if (order.catatan.trim().isNotEmpty)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: PosColors.amber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Catatan: ${order.catatan}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                IconButton(
                  tooltip: 'Cetak Tiket Barista',
                  onPressed: () => ThermalPrinterService.printKitchenTicket(
                    order,
                    settings,
                    menus: menus,
                    inventory: inventory,
                  ),
                  icon: const Icon(Icons.print_outlined),
                ),
                const SizedBox(width: 8),
                if (actionLabel != null && nextStatus != null)
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Builder(
                        builder: (context) {
                          final lockedByFifo = enforceFifoStart &&
                              queuePosition != null &&
                              queuePosition! > 1;
                          final lockedByChecklist =
                              nextStatus == OrderStatus.selesai && !isComplete;
                          final isDisabled = lockedByFifo || lockedByChecklist;
                          final showConfirmReady =
                              isComplete && nextStatus == OrderStatus.selesai;
                          return Tooltip(
                            message: lockedByFifo
                                ? 'Antrean FIFO: proses #1 terlebih dahulu'
                                : lockedByChecklist
                                    ? 'Centang semua item (atau tekan Ceklis Semua) sebelum konfirmasi selesai'
                                    : '',
                            child: FilledButton.icon(
                              key: ValueKey('advance_order_${order.orderId}'),
                              style: FilledButton.styleFrom(
                                backgroundColor:
                                    showConfirmReady ? PosColors.sage : accent,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                              ),
                              onPressed: isDisabled
                                  ? null
                                  : () => onAdvanceStatus(order, nextStatus!),
                              icon: Icon(
                                showConfirmReady
                                    ? Icons.check_circle_rounded
                                    : lockedByChecklist
                                        ? Icons.hourglass_bottom_rounded
                                        : Icons.play_arrow_rounded,
                                size: 16,
                              ),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  lockedByFifo
                                      ? 'Antre (#$queuePosition)'
                                      : lockedByChecklist
                                          ? 'Belum Semua Siap ($pct%)'
                                          : showConfirmReady
                                              ? 'Konfirmasi Siap Diambil'
                                              : actionLabel!,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
