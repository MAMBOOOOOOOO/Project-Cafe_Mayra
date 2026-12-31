import 'package:cloud_firestore/cloud_firestore.dart';
import 'app_user.dart';
import 'enums.dart';

class OrderItem {
  const OrderItem({
    required this.menuId,
    required this.namaMenu,
    required this.hargaSatuan,
    required this.qty,
    this.doneQty = 0,
    this.cupSize = '',
    this.sugarLevel = 'Normal',
    this.iceLevel = 'Normal',
    this.selectedAddons = const [],
    this.catatan = '',
  });

  final String menuId;
  final String namaMenu;
  final double hargaSatuan;
  final int qty;
  final int doneQty;
  final String cupSize;
  final String sugarLevel;
  final String iceLevel;
  final List<String> selectedAddons;
  final String catatan;

  double get subtotal => hargaSatuan * qty;

  int get clampedDoneQty => doneQty.clamp(0, qty);
  int get remainingQty => (qty - clampedDoneQty).clamp(0, qty);

  bool hasSameCustomization(OrderItem other) {
    if (menuId != other.menuId ||
        cupSize != other.cupSize ||
        sugarLevel != other.sugarLevel ||
        iceLevel != other.iceLevel ||
        catatan.trim() != other.catatan.trim() ||
        selectedAddons.length != other.selectedAddons.length) {
      return false;
    }
    for (int i = 0; i < selectedAddons.length; i++) {
      if (selectedAddons[i] != other.selectedAddons[i]) return false;
    }
    return true;
  }

  String get customizationSummary {
    final parts = <String>[];
    if (cupSize.isNotEmpty && cupSize != '-') parts.add('Ukuran: $cupSize');
    if (sugarLevel.isNotEmpty && sugarLevel != '-') {
      parts.add('Gula: $sugarLevel');
    }
    if (iceLevel.isNotEmpty && iceLevel != '-') {
      parts.add('Es: $iceLevel');
    }
    if (selectedAddons.isNotEmpty) {
      parts.add('+ ${selectedAddons.join(', ')}');
    }
    if (catatan.trim().isNotEmpty) parts.add(catatan.trim());
    return parts.join(' • ');
  }

