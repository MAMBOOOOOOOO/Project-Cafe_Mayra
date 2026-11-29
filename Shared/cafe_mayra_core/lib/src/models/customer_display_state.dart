import 'package:cloud_firestore/cloud_firestore.dart';
import 'app_user.dart';
import 'order_model.dart';

class CustomerDisplayState {
  const CustomerDisplayState({
    this.items = const [],
    this.subtotal = 0,
    this.diskon = 0,
    this.pajak = 0,
    this.biayaLayanan = 0,
    this.pembulatan = 0,
    this.totalHarga = 0,
    this.promoName,
    this.orderNumber = '',
    this.customerName = 'Pelanggan',
    this.paymentMode = 'idle',
    this.qrisPayload = '',
    this.updatedAt,
  });

  final List<OrderItem> items;
  final double subtotal;
  final double diskon;
  final double pajak;
  final double biayaLayanan;
  final double pembulatan;
  final double totalHarga;
  final String? promoName;
  final String orderNumber;
  final String customerName;
  final String paymentMode; // idle, cart, qris, paid
  final String qrisPayload;
  final DateTime? updatedAt;

  factory CustomerDisplayState.fromMap(Map<String, dynamic> map) {
    final rawItems = map['items'] as List<dynamic>? ?? const [];
    return CustomerDisplayState(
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
      promoName: map['promo_name'] as String?,
      orderNumber: (map['order_number'] as String?) ?? '',
      customerName: (map['customer_name'] as String?) ?? 'Pelanggan',
      paymentMode: (map['payment_mode'] as String?) ?? 'idle',
      qrisPayload: (map['qris_payload'] as String?) ?? '',
      updatedAt: map['updated_at'] != null
          ? parseFirestoreDate(map['updated_at'])
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'items': items.map((e) => e.toMap()).toList(),
      'subtotal': subtotal,
      'diskon': diskon,
      'pajak': pajak,
      'biaya_layanan': biayaLayanan,
      'pembulatan': pembulatan,
      'total_harga': totalHarga,
      'promo_name': promoName,
      'order_number': orderNumber,
      'customer_name': customerName,
      'payment_mode': paymentMode,
      'qris_payload': qrisPayload,
      'updated_at': Timestamp.fromDate(updatedAt ?? DateTime.now()),
    };
  }
}
