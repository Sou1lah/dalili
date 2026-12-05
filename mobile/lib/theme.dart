import 'package:material_ui/material_ui.dart';

abstract final class DaliliPalette {
  static const ink = Color(0xFF10202F);
  static const muted = Color(0xFF4F6070);
  static const line = Color(0xFFD5DCE3);
  static const background = Color(0xFFF2F4F6);
  static const surface = Color(0xFFFFFFFF);
  static const primary = Color(0xFF0B7F86);
  static const deepPrimary = Color(0xFF0A666C);
  static const success = Color(0xFF0B6B43);
  static const error = Color(0xFFB42318);

  static const darkInk = Color(0xFFE8EEF4);
  static const darkMuted = Color(0xFF9FB0C0);
  static const darkLine = Color(0xFF243545);
  static const darkBackground = Color(0xFF0D1620);
  static const darkSurface = Color(0xFF142230);
  static const darkPrimary = Color(0xFF4FC3C8);
}

abstract final class DaliliTheme {
  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final colors =
        ColorScheme.fromSeed(
          seedColor: DaliliPalette.primary,
          brightness: brightness,
        ).copyWith(
          primary: isDark ? DaliliPalette.darkPrimary : DaliliPalette.primary,
          onPrimary: isDark
              ? DaliliPalette.darkBackground
              : DaliliPalette.surface,
          primaryContainer: isDark
              ? const Color(0xFF12373A)
              : const Color(0xFFD3F1F1),
          onPrimaryContainer: isDark
              ? const Color(0xFF9FE0E0)
              : DaliliPalette.deepPrimary,
          secondary: isDark ? DaliliPalette.darkPrimary : DaliliPalette.primary,
          onSecondary: isDark
              ? DaliliPalette.darkBackground
              : DaliliPalette.surface,
          secondaryContainer: isDark
              ? DaliliPalette.darkSurface
              : const Color(0xFFE8EEF2),
          onSecondaryContainer: isDark
              ? DaliliPalette.darkInk
              : DaliliPalette.ink,
          tertiary: isDark ? const Color(0xFF6FE3A8) : DaliliPalette.success,
          onTertiary: isDark
              ? DaliliPalette.darkBackground
              : DaliliPalette.surface,
          tertiaryContainer: isDark
              ? const Color(0xFF0F3A28)
              : const Color(0xFFDCF6E8),
          onTertiaryContainer: isDark
              ? const Color(0xFF6FE3A8)
              : DaliliPalette.success,
          error: isDark ? const Color(0xFFFF9A90) : DaliliPalette.error,
          onError: isDark
              ? DaliliPalette.darkBackground
              : DaliliPalette.surface,
          surface: isDark ? DaliliPalette.darkSurface : DaliliPalette.surface,
          onSurface: isDark ? DaliliPalette.darkInk : DaliliPalette.ink,
          onSurfaceVariant: isDark
              ? DaliliPalette.darkMuted
              : DaliliPalette.muted,
          outline: isDark ? DaliliPalette.darkMuted : DaliliPalette.muted,
          outlineVariant: isDark ? DaliliPalette.darkLine : DaliliPalette.line,
        );
    final baseTextTheme = isDark
        ? ThemeData.dark().textTheme
        : ThemeData.light().textTheme;

    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      scaffoldBackgroundColor: isDark
          ? DaliliPalette.darkBackground
          : DaliliPalette.background,
      dividerColor: isDark ? DaliliPalette.darkLine : DaliliPalette.line,
      textTheme: baseTextTheme.apply(
        fontFamily: 'Lexend',
        fontFamilyFallback: const ['NotoSansArabic'],
      ),
      dividerTheme: DividerThemeData(
        color: isDark ? DaliliPalette.darkLine : DaliliPalette.line,
        thickness: 1,
        space: 1,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.primary,
        linearTrackColor: colors.primaryContainer,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: isDark ? DaliliPalette.darkLine : DaliliPalette.line,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.primary, width: 1.5),
        ),
      ),
    );
  }
}
