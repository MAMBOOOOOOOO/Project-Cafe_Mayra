import 'package:flutter/material.dart';

class PosColors {
  static const canvas = Color(0xFFF8F4EC);
  static const surface = Color(0xFFFFFFFF);
  static const sidebar = Color(0xFFFFFFFF);
  static const sidebarActive = Color(0xFFFDF0E4);
  static const espresso = Color(0xFF2D1E16);
  static const caramel = Color(0xFFBA6E38);
  static const softCream = Color(0xFFF3EBE1);
  static const sage = Color(0xFF397A4B);
  static const amber = Color(0xFFD97706);
  static const danger = Color(0xFFB91C1C);
  static const info = Color(0xFF1D4ED8);
  static const mutedText = Color(0xFF72645B);
  static const border = Color(0xFFE7DDD0);
  static const dot = Color(0xFFE2D6C7);
}

ThemeData buildPosTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: PosColors.caramel,
    primary: PosColors.espresso,
    secondary: PosColors.caramel,
    surface: PosColors.surface,
    error: PosColors.danger,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: PosColors.canvas,
    dividerTheme: const DividerThemeData(
      color: PosColors.border,
      thickness: 1,
    ),
    cardTheme: CardThemeData(
      color: PosColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: PosColors.border),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: PosColors.surface,
      selectedColor: PosColors.espresso,
      secondarySelectedColor: PosColors.espresso,
      showCheckmark: false,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: PosColors.border),
      ),
      side: const BorderSide(color: PosColors.border),
      labelStyle: const TextStyle(
        color: PosColors.espresso,
        fontWeight: FontWeight.w600,
        fontSize: 12.5,
      ),
      secondaryLabelStyle: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w700,
        fontSize: 12.5,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: PosColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PosColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PosColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PosColors.caramel, width: 1.5),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: PosColors.surface,
        foregroundColor: PosColors.espresso,
        side: const BorderSide(color: PosColors.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: PosColors.caramel,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: PosColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
    ),
  );
}
