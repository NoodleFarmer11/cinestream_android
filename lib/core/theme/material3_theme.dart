import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Default Material Design 3 (Material You) seed color matching CineStream Web.
const Color kMaterial3DefaultSeed = Color(0xFFA8C7FA);
const String kMaterial3DefaultSeedHex = '#A8C7FA';

/// Curated Material You seed swatches selectable inside Android Settings.
const List<({String label, String hex, Color color})> kMaterial3SeedSwatches = [
  (label: 'Xanh dương', hex: '#A8C7FA', color: Color(0xFFA8C7FA)),
  (label: 'Oải hương', hex: '#CBA6F7', color: Color(0xFFCBA6F7)),
  (label: 'Đỏ hồng', hex: '#E11D48', color: Color(0xFFE11D48)),
  (label: 'Ngọc lục', hex: '#34D399', color: Color(0xFF34D399)),
  (label: 'Vàng ấm', hex: '#F5B800', color: Color(0xFFF5B800)),
  (label: 'Cyan', hex: '#56E9F0', color: Color(0xFF56E9F0)),
  (label: 'San hô', hex: '#FB923C', color: Color(0xFFFB923C)),
  (label: 'Trung tính', hex: '#FFFFFF', color: Color(0xFFFFFFFF)),
];

class Material3DarkTokens {
  final Color seed;
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color secondary;
  final Color onSecondary;
  final Color secondaryContainer;
  final Color onSecondaryContainer;
  final Color tertiary;
  final Color onTertiary;
  final Color tertiaryContainer;
  final Color onTertiaryContainer;
  final Color surfaceDim;
  final Color surface;
  final Color surfaceBright;
  final Color surfaceContainerLowest;
  final Color surfaceContainerLow;
  final Color surfaceContainer;
  final Color surfaceContainerHigh;
  final Color surfaceContainerHighest;
  final Color onSurface;
  final Color onSurfaceVariant;
  final Color outline;
  final Color outlineVariant;
  final Color inverseSurface;
  final Color inverseOnSurface;
  final Color inversePrimary;
  final Color error;
  final Color onError;
  final Color errorContainer;
  final Color onErrorContainer;

  const Material3DarkTokens({
    required this.seed,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.secondary,
    required this.onSecondary,
    required this.secondaryContainer,
    required this.onSecondaryContainer,
    required this.tertiary,
    required this.onTertiary,
    required this.tertiaryContainer,
    required this.onTertiaryContainer,
    required this.surfaceDim,
    required this.surface,
    required this.surfaceBright,
    required this.surfaceContainerLowest,
    required this.surfaceContainerLow,
    required this.surfaceContainer,
    required this.surfaceContainerHigh,
    required this.surfaceContainerHighest,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.outline,
    required this.outlineVariant,
    required this.inverseSurface,
    required this.inverseOnSurface,
    required this.inversePrimary,
    required this.error,
    required this.onError,
    required this.errorContainer,
    required this.onErrorContainer,
  });
}

Color parseSeedHex(String? hex, {Color fallback = kMaterial3DefaultSeed}) {
  if (hex == null) return fallback;
  var clean = hex.trim().replaceFirst('#', '').toUpperCase();
  if (clean.length == 3) {
    clean = '${clean[0]}${clean[0]}${clean[1]}${clean[1]}${clean[2]}${clean[2]}';
  }
  if (!RegExp(r'^[0-9A-F]{6}$').hasMatch(clean)) return fallback;
  final value = int.tryParse('FF$clean', radix: 16);
  return value == null ? fallback : Color(value);
}

String colorToHex(Color c) {
  final r = c.red.toRadixString(16).padLeft(2, '0').toUpperCase();
  final g = c.green.toRadixString(16).padLeft(2, '0').toUpperCase();
  final b = c.blue.toRadixString(16).padLeft(2, '0').toUpperCase();
  return '#$r$g$b';
}

