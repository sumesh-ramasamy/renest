import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Renest design system.
/// Warm, editorial, gallery-like: the app should feel like a design
/// magazine, not a utility. Hand-tuned palettes (Material's generated
/// dark scheme from a brown seed turns to mud: never again).
abstract final class RenestColors {
  // Brand
  static const oak = Color(0xFFB08954);
  static const oakBright = Color(0xFFD9A96A);
  static const cream = Color(0xFFF7F2E9);
  static const linen = Color(0xFFEFE7DA);

  // Light surfaces
  static const paperLight = Color(0xFFFBF8F3);
  static const cardLight = Color(0xFFFFFFFF);
  static const inkLight = Color(0xFF2A241C);

  // Dark surfaces: deep warm charcoal, NOT brown
  static const paperDark = Color(0xFF141210);
  static const cardDark = Color(0xFF1F1B17);
  static const cardDarkRaised = Color(0xFF282218);
  static const inkDark = Color(0xFFF2EBDF);
}

class RenestTheme {
  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;

    final scheme = ColorScheme(
      brightness: brightness,
      primary: isDark ? RenestColors.oakBright : RenestColors.oak,
      onPrimary: isDark ? const Color(0xFF241A0D) : Colors.white,
      primaryContainer:
          isDark ? const Color(0xFF3A2E1D) : const Color(0xFFF3E3CB),
      onPrimaryContainer:
          isDark ? RenestColors.cream : const Color(0xFF3A2E1D),
      secondary: isDark ? const Color(0xFFC9BBA4) : const Color(0xFF6E6250),
      onSecondary: isDark ? const Color(0xFF241A0D) : Colors.white,
      secondaryContainer:
          isDark ? RenestColors.cardDarkRaised : RenestColors.linen,
      onSecondaryContainer:
          isDark ? RenestColors.cream : RenestColors.inkLight,
      error: isDark ? const Color(0xFFFFB4AB) : const Color(0xFFB3261E),
      onError: isDark ? const Color(0xFF690005) : Colors.white,
      surface: isDark ? RenestColors.paperDark : RenestColors.paperLight,
      onSurface: isDark ? RenestColors.inkDark : RenestColors.inkLight,
      surfaceContainerHighest:
          isDark ? RenestColors.cardDarkRaised : RenestColors.linen,
      surfaceContainerHigh:
          isDark ? RenestColors.cardDark : const Color(0xFFF5F0E7),
      surfaceContainer:
          isDark ? RenestColors.cardDark : RenestColors.cardLight,
      onSurfaceVariant:
          isDark ? const Color(0xFFB5AA97) : const Color(0xFF7A6F5D),
      outline: isDark ? const Color(0xFF57503F) : const Color(0xFFCCC2B0),
      outlineVariant:
          isDark ? const Color(0xFF322C22) : const Color(0xFFE3DACB),
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface:
          isDark ? RenestColors.cream : const Color(0xFF33302A),
      onInverseSurface:
          isDark ? RenestColors.inkLight : RenestColors.cream,
      inversePrimary: RenestColors.oak,
    );

    final base = ThemeData(brightness: brightness);
    final body = GoogleFonts.interTextTheme(base.textTheme).apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    );
    TextStyle serif(TextStyle? s, {FontWeight w = FontWeight.w600}) =>
        GoogleFonts.fraunces(textStyle: s, fontWeight: w);
    final text = body.copyWith(
      displayLarge: serif(body.displayLarge),
      displayMedium: serif(body.displayMedium),
      displaySmall: serif(body.displaySmall),
      headlineLarge: serif(body.headlineLarge),
      headlineMedium: serif(body.headlineMedium),
      headlineSmall: serif(body.headlineSmall),
      titleLarge: serif(body.titleLarge, w: FontWeight.w700),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      textTheme: text,
      scaffoldBackgroundColor: scheme.surface,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: GoogleFonts.fraunces(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primaryContainer,
        elevation: 0,
        labelTextStyle: WidgetStatePropertyAll(
          GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w500),
        ),
      ),
      // NOTE: never Size.fromHeight here: that implies infinite min
      // WIDTH and detonates inside ListTile.trailing / Rows.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: GoogleFonts.inter(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          side: BorderSide(color: scheme.outline),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: GoogleFonts.inter(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: GoogleFonts.inter(
          color: scheme.onInverseSurface,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.primary,
      ),
    );
  }
}
