import 'package:flutter/material.dart';

/// Unified Joraa Emerald Medical Palette (Light + Deep Emerald Dark) with Tajawal font
class AppPalette {
  AppPalette._();

  // Signature Joraa Emerald Brand Colors
  static const Color primary = Color(0xFF0D7C66);
  static const Color primaryDark = Color(0xFF085445);
  static const Color primaryLight = Color(0xFF18987F);
  static const Color primaryContainer = Color(0xFFE0F4EE);
  static const Color secondary = Color(0xFF41B3A2);

  // Backwards-compatible aliases mapped to Joraa Emerald
  static const Color primaryBlue = primary;
  static const Color primaryDeep = primaryDark;

  // Joraa Light Palette (exact JoraaColors)
  static const Color lightBg = Color(0xFFF4F9F8);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceAlt = Color(0xFFEBF5F2);
  static const Color lightBorder = Color(0xFFDDEAE6);
  static const Color lightNavBg = Color(0xFFFFFFFF);
  static const Color lightNavIndicator = Color(0xFFE0F4EE);
  static const Color lightText = Color(0xFF102A24);
  static const Color lightMuted = Color(0xFF56706A);
  static const Color lightCompanyBg = Color(0xFFE0F4EE);
  static const Color lightCompanyText = Color(0xFF085445);

  // Matching Deep Emerald Dark Palette
  static const Color darkBg = Color(0xFF071A16);
  static const Color darkSurface = Color(0xFF0F2A24);
  static const Color darkSurfaceAlt = Color(0xFF13352E);
  static const Color darkBorder = Color(0xFF1E463E);
  static const Color darkNavBg = Color(0xFF0B221D);
  static const Color darkNavIndicator = Color(0xFF14483C);
  static const Color darkText = Color(0xFFECFDF5);
  static const Color darkMuted = Color(0xFF8EB5AC);
  static const Color darkCompanyBg = Color(0xFF144237);
  static const Color darkCompanyText = Color(0xFF5EEAD4);

  // Price & Status Tokens (from Joraa)
  static const Color pricePillBg = Color(0xFFD1FAE5);
  static const Color pricePillText = Color(0xFF047857);
  static const Color danger = Color(0xFFEF4444);

  static const Color upcomingFg = Color(0xFF355C96);
  static const Color upcomingBg = Color(0xFFEAF1FB);
  static const Color upcomingBgDark = Color(0xFF172B44);
  static const Color upcomingFgDark = Color(0xFF93C5FD);

  static const Color waitingFg = Color(0xFFB45309);
  static const Color waitingBg = Color(0xFFFEF3C7);
  static const Color waitingBgDark = Color(0xFF3B280D);
  static const Color waitingFgDark = Color(0xFFFCD34D);
  static const Color waitingAccent = Color(0xFFF59E0B);

  static const Color takenFg = Color(0xFF047857);
  static const Color takenBg = Color(0xFFD1FAE5);
  static const Color takenBgDark = Color(0xFF0D3328);
  static const Color takenFgDark = Color(0xFF6EE7B7);
  static const Color takenAccent = Color(0xFF10B981);

  static const Color missedFg = Color(0xFFB91C1C);
  static const Color missedBg = Color(0xFFFEE2E2);
  static const Color missedBgDark = Color(0xFF3B1518);
  static const Color missedFgDark = Color(0xFFFCA5A5);
  static const Color missedAccent = Color(0xFFEF4444);

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [primaryDark, primary, primaryLight],
  );
}

class AppTheme {
  AppTheme._();

  static const String fontFamily = 'Tajawal';

  static ThemeData dark() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppPalette.primary,
        brightness: Brightness.dark,
        primary: AppPalette.secondary,
        onPrimary: const Color(0xFF04231C),
        primaryContainer: AppPalette.darkNavIndicator,
        onPrimaryContainer: AppPalette.darkText,
        secondary: AppPalette.primaryLight,
        surface: AppPalette.darkSurface,
        onSurface: AppPalette.darkText,
        error: AppPalette.missedAccent,
      ),
      scaffoldBackgroundColor: AppPalette.darkBg,
    );

    final textTheme = base.textTheme.apply(
      fontFamily: fontFamily,
      bodyColor: AppPalette.darkText,
      displayColor: AppPalette.darkText,
    );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: AppPalette.darkText,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: AppPalette.darkText,
        ),
      ),
      cardTheme: CardTheme(
        color: AppPalette.darkSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppPalette.darkBorder, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppPalette.darkSurfaceAlt,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppPalette.darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppPalette.darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppPalette.secondary, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppPalette.missedAccent),
        ),
        labelStyle: const TextStyle(color: AppPalette.darkMuted),
        hintStyle: const TextStyle(color: AppPalette.darkMuted),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppPalette.primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppPalette.secondary,
          side: const BorderSide(color: AppPalette.secondary),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppPalette.darkSurfaceAlt,
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: AppPalette.darkText,
          fontSize: 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppPalette.darkBorder),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppPalette.darkNavBg,
        indicatorColor: AppPalette.darkNavIndicator,
        surfaceTintColor: Colors.transparent,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: fontFamily,
            fontSize: 12,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? const Color(0xFF5EEAD4) : AppPalette.darkMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return IconThemeData(
            color: active ? const Color(0xFF5EEAD4) : AppPalette.darkMuted,
            size: 23,
          );
        }),
      ),
      dividerColor: AppPalette.darkBorder,
    );
  }

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: fontFamily,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppPalette.primary,
        brightness: Brightness.light,
        primary: AppPalette.primary,
        onPrimary: Colors.white,
        primaryContainer: AppPalette.primaryContainer,
        onPrimaryContainer: AppPalette.primaryDark,
        secondary: AppPalette.secondary,
        surface: AppPalette.lightSurface,
        onSurface: AppPalette.lightText,
        error: AppPalette.missedAccent,
      ),
      scaffoldBackgroundColor: AppPalette.lightBg,
    );

    final textTheme = base.textTheme.apply(
      fontFamily: fontFamily,
      bodyColor: AppPalette.lightText,
      displayColor: AppPalette.lightText,
    );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: AppPalette.lightText,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: AppPalette.lightText,
        ),
      ),
      cardTheme: CardTheme(
        color: AppPalette.lightSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppPalette.lightBorder, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppPalette.lightSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppPalette.lightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppPalette.lightBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppPalette.primary, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppPalette.missedAccent),
        ),
        labelStyle: const TextStyle(color: AppPalette.lightMuted),
        hintStyle: const TextStyle(color: Color(0xFF839B95)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppPalette.primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppPalette.primary,
          side: const BorderSide(color: AppPalette.primary),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppPalette.primaryDark,
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontSize: 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppPalette.lightNavBg,
        indicatorColor: AppPalette.lightNavIndicator,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shadowColor: Colors.black12,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: fontFamily,
            fontSize: 12,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? AppPalette.primaryDark : AppPalette.lightMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return IconThemeData(
            color: active ? AppPalette.primary : AppPalette.lightMuted,
            size: 23,
          );
        }),
      ),
      dividerColor: AppPalette.lightBorder,
    );
  }
}
