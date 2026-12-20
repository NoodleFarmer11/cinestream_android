import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppThemePreset {
  final String id;
  final String name;
  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color border;
  final Color accent;
  final Color accentInk;
  final Color textPrimary;
  final Color textSecondary;
  final List<Color> swatches;

  const AppThemePreset({
    required this.id,
    required this.name,
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.border,
    required this.accent,
    required this.accentInk,
    required this.textPrimary,
    required this.textSecondary,
    required this.swatches,
  });
}

/// Default CineStream Gold preset matches the reference mockup (deep navy slate + warm gold #F5B800),
/// plus all 10 curated presets synced with the CineStream web app.
const List<AppThemePreset> kThemePresets = [
  AppThemePreset(
    id: 'cinestream_gold',
    name: 'CineStream Gold',
    background: Color(0xFF0D111E),
    surface: Color(0xFF161C2E),
    surfaceElevated: Color(0xFF1F2740),
    border: Color(0x28FFFFFF),
    accent: Color(0xFFF5B800),
    accentInk: Color(0xFF0D111E),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFF9AA4BF),
    swatches: [Color(0xFFF5B800), Color(0xFF1F2740), Color(0xFF0D111E)],
  ),
  AppThemePreset(
    id: 'monochrome',
    name: 'Monochrome',
    background: Color(0xFF111319),
    surface: Color(0xFF1C1F2B),
    surfaceElevated: Color(0xFF252938),
    border: Color(0x24FFFFFF),
    accent: Color(0xFFFFFFFF),
    accentInk: Color(0xFF111319),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFFA8B0C2),
    swatches: [Color(0xFFFFFFFF), Color(0xFF475569), Color(0xFF111319)],
  ),
  AppThemePreset(
    id: 'catppuccin_mocha',
    name: 'Catppuccin',
    background: Color(0xFF1E1E2E),
    surface: Color(0xFF26263A),
    surfaceElevated: Color(0xFF313244),
    border: Color(0x2ECBA6F7),
    accent: Color(0xFFCBA6F7),
    accentInk: Color(0xFF11111B),
    textPrimary: Color(0xFFCDD6F4),
    textSecondary: Color(0xFFA6ADC8),
    swatches: [Color(0xFFCBA6F7), Color(0xFF89B4FA), Color(0xFFF5C2E7)],
  ),
  AppThemePreset(
    id: 'catppuccin_macchiato',
    name: 'Macchiato',
    background: Color(0xFF24273A),
    surface: Color(0xFF2D3148),
    surfaceElevated: Color(0xFF363A4F),
    border: Color(0x2E8AADF4),
    accent: Color(0xFF8AADF4),
    accentInk: Color(0xFF181926),
    textPrimary: Color(0xFFCAD3F5),
    textSecondary: Color(0xFFA5ADCB),
    swatches: [Color(0xFF8AADF4), Color(0xFFC6A0F6), Color(0xFFA6DA95)],
  ),
  AppThemePreset(
    id: 'rose_pine',
    name: 'Rosé Pine',
    background: Color(0xFF191724),
    surface: Color(0xFF1F1D2E),
    surfaceElevated: Color(0xFF26233A),
    border: Color(0x2EEBBCBA),
    accent: Color(0xFFEBBCBA),
    accentInk: Color(0xFF191724),
    textPrimary: Color(0xFFE0DEF4),
    textSecondary: Color(0xFF908CAA),
    swatches: [Color(0xFFEBBCBA), Color(0xFFC4A7E7), Color(0xFF9CCFD8)],
  ),
  AppThemePreset(
    id: 'rose_moon',
    name: 'Rosé Moon',
    background: Color(0xFF232136),
    surface: Color(0xFF2A273F),
    surfaceElevated: Color(0xFF393552),
    border: Color(0x2EC4A7E7),
    accent: Color(0xFFC4A7E7),
    accentInk: Color(0xFF232136),
    textPrimary: Color(0xFFE0DEF4),
    textSecondary: Color(0xFF908CAA),
    swatches: [Color(0xFFC4A7E7), Color(0xFFEA9A97), Color(0xFF9CCFD8)],
  ),
  AppThemePreset(
    id: 'dracula',
    name: 'Dracula',
    background: Color(0xFF282A36),
    surface: Color(0xFF303341),
    surfaceElevated: Color(0xFF3B3F52),
    border: Color(0x2EBD93F9),
    accent: Color(0xFFBD93F9),
    accentInk: Color(0xFF1E1F29),
    textPrimary: Color(0xFFF8F8F2),
    textSecondary: Color(0xFFB4B9CE),
    swatches: [Color(0xFFBD93F9), Color(0xFFFF79C6), Color(0xFF50FA7B)],
  ),
  AppThemePreset(
    id: 'tokyo_night',
    name: 'Tokyo Night',
    background: Color(0xFF1A1B26),
    surface: Color(0xFF222434),
    surfaceElevated: Color(0xFF2C2F44),
    border: Color(0x2E7AA2F7),
    accent: Color(0xFF7AA2F7),
    accentInk: Color(0xFF15161E),
    textPrimary: Color(0xFFC0CAF5),
    textSecondary: Color(0xFF9AA5CE),
    swatches: [Color(0xFF7AA2F7), Color(0xFFBB9AF7), Color(0xFF7DCFFF)],
  ),
  AppThemePreset(
    id: 'nord',
    name: 'Nord',
    background: Color(0xFF2E3440),
    surface: Color(0xFF353C4A),
    surfaceElevated: Color(0xFF3E4758),
    border: Color(0x2E88C0D0),
    accent: Color(0xFF88C0D0),
    accentInk: Color(0xFF242933),
    textPrimary: Color(0xFFECEFF4),
    textSecondary: Color(0xFFD8DEE9),
    swatches: [Color(0xFF88C0D0), Color(0xFF81A1C1), Color(0xFFA3BE8C)],
  ),
  AppThemePreset(
    id: 'gruvbox',
    name: 'Gruvbox',
    background: Color(0xFF1D2021),
    surface: Color(0xFF282828),
    surfaceElevated: Color(0xFF32302F),
    border: Color(0x2EFABD2F),
    accent: Color(0xFFFABD2F),
    accentInk: Color(0xFF1D2021),
    textPrimary: Color(0xFFEBDBB2),
    textSecondary: Color(0xFFBDAE93),
    swatches: [Color(0xFFFABD2F), Color(0xFFFE8019), Color(0xFFB8BB26)],
  ),
  AppThemePreset(
    id: 'amoled',
    name: 'AMOLED',
    background: Color(0xFF000000),
    surface: Color(0xFF0B0D12),
    surfaceElevated: Color(0xFF141821),
    border: Color(0x26FFFFFF),
    accent: Color(0xFF56E9F0),
    accentInk: Color(0xFF000000),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFA0A8B8),
    swatches: [Color(0xFF56E9F0), Color(0xFFFFFFFF), Color(0xFF000000)],
  ),
];

