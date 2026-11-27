import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Spacing on a 4 pt grid.
abstract final class Space {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// Side gutter for every screen.
  static const double gutter = 20;
}

abstract final class Radii {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 18;
}

/// Type. Inter for words; Barlow for numbers, with tabular figures so a
/// column of weights lines up and a changing number doesn't jitter.
abstract final class AppText {
  static const _num = 'Barlow';
  static const _tab = [FontFeature.tabularFigures()];

  static TextStyle display(AppColors c) => TextStyle(
    fontFamily: _num,
    fontWeight: FontWeight.w600,
    fontSize: 44,
    height: 1,
    color: c.ink,
    fontFeatures: _tab,
  );

  static TextStyle number(AppColors c, {double size = 22}) => TextStyle(
    fontFamily: _num,
    fontWeight: FontWeight.w600,
    fontSize: size,
    height: 1.1,
    color: c.ink,
    fontFeatures: _tab,
  );

  static TextStyle title(AppColors c) => TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w700,
    height: 1.2,
    letterSpacing: -0.4,
    color: c.ink,
  );

  static TextStyle heading(AppColors c) => TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w600,
    height: 1.25,
    letterSpacing: -0.2,
    color: c.ink,
  );

  static TextStyle body(AppColors c) =>
      TextStyle(fontSize: 15, height: 1.4, color: c.ink);

  static TextStyle muted(AppColors c) =>
      TextStyle(fontSize: 14, height: 1.4, color: c.inkMuted);

  /// Small caps-style labels above groups ("LAST TIME", "THIS WEEK").
  static TextStyle label(AppColors c) => TextStyle(
    fontSize: 11.5,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.9,
    height: 1.2,
    color: c.inkMuted,
  );
}

abstract final class AppTheme {
  static ThemeData light() => _build(AppColors.light, Brightness.light);
  static ThemeData dark() => _build(AppColors.dark, Brightness.dark);

  static ThemeData _build(AppColors c, Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: c.accent,
      brightness: brightness,
    ).copyWith(
      primary: c.accent,
      onPrimary: c.onAccent,
      surface: c.surface,
      onSurface: c.ink,
      outline: c.line,
      error: c.danger,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: 'Inter',
      scaffoldBackgroundColor: c.page,
      extensions: [c],
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      appBarTheme: AppBarTheme(
        backgroundColor: c.page,
        surfaceTintColor: Colors.transparent,
        foregroundColor: c.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: AppText.heading(c),
      ),
      dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: c.inkFaint,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.lg)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.ink,
        contentTextStyle: TextStyle(color: c.page, fontSize: 14),
        actionTextColor: c.accent,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surfaceRaised,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.md),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.md,
        ),
        hintStyle: TextStyle(color: c.inkFaint),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.page,
        surfaceTintColor: Colors.transparent,
        indicatorColor: c.surfaceRaised,
        height: 64,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? c.ink : c.inkMuted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? c.ink : c.inkMuted,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.ink,
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.onAccent : c.inkMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.accent : c.surfaceRaised,
        ),
      ),
    );
  }
}
