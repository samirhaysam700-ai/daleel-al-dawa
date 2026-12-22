import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppPalette {
  AppPalette._();

  // Dark palette (inspired by Daleel Al-Dawa Al-Shamel midnight navy + medical blue)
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

  // Light palette (clean crisp medical blue on ice white)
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

  // Shared brand accents
  static const Color primaryBlue = Color(0xFF2196F3);
  static const Color primaryDeep = Color(0xFF1565C0);
  static const Color pricePillBg = Color(0xFFDDF7E4);
  static const Color pricePillText = Color(0xFF166534);
  static const Color danger = Color(0xFFEF4444);
}

class AppTheme {
  AppTheme._();

  static ThemeData dark() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppPalette.primaryBlue,
        brightness: Brightness.dark,
        primary: AppPalette.primaryBlue,
        secondary: const Color(0xFF38BDF8),
        surface: AppPalette.darkSurface,
      ),
      scaffoldBackgroundColor: AppPalette.darkBg,
    );

    final textTheme = GoogleFonts.ibmPlexSansArabicTextTheme(base.textTheme).apply(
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
      ),
      cardTheme: CardTheme(
        color: AppPalette.darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppPalette.darkBorder, width: 1),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppPalette.darkNavBg,
        indicatorColor: AppPalette.darkNavIndicator,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return GoogleFonts.ibmPlexSansArabic(
            fontSize: 12,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? const Color(0xFF4DABF7) : AppPalette.darkMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return IconThemeData(
            color: active ? const Color(0xFF4DABF7) : AppPalette.darkMuted,
            size: 24,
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
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppPalette.primaryBlue,
        brightness: Brightness.light,
        primary: AppPalette.primaryDeep,
        secondary: AppPalette.primaryBlue,
        surface: AppPalette.lightSurface,
      ),
      scaffoldBackgroundColor: AppPalette.lightBg,
    );

    final textTheme = GoogleFonts.ibmPlexSansArabicTextTheme(base.textTheme).apply(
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
      ),
      cardTheme: CardTheme(
        color: AppPalette.lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppPalette.lightBorder, width: 1),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppPalette.lightNavBg,
        indicatorColor: AppPalette.lightNavIndicator,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return GoogleFonts.ibmPlexSansArabic(
            fontSize: 12,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? AppPalette.primaryDeep : AppPalette.lightMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return IconThemeData(
            color: active ? AppPalette.primaryDeep : AppPalette.lightMuted,
            size: 24,
          );
        }),
      ),
      dividerColor: AppPalette.lightBorder,
    );
  }
}
