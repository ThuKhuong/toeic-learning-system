import 'package:flutter/material.dart';

abstract final class ToeicColors {
  static const ink = Color(0xFF111827);
  static const muted = Color(0xFF4B5563);
  static const teal = Color(0xFF0F766E);
  static const mint = Color(0xFFF0FDFA);
  static const background = Color(0xFFF8FAFC);
  static const line = Color(0xFFE2E8F0);
  static const coral = Color(0xFFB45309);
  static const peach = Color(0xFFFEF3C7);
  static const blue = Color(0xFF0369A1);
  static const ice = Color(0xFFF0F9FF);
  static const error = Color(0xFFB91C1C);
}

ThemeData toeicTheme() {
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(6));
  final scheme = ColorScheme.fromSeed(seedColor: ToeicColors.teal).copyWith(
    primary: ToeicColors.teal,
    onPrimary: Colors.white,
    secondary: ToeicColors.ink,
    surface: Colors.white,
    surfaceTint: Colors.transparent,
    onSurface: ToeicColors.ink,
    onSurfaceVariant: ToeicColors.muted,
    outline: const Color(0xFFCBD5E1),
    outlineVariant: ToeicColors.line,
    error: ToeicColors.error,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: ToeicColors.background,
    fontFamily: 'Roboto',
    splashFactory: InkRipple.splashFactory,
    textTheme: const TextTheme(
      headlineLarge: TextStyle(
        fontSize: 22,
        height: 1.3,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.4,
        color: ToeicColors.ink,
      ),
      headlineMedium: TextStyle(
        fontSize: 19,
        height: 1.35,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
        color: ToeicColors.ink,
      ),
      headlineSmall: TextStyle(
        fontSize: 17,
        height: 1.35,
        fontWeight: FontWeight.w600,
        color: ToeicColors.ink,
      ),
      titleLarge: TextStyle(
        fontSize: 16,
        height: 1.4,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: ToeicColors.ink,
      ),
      titleMedium: TextStyle(
        fontSize: 15,
        height: 1.4,
        fontWeight: FontWeight.w600,
        color: ToeicColors.ink,
      ),
      titleSmall: TextStyle(
        fontSize: 13,
        height: 1.4,
        fontWeight: FontWeight.w600,
        color: ToeicColors.ink,
      ),
      bodyLarge: TextStyle(fontSize: 15, height: 1.55, color: ToeicColors.ink),
      bodyMedium: TextStyle(fontSize: 14, height: 1.5, color: ToeicColors.ink),
      bodySmall: TextStyle(fontSize: 12, height: 1.45, color: ToeicColors.muted),
      labelLarge: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: ToeicColors.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      toolbarHeight: 54,
      shape: Border(bottom: BorderSide(color: ToeicColors.line)),
      titleTextStyle: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: ToeicColors.ink,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: shape.copyWith(side: const BorderSide(color: ToeicColors.line)),
    ),
    dividerTheme: const DividerThemeData(
      color: ToeicColors.line,
      thickness: 1,
      space: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      labelStyle: const TextStyle(fontSize: 13, color: ToeicColors.muted),
      hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
      prefixIconColor: ToeicColors.muted,
      suffixIconColor: ToeicColors.muted,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: const BorderSide(color: ToeicColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: const BorderSide(color: ToeicColors.teal, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: const BorderSide(color: ToeicColors.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: const BorderSide(color: ToeicColors.error, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 42),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        elevation: 0,
        backgroundColor: ToeicColors.teal,
        foregroundColor: Colors.white,
        shadowColor: Colors.transparent,
        minimumSize: const Size(0, 42),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 40),
        foregroundColor: ToeicColors.ink,
        side: const BorderSide(color: Color(0xFFCBD5E1)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(40, 38),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: ToeicColors.muted,
        minimumSize: const Size(40, 40),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: ToeicColors.mint,
      height: 62,
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w400,
          color: states.contains(WidgetState.selected)
              ? ToeicColors.teal
              : ToeicColors.muted,
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      side: const BorderSide(color: ToeicColors.line),
      backgroundColor: Colors.white,
      selectedColor: ToeicColors.mint,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      labelStyle: const TextStyle(fontSize: 12, color: ToeicColors.ink),
      secondaryLabelStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: ToeicColors.teal,
      ),
      checkmarkColor: ToeicColors.teal,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 2,
      shape: shape,
      titleTextStyle: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: ToeicColors.ink,
      ),
      contentTextStyle: const TextStyle(
        fontSize: 14,
        height: 1.55,
        color: ToeicColors.muted,
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: ToeicColors.line,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: ToeicColors.muted,
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      titleTextStyle: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: ToeicColors.ink,
      ),
      subtitleTextStyle: TextStyle(
        fontSize: 12,
        height: 1.5,
        color: ToeicColors.muted,
      ),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: ToeicColors.teal,
      unselectedLabelColor: ToeicColors.muted,
      indicatorColor: ToeicColors.teal,
      dividerColor: ToeicColors.line,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: ToeicColors.teal,
      linearTrackColor: ToeicColors.line,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ToeicColors.ink,
      contentTextStyle: const TextStyle(fontSize: 13, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
  );
}
