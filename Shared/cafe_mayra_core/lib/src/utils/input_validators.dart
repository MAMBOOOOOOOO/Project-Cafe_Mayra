import 'package:flutter/services.dart';

/// Shared strict input formatters, parsers, and validators for both
/// Employees POS and Customer apps.
class InputValidators {
  InputValidators._();

  /// Strict email format: `namaPenggunaEmail@DomainEmail.ExtensionDomain`
  /// (requires `@`, valid domain labels, and a TLD extension of at least 2 letters).
  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9](?:[A-Za-z0-9._%+-]*[A-Za-z0-9])?@[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)*\.[A-Za-z]{2,}$',
  );

  static final RegExp _lettersRegex = RegExp(r'[A-Za-z]');

  /// Matches Unicode emoticons, emojis, pictographs, regional flags,
  /// keycap combiners, ZWJ sequences, and emoji variation selectors.
  static final RegExp _emojiRegex = RegExp(
    r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2300}-\u{23FF}\u{2B00}-\u{2BFF}\u{1F1E6}-\u{1F1FF}\u{FE0E}\u{FE0F}\u{200D}\u{20E3}\u{E0020}-\u{E007F}]',
    unicode: true,
  );

  /// Matches HTML angle brackets and invisible ASCII control characters
  /// (excluding standard newline/tab) to prevent XSS/markup injection.
  static final RegExp _unsafeMarkupOrControlRegex = RegExp(
    r'[<>]|[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]',
  );

  /// Combined banned pattern for free-text formatters (emoji + `<`/`>` + control chars).
  static final RegExp _bannedGlobalCharsRegex = RegExp(
    r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2300}-\u{23FF}\u{2B00}-\u{2BFF}\u{1F1E6}-\u{1F1FF}\u{FE0E}\u{FE0F}\u{200D}\u{20E3}\u{E0020}-\u{E007F}<>\x00-\x08\x0B\x0C\x0E-\x1F\x7F]',
    unicode: true,
  );

  static final RegExp _personNameValidFullRegex =
      RegExp(r"^[A-Za-z0-9\s.'\-]+$");
  static final RegExp _personNameDisallowedRegex =
      RegExp(r"[^A-Za-z0-9\s.'\-]");
  static final RegExp _searchValidFullRegex = RegExp(r'^[A-Za-z0-9 ]+$');
  static final RegExp _searchDisallowedRegex = RegExp(r'[^A-Za-z0-9 ]');
  static final RegExp _loginAllowedFullRegex = RegExp(r'^[A-Za-z0-9@.]+$');
  static final RegExp _loginDisallowedRegex = RegExp(r'[^A-Za-z0-9@.]');
  static final RegExp _strictLoginEmailRegex = RegExp(
    r'^[A-Za-z0-9]+(?:\.[A-Za-z0-9]+)*@[A-Za-z0-9]+(?:\.[A-Za-z0-9]+)*\.[A-Za-z]{2,}$',
  );
  static final RegExp _qrisValidFullRegex = RegExp(r'^[A-Za-z0-9._\-]+$');
  static final RegExp _qrisDisallowedRegex = RegExp(r'[^A-Za-z0-9._\-]');
  static final RegExp _repeatedDigitsRegex = RegExp(r'^(\d)\1+$');

  /// Returns `true` when [raw] contains any Unicode emoticon / emoji character.
  static bool containsEmoji(String? raw) {
    if (raw == null || raw.isEmpty) return false;
    return _emojiRegex.hasMatch(raw);
  }

  /// Returns `true` when [raw] contains HTML angle brackets or control characters.
  static bool containsUnsafeMarkup(String? raw) {
    if (raw == null || raw.isEmpty) return false;
    return _unsafeMarkupOrControlRegex.hasMatch(raw);
  }

  /// Removes all Unicode emoticons / emojis from [raw].
  static String stripEmoji(String raw) => raw.replaceAll(_emojiRegex, '');

  /// Collapses consecutive spaces into a single space and trims ends.
  static String normalizeSpaces(String raw) =>
      raw.trim().replaceAll(RegExp(r'[ \t]{2,}'), ' ');

  /// Global string sanitizer: strips emoticons / emojis, `<`/`>`, control chars,
  /// collapses repeated spaces, and trims whitespace.
  static String sanitizeText(String? raw) {
    if (raw == null) return '';
    return normalizeSpaces(raw.replaceAll(_bannedGlobalCharsRegex, ''));
  }

  /// Global formatter blocking emoticons / emojis and unsafe control/markup chars
  /// without disturbing IME composing regions or Backspace/Delete events.
  static const TextInputFormatter noEmojiFormatter =
      _NoEmojiTextInputFormatter();

  /// Person / nickname / staff / account-holder formatter allowing letters,
  /// digits, spaces, `.`, `'`, and `-` only (no emoji or markup symbols).
  static List<TextInputFormatter> personName({int maxLength = 50}) => [
        _SafeAllowPatternFormatter(
          validFullPattern: _personNameValidFullRegex,
          disallowedPattern: _personNameDisallowedRegex,
        ),
        _SafeLengthLimitingFormatter(maxLength),
      ];

  /// Search bar formatter: letters, digits, and spaces ONLY (zero symbols/emoji).
  static List<TextInputFormatter> searchQuery({int maxLength = 80}) => [
        _SafeAllowPatternFormatter(
          validFullPattern: _searchValidFullRegex,
          disallowedPattern: _searchDisallowedRegex,
        ),
        _SafeLengthLimitingFormatter(maxLength),
      ];

  /// Login Email formatter: letters, digits, and ONLY `@` and `.` symbols.
  static List<TextInputFormatter> loginEmail({int maxLength = 50}) => [
        _SafeAllowPatternFormatter(
          validFullPattern: _loginAllowedFullRegex,
          disallowedPattern: _loginDisallowedRegex,
        ),
        _SafeLengthLimitingFormatter(maxLength),
      ];

  /// Login Password formatter: letters, digits, and ONLY `@` and `.` symbols.
  static List<TextInputFormatter> loginPassword({int maxLength = 255}) => [
        _SafeAllowPatternFormatter(
          validFullPattern: _loginAllowedFullRegex,
          disallowedPattern: _loginDisallowedRegex,
        ),
        _SafeLengthLimitingFormatter(maxLength),
      ];

  /// QRIS Merchant ID formatter allowing alphanumeric, `.`, `_`, `-` (no spaces/emoji).
  static List<TextInputFormatter> qrisMerchantId({int maxLength = 64}) => [
        _SafeAllowPatternFormatter(
          validFullPattern: _qrisValidFullRegex,
          disallowedPattern: _qrisDisallowedRegex,
        ),
        _SafeLengthLimitingFormatter(maxLength),
      ];

  /// Integer-only formatter (digits `0-9` only, e.g. Rupiah price/cash).
  static List<TextInputFormatter> integerOnly({int maxDigits = 10}) => [
        _SafeAllowPatternFormatter(
          validFullPattern: RegExp(r'^[0-9]+$'),
          disallowedPattern: RegExp(r'[^0-9]'),
        ),
        _SafeLengthLimitingFormatter(maxDigits),
      ];

  /// Non-negative decimal formatter accepting digits and at most ONE `.` or `,`.
  static List<TextInputFormatter> unsignedDecimal({int maxLength = 12}) => [
        _SafeAllowPatternFormatter(
          validFullPattern: RegExp(r'^[0-9.,]+$'),
          disallowedPattern: RegExp(r'[^0-9.,]'),
        ),
        const _SingleDecimalFormatter(allowNegative: false),
        _SafeLengthLimitingFormatter(maxLength),
      ];

  /// Signed decimal formatter accepting optional leading `-`, digits, and at
  /// most ONE `.` or `,` (e.g. stock opname +/-).
  static List<TextInputFormatter> signedDecimal({int maxLength = 12}) => [
        _SafeAllowPatternFormatter(
          validFullPattern: RegExp(r'^[0-9.,-]+$'),
          disallowedPattern: RegExp(r'[^0-9.,-]'),
        ),
        const _SingleDecimalFormatter(allowNegative: true),
        _SafeLengthLimitingFormatter(maxLength),
      ];

  /// Phone / WhatsApp formatter allowing only digits, `+`, `-`, and spaces.
  static List<TextInputFormatter> phone({int maxLength = 18}) => [
        _SafeAllowPatternFormatter(
          validFullPattern: RegExp(r'^[0-9+\-\s]+$'),
          disallowedPattern: RegExp(r'[^0-9+\-\s]'),
        ),
        _SafeLengthLimitingFormatter(maxLength),
      ];

  /// Bank account number formatter allowing digits, `-`, and spaces.
  static List<TextInputFormatter> bankAccount({int maxLength = 24}) => [
        _SafeAllowPatternFormatter(
          validFullPattern: RegExp(r'^[0-9\-\s]+$'),
          disallowedPattern: RegExp(r'[^0-9\-\s]'),
        ),
        _SafeLengthLimitingFormatter(maxLength),
      ];

  /// Character length cap for free-text inputs with global no-emoji protection.
  static List<TextInputFormatter> maxLength(int max) => [
        noEmojiFormatter,
        _SafeLengthLimitingFormatter(max),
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

  /// Strict validator for Login Email forms: ONLY letters, digits, `@`, and `.`,
  /// max [maxLength] chars, trimmed, no emoji, valid email format.
  static String? validateLoginEmail(
    String? raw, {
    bool required = true,
    int maxLength = 50,
    String label = 'Email',
  }) {
    final clean = (raw ?? '').trim();
    if (clean.isEmpty) {
      return required ? '$label wajib diisi.' : null;
    }
    if (containsEmoji(clean)) {
      return '$label tidak boleh mengandung emoji.';
    }
    if (clean.length > maxLength) {
      return '$label maksimal $maxLength karakter.';
    }
    if (!_loginAllowedFullRegex.hasMatch(clean)) {
      return '$label hanya boleh berisi huruf, angka, @, dan titik (.).';
    }
    if (clean.contains('..') || !_strictLoginEmailRegex.hasMatch(clean)) {
      return 'Masukkan alamat email yang valid (contoh: nama@email.com).';
    }
    return null;
  }

  /// Strict validator for Login Password forms: ONLY letters, digits, `@`, and `.`,
  /// min [minLength]..max [maxLength] chars, trimmed, no emoji.
  static String? validateLoginPassword(
    String? raw, {
    int minLength = 6,
    int maxLength = 255,
    bool required = true,
    String label = 'Kata Sandi',
  }) {
    final clean = (raw ?? '').trim();
    if (clean.isEmpty) {
      return required ? '$label wajib diisi.' : null;
    }
    if (containsEmoji(clean)) {
      return '$label tidak boleh mengandung emoji.';
    }
    if (!_loginAllowedFullRegex.hasMatch(clean)) {
      return '$label hanya boleh berisi huruf, angka, @, dan titik (.).';
    }
    if (clean.length < minLength) {
      return '$label minimal $minLength karakter.';
    }
    if (clean.length > maxLength) {
      return '$label maksimal $maxLength karakter.';
    }
    return null;
  }

  static String? validateEmail(
    String? raw, {
    bool required = true,
    int maxLength = 50,
    String label = 'Email',
  }) {
    final clean = (raw ?? '').trim();
    if (clean.isEmpty) {
      return required ? '$label wajib diisi.' : null;
    }
    if (containsEmoji(clean)) {
      return '$label tidak boleh mengandung emoji.';
    }
    if (containsUnsafeMarkup(clean)) {
      return '$label mengandung karakter yang tidak diizinkan.';
    }
    if (clean.length > maxLength) {
      return '$label maksimal $maxLength karakter.';
    }
    if (clean.contains('..') || !_emailRegex.hasMatch(clean)) {
      return 'Masukkan alamat email yang valid (contoh: nama@email.com).';
    }
    return null;
  }

  static String? validatePassword(
    String? raw, {
    int minLength = 6,
    int maxLength = 255,
    bool required = true,
    String label = 'Kata Sandi',
  }) {
    final clean = (raw ?? '').trim();
    if (clean.isEmpty) {
      return required ? '$label wajib diisi.' : null;
    }
    if (containsEmoji(clean)) {
      return '$label tidak boleh mengandung emoji.';
    }
    if (containsUnsafeMarkup(clean)) {
      return '$label mengandung karakter yang tidak diizinkan.';
    }
    if (clean.length < minLength) {
      return '$label minimal $minLength karakter.';
    }
    if (clean.length > maxLength) {
      return '$label maksimal $maxLength karakter.';
    }
    return null;
  }

  static String? validatePersonName(
    String? raw, {
    String label = 'Nama',
    int minLength = 2,
    int maxLength = 50,
    bool required = true,
  }) {
    final clean = normalizeSpaces(raw ?? '');
    if (clean.isEmpty) {
      return required ? '$label wajib diisi.' : null;
    }
    if (containsEmoji(clean)) {
      return '$label tidak boleh mengandung emoji.';
    }
    if (!_personNameValidFullRegex.hasMatch(clean)) {
      return '$label hanya boleh berisi huruf, angka, dan tanda baca standar.';
    }
    if (clean.length < minLength) {
      return '$label minimal $minLength karakter.';
    }
    if (clean.length > maxLength) {
      return '$label maksimal $maxLength karakter.';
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
    if (containsEmoji(clean)) {
      return '$label tidak boleh mengandung emoji.';
    }
    if (_lettersRegex.hasMatch(clean)) {
      return '$label hanya boleh berisi angka.';
    }
    final digits = clean.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 9 || digits.length > 15) {
      return '$label harus terdiri dari 9–15 digit.';
    }
    if (_repeatedDigitsRegex.hasMatch(digits)) {
      return 'Masukkan $label yang valid.';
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
    final clean = normalizeSpaces(raw ?? '');
    if (clean.isEmpty) {
      return required ? '$label wajib diisi.' : null;
    }
    if (containsEmoji(clean)) {
      return '$label tidak boleh mengandung emoji.';
    }
    if (containsUnsafeMarkup(clean)) {
      return '$label mengandung karakter yang tidak diizinkan.';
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
    if (containsEmoji(clean)) {
      return '$label tidak boleh mengandung emoji.';
    }
    final normalized = clean.replaceAll(',', '.');
    final dotIdx = normalized.indexOf('.');
    if (dotIdx >= 0 && normalized.length - dotIdx - 1 > 2) {
      return '$label maksimal 2 angka di belakang koma.';
    }
    final parsed = parseDecimal(clean);
    if (parsed == null) {
      return 'Masukkan angka $label yang valid.';
    }
    if (parsed < 0 || parsed > 100) {
      return '$label harus antara 0% hingga 100%.';
    }
    return null;
  }

  static String? validateUrl(
    String? raw, {
    required String label,
    int maxLength = 255,
    bool required = false,
  }) {
    final clean = (raw ?? '').trim();
    if (clean.isEmpty) {
      return required ? '$label wajib diisi.' : null;
    }
    if (containsEmoji(clean)) {
      return '$label tidak boleh mengandung emoji.';
    }
    if (containsUnsafeMarkup(clean) || clean.contains(RegExp(r'\s'))) {
      return 'Masukkan $label yang valid tanpa spasi.';
    }
    if (clean.length > maxLength) {
      return '$label maksimal $maxLength karakter.';
    }
    final uri = Uri.tryParse(clean);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.trim().isEmpty) {
      return 'Masukkan URL valid yang diawali http:// atau https://.';
    }
    return null;
  }
}

/// Clears IME composing underlines on Latin/ASCII text so Flutter Web
/// (Windows Emoji Picker `Win+.` or Android Gboard) never freezes an
/// undeletable 2-character underline at `0..2`.
TextEditingValue _clearStuckComposing(TextEditingValue value) {
  final c = value.composing;
  if (!c.isValid || c.isCollapsed) return value;
  return value.copyWith(composing: TextRange.empty);
}

class _NoEmojiTextInputFormatter extends TextInputFormatter {
  const _NoEmojiTextInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty ||
        !InputValidators._bannedGlobalCharsRegex.hasMatch(newValue.text)) {
      return _clearStuckComposing(newValue);
    }
    final cleaned =
        newValue.text.replaceAll(InputValidators._bannedGlobalCharsRegex, '');
    final base = newValue.selection.baseOffset;
    if (base < 0) {
      return TextEditingValue(text: cleaned);
    }
    final safeBase = base.clamp(0, newValue.text.length);
    final cleanedPrefixLen = newValue.text
        .substring(0, safeBase)
        .replaceAll(InputValidators._bannedGlobalCharsRegex, '')
        .length;
    return TextEditingValue(
      text: cleaned,
      selection: TextSelection.collapsed(
        offset: cleanedPrefixLen.clamp(0, cleaned.length),
      ),
    );
  }
}

