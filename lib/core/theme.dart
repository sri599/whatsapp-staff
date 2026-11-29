import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  // Primary Palette - Rich Emerald & Deep Forest
  static const green900 = Color(0xFF0A2E23); // Deep dark forest
  static const green800 = Color(0xFF114B3A); // Primary brand color
  static const green600 = Color(0xFF1E7A5E); // Active states / Primary variants
  static const green500 = Color(0xFF289874); // Vibrant accents
  static const green400 = Color(0xFF52BA91); // Medium mint highlight
  static const green200 = Color(0xFFA6E3C6); // Soft tint container fill
  static const green100 = Color(0xFFE4F7EC); // Ultra-light tint for selection & highlight
  static const lime = Color(0xFFD6F599);     // High-energy accent / badge highlight

  // Surface & Neutral System
  static const background = Color(0xFFF8FAF9); // Clean off-white background
  static const surface = Colors.white;         // Clean surface for cards & sheets
  static const card = Color(0xFFF1F5F3);        // Subtle fill for input fields & unselected tiles
  static const surfaceVariant = Color(0xFFE5EAE7); // Secondary surface fill

  // Typography Colors
  static const textDark = Color(0xFF0D1B16);   // High-contrast primary text
  static const textMuted = Color(0xFF56655E);  // Readable secondary text
  static const textLight = Color(0xFF8C9992);  // Disabled / tertiary text

  // Borders & Dividers
  static const border = Color(0xFFE2E8E4);    // Subtle hairline border
  static const borderFocused = Color(0xFF114B3A); // Focused stroke boundary

  // System States
  static const danger = Color(0xFFDC2626);    // Modern vibrant red
  static const success = Color(0xFF168039);   // Positive state green
  static const warning = Color(0xFFD97706);   // Amber alert state
}

class AppTheme {
  static ThemeData get light {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: AppColors.green800,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.background,

      // Explicit modern M3 Color Scheme Mapping
      colorScheme: baseScheme.copyWith(
        primary: AppColors.green800,
        onPrimary: Colors.white,
        primaryContainer: AppColors.green200,
        onPrimaryContainer: AppColors.green900,
        secondary: AppColors.green600,
        onSecondary: Colors.white,
        surface: AppColors.surface,
        onSurface: AppColors.textDark,
        surfaceContainerHighest: AppColors.card,
        onSurfaceVariant: AppColors.textMuted,
        outline: AppColors.border,
        error: AppColors.danger,
      ),

      // Global Component Themes for a Tailored UX
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.background,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: AppColors.textDark, size: 22),
        actionsIconTheme: const IconThemeData(color: AppColors.textDark, size: 22),
        titleTextStyle: AppFonts.h2(color: AppColors.textDark),
      ),

      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.card,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.green800, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.danger, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.5),
        ),
        hintStyle: AppFonts.body(color: AppColors.textLight),
        prefixIconColor: AppColors.textMuted,
        suffixIconColor: AppColors.textMuted,
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.green800,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size.fromHeight(50),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: AppFonts.h3(color: Colors.white),
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.green800,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size.fromHeight(50),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: AppFonts.h3(color: Colors.white),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.green800,
          minimumSize: const Size.fromHeight(48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          side: const BorderSide(color: AppColors.border, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: AppFonts.style(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.green800),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.green800,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: AppFonts.style(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.green800,
        foregroundColor: Colors.white,
        elevation: 2,
        highlightElevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),

      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surface,
        elevation: 0,
        height: 64,
        indicatorColor: AppColors.green200,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppFonts.style(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.green900);
          }
          return AppFonts.style(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textMuted);
        }),
      ),

      chipTheme: ChipThemeData(
        backgroundColor: AppColors.card,
        selectedColor: AppColors.green200,
        disabledColor: AppColors.card,
        side: const BorderSide(color: AppColors.border, width: 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        labelStyle: AppFonts.style(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.textDark),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      ),

      tabBarTheme: TabBarThemeData(
        indicatorColor: AppColors.green800,
        indicatorSize: TabBarIndicatorSize.tab,
        labelColor: AppColors.green800,
        unselectedLabelColor: AppColors.textMuted,
        dividerColor: AppColors.border,
        labelStyle: AppFonts.style(fontSize: 14, fontWeight: FontWeight.w700),
        unselectedLabelStyle: AppFonts.style(fontSize: 14, fontWeight: FontWeight.w500),
      ),

      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.green800,
        contentTextStyle: AppFonts.body(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        elevation: 4,
      ),

      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: AppColors.surface,
        dragHandleColor: AppColors.border,
        dragHandleSize: Size(36, 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titleTextStyle: AppFonts.h2(color: AppColors.textDark),
        contentTextStyle: AppFonts.body(color: AppColors.textMuted),
      ),

      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
        textStyle: AppFonts.body(color: AppColors.textDark),
      ),

      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 1,
        space: 1,
      ),
    );
  }
}

/// Fonts: Montserrat for headings/numbers/buttons (w700+), Inter for body.
class AppFonts {
  AppFonts._();

  static TextStyle style({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? height,
    double? letterSpacing,
  }) {
    final w = fontWeight ?? FontWeight.w400;
    if (w.value >= 700) {
      return GoogleFonts.montserrat(
        fontSize: fontSize,
        fontWeight: w,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );
    }
    return GoogleFonts.inter(
      fontSize: fontSize,
      fontWeight: w,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static TextStyle h1({Color? color}) => style(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: color ?? AppColors.textDark,
      );

  static TextStyle h2({Color? color}) => style(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: color ?? AppColors.textDark,
      );

  static TextStyle h3({Color? color}) => style(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: color ?? AppColors.textDark,
      );

  static TextStyle body({Color? color}) => style(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: color ?? AppColors.textDark,
      );

  static TextStyle bodyMedium({Color? color}) => style(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: color ?? AppColors.textDark,
      );

  static TextStyle sub({Color? color}) => style(
        fontSize: 13,
        fontWeight: FontWeight.w400,
        color: color ?? AppColors.textMuted,
      );

  static TextStyle caption({Color? color}) => style(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: color ?? AppColors.textLight,
      );
}
