import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/cafe_settings.dart';
import '../models/enums.dart';
import '../models/inventory_item.dart';
import '../models/menu_item.dart';
import '../models/order_model.dart';
import '../utils/order_calculator.dart';
import '../utils/relation_guards.dart';

class CashAtCashierEligibility {
  const CashAtCashierEligibility({
    this.activeUnpaidOrder,
    this.cooldownSecondsRemaining = 0,
    this.timeoutReason,
  });

  final OrderModel? activeUnpaidOrder;
  final int cooldownSecondsRemaining;
  final String? timeoutReason;

  bool get isAllowed =>
      activeUnpaidOrder == null && cooldownSecondsRemaining <= 0;

  String formatRemainingDuration() {
    if (cooldownSecondsRemaining <= 0) return '0 menit';
    final totalMinutes = (cooldownSecondsRemaining / 60).ceil();
    if (totalMinutes >= 60) {
      final hours = totalMinutes ~/ 60;
      final mins = totalMinutes % 60;
      return mins > 0 ? '$hours jam $mins menit' : '$hours jam';
    }
    return '$totalMinutes menit';
  }
}

class OrderRepository {
  OrderRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  static const Duration unpaidCashCancelCooldown = Duration(minutes: 3);
  static const Duration unpaidCashExpiryWarning = Duration(minutes: 15);

  /// Role-tiered spam timeout durations:
  /// - Barista (frontline): short tactical timeouts (15m / 30m)
  /// - Manager & Admin: short + extended timeouts (15m / 30m / 1h / 24h)
  static List<Duration> allowedCashTimeoutOptionsForRole(UserRole role) {
    switch (role) {
      case UserRole.barista:
        return const [
          Duration(minutes: 15),
          Duration(minutes: 30),
        ];
      case UserRole.manager:
      case UserRole.admin:
        return const [
          Duration(minutes: 15),
          Duration(minutes: 30),
          Duration(hours: 1),
          Duration(hours: 24),
        ];
      case UserRole.customer:
        return const [];
    }
  }

  static String formatTimeoutOptionLabel(Duration d) {
    if (d.inHours >= 1) {
      return '${d.inHours} Jam';
    }
    return '${d.inMinutes} Menit';
  }

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _ordersRef =>
      _firestore.collection('orders');

  CollectionReference<Map<String, dynamic>> get _countersRef =>
      _firestore.collection('order_counters');

  /// Allocates the next daily sequence number and returns `TRX-ddMM-yyyy-NNN`.
  Future<String> generateNextOrderNumber([DateTime? now]) async {
    final dt = now ?? DateTime.now();
    final dateKey =
        '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    final docRef = _countersRef.doc(dateKey);
    final nextSeq = await _firestore.runTransaction((tx) async {
      final snap = await tx.get(docRef);
      final current =
          snap.exists ? ((snap.data()?['last_seq'] as num?) ?? 0).toInt() : 0;
      final next = current + 1;
      tx.set(docRef, {
        'last_seq': next,
        'date_key': dateKey,
        'updated_at': Timestamp.fromDate(dt),
      });
      return next;
    });
    return OrderCalculator.generateOrderNumber(dt, nextSeq);
  }

  CollectionReference<Map<String, dynamic>> get _inventoryRef =>
      _firestore.collection('inventory');