  factory OrderItem.fromMap(Map<String, dynamic> map) {
    final parsedQty = ((map['qty'] as num?) ?? 1).toInt();
    final safeQty = parsedQty < 1 ? 1 : parsedQty;
    final parsedDone = ((map['done_qty'] as num?) ?? 0).toInt();
    final rawAddons = map['selected_addons'] as List<dynamic>? ?? const [];
    return OrderItem(
      menuId: (map['menu_id'] as String?) ?? '',
      namaMenu: (map['nama_menu'] as String?) ?? '',
      hargaSatuan: ((map['harga_satuan'] as num?) ?? 0).toDouble(),
      qty: safeQty,
      doneQty: parsedDone.clamp(0, safeQty),
      cupSize: (map['cup_size'] as String?) ?? '',
      sugarLevel: (map['sugar_level'] as String?) ?? 'Normal',
      iceLevel: (map['ice_level'] as String?) ?? 'Normal',
      selectedAddons: rawAddons.whereType<String>().toList(),
      catatan: (map['catatan'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'menu_id': menuId,
      'nama_menu': namaMenu,
      'harga_satuan': hargaSatuan,
      'qty': qty,
      'done_qty': clampedDoneQty,
      if (cupSize.isNotEmpty) 'cup_size': cupSize,
      'sugar_level': sugarLevel,
      'ice_level': iceLevel,
      if (selectedAddons.isNotEmpty) 'selected_addons': selectedAddons,
      'catatan': catatan,
      'subtotal': subtotal,
    };
  }

  OrderItem copyWith({
    int? qty,
    int? doneQty,
    String? cupSize,
    String? sugarLevel,
    String? iceLevel,
    List<String>? selectedAddons,
    String? catatan,
  }) {
    final nextQty = qty ?? this.qty;
    return OrderItem(
      menuId: menuId,
      namaMenu: namaMenu,
      hargaSatuan: hargaSatuan,
      qty: nextQty,
      doneQty: (doneQty ?? this.doneQty).clamp(0, nextQty),
      cupSize: cupSize ?? this.cupSize,
      sugarLevel: sugarLevel ?? this.sugarLevel,
      iceLevel: iceLevel ?? this.iceLevel,
      selectedAddons: selectedAddons ?? this.selectedAddons,
      catatan: catatan ?? this.catatan,
    );
  }
}

class OrderModel {
  const OrderModel({
    required this.orderId,
    required this.orderNumber,
    required this.customerId,
    required this.customerName,
    required this.kasirId,
    this.shiftId = '',
    this.branchId = '',
    required this.tipeOrder,
    required this.tipeLayanan,
    required this.items,
    required this.subtotal,
    required this.diskon,
    required this.pajak,
    required this.biayaLayanan,
    this.pembulatan = 0,
    required this.totalHarga,
    required this.metodeBayar,
    required this.uangDiterima,
    required this.kembalian,
    required this.statusBayar,
    required this.statusPesanan,
    required this.createdAt,
    this.promoId,
    this.promoName,
    this.catatan = '',
    this.orderChannel = 'Direct',
    this.voidReason,
    this.voidAuthorizedBy,
    this.cashTimeoutUntil,
    this.inventoryDeducted = true,
    this.updatedAt,
  });

  final String orderId;
  final String orderNumber;
  final String customerId;
  final String customerName;
  final String kasirId;
  final String shiftId;
  final String branchId;
  final OrderType tipeOrder;

  bool belongsToBranch(
    String targetBranchId, {
    String defaultBranchId = 'cabang_utama',
  }) {
    final target = targetBranchId.trim();
    if (target.isEmpty) return true;
    final current = branchId.trim();
    if (current.isEmpty) return target == defaultBranchId;
    return current == target;
  }
  final ServiceType tipeLayanan;
  final List<OrderItem> items;
  final double subtotal;
  final double diskon;
  final double pajak;
  final double biayaLayanan;
  final double pembulatan;
  final double totalHarga;
  final PaymentMethod metodeBayar;
  final double uangDiterima;
  final double kembalian;
  final PaymentStatus statusBayar;
  final OrderStatus statusPesanan;
  final String? promoId;
  final String? promoName;
  final String catatan;
  final String orderChannel;
  final String? voidReason;
  final String? voidAuthorizedBy;
  /// When set on a voided unpaid "Bayar di Kasir" order, restricts the customer
  /// from submitting another unpaid cash order until this timestamp.
  final DateTime? cashTimeoutUntil;
  /// Whether raw materials & packaging stock have been atomically deducted for
  /// this order. Customer-created orders start with `false` so staff POS /
  /// Barista sessions deduct stock exactly once (and never double-deduct).
  final bool inventoryDeducted;
  final DateTime createdAt;
  final DateTime? updatedAt;

  int get totalItemsCount => items.fold(0, (sum, item) => sum + item.qty);

  int get completedUnitsCount {
    if (statusPesanan == OrderStatus.selesai) return totalItemsCount;
    return items.fold(0, (sum, item) => sum + item.clampedDoneQty);
  }

  int get remainingUnitsCount =>
      (totalItemsCount - completedUnitsCount).clamp(0, totalItemsCount);

  double get completionProgress {
    if (totalItemsCount <= 0) return 0;
    return (completedUnitsCount / totalItemsCount).clamp(0.0, 1.0);
  }

  int get completionPercentage => (completionProgress * 100).round();

  bool get isAllItemsPrepared =>
      totalItemsCount > 0 && completedUnitsCount >= totalItemsCount;

  /// Returns `true` when this order was placed by a guest (POS walk-in /
  /// guest checkout without registered UID, a guest `AppUser`, or tagged
  /// with `(Guest)`).
  bool isGuestOrder({Set<String> guestUserIds = const {}}) {
    final id = customerId.trim();
    final lowerName = customerName.trim().toLowerCase();
    return id.isEmpty ||
        id == 'walk_in' ||
        id.startsWith('guest_') ||
        guestUserIds.contains(id) ||
        lowerName.endsWith('(guest)') ||
        lowerName == 'guest' ||
        lowerName == 'akun guest' ||
        lowerName == 'pelanggan umum' ||
        lowerName == 'tamu';
  }

  /// Standardized customer display label for financial & sales reports:
  /// all guest orders regardless of custom name are unified as `'Guest'`.
  String reportCustomerLabel({Set<String> guestUserIds = const {}}) {
    if (isGuestOrder(guestUserIds: guestUserIds)) return 'Guest';
    final clean = customerName.trim();
    return clean.isEmpty ? 'Guest' : clean;
  }

  OrderModel copyWith({
    List<OrderItem>? items,
    OrderStatus? statusPesanan,
    DateTime? cashTimeoutUntil,
    bool? inventoryDeducted,
    DateTime? updatedAt,
  }) {
    return OrderModel(
      orderId: orderId,
      orderNumber: orderNumber,
      customerId: customerId,
      customerName: customerName,
      kasirId: kasirId,
      shiftId: shiftId,
      branchId: branchId,
      tipeOrder: tipeOrder,
      tipeLayanan: tipeLayanan,
      items: items ?? this.items,
      subtotal: subtotal,
      diskon: diskon,
      pajak: pajak,
      biayaLayanan: biayaLayanan,
      pembulatan: pembulatan,
      totalHarga: totalHarga,
      metodeBayar: metodeBayar,
      uangDiterima: uangDiterima,
      kembalian: kembalian,
      statusBayar: statusBayar,
      statusPesanan: statusPesanan ?? this.statusPesanan,
      promoId: promoId,
      promoName: promoName,
      catatan: catatan,
      orderChannel: orderChannel,
      voidReason: voidReason,
      voidAuthorizedBy: voidAuthorizedBy,
      cashTimeoutUntil: cashTimeoutUntil ?? this.cashTimeoutUntil,
      inventoryDeducted: inventoryDeducted ?? this.inventoryDeducted,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory OrderModel.fromMap(Map<String, dynamic> map, {String? id}) {
    final rawItems = map['items'] as List<dynamic>? ?? const [];
    return OrderModel(
      orderId: (map['order_id'] as String?) ?? id ?? '',
      orderNumber: (map['order_number'] as String?) ??
          ((map['order_id'] as String?) ?? id ?? '').toUpperCase(),
      customerId: (map['customer_id'] as String?) ?? '',
      customerName: (map['customer_name'] as String?) ?? 'Pelanggan',
      kasirId: (map['kasir_id'] as String?) ?? '',
      shiftId: (map['shift_id'] as String?) ?? '',
      branchId: ((map['branch_id'] as String?) ?? '').trim(),
      tipeOrder: OrderType.fromValue(map['tipe_order'] as String?),
      tipeLayanan: ServiceType.fromValue(map['tipe_layanan'] as String?),
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(OrderItem.fromMap)
          .toList(),
      subtotal: ((map['subtotal'] as num?) ?? 0).toDouble(),
      diskon: ((map['diskon'] as num?) ?? 0).toDouble(),
      pajak: ((map['pajak'] as num?) ?? 0).toDouble(),
      biayaLayanan: ((map['biaya_layanan'] as num?) ?? 0).toDouble(),
      pembulatan: ((map['pembulatan'] as num?) ?? 0).toDouble(),
      totalHarga: ((map['total_harga'] as num?) ?? 0).toDouble(),
      metodeBayar: PaymentMethod.fromValue(map['metode_bayar'] as String?),
      uangDiterima: ((map['uang_diterima'] as num?) ?? 0).toDouble(),
      kembalian: ((map['kembalian'] as num?) ?? 0).toDouble(),
      statusBayar: PaymentStatus.fromValue(map['status_bayar'] as String?),
      statusPesanan: OrderStatus.fromValue(map['status_pesanan'] as String?),
      promoId: map['promo_id'] as String?,
      promoName: map['promo_name'] as String?,
      catatan: (map['catatan'] as String?) ?? '',
      orderChannel: (map['order_channel'] as String?) ?? 'Direct',
      voidReason: map['void_reason'] as String?,
      voidAuthorizedBy: map['void_authorized_by'] as String?,
      cashTimeoutUntil: map['cash_timeout_until'] != null
          ? parseFirestoreDate(map['cash_timeout_until'])
          : null,
      inventoryDeducted: map.containsKey('inventory_deducted')
          ? ((map['inventory_deducted'] as bool?) ?? true)
          : true,
      createdAt: parseFirestoreDate(map['created_at']),
      updatedAt: map['updated_at'] != null
          ? parseFirestoreDate(map['updated_at'])
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'order_id': orderId,
      'order_number': orderNumber,
      'customer_id': customerId,
      'customer_name': customerName,
      'kasir_id': kasirId,
      'shift_id': shiftId,
      if (branchId.trim().isNotEmpty) 'branch_id': branchId.trim(),
      'tipe_order': tipeOrder.value,
      'tipe_layanan': tipeLayanan.value,
      'items': items.map((e) => e.toMap()).toList(),
      'subtotal': subtotal,
      'diskon': diskon,
      'pajak': pajak,
      'biaya_layanan': biayaLayanan,
      'pembulatan': pembulatan,
      'total_harga': totalHarga,
      'metode_bayar': metodeBayar.value,
      'uang_diterima': uangDiterima,
      'kembalian': kembalian,
      'status_bayar': statusBayar.value,
      'status_pesanan': statusPesanan.value,
      'promo_id': promoId,
      'promo_name': promoName,
      'catatan': catatan,
      'order_channel': orderChannel,
      'void_reason': voidReason,
      'void_authorized_by': voidAuthorizedBy,
      if (cashTimeoutUntil != null)
        'cash_timeout_until': Timestamp.fromDate(cashTimeoutUntil!),
      'inventory_deducted': inventoryDeducted,
      'created_at': Timestamp.fromDate(createdAt),
      'updated_at': Timestamp.fromDate(updatedAt ?? createdAt),
    };
  }
}
