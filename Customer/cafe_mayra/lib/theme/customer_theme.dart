import 'package:flutter/material.dart';

class CustomerColors {
  static const cream = Color(0xFFFAF6F1);
  static const surface = Color(0xFFFFFFFF);
  static const softLatte = Color(0xFFF1E8DD);
  static const espresso = Color(0xFF3E2723);
  static const espressoDark = Color(0xFF261714);
  static const caramel = Color(0xFFC67C4E);
  static const sage = Color(0xFF2E7D32);
  static const amber = Color(0xFFD97706);
  static const danger = Color(0xFFB91C1C);
  static const mutedText = Color(0xFF6D5E57);
  static const border = Color(0xFFE6DDD3);
}

ThemeData buildCustomerTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: CustomerColors.caramel,
    primary: CustomerColors.espresso,
    secondary: CustomerColors.caramel,
    surface: CustomerColors.surface,
    error: CustomerColors.danger,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: CustomerColors.cream,
    appBarTheme: const AppBarTheme(
      backgroundColor: CustomerColors.cream,
      foregroundColor: CustomerColors.espresso,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: CustomerColors.espresso,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
    cardTheme: CardThemeData(
      color: CustomerColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: CustomerColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: CustomerColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: CustomerColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: CustomerColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: CustomerColors.caramel, width: 1.6),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: CustomerColors.espresso,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
  );
}