AppThemePreset findThemePreset(String id) {
  return kThemePresets.firstWhere(
    (p) => p.id == id,
    orElse: () => kThemePresets.first,
  );
}

ThemeData buildThemeData(AppThemePreset preset) {
  final base = ThemeData.dark(useMaterial3: true);
  final textTheme = GoogleFonts.beVietnamProTextTheme(base.textTheme).apply(
    bodyColor: preset.textPrimary,
    displayColor: preset.textPrimary,
  );

  return base.copyWith(
    scaffoldBackgroundColor: preset.background,
    primaryColor: preset.accent,
    colorScheme: ColorScheme.dark(
      primary: preset.accent,
      onPrimary: preset.accentInk,
      secondary: preset.accent,
      onSecondary: preset.accentInk,
      surface: preset.surface,
      onSurface: preset.textPrimary,
      error: const Color(0xFFF87171),
    ),
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: preset.textPrimary,
      titleTextStyle: textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        color: preset.textPrimary,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: preset.surfaceElevated,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: preset.textPrimary),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: preset.accent,
      inactiveTrackColor: Colors.white.withOpacity(0.14),
      thumbColor: preset.accent,
      overlayColor: preset.accent.withOpacity(0.18),
      valueIndicatorColor: preset.accent,
      valueIndicatorTextStyle: TextStyle(
        color: preset.accentInk,
        fontWeight: FontWeight.w700,
        fontSize: 12,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: preset.surface,
      hintStyle: TextStyle(color: preset.textSecondary.withOpacity(0.8)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: preset.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: preset.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: preset.accent, width: 1.5),
      ),
    ),
    dividerColor: Colors.white.withOpacity(0.08),
  );
}