double _relativeLuminance(Color c) {
  double lin(int ch) {
    final v = ch / 255.0;
    return v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * lin(c.red) + 0.7152 * lin(c.green) + 0.0722 * lin(c.blue);
}

double contrastRatio(Color a, Color b) {
  final la = _relativeLuminance(a);
  final lb = _relativeLuminance(b);
  final lighter = math.max(la, lb);
  final darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}

Color _hslColor(double h, double sPercent, double lPercent) {
  final hue = ((h % 360.0) + 360.0) % 360.0;
  final sat = (sPercent.clamp(0.0, 100.0)) / 100.0;
  final lit = (lPercent.clamp(0.0, 100.0)) / 100.0;
  return HSLColor.fromAHSL(1.0, hue, sat, lit).toColor();
}

Color _tuneLightnessForContrast(
  double h,
  double sPercent,
  double startL,
  Color against,
  double minRatio,
  double dir,
) {
  var l = startL.clamp(0.0, 100.0);
  var candidate = _hslColor(h, sPercent, l);
  var guard = 0;
  while (contrastRatio(candidate, against) < minRatio && guard < 100) {
    l = (l + dir * 1.5).clamp(0.0, 100.0);
    candidate = _hslColor(h, sPercent, l);
    guard += 1;
    if ((dir > 0 && l >= 100.0) || (dir < 0 && l <= 0.0)) break;
  }
  return candidate;
}

/// Port of CineStream Web's `buildMaterial3DarkTokens` ensuring WCAG AA contrast
/// across every `on*` pair and calm tonal surface containers.
Material3DarkTokens buildMaterial3DarkTokens([Color seedColor = kMaterial3DefaultSeed]) {
  final hsl = HSLColor.fromColor(seedColor);
  final sPct = hsl.saturation * 100.0;
  final lPct = hsl.lightness * 100.0;
  final isAchromatic = sPct < 8.0 || lPct < 4.0 || lPct > 96.0;

  final primaryHue = isAchromatic ? 220.0 : hsl.hue;
  final tertiaryHue = isAchromatic ? 280.0 : (hsl.hue + 60.0) % 360.0;

  final neutralSat = isAchromatic ? 5.0 : (sPct * 0.14).clamp(6.0, 12.0);
  final neutralVarSat = isAchromatic ? 7.0 : (sPct * 0.18).clamp(8.0, 15.0);
  final primarySat = isAchromatic ? 14.0 : sPct.clamp(48.0, 86.0);
  final secondarySat = isAchromatic ? 12.0 : (sPct * 0.34).clamp(20.0, 34.0);
  final tertiarySat = isAchromatic ? 22.0 : (sPct * 0.56).clamp(30.0, 56.0);

  // Surface container elevation ladder (M3 Dark)
  final surfaceDim = _hslColor(primaryHue, neutralSat, 7.5);
  final surface = _hslColor(primaryHue, neutralSat, 8.8);
  final surfaceBright = _hslColor(primaryHue, neutralSat, 23.5);
  final surfaceContainerLowest = _hslColor(primaryHue, neutralSat, 5.8);
  final surfaceContainerLow = _hslColor(primaryHue, neutralSat, 11.4);
  final surfaceContainer = _hslColor(primaryHue, neutralSat, 13.8);
  final surfaceContainerHigh = _hslColor(primaryHue, neutralSat, 17.6);
  final surfaceContainerHighest = _hslColor(primaryHue, neutralSat, 21.8);

  final onSurface = _tuneLightnessForContrast(primaryHue, neutralVarSat, 90.0, surfaceContainerHighest, 7.0, 1.0);
  final onSurfaceVariant = _tuneLightnessForContrast(primaryHue, neutralVarSat, 78.0, surfaceContainerHigh, 5.2, 1.0);
  final outline = _tuneLightnessForContrast(primaryHue, neutralVarSat, 58.0, surfaceContainer, 3.2, 1.0);
  final outlineVariant = _hslColor(primaryHue, neutralVarSat, 29.0);

  // Primary family
  final primary = _tuneLightnessForContrast(primaryHue, primarySat, 79.0, surfaceContainer, 6.2, 1.0);
  final onPrimary = _tuneLightnessForContrast(primaryHue, (primarySat * 0.85).clamp(10.0, 72.0), 16.0, primary, 7.0, -1.0);
  final primaryContainer = _hslColor(primaryHue, (primarySat * 0.62).clamp(14.0, 58.0), 28.0);
  final onPrimaryContainer = _tuneLightnessForContrast(primaryHue, (primarySat * 0.85).clamp(12.0, 78.0), 90.0, primaryContainer, 7.0, 1.0);

  // Secondary family
  final secondary = _tuneLightnessForContrast(primaryHue, secondarySat, 79.0, surfaceContainer, 5.5, 1.0);
  final onSecondary = _tuneLightnessForContrast(primaryHue, secondarySat, 17.0, secondary, 7.0, -1.0);
  final secondaryContainer = _hslColor(primaryHue, (secondarySat * 0.9).clamp(12.0, 32.0), 29.0);
  final onSecondaryContainer = _tuneLightnessForContrast(primaryHue, (secondarySat * 0.85).clamp(10.0, 34.0), 90.0, secondaryContainer, 7.0, 1.0);

  // Tertiary family
  final tertiary = _tuneLightnessForContrast(tertiaryHue, tertiarySat, 80.0, surfaceContainer, 5.5, 1.0);
  final onTertiary = _tuneLightnessForContrast(tertiaryHue, tertiarySat, 17.0, tertiary, 7.0, -1.0);
  final tertiaryContainer = _hslColor(tertiaryHue, (tertiarySat * 0.65).clamp(16.0, 44.0), 29.0);
  final onTertiaryContainer = _tuneLightnessForContrast(tertiaryHue, (tertiarySat * 0.8).clamp(16.0, 56.0), 91.0, tertiaryContainer, 7.0, 1.0);

  // Inverse family (Snackbars)
  final inverseSurface = _hslColor(primaryHue, neutralSat, 90.0);
  final inverseOnSurface = _tuneLightnessForContrast(primaryHue, neutralSat, 18.0, inverseSurface, 10.0, -1.0);
  final inversePrimary = _tuneLightnessForContrast(primaryHue, (primarySat * 0.85).clamp(14.0, 72.0), 38.0, inverseSurface, 4.8, -1.0);

  return Material3DarkTokens(
    seed: seedColor,
    primary: primary,
    onPrimary: onPrimary,
    primaryContainer: primaryContainer,
    onPrimaryContainer: onPrimaryContainer,
    secondary: secondary,
    onSecondary: onSecondary,
    secondaryContainer: secondaryContainer,
    onSecondaryContainer: onSecondaryContainer,
    tertiary: tertiary,
    onTertiary: onTertiary,
    tertiaryContainer: tertiaryContainer,
    onTertiaryContainer: onTertiaryContainer,
    surfaceDim: surfaceDim,
    surface: surface,
    surfaceBright: surfaceBright,
    surfaceContainerLowest: surfaceContainerLowest,
    surfaceContainerLow: surfaceContainerLow,
    surfaceContainer: surfaceContainer,
    surfaceContainerHigh: surfaceContainerHigh,
    surfaceContainerHighest: surfaceContainerHighest,
    onSurface: onSurface,
    onSurfaceVariant: onSurfaceVariant,
    outline: outline,
    outlineVariant: outlineVariant,
    inverseSurface: inverseSurface,
    inverseOnSurface: inverseOnSurface,
    inversePrimary: inversePrimary,
    error: const Color(0xFFFFB4AB),
    onError: const Color(0xFF690005),
    errorContainer: const Color(0xFF93000A),
    onErrorContainer: const Color(0xFFFFDAD6),
  );
}
