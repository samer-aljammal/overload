import 'package:flutter/material.dart';

/// Overload colour tokens. Rules (docs/DESIGN.md):
///
/// - The page is chalk and iron: warm off-white in light mode, near-black
///   in dark mode. Almost everything is ink on that.
/// - **One accent, for one meaning: progress.** Orange marks the primary
///   action and anything you beat — a set, a record, a trend. If orange is
///   on screen, something went up.
/// - Being below last time is not an error. It is shown in muted ink, never
///   red: an off day is normal training, not a warning.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.page,
    required this.surface,
    required this.surfaceRaised,
    required this.ink,
    required this.inkMuted,
    required this.inkFaint,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.danger,
  });

  final Color page;
  final Color surface;
  final Color surfaceRaised;
  final Color ink;
  final Color inkMuted;
  final Color inkFaint;
  final Color line;
  final Color accent;
  final Color onAccent;
  final Color accentSoft;

  /// Destructive actions only (delete a session). Never for performance.
  final Color danger;

  static const light = AppColors(
    page: Color(0xFFF3F1EC),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFEAE7E0),
    ink: Color(0xFF17181A),
    inkMuted: Color(0xFF686B71),
    inkFaint: Color(0xFFA9AAAD),
    line: Color(0xFFE1DED6),
    accent: Color(0xFFE2581F),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFFBE3D6),
    danger: Color(0xFFB3261E),
  );

  static const dark = AppColors(
    page: Color(0xFF0E0F10),
    surface: Color(0xFF17181A),
    surfaceRaised: Color(0xFF222326),
    ink: Color(0xFFEDECE8),
    inkMuted: Color(0xFF94959A),
    inkFaint: Color(0xFF55575C),
    line: Color(0xFF26272A),
    accent: Color(0xFFFF6B2C),
    onAccent: Color(0xFF140A05),
    accentSoft: Color(0xFF3A1D10),
    danger: Color(0xFFF2B8B5),
  );

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      page: l(page, other.page),
      surface: l(surface, other.surface),
      surfaceRaised: l(surfaceRaised, other.surfaceRaised),
      ink: l(ink, other.ink),
      inkMuted: l(inkMuted, other.inkMuted),
      inkFaint: l(inkFaint, other.inkFaint),
      line: l(line, other.line),
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      accentSoft: l(accentSoft, other.accentSoft),
      danger: l(danger, other.danger),
    );
  }
}

extension AppColorsX on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
}