class _SafeAllowPatternFormatter extends TextInputFormatter {
  const _SafeAllowPatternFormatter({
    required this.validFullPattern,
    required this.disallowedPattern,
  });

  final RegExp validFullPattern;
  final RegExp disallowedPattern;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty || validFullPattern.hasMatch(newValue.text)) {
      return _clearStuckComposing(newValue);
    }
    final cleaned = newValue.text.replaceAll(disallowedPattern, '');
    final base = newValue.selection.baseOffset;
    if (base < 0) {
      return TextEditingValue(text: cleaned);
    }
    final safeBase = base.clamp(0, newValue.text.length);
    final cleanedPrefixLen = newValue.text
        .substring(0, safeBase)
        .replaceAll(disallowedPattern, '')
        .length;
    return TextEditingValue(
      text: cleaned,
      selection: TextSelection.collapsed(
        offset: cleanedPrefixLen.clamp(0, cleaned.length),
      ),
    );
  }
}

class _SafeLengthLimitingFormatter extends TextInputFormatter {
  _SafeLengthLimitingFormatter(this.maxLength)
      : _delegate = LengthLimitingTextInputFormatter(
          maxLength,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
        );

  final int maxLength;
  final LengthLimitingTextInputFormatter _delegate;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty ||
        newValue.text.length <= oldValue.text.length ||
        newValue.text.length <= maxLength) {
      return _clearStuckComposing(newValue);
    }
    return _delegate.formatEditUpdate(oldValue, newValue);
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
    if (text.isEmpty || text.length < oldValue.text.length) return newValue;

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
