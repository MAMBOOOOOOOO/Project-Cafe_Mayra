import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/enums.dart';
import '../models/inventory_item.dart';
import '../models/menu_item.dart';
import '../models/order_model.dart';
import '../utils/order_calculator.dart';

class OrderRepository {
  OrderRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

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

  CollectionReference<Map<String, dynamic>> get _shiftsRef =>
      _firestore.collection('shifts');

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

  Stream<List<OrderModel>> watchCustomerOrders(String customerId) {
    return _ordersRef
        .where('customer_id', isEqualTo: customerId)
        .orderBy('created_at', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => OrderModel.fromMap(d.data(), id: d.id))
            .toList());
  }

  Stream<List<OrderModel>> watchWaitingPaymentOrders() {
    return _ordersRef
        .where('status_bayar', isEqualTo: PaymentStatus.belumBayar.value)
        .orderBy('created_at', descending: false)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => OrderModel.fromMap(d.data(), id: d.id))
            .toList());
  }

  Stream<List<OrderModel>> watchBaristaQueueOrders() {
    return _ordersRef
        .where('status_bayar', isEqualTo: PaymentStatus.lunas.value)
        .orderBy('created_at', descending: false)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => OrderModel.fromMap(d.data(), id: d.id))
            .toList());
  }

  Stream<List<OrderModel>> watchOrdersByShift(String shiftId) {
    return _ordersRef
        .where('shift_id', isEqualTo: shiftId)
        .orderBy('created_at', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => OrderModel.fromMap(d.data(), id: d.id))
            .toList());
  }

  /// Creates an order, deducts linked inventory stock if available, and
  /// updates shift totals when paid at POS.
  Future<OrderModel> createOrder(
    OrderModel order, {
    List<MenuItemModel> menuCatalog = const [],
  }) async {
    final docRef =
        order.orderId.isEmpty ? _ordersRef.doc() : _ordersRef.doc(order.orderId);
    final now = DateTime.now();
    final savedOrder = OrderModel(
      orderId: docRef.id,
      orderNumber: order.orderNumber,
      customerId: order.customerId,
      customerName: order.customerName,
      kasirId: order.kasirId,
      shiftId: order.shiftId,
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
      promoId: order.promoId,
      promoName: order.promoName,
      catatan: order.catatan,
      createdAt: now,
      updatedAt: now,
    );

    final batch = _firestore.batch();
    batch.set(docRef, savedOrder.toMap());

    // Update shift running totals if order is already paid during POS shift
    if (savedOrder.statusBayar == PaymentStatus.lunas &&
        savedOrder.shiftId.isNotEmpty) {
      final field = savedOrder.metodeBayar == PaymentMethod.tunai
          ? 'total_tunai'
          : 'total_non_tunai';
      batch.update(_shiftsRef.doc(savedOrder.shiftId), {
        field: FieldValue.increment(savedOrder.totalHarga),
      });
    }

    await batch.commit();

    // Deduct linked raw material inventory when order is already paid (best-effort)
    if (savedOrder.statusBayar == PaymentStatus.lunas &&
        menuCatalog.isNotEmpty) {
      try {
        await _deductInventoryForOrder(savedOrder, menuCatalog);
      } catch (_) {}
    }

    return savedOrder;
  }

  Future<void> confirmCashierPayment({
    required OrderModel order,
    required String kasirId,
    required String shiftId,
    required PaymentMethod metodeBayar,
    required double uangDiterima,
    required double kembalian,
    double? finalTotalHarga,
    double pembulatan = 0,
    String? customerId,
    String? customerName,
    String? catatan,
    List<MenuItemModel> menuCatalog = const [],
  }) async {
    final now = DateTime.now();
    final effectiveTotal = finalTotalHarga ?? order.totalHarga;
    final batch = _firestore.batch();
    batch.update(_ordersRef.doc(order.orderId), {
      'kasir_id': kasirId,
      'shift_id': shiftId,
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
      'updated_at': Timestamp.fromDate(now),
    });

    if (shiftId.isNotEmpty) {
      final field = metodeBayar == PaymentMethod.tunai
          ? 'total_tunai'
          : 'total_non_tunai';
      batch.update(_shiftsRef.doc(shiftId), {
        field: FieldValue.increment(effectiveTotal),
      });
    }

    await batch.commit();

    if (menuCatalog.isNotEmpty) {
      try {
        await _deductInventoryForOrder(order, menuCatalog);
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

  Future<void> deleteOrder(String orderId) async {
    await _ordersRef.doc(orderId).delete();
  }

  Future<void> _deductInventoryForOrder(
    OrderModel order,
    List<MenuItemModel> menuCatalog,
  ) async {
    final menuById = {for (final m in menuCatalog) m.menuId: m};
    final usage = <String, double>{};
    for (final item in order.items) {
      final menu = menuById[item.menuId];
      if (menu == null) continue;
      for (final ing in menu.resep) {
        if (ing.inventoryItemId.isEmpty || ing.jumlahPakai <= 0) continue;
        usage[ing.inventoryItemId] =
            (usage[ing.inventoryItemId] ?? 0) + (ing.jumlahPakai * item.qty);
      }
    }
    if (usage.isEmpty) return;

    await _firestore.runTransaction((tx) async {
      final snapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final id in usage.keys) {
        snapshots[id] = await tx.get(_inventoryRef.doc(id));
      }
      final nowDt = DateTime.now();
      final now = Timestamp.fromDate(nowDt);
      final logsRef = _firestore.collection('stock_logs');
      for (final entry in usage.entries) {
        final snap = snapshots[entry.key];
        if (snap == null || !snap.exists || snap.data() == null) continue;
        final data = snap.data()!;
        final current = ((data['stok_saat_ini'] as num?) ?? 0).toDouble();
        final next =
            (current - entry.value).clamp(0, double.infinity).toDouble();
        tx.update(_inventoryRef.doc(entry.key), {
          'stok_saat_ini': next,
          'updated_at': now,
        });

        final logDoc = logsRef.doc();
        final log = StockMutationLog(
          logId: logDoc.id,
          inventoryItemId: entry.key,
          namaBahan: (data['nama_bahan'] as String?) ?? '',
          satuan: (data['satuan'] as String?) ?? 'pcs',
          delta: next - current,
          stokSebelum: current,
          stokSesudah: next,
          tipe: 'penjualan',
          catatan: 'Order ${order.orderNumber}',
          createdAt: nowDt,
        );
        tx.set(logDoc, log.toMap());
      }
    });
  }
}
