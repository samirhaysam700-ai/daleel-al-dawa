import 'package:flutter/material.dart';

/// Original Midnight-Navy & Medical-Blue Palette (Light + Dark) with bundled Tajawal font
class AppPalette {
  AppPalette._();

  // Original Brand Medical Blue Accents
  static const Color primary = Color(0xFF2196F3);
  static const Color primaryDark = Color(0xFF0D47A1);
  static const Color primaryLight = Color(0xFF42A5F5);
  static const Color primaryContainer = Color(0xFFDCEEFF);
  static const Color secondary = Color(0xFF38BDF8);

  static const Color primaryBlue = Color(0xFF2196F3);
  static const Color primaryDeep = Color(0xFF1565C0);

  // Original Dark Palette (midnight navy + medical blue)
  static const Color darkBg = Color(0xFF0D1B2E);
  static const Color darkSurface = Color(0xFF16263E);
  static const Color darkSurfaceAlt = Color(0xFF132238);
  static const Color darkBorder = Color(0xFF233958);
  static const Color darkNavBg = Color(0xFF102037);
  static const Color darkNavIndicator = Color(0xFF1B3B66);
  static const Color darkText = Color(0xFFF3F7FC);
  static const Color darkMuted = Color(0xFF8EA3BF);
  static const Color darkCompanyBg = Color(0xFF1B365C);
  static const Color darkCompanyText = Color(0xFF63B3FF);

  // Original Light Palette (clean crisp medical blue on ice white)
  static const Color lightBg = Color(0xFFF3F6FB);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceAlt = Color(0xFFEBF1F8);
  static const Color lightBorder = Color(0xFFDCE6F2);
  static const Color lightNavBg = Color(0xFFFFFFFF);
  static const Color lightNavIndicator = Color(0xFFDCEEFF);
  static const Color lightText = Color(0xFF0F1E33);
  static const Color lightMuted = Color(0xFF5D728E);
  static const Color lightCompanyBg = Color(0xFFE6F2FF);
  static const Color lightCompanyText = Color(0xFF1565C0);

  // Price & Dose Status Tokens
  static const Color pricePillBg = Color(0xFFDDF7E4);
  static const Color pricePillText = Color(0xFF166534);
  static const Color danger = Color(0xFFEF4444);

  static const Color upcomingFg = Color(0xFF1565C0);
  static const Color upcomingBg = Color(0xFFE6F2FF);
  static const Color upcomingBgDark = Color(0xFF1B365C);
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
    colors: [Color(0xFF1976D2), Color(0xFF0D47A1)],
  );
}

class AppTheme {
  AppTheme._();

  static const String fontFamily = 'SFArabic';
  static const List<String> fontFallback = ['SFPro'];

  static ThemeData dark() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFallback,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppPalette.primaryBlue,
        brightness: Brightness.dark,
        primary: AppPalette.primaryBlue,
        onPrimary: Colors.white,
        primaryContainer: AppPalette.darkNavIndicator,
        onPrimaryContainer: AppPalette.darkText,
        secondary: AppPalette.secondary,
        surface: AppPalette.darkSurface,
        onSurface: AppPalette.darkText,
        error: AppPalette.danger,
      ),
      scaffoldBackgroundColor: AppPalette.darkBg,
    );

    final textTheme = base.textTheme.apply(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFallback,
      bodyColor: AppPalette.darkText,
      displayColor: AppPalette.darkText,
    );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppPalette.darkBg,
        foregroundColor: AppPalette.darkText,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFallback,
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
          borderRadius: BorderRadius.circular(18),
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
          borderSide: const BorderSide(color: AppPalette.primaryBlue, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppPalette.danger),
        ),
        labelStyle: const TextStyle(color: AppPalette.darkMuted),
        hintStyle: const TextStyle(color: AppPalette.darkMuted),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppPalette.primaryBlue,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontFamilyFallback: fontFallback,
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppPalette.secondary,
          side: const BorderSide(color: AppPalette.primaryBlue),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontFamilyFallback: fontFallback,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppPalette.darkSurface,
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
            fontFamilyFallback: fontFallback,
            fontSize: 12,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? const Color(0xFF4DABF7) : AppPalette.darkMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return IconThemeData(
            color: active ? const Color(0xFF4DABF7) : AppPalette.darkMuted,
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
      fontFamilyFallback: fontFallback,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppPalette.primaryBlue,
        brightness: Brightness.light,
        primary: AppPalette.primaryDeep,
        onPrimary: Colors.white,
        primaryContainer: AppPalette.lightNavIndicator,
        onPrimaryContainer: AppPalette.primaryDeep,
        secondary: AppPalette.primaryBlue,
        surface: AppPalette.lightSurface,
        onSurface: AppPalette.lightText,
        error: AppPalette.danger,
      ),
      scaffoldBackgroundColor: AppPalette.lightBg,
    );

    final textTheme = base.textTheme.apply(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFallback,
      bodyColor: AppPalette.lightText,
      displayColor: AppPalette.lightText,
    );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppPalette.lightBg,
        foregroundColor: AppPalette.lightText,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fontFallback,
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
          borderRadius: BorderRadius.circular(18),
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
          borderSide: const BorderSide(color: AppPalette.primaryDeep, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppPalette.danger),
        ),
        labelStyle: const TextStyle(color: AppPalette.lightMuted),
        hintStyle: const TextStyle(color: AppPalette.lightMuted),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppPalette.primaryDeep,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontFamilyFallback: fontFallback,
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppPalette.primaryDeep,
          side: const BorderSide(color: AppPalette.primaryDeep),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontFamilyFallback: fontFallback,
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
            fontFamilyFallback: fontFallback,
            fontSize: 12,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? AppPalette.primaryDeep : AppPalette.lightMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return IconThemeData(
            color: active ? AppPalette.primaryDeep : AppPalette.lightMuted,
            size: 23,
          );
        }),
      ),
      dividerColor: AppPalette.lightBorder,
    );
  }
}
