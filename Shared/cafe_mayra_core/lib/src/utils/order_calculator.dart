import '../models/cafe_settings.dart';
import '../models/order_model.dart';

class OrderTotals {
  const OrderTotals({
    required this.subtotal,
    required this.diskon,
    required this.pajak,
    required this.biayaLayanan,
    required this.totalHarga,
  });

  final double subtotal;
  final double diskon;
  final double pajak;
  final double biayaLayanan;
  final double totalHarga;
}

class OrderCalculator {
  static OrderTotals calculateTotals({
    required List<OrderItem> items,
    required CafeSettings settings,
    double diskon = 0,
  }) {
    final subtotal = items.fold<double>(0, (sum, item) => sum + item.subtotal);
    final safeDiskon = diskon.clamp(0, subtotal).toDouble();
    final afterDiscount = (subtotal - safeDiskon).clamp(0, double.infinity);
    final pajak = (afterDiscount * (settings.pajakPersen / 100)).roundToDouble();
    final service =
        (afterDiscount * (settings.servicePersen / 100)).roundToDouble();
    final totalHarga = afterDiscount + pajak + service;

    return OrderTotals(
      subtotal: subtotal,
      diskon: safeDiskon,
      pajak: pajak,
      biayaLayanan: service,
      totalHarga: totalHarga,
    );
  }

  static double calculateRawChange({
    required double totalHarga,
    required double uangDiterima,
  }) {
    if (uangDiterima <= totalHarga) return 0;
    return uangDiterima - totalHarga;
  }

  /// Calculates customer change, rounded UP to the next Rp 500 multiple by
  /// default so cashiers do not need small coins below Rp 500.
  static double calculateChange({
    required double totalHarga,
    required double uangDiterima,
    bool roundTo500 = true,
  }) {
    final raw = calculateRawChange(
      totalHarga: totalHarga,
      uangDiterima: uangDiterima,
    );
    if (!roundTo500 || raw == 0) return raw;
    return (raw / 500).ceil() * 500.0;
  }

  /// Rounds cash bill to nearest [step] (default Rp 500) because small coins
  /// (< Rp 500) rarely circulate in physical cash payments.
  static double roundCashTotal(double totalHarga, {int step = 500}) {
    if (totalHarga <= 0) return 0;
    final rounded = (totalHarga / step).round() * step.toDouble();
    if (rounded <= 0) return step.toDouble();
    return rounded;
  }

  /// Returns up to 5 ascending cash denominations >= [cashTotal] for quick
  /// cashier tap buttons (first item is always exact cash total).
  static List<int> smartCashSuggestions(double cashTotal) {
    final target = cashTotal.round();
    if (target <= 0) return const [20000, 50000, 100000];
    final suggestions = <int>{target};

    int ceilTo(int step) => ((target + step - 1) ~/ step) * step;

    final next1k = ceilTo(1000);
    if (next1k > target && next1k - target <= 1000) {
      suggestions.add(next1k);
    }
    final next5k = ceilTo(5000);
    if (next5k > target) suggestions.add(next5k);
    final next10k = ceilTo(10000);
    if (next10k > target) suggestions.add(next10k);

    for (final note in const [
      10000,
      20000,
      50000,
      100000,
      200000,
      500000,
    ]) {
      if (note > target) {
        suggestions.add(note);
      }
    }

    final sorted = suggestions.toList()..sort();
    return sorted.take(5).toList();
  }

  static String generateOrderNumber([DateTime? now, int dailyQueue = 1]) {
    final dt = now ?? DateTime.now();
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final y = dt.year.toString().padLeft(4, '0');
    final seq = dailyQueue < 1 ? 1 : dailyQueue;
    final queueStr = seq.toString().padLeft(3, '0');
    return 'TRX-$d$m-$y-$queueStr';
  }

  static String buildQrisPayload({
    required String merchantId,
    required String orderNumber,
    required double totalHarga,
  }) {
    final amount = totalHarga.round();
    return 'QRIS|$merchantId|REF:$orderNumber|AMT:$amount|CUR:IDR';
  }
}
