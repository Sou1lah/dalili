import 'package:material_ui/material_ui.dart';

// One green for the whole app. Red stays for urgent and missing states only.
abstract final class DaliliPalette {
  static const ink = Color(0xFF0E1B26);
  static const muted = Color(0xFF4D5D6B);
  static const line = Color(0xFFE4EAED);
  static const fill = Color(0xFFEDEFF1);
  static const background = Color(0xFFFFFFFF);
  static const surface = Color(0xFFFFFFFF);
  static const primary = Color(0xFF0E7A45);
  static const deepPrimary = Color(0xFF0A6338);
  static const error = Color(0xFFC2261A);

  static const darkInk = Color(0xFFEAF1F5);
  static const darkMuted = Color(0xFF9DB0BD);
  static const darkLine = Color(0xFF24323D);
  static const darkFill = Color(0xFF1C2832);
  static const darkBackground = Color(0xFF081118);
  static const darkSurface = Color(0xFF121C24);
  static const darkPrimary = Color(0xFF5FD99A);
  static const darkOnPrimary = Color(0xFF062214);
}

abstract final class DaliliRadius {
  static const card = 22.0;
  static const control = 14.0;
  static const tile = 12.0;
}

abstract final class DaliliTheme {
  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final primary = isDark ? DaliliPalette.darkPrimary : DaliliPalette.primary;
    final onPrimary = isDark
        ? DaliliPalette.darkOnPrimary
        : DaliliPalette.surface;
    final line = isDark ? DaliliPalette.darkLine : DaliliPalette.line;
    final fill = isDark ? DaliliPalette.darkFill : DaliliPalette.fill;
    final colors =
        ColorScheme.fromSeed(
          seedColor: DaliliPalette.primary,
          brightness: brightness,
        ).copyWith(
          primary: primary,
          onPrimary: onPrimary,
          primaryContainer: isDark
              ? const Color(0xFF12382A)
              : const Color(0xFFDCF6E8),
          onPrimaryContainer: isDark
              ? const Color(0xFFA9E6C6)
              : DaliliPalette.deepPrimary,
          secondary: primary,
          onSecondary: onPrimary,
          secondaryContainer: isDark
              ? const Color(0xFF12382A)
              : const Color(0xFFDCF6E8),
          onSecondaryContainer: isDark
              ? const Color(0xFFA9E6C6)
              : DaliliPalette.deepPrimary,
          tertiary: primary,
          onTertiary: onPrimary,
          tertiaryContainer: isDark
              ? const Color(0xFF12382A)
              : const Color(0xFFDCF6E8),
          onTertiaryContainer: isDark
              ? const Color(0xFFA9E6C6)
              : DaliliPalette.deepPrimary,
          error: isDark ? const Color(0xFFFF9A90) : DaliliPalette.error,
          onError: isDark
              ? DaliliPalette.darkBackground
              : DaliliPalette.surface,
          surface: isDark ? DaliliPalette.darkSurface : DaliliPalette.surface,
          onSurface: isDark ? DaliliPalette.darkInk : DaliliPalette.ink,
          onSurfaceVariant: isDark
              ? DaliliPalette.darkMuted
              : DaliliPalette.muted,
          surfaceContainerHighest: fill,
          surfaceTint: Colors.transparent,
          outline: isDark ? DaliliPalette.darkMuted : DaliliPalette.muted,
          outlineVariant: line,
        );
    final baseTextTheme = isDark
        ? ThemeData.dark().textTheme
        : ThemeData.light().textTheme;
    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(DaliliRadius.control),
    );
    const controlSize = Size(48, 48);
    // Component text styles replace the theme's, so they name the font too.
    const label = TextStyle(
      fontFamily: 'Lexend',
      fontFamilyFallback: ['NotoSansArabic'],
      fontWeight: FontWeight.w600,
      fontSize: 14,
    );
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(DaliliRadius.control),
      borderSide: BorderSide.none,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      scaffoldBackgroundColor: isDark
          ? DaliliPalette.darkBackground
          : DaliliPalette.background,
      dividerColor: line,
      textTheme: baseTextTheme.apply(
        fontFamily: 'Lexend',
        fontFamilyFallback: const ['NotoSansArabic'],
        bodyColor: colors.onSurface,
        displayColor: colors.onSurface,
      ),
      dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.primary,
        linearTrackColor: colors.primaryContainer,
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
        // Soft neutral lift on white; a hairline carries the edge in dark.
        elevation: isDark ? 0 : 3,
        shadowColor: Colors.black.withValues(alpha: 0.22),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DaliliRadius.card),
          side: BorderSide(color: line),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: controlSize,
          shape: controlShape,
          textStyle: label,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: controlSize,
          shape: controlShape,
          side: BorderSide(color: colors.primary, width: 1.5),
          textStyle: label,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: controlSize,
          shape: controlShape,
          textStyle: label,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: controlSize),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colors.surface,
        side: BorderSide(color: line),
        shape: const StadiumBorder(),
        labelStyle: label.copyWith(
          color: colors.onSurface,
          fontWeight: FontWeight.w500,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? colors.primary : fill,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: controlShape,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DaliliRadius.card),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fill,
        hintStyle: TextStyle(color: colors.onSurfaceVariant),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DaliliRadius.control),
          borderSide: BorderSide(color: colors.primary, width: 1.5),
        ),
      ),
    );
  }
}