  Stream<List<OrderModel>> watchAllOrders({int limit = 250}) {
    return _ordersRef
        .orderBy('created_at', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => OrderModel.fromMap(d.data(), id: d.id))
            .toList());
  }

  Stream<List<OrderModel>> watchCustomerOrders(
    String customerId, {
    int limit = 80,
  }) {
    return _ordersRef
        .where('customer_id', isEqualTo: customerId)
        .orderBy('created_at', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => OrderModel.fromMap(d.data(), id: d.id))
            .toList());
  }

  Stream<List<OrderModel>> watchWaitingPaymentOrders({int limit = 100}) {
    return _ordersRef
        .where('status_bayar', isEqualTo: PaymentStatus.belumBayar.value)
        .orderBy('created_at', descending: false)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => OrderModel.fromMap(d.data(), id: d.id))
            .toList());
  }

  Stream<List<OrderModel>> watchBaristaQueueOrders({int limit = 150}) {
    return _ordersRef
        .where('status_bayar', isEqualTo: PaymentStatus.lunas.value)
        .orderBy('created_at', descending: false)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => OrderModel.fromMap(d.data(), id: d.id))
            .toList());
  }

  /// Creates an order and deducts linked inventory stock if available and
  /// [deductInventory] is true.
  Future<OrderModel> createOrder(
    OrderModel order, {
    List<MenuItemModel> menuCatalog = const [],
    List<InventoryItem> inventoryCatalog = const [],
    CafeSettings? settings,
    bool deductInventory = true,
  }) async {
    final docRef =
        order.orderId.isEmpty ? _ordersRef.doc() : _ordersRef.doc(order.orderId);
    final now = DateTime.now();
    final shouldDeductNow = deductInventory &&
        order.statusBayar == PaymentStatus.lunas &&
        menuCatalog.isNotEmpty;
    final savedOrder = OrderModel(
      orderId: docRef.id,
      orderNumber: order.orderNumber,
      customerId: order.customerId,
      customerName: order.customerName,
      kasirId: order.kasirId,
      shiftId: order.shiftId,
      branchId: order.branchId,
      tipeOrder: order.tipeOrder,
      tipeLayanan: order.tipeLayanan,
      orderChannel: order.orderChannel,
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
      promoId: order.promoId,
      promoName: order.promoName,
      voidReason: order.voidReason,
      voidAuthorizedBy: order.voidAuthorizedBy,
      catatan: order.catatan,
      inventoryDeducted: false,
      createdAt: now,
      updatedAt: now,
    );

    await docRef.set(savedOrder.toMap());

    // Deduct linked raw material & packaging inventory when order is already paid
    if (shouldDeductNow) {
      try {
        final deducted = await deductInventoryForOrderIfNeeded(
          savedOrder,
          menuCatalog: menuCatalog,
          inventoryCatalog: inventoryCatalog,
          settings: settings,
        );
        if (deducted) {
          return savedOrder.copyWith(inventoryDeducted: true);
        }
      } catch (_) {}
    }

    return savedOrder;
  }

  Future<void> confirmCashierPayment({
    required OrderModel order,
    required String kasirId,
    String shiftId = '',
    required PaymentMethod metodeBayar,
    required double uangDiterima,
    required double kembalian,
    double? finalTotalHarga,
    double pembulatan = 0,
    String? customerId,
    String? customerName,
    String? catatan,
    List<MenuItemModel> menuCatalog = const [],
    List<InventoryItem> inventoryCatalog = const [],
    CafeSettings? settings,
  }) async {
    final now = DateTime.now();
    final effectiveTotal = finalTotalHarga ?? order.totalHarga;
    final orderRef = _ordersRef.doc(order.orderId);

    final confirmed = await _firestore.runTransaction<bool>((tx) async {
      final snap = await tx.get(orderRef);
      if (!snap.exists) return false;
      final data = snap.data();
      if (data == null ||
          data['status_bayar'] == PaymentStatus.lunas.value ||
          data['status_bayar'] == PaymentStatus.voided.value) {
        return false;
      }

      tx.update(orderRef, {
        'kasir_id': kasirId,
        if (shiftId.isNotEmpty) 'shift_id': shiftId,
        if (customerId != null) 'customer_id': customerId,
        if (customerName != null) 'customer_name': customerName,
        if (catatan != null) 'catatan': catatan,
        'metode_bayar': metodeBayar.value,
        'uang_diterima': uangDiterima,
        'kembalian': kembalian,
        'pembulatan': pembulatan,
        'total_harga': effectiveTotal,
        'status_bayar': PaymentStatus.lunas.value,
        'status_pesanan': OrderStatus.menunggu.value,
        'inventory_deducted': false,
        'updated_at': Timestamp.fromDate(now),
      });
      return true;
    });

    if (confirmed && menuCatalog.isNotEmpty) {
      try {
        await deductInventoryForOrderIfNeeded(
          order.copyWith(inventoryDeducted: false),
          menuCatalog: menuCatalog,
          inventoryCatalog: inventoryCatalog,
          settings: settings,
        );
      } catch (_) {}
    }
  }

  Future<void> updateOrderStatus(
    String orderId,
    OrderStatus status, {
    List<OrderItem>? items,
  }) async {
    final payload = <String, dynamic>{
      'status_pesanan': status.value,
      'updated_at': Timestamp.fromDate(DateTime.now()),
    };
    if (items != null) {
      final finalItems = status == OrderStatus.selesai
          ? items.map((e) => e.copyWith(doneQty: e.qty)).toList()
          : items;
      payload['items'] = finalItems.map((e) => e.toMap()).toList();
    }
    await _ordersRef.doc(orderId).update(payload);
  }

  Future<void> updateOrderItemsChecklist(
    String orderId,
    List<OrderItem> updatedItems,
  ) async {
    await _ordersRef.doc(orderId).update({
      'items': updatedItems.map((e) => e.toMap()).toList(),
      'updated_at': Timestamp.fromDate(DateTime.now()),
    });
  }

  /// Checks whether [customerId] is allowed to submit a new unpaid
  /// "Bayar di Kasir" order:
  /// 1) Blocks if there is already an active unpaid (`belumBayar`) mobile order.
  /// 2) Blocks during [cancelCooldown] after a recently canceled/voided
  ///    "Bayar di Kasir" order to deter prank/spam retries.
  Future<CashAtCashierEligibility> checkCashAtCashierEligibility(
    String customerId, {
    Duration cancelCooldown = unpaidCashCancelCooldown,
    DateTime? now,
  }) async {
    final cleanId = customerId.trim();
    if (cleanId.isEmpty) {
      return const CashAtCashierEligibility();
    }
    final snap = await _ordersRef
        .where('customer_id', isEqualTo: cleanId)
        .limit(40)
        .get();
    final orders = snap.docs
        .map((d) => OrderModel.fromMap(d.data(), id: d.id))
        .toList();
    return evaluateCashAtCashierEligibility(
      orders,
      cancelCooldown: cancelCooldown,
      now: now,
    );
  }

  /// Pure helper for evaluating anti-spam rules on a customer's recent orders.
  ///
  /// - Active unpaid `Bayar di Kasir` order -> blocks new unpaid order.
  /// - Voided order WITH explicit `cashTimeoutUntil` in the future -> blocks
  ///   until that exact timestamp.
  /// - Voided order WITHOUT `cashTimeoutUntil` ("Salah pesan / batal biasa") ->
  ///   no timeout, EXCEPT legacy voided orders whose reason mentions spam/iseng
  ///   still respect [cancelCooldown].
  static CashAtCashierEligibility evaluateCashAtCashierEligibility(
    Iterable<OrderModel> customerOrders, {
    Duration cancelCooldown = unpaidCashCancelCooldown,
    DateTime? now,
  }) {
    final refNow = now ?? DateTime.now();
    OrderModel? latestUnpaid;
    DateTime? latestTimeoutUntil;
    String? latestTimeoutReason;

    for (final o in customerOrders) {
      if (o.tipeOrder != OrderType.appAndroid) continue;
      if (o.statusBayar == PaymentStatus.belumBayar) {
        if (latestUnpaid == null || o.createdAt.isAfter(latestUnpaid.createdAt)) {
          latestUnpaid = o;
        }
      } else if (o.statusBayar == PaymentStatus.voided &&
          o.uangDiterima <= 0) {
        DateTime? candidateUntil = o.cashTimeoutUntil;
        if (candidateUntil == null && cancelCooldown > Duration.zero) {
          final reasonLower = (o.voidReason ?? '').toLowerCase();
          final isLegacySpamOrUnlabeled = reasonLower.isEmpty ||
              reasonLower.contains('spam') ||
              reasonLower.contains('iseng');
          if (isLegacySpamOrUnlabeled) {
            final ts = o.updatedAt ?? o.createdAt;
            candidateUntil = ts.add(cancelCooldown);
          }
        }
        if (candidateUntil != null && candidateUntil.isAfter(refNow)) {
          if (latestTimeoutUntil == null ||
              candidateUntil.isAfter(latestTimeoutUntil)) {
            latestTimeoutUntil = candidateUntil;
            latestTimeoutReason = o.voidReason;
          }
        }
      }
    }

    if (latestUnpaid != null) {
      return CashAtCashierEligibility(activeUnpaidOrder: latestUnpaid);
    }

    if (latestTimeoutUntil != null) {
      final remaining = latestTimeoutUntil
          .difference(refNow)
          .inSeconds
          .clamp(1, 86400 * 7);
      return CashAtCashierEligibility(
        cooldownSecondsRemaining: remaining,
        timeoutReason: latestTimeoutReason,
      );
    }

    return const CashAtCashierEligibility();
  }

  /// Cancels (voids) an unpaid "Bayar di Kasir" order so it leaves the cashier
  /// queue without deducting or mutating inventory.
  ///
  /// When [timeoutDuration] > [Duration.zero], sets `cash_timeout_until` on the
  /// voided order so the customer cannot create another unpaid cash order until
  /// the timeout expires.
  Future<bool> cancelWaitingOrder({
    required OrderModel order,
    required String authorizedBy,
    required String reason,
    Duration timeoutDuration = Duration.zero,
  }) async {
    final orderRef = _ordersRef.doc(order.orderId);
    final cleanReason = reason.trim().isEmpty
        ? 'Dibatalkan di kasir'
        : reason.trim();
    final cleanAuthor = authorizedBy.trim().isEmpty
        ? 'kasir'
        : authorizedBy.trim();

    return _firestore.runTransaction<bool>((tx) async {
      final snap = await tx.get(orderRef);
      if (!snap.exists) return false;
      final data = snap.data();
      if (data == null ||
          data['status_bayar'] != PaymentStatus.belumBayar.value) {
        return false;
      }
      final now = DateTime.now();
      tx.update(orderRef, {
        'status_bayar': PaymentStatus.voided.value,
        'void_reason': cleanReason,
        'void_authorized_by': cleanAuthor,
        if (timeoutDuration > Duration.zero)
          'cash_timeout_until': Timestamp.fromDate(now.add(timeoutDuration)),
        'updated_at': Timestamp.fromDate(now),
      });
      return true;
    });
  }

  Future<void> deleteOrder(String orderId) async {
    final snap = await _ordersRef.doc(orderId).get();
    final data = snap.data();
    if (snap.exists && data != null) {
      final order = OrderModel.fromMap(data, id: snap.id);
      final check = RelationGuards.checkOrderDelete(order: order);
      if (check.hasRelations) {
        throw StateError(check.message);
      }
    }
    await _ordersRef.doc(orderId).delete();
  }

  /// Computes total raw material usage per `inventoryItemId` for [order]:
  /// 1) base menu `resep`,
  /// 2) selected variant cup packaging (both Dine-In & Takeaway),
  /// 3) menu takeaway packaging such as Bowl/Bento (Takeaway only), and
  /// 4) selected add-on ingredients linked on [MenuAddonOption].
  static Map<String, double> computeInventoryUsage(
    OrderModel order,
    List<MenuItemModel> menuCatalog, {
    CafeSettings? settings,
  }) {
    final menuById = {for (final m in menuCatalog) m.menuId: m};
    final effectiveSettings = settings ?? const CafeSettings();
    final usage = <String, double>{};

    void addUsage(String invId, double amount) {
      final cleanId = invId.trim();
      if (cleanId.isEmpty || amount <= 0) return;
      usage[cleanId] = (usage[cleanId] ?? 0) + amount;
    }

    for (final item in order.items) {
      final menu = menuById[item.menuId];
      if (menu == null || item.qty <= 0) continue;

      // 1) Resolve selected variant (for additive variant recipe & packaging)
      final configuredVariants = menu.variants ?? const <MenuVariantOption>[];
      MenuVariantOption? matchedVariant;
      if (configuredVariants.isNotEmpty) {
        matchedVariant =
            menu.resolveVariantByName(item.cupSize) ?? configuredVariants.first;
      }

      // 2) Base recipe + variant extra recipe ingredients
      final effectiveRecipe =
          menu.effectiveRecipeForVariant(matchedVariant?.nama);
      for (final ing in effectiveRecipe) {
        addUsage(ing.inventoryItemId, ing.jumlahPakai * item.qty);
      }

      // 3) Cup / variant packaging (applies per service type)
      if (matchedVariant != null) {
        final variantPack =
            matchedVariant.packagingForService(order.tipeLayanan);
        if (variantPack != null) {
          addUsage(
            variantPack.inventoryItemId,
            variantPack.qty * item.qty,
          );
        }
      }

      // 3) Takeaway-only packaging (e.g. Paper Bowl for food)
      if (order.tipeLayanan == ServiceType.takeaway &&
          menu.hasTakeawayPackaging) {
        addUsage(
          menu.takeawayPackagingInventoryItemId,
          menu.takeawayPackagingQty * item.qty,
        );
      }

      // 4) Selected add-on ingredients & service packaging (Pilihan Wajib / Add-On)
      if (item.selectedAddons.isNotEmpty) {
        final reqSelections =
            menu.extractRequiredSelectionsFromAddons(item.selectedAddons);
        final matchedCombo = menu.matchRequiredCombinationRule(reqSelections);
        final comboPack = matchedCombo?.packagingForService(order.tipeLayanan);
        if (comboPack != null) {
          addUsage(comboPack.inventoryItemId, comboPack.qty * item.qty);
        }
        final comboGroupTitles = <String>{
          if (matchedCombo != null && comboPack != null)
            for (final g in menu.requiredGroups ?? const <AddonGroupTemplate>[])
              if (matchedCombo.selections.keys
                  .any((k) => k.trim().toLowerCase() == g.groupId.trim().toLowerCase()))
                g.judul.trim().toLowerCase(),
        };

        for (final chosenAddon in item.selectedAddons) {
          final matched =
              effectiveSettings.matchSelectedAddonOption(menu, chosenAddon);
          if (matched != null) {
            if (matched.hasInventoryLink) {
              addUsage(matched.inventoryItemId, matched.jumlahPakai * item.qty);
            }
            final colonIdx = chosenAddon.indexOf(':');
            final groupTitle = colonIdx > 0
                ? chosenAddon.substring(0, colonIdx).trim().toLowerCase()
                : '';
            if (comboPack == null || !comboGroupTitles.contains(groupTitle)) {
              final pack = matched.packagingForService(order.tipeLayanan);
              if (pack != null) {
                addUsage(pack.inventoryItemId, pack.qty * item.qty);
              }
            }
          }
        }
      }
    }
    return usage;
  }

  /// Atomically deducts linked raw materials & packaging (cups, bowls, add-ons)
  /// for a paid [order] if and only if `inventory_deducted` is not yet `true`.
  ///
  /// Safe to call concurrently from multiple POS / Barista sessions because the
  /// Firestore transaction verifies `inventory_deducted != true` and flips it
  /// to `true` in the same atomic commit as the inventory updates.
  Future<bool> deductInventoryForOrderIfNeeded(
    OrderModel order, {
    required List<MenuItemModel> menuCatalog,
    List<InventoryItem> inventoryCatalog = const [],
    CafeSettings? settings,
  }) async {
    if (order.orderId.trim().isEmpty) return false;
    if (order.inventoryDeducted) return false;
    if (menuCatalog.isEmpty) return false;

    final usage = computeInventoryUsage(order, menuCatalog, settings: settings);
    final orderBranch = order.branchId.trim();
    final defaultBranch = settings?.primaryBranchId ?? 'cabang_utama';
    final branchInv = orderBranch.isEmpty
        ? inventoryCatalog
        : inventoryCatalog
            .where(
              (i) => i.belongsToBranch(
                orderBranch,
                defaultBranchId: defaultBranch,
              ),
            )
            .toList();
    final branchInvMap = InventoryItem.buildLookupMap(branchInv);
    final orderRef = _ordersRef.doc(order.orderId);

    return _firestore.runTransaction<bool>((tx) async {
      final orderSnap = await tx.get(orderRef);
      if (!orderSnap.exists) return false;
      final orderData = orderSnap.data();
      if (orderData == null) return false;
      if (orderData['inventory_deducted'] == true) return false;
      if (orderData['status_bayar'] != PaymentStatus.lunas.value) return false;

      final nowDt = DateTime.now();
      final now = Timestamp.fromDate(nowDt);

      if (usage.isEmpty) {
        tx.update(orderRef, {
          'inventory_deducted': true,
          'updated_at': now,
        });
        return true;
      }

      final ids = usage.keys.toList();
      final resolvedDirectIds = <String?>[
        for (final rawId in ids)
          InventoryItem.findMatch(
            branchInv,
            rawId,
            lookupMap: branchInvMap,
          )?.itemId,
      ];

      String canonicalBaseId(String rawId) {
        final idx = rawId.indexOf('__br__');
        return idx > 0 ? rawId.substring(0, idx) : rawId;
      }

      final directSnaps = await Future.wait(
        List.generate(ids.length, (i) {
          final target = resolvedDirectIds[i] ?? ids[i];
          return tx.get(_inventoryRef.doc(target));
        }),
      );
      final branchSnaps = orderBranch.isNotEmpty
          ? await Future.wait(
              ids.map(
                (id) => tx.get(
                  _inventoryRef.doc(
                    InventoryItem.branchCopyId(
                      canonicalBaseId(id),
                      orderBranch,
                    ),
                  ),
                ),
              ),
            )
          : const <DocumentSnapshot<Map<String, dynamic>>>[];

      final logsRef = _firestore.collection('stock_logs');
      final resolvedTargets = <String, ({double amount, Map<String, dynamic> data})>{};

      for (int i = 0; i < ids.length; i++) {
        final amount = usage[ids[i]] ?? 0;
        if (amount <= 0) continue;

        DocumentSnapshot<Map<String, dynamic>>? targetSnap;
        String targetDocId = ids[i];

        if (resolvedDirectIds[i] != null &&
            directSnaps[i].exists &&
            directSnaps[i].data() != null) {
          targetSnap = directSnaps[i];
          targetDocId = directSnaps[i].id;
        } else if (orderBranch.isNotEmpty) {
          final bSnap = branchSnaps[i];
          if (bSnap.exists && bSnap.data() != null) {
            targetSnap = bSnap;
            targetDocId = bSnap.id;
          } else {
            final pSnap = directSnaps[i];
            final pData = pSnap.data();
            if (pSnap.exists && pData != null) {
              final pBranch = ((pData['branch_id'] as String?) ?? '').trim();
              final belongsHere = pBranch == orderBranch ||
                  (pBranch.isEmpty && orderBranch == defaultBranch);
              if (belongsHere) {
                targetSnap = pSnap;
                targetDocId = pSnap.id;
              }
            }
          }
        } else {
          final pSnap = directSnaps[i];
          if (pSnap.exists && pSnap.data() != null) {
            targetSnap = pSnap;
            targetDocId = pSnap.id;
          }
        }

        if (targetSnap == null || targetSnap.data() == null) continue;
        final existing = resolvedTargets[targetDocId];
        resolvedTargets[targetDocId] = (
          amount: (existing?.amount ?? 0) + amount,
          data: existing?.data ?? targetSnap.data()!,
        );
      }

      for (final entry in resolvedTargets.entries) {
        final targetDocId = entry.key;
        final amount = entry.value.amount;
        final data = entry.value.data;
        final current = ((data['stok_saat_ini'] as num?) ?? 0).toDouble();
        final next = (current - amount).clamp(0, double.infinity).toDouble();
        tx.update(_inventoryRef.doc(targetDocId), {
          'stok_saat_ini': next,
          'updated_at': now,
        });

        final logDoc = logsRef.doc();
        final log = StockMutationLog(
          logId: logDoc.id,
          inventoryItemId: targetDocId,
          namaBahan: (data['nama_bahan'] as String?) ?? '',
          satuan: (data['satuan'] as String?) ?? 'pcs',
          delta: next - current,
          stokSebelum: current,
          stokSesudah: next,
          tipe: 'penjualan',
          catatan: 'Order ${order.orderNumber}',
          branchId: ((data['branch_id'] as String?) ?? orderBranch).trim(),
          createdAt: nowDt,
        );
        tx.set(logDoc, log.toMap());
      }

      tx.update(orderRef, {
        'inventory_deducted': true,
        'updated_at': now,
      });
      return true;
    });
  }
}
