import 'package:intl/intl.dart';

class CurrencyFormatter {
  static final NumberFormat _idrFormat = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  static String formatIdr(num value) => _idrFormat.format(value.round());

  static String formatNumber(num value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(1);
  }
}

class DateFormatter {
  static String dateTime(DateTime dt) =>
      DateFormat('dd/MM/yyyy HH:mm').format(dt);

  static String timeOnly(DateTime dt) => DateFormat('HH:mm').format(dt);

  static String dateOnly(DateTime dt) =>
      DateFormat('dd MMM yyyy').format(dt);

  static String fileTimestamp(DateTime dt) =>
      DateFormat('yyyyMMdd_HHmm').format(dt);
}
