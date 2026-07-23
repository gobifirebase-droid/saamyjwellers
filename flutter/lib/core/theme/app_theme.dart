import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Gold / cream palette used across the whole app.
class AppColors {
  static const Color gold = Color(0xFFC9A227);
  static const Color deepGold = Color(0xFF9A7B1A);
  static const Color richGold = Color(0xFFD4AF37);
  static const Color lightGold = Color(0xFFF0E0A0);
  static const Color champagne = Color(0xFFF7EFD8);
  static const Color cream = Color(0xFFFFF8EC);
  static const Color ivory = Color(0xFFFFFCF6);
  static const Color charcoal = Color(0xFF2C2C2C);
  static const Color softGoldBg = Color(0xFFF5EBD0);
  static const Color headerGradientStart = Color(0xFF7A6210);

  static const Color burgundy = deepGold;
  static const Color deepBurgundy = headerGradientStart;
  static const Color softRose = softGoldBg;

  /// Gradient used for header bars, buttons and admin app bars.
  static const List<Color> headerGradient = [
    headerGradientStart,
    deepGold,
    richGold,
  ];
}

class AppTheme {
  static ThemeData get light {
    final base = ColorScheme.fromSeed(
      seedColor: AppColors.gold,
      primary: AppColors.deepGold,
      secondary: AppColors.richGold,
      surface: AppColors.ivory,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: base,
      scaffoldBackgroundColor: AppColors.cream,
      textTheme: GoogleFonts.latoTextTheme().copyWith(
        headlineSmall: GoogleFonts.cinzel(
          fontWeight: FontWeight.w700,
          color: AppColors.deepGold,
        ),
        titleLarge: GoogleFonts.cinzel(
          fontWeight: FontWeight.w600,
          color: AppColors.charcoal,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.deepGold,
        foregroundColor: Colors.white,
        centerTitle: true,
        elevation: 0,
        titleTextStyle: GoogleFonts.cinzel(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.5,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.deepGold,
          foregroundColor: Colors.white,
          minimumSize: const Size(double.infinity, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.deepGold,
          minimumSize: const Size(double.infinity, 48),
          side: const BorderSide(color: AppColors.deepGold),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      chipTheme: ChipThemeData(
        selectedColor: AppColors.deepGold,
        backgroundColor: Colors.white,
        side: BorderSide(color: AppColors.gold.withValues(alpha: 0.5)),
        labelStyle: GoogleFonts.lato(fontWeight: FontWeight.w600, color: AppColors.charcoal),
        secondaryLabelStyle: GoogleFonts.lato(fontWeight: FontWeight.w600, color: Colors.white),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.gold, width: 2),
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 3,
        shadowColor: AppColors.gold.withValues(alpha: 0.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
