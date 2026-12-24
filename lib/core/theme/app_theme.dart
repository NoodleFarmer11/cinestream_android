import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'material3_theme.dart';

class CineStreamThemeFlags extends ThemeExtension<CineStreamThemeFlags> {
  final bool isMaterial3;
  final Material3DarkTokens? m3Tokens;

  const CineStreamThemeFlags({
    this.isMaterial3 = false,
    this.m3Tokens,
  });

  @override
  CineStreamThemeFlags copyWith({bool? isMaterial3, Material3DarkTokens? m3Tokens}) {
    return CineStreamThemeFlags(
      isMaterial3: isMaterial3 ?? this.isMaterial3,
      m3Tokens: m3Tokens ?? this.m3Tokens,
    );
  }

  @override
  CineStreamThemeFlags lerp(ThemeExtension<CineStreamThemeFlags>? other, double t) {
    if (other is! CineStreamThemeFlags) return this;
    return t < 0.5 ? this : other;
  }
}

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
  final bool isMaterial3;
  final Material3DarkTokens? m3Tokens;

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
    this.isMaterial3 = false,
    this.m3Tokens,
  });
}

String _activeM3SeedHex = kMaterial3DefaultSeedHex;

void setActiveMaterial3Seed(String hex) {
  _activeM3SeedHex = hex.trim().isNotEmpty ? hex.trim() : kMaterial3DefaultSeedHex;
}

AppThemePreset buildMaterial3Preset([String? seedHex]) {
  final tokens = buildMaterial3DarkTokens(parseSeedHex(seedHex ?? _activeM3SeedHex));
  return AppThemePreset(
    id: 'material_3',
    name: 'Material Design 3',
    background: tokens.surfaceDim,
    surface: tokens.surfaceContainer,
    surfaceElevated: tokens.surfaceContainerHigh,
    border: tokens.outlineVariant,
    accent: tokens.primary,
    accentInk: tokens.onPrimary,
    textPrimary: tokens.onSurface,
    textSecondary: tokens.onSurfaceVariant,
    swatches: [
      tokens.primary,
      tokens.secondaryContainer,
      tokens.tertiary,
      tokens.surfaceContainerHighest,
    ],
    isMaterial3: true,
    m3Tokens: tokens,
  );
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
  AppThemePreset(
    id: 'material_3',
    name: 'Material Design 3',
    background: Color(0xFF111318),
    surface: Color(0xFF1D2024),
    surfaceElevated: Color(0xFF282A2F),
    border: Color(0xFF44474F),
    accent: Color(0xFFA8C7FA),
    accentInk: Color(0xFF062E6F),
    textPrimary: Color(0xFFE2E2E9),
    textSecondary: Color(0xFFC4C6D0),
    swatches: [Color(0xFFA8C7FA), Color(0xFF3E4759), Color(0xFFD6BEE4), Color(0xFF282A2F)],
    isMaterial3: true,
  ),
];

AppThemePreset findThemePreset(String id, {String? seedHex}) {
  if (id == 'material_3' || id == 'material-3') {
    return buildMaterial3Preset(seedHex);
  }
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

  if (preset.isMaterial3) {
    final m3 = preset.m3Tokens ?? buildMaterial3DarkTokens(parseSeedHex(_activeM3SeedHex));
    final cs = ColorScheme.dark(
      primary: m3.primary,
      onPrimary: m3.onPrimary,
      primaryContainer: m3.primaryContainer,
      onPrimaryContainer: m3.onPrimaryContainer,
      secondary: m3.secondary,
      onSecondary: m3.onSecondary,
      secondaryContainer: m3.secondaryContainer,
      onSecondaryContainer: m3.onSecondaryContainer,
      tertiary: m3.tertiary,
      onTertiary: m3.onTertiary,
      tertiaryContainer: m3.tertiaryContainer,
      onTertiaryContainer: m3.onTertiaryContainer,
      surface: m3.surface,
      surfaceContainerLowest: m3.surfaceContainerLowest,
      surfaceContainerLow: m3.surfaceContainerLow,
      surfaceContainer: m3.surfaceContainer,
      surfaceContainerHigh: m3.surfaceContainerHigh,
      surfaceContainerHighest: m3.surfaceContainerHighest,
      onSurface: m3.onSurface,
      onSurfaceVariant: m3.onSurfaceVariant,
      outline: m3.outline,
      outlineVariant: m3.outlineVariant,
      inverseSurface: m3.inverseSurface,
      onInverseSurface: m3.inverseOnSurface,
      inversePrimary: m3.inversePrimary,
      error: m3.error,
      onError: m3.onError,
      errorContainer: m3.errorContainer,
      onErrorContainer: m3.onErrorContainer,
    );

    return base.copyWith(
      scaffoldBackgroundColor: m3.surfaceDim,
      primaryColor: m3.primary,
      colorScheme: cs,
      textTheme: textTheme,
      extensions: [CineStreamThemeFlags(isMaterial3: true, m3Tokens: m3)],
      appBarTheme: AppBarTheme(
        backgroundColor: m3.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 1,
        foregroundColor: m3.onSurface,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: m3.onSurface,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: m3.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: m3.inverseOnSurface),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return m3.onPrimary;
          return m3.outline;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return m3.primary;
          return m3.surfaceContainerHighest;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return m3.primary;
          return m3.outline;
        }),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: m3.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: m3.primary,
        inactiveTrackColor: m3.surfaceContainerHighest,
        thumbColor: m3.primary,
        overlayColor: m3.primary.withOpacity(0.16),
        valueIndicatorColor: m3.primary,
        valueIndicatorTextStyle: TextStyle(
          color: m3.onPrimary,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: m3.surfaceContainerHighest,
        hintStyle: TextStyle(color: m3.onSurfaceVariant),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: m3.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: m3.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: m3.primary, width: 1.8),
        ),
      ),
      dividerColor: m3.outlineVariant,
    );
  }

  return base.copyWith(
    scaffoldBackgroundColor: preset.background,
    primaryColor: preset.accent,
    extensions: const [CineStreamThemeFlags(isMaterial3: false)],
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
