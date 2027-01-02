import 'package:flutter/material.dart';

class CustomerColors {
  static const cream = Color(0xFFF8F4EC);
  static const surface = Color(0xFFFFFFFF);
  static const softLatte = Color(0xFFF3EBE1);
  static const activePill = Color(0xFFFDF0E4);
  static const espresso = Color(0xFF2D1E16);
  static const espressoDark = Color(0xFF1E130D);
  static const caramel = Color(0xFFBA6E38);
  static const sage = Color(0xFF397A4B);
  static const amber = Color(0xFFD97706);
  static const danger = Color(0xFFB91C1C);
  static const mutedText = Color(0xFF72645B);
  static const border = Color(0xFFE7DDD0);
  static const dot = Color(0xFFE2D6C7);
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
    fontFamily: 'Roboto',
    colorScheme: scheme,
    scaffoldBackgroundColor: CustomerColors.cream,
    dividerTheme: const DividerThemeData(
      color: CustomerColors.border,
      thickness: 1,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: CustomerColors.surface,
      foregroundColor: CustomerColors.espresso,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: CustomerColors.espresso,
        fontSize: 19,
        fontWeight: FontWeight.w700,
      ),
    ),
    cardTheme: CardThemeData(
      color: CustomerColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: CustomerColors.border),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: CustomerColors.surface,
      selectedColor: CustomerColors.espresso,
      secondarySelectedColor: CustomerColors.espresso,
      color: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return CustomerColors.espresso;
        }
        return CustomerColors.surface;
      }),
      showCheckmark: false,
      shape: const StadiumBorder(),
      side: WidgetStateBorderSide.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return const BorderSide(color: CustomerColors.espresso);
        }
        return const BorderSide(color: CustomerColors.border);
      }),
      labelStyle: WidgetStateTextStyle.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          color: selected ? Colors.white : CustomerColors.espresso,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          fontSize: 12.5,
        );
      }),
      secondaryLabelStyle: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w700,
        fontSize: 12.5,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: CustomerColors.surface,
      errorMaxLines: 2,
      errorStyle: const TextStyle(
        fontSize: 12,
        height: 1.3,
        color: CustomerColors.danger,
        fontWeight: FontWeight.w500,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: CustomerColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: CustomerColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: CustomerColors.caramel, width: 1.5),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: CustomerColors.surface,
        foregroundColor: CustomerColors.espresso,
        side: const BorderSide(color: CustomerColors.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: CustomerColors.caramel,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: CustomerColors.surface,
        foregroundColor: CustomerColors.espresso,
        selectedBackgroundColor: CustomerColors.espresso,
        selectedForegroundColor: Colors.white,
        side: const BorderSide(color: CustomerColors.border),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: CustomerColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
    ),
  );
}
