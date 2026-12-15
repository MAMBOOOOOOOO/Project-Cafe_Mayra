import 'package:flutter/services.dart';

/// Shared strict input formatters, parsers, and validators for both
/// Employees POS and Customer apps.
class InputValidators {
  InputValidators._();

  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
  );

  static final RegExp _lettersRegex = RegExp(r'[A-Za-z]');

  /// Integer-only formatter (digits `0-9` only, e.g. Rupiah price/cash).
  static List<TextInputFormatter> integerOnly({int maxDigits = 10}) => [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(maxDigits),
      ];

  /// Non-negative decimal formatter accepting digits and at most ONE `.` or `,`.
  static List<TextInputFormatter> unsignedDecimal({int maxLength = 12}) => [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        const _SingleDecimalFormatter(allowNegative: false),
        LengthLimitingTextInputFormatter(maxLength),
      ];

  /// Signed decimal formatter accepting optional leading `-`, digits, and at
  /// most ONE `.` or `,` (e.g. stock opname +/-).
  static List<TextInputFormatter> signedDecimal({int maxLength = 12}) => [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,-]')),
        const _SingleDecimalFormatter(allowNegative: true),
        LengthLimitingTextInputFormatter(maxLength),
      ];

  /// Phone / WhatsApp formatter allowing only digits, `+`, `-`, and spaces.
  static List<TextInputFormatter> phone({int maxLength = 18}) => [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-\s]')),
        LengthLimitingTextInputFormatter(maxLength),
      ];

  /// Bank account number formatter allowing digits, `-`, and spaces.
  static List<TextInputFormatter> bankAccount({int maxLength = 24}) => [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9\-\s]')),
        LengthLimitingTextInputFormatter(maxLength),
      ];

  /// Simple character length cap for free-text inputs.
  static List<TextInputFormatter> maxLength(int max) => [
        LengthLimitingTextInputFormatter(max),
      ];

  /// Parses a decimal string (supporting both `,` and `.`) and returns `null`
  /// for empty, non-numeric, `NaN`, or `Infinity` inputs.
  static double? parseDecimal(String raw) {
    final clean = raw.trim().replaceAll(',', '.');
    if (clean.isEmpty) return null;
    final parsed = double.tryParse(clean);
    if (parsed == null || !parsed.isFinite) return null;
    return parsed;
  }

  /// Parses a non-negative Rupiah integer/amount string, rejecting `NaN`,
  /// `Infinity`, negative values, or ambiguous decimal/letter strings.
  static double? parseRupiah(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty || !RegExp(r'^\d+$').hasMatch(clean)) return null;
    final parsed = double.tryParse(clean);
    if (parsed == null || !parsed.isFinite || parsed < 0) return null;
    return parsed;
  }

  static bool isValidEmail(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty || clean.length > 120) return false;
    return _emailRegex.hasMatch(clean);
  }

  static String? validateEmail(
    String? raw, {
    bool required = true,
    String label = 'Email',
  }) {
    final clean = (raw ?? '').trim();
    if (clean.isEmpty) {
      return required ? '$label wajib diisi.' : null;
    }
    if (clean.length > 120) {
      return '$label maksimal 120 karakter.';
    }
    if (!_emailRegex.hasMatch(clean)) {
      return 'Format $label tidak valid (contoh: nama@email.com).';
    }
    return null;
  }

  static String? validatePhone(
    String? raw, {
    bool required = true,
    String label = 'Nomor Telepon',
  }) {
    final clean = (raw ?? '').trim();
    if (clean.isEmpty) {
      return required ? '$label wajib diisi.' : null;
    }
    if (_lettersRegex.hasMatch(clean)) {
      return '$label tidak boleh mengandung huruf.';
    }
    final digits = clean.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 9 || digits.length > 15) {
      return '$label harus terdiri dari 9–15 digit angka.';
    }
    return null;
  }

  static String? validateText(
    String? raw, {
    required String label,
    int minLength = 2,
    int maxLength = 80,
    bool required = true,
  }) {
    final clean = (raw ?? '').trim();
    if (clean.isEmpty) {
      return required ? '$label wajib diisi.' : null;
    }
    if (clean.length < minLength) {
      return '$label minimal $minLength karakter.';
    }
    if (clean.length > maxLength) {
      return '$label maksimal $maxLength karakter.';
    }
    return null;
  }

  static String? validatePercent(
    String? raw, {
    required String label,
  }) {
    final clean = (raw ?? '').trim();
    if (clean.isEmpty) return null;
    final parsed = parseDecimal(clean);
    if (parsed == null) {
      return '$label harus berupa angka yang valid.';
    }
    if (parsed < 0 || parsed > 100) {
      return '$label harus di antara 0% sampai 100%.';
    }
    return null;
  }

  static String? validateUrl(
    String? raw, {
    required String label,
    bool required = false,
  }) {
    final clean = (raw ?? '').trim();
    if (clean.isEmpty) {
      return required ? '$label wajib diisi.' : null;
    }
    final uri = Uri.tryParse(clean);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.trim().isEmpty) {
      return '$label harus berupa URL http:// atau https:// yang valid.';
    }
    return null;
  }
}

class _SingleDecimalFormatter extends TextInputFormatter {
  const _SingleDecimalFormatter({required this.allowNegative});

  final bool allowNegative;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.isEmpty) return newValue;

    // Only allow `-` at index 0 when negative numbers are permitted.
    final minusCount = '-'.allMatches(text).length;
    if (minusCount > 0) {
      if (!allowNegative || minusCount > 1 || !text.startsWith('-')) {
        return oldValue;
      }
    }

    // Allow at most ONE decimal separator (`.` or `,`).
    final sepCount = RegExp(r'[.,]').allMatches(text).length;
    if (sepCount > 1) {
      return oldValue;
    }

    return newValue;
  }
}
