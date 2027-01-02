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
    fontFamily: 'Roboto',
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
      color: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return PosColors.espresso;
        }
        return PosColors.surface;
      }),
      showCheckmark: false,
      checkmarkColor: Colors.white,
      shape: const StadiumBorder(),
      side: WidgetStateBorderSide.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return const BorderSide(color: PosColors.espresso);
        }
        return const BorderSide(color: PosColors.border);
      }),
      labelStyle: WidgetStateTextStyle.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          color: selected ? Colors.white : PosColors.espresso,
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
      fillColor: PosColors.surface,
      errorMaxLines: 2,
      errorStyle: const TextStyle(
        fontSize: 12,
        height: 1.3,
        color: PosColors.danger,
        fontWeight: FontWeight.w500,
      ),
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
        minimumSize: const Size(0, 42),
        side: const BorderSide(color: PosColors.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: PosColors.caramel,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 42),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: PosColors.surface,
        foregroundColor: PosColors.espresso,
        selectedBackgroundColor: PosColors.espresso,
        selectedForegroundColor: Colors.white,
        side: const BorderSide(color: PosColors.border),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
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
