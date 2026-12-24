import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cinestream_android/core/router/app_router.dart';
import 'package:cinestream_android/core/theme/app_theme.dart';
import 'package:cinestream_android/core/theme/material3_theme.dart';
import 'package:cinestream_android/data/models/user_models.dart';

void main() {
  group('resolveDeepLinkRedirect', () {
    test('redirects Google OAuth PKCE callback to /profile', () {
      expect(
        resolveDeepLinkRedirect(
          Uri.parse('cinestream://login-callback/?code=8da80173-9fbe-448f-94e7-5c746ea61393'),
        ),
        '/profile',
      );
      expect(
        resolveDeepLinkRedirect(
          Uri.parse('cinestream://login-callback#access_token=abc'),
        ),
        '/profile',
      );
      expect(
        resolveDeepLinkRedirect(Uri.parse('/login-callback?code=xyz')),
        '/profile',
      );
    });

    test('maps kawaihost.qzz.io App Links to internal routes', () {
      expect(
        resolveDeepLinkRedirect(Uri.parse('https://kawaihost.qzz.io/#/phim/frieren')),
        '/movie/frieren',
      );
      expect(
        resolveDeepLinkRedirect(Uri.parse('https://kawaihost.qzz.io/#/ho-so/user-123')),
        '/profile/user-123',
      );
      expect(
        resolveDeepLinkRedirect(Uri.parse('https://kawaihost.qzz.io/#/bang-xep-hang')),
        '/leaderboard',
      );
      expect(
        resolveDeepLinkRedirect(Uri.parse('https://kawaihost.qzz.io/#/watchlist')),
        '/watchlist',
      );
    });

    test('leaves normal in-app routes untouched', () {
      expect(resolveDeepLinkRedirect(Uri.parse('/home')), isNull);
      expect(resolveDeepLinkRedirect(Uri.parse('/movie/abc')), isNull);
      expect(resolveDeepLinkRedirect(Uri.parse('/player/abc?ep=tap-1')), isNull);
    });
  });

  group('Material Design 3 dynamic tonal palette', () {
    test('enforces WCAG AA contrast across colorful and achromatic seeds', () {
      final seeds = [
        const Color(0xFFA8C7FA),
        const Color(0xFFE11D48),
        const Color(0xFF34D399),
        const Color(0xFFF5B800),
        const Color(0xFFFFFFFF),
        const Color(0xFF000000),
      ];
      for (final seed in seeds) {
        final t = buildMaterial3DarkTokens(seed);
        expect(contrastRatio(t.onPrimary, t.primary), greaterThanOrEqualTo(4.5));
        expect(contrastRatio(t.onPrimaryContainer, t.primaryContainer), greaterThanOrEqualTo(4.5));
        expect(contrastRatio(t.onSecondary, t.secondary), greaterThanOrEqualTo(4.5));
        expect(contrastRatio(t.onSecondaryContainer, t.secondaryContainer), greaterThanOrEqualTo(4.5));
        expect(contrastRatio(t.onTertiary, t.tertiary), greaterThanOrEqualTo(4.5));
        expect(contrastRatio(t.onTertiaryContainer, t.tertiaryContainer), greaterThanOrEqualTo(4.5));
        expect(contrastRatio(t.onSurface, t.surface), greaterThanOrEqualTo(7.0));
        expect(contrastRatio(t.onSurfaceVariant, t.surfaceContainerHigh), greaterThanOrEqualTo(4.5));
        expect(contrastRatio(t.inverseOnSurface, t.inverseSurface), greaterThanOrEqualTo(7.0));
      }
    });

    test('findThemePreset resolves both material_3 and material-3 ids', () {
      final a = findThemePreset('material_3', seedHex: '#E11D48');
      final b = findThemePreset('material-3', seedHex: '#E11D48');
      expect(a.isMaterial3, isTrue);
      expect(b.isMaterial3, isTrue);
      expect(a.accent, equals(b.accent));
      expect(a.m3Tokens, isNotNull);
    });
  });

  test('AppUserSettings serializes m3SeedColor and animationsEnabled', () {
    const initial = AppUserSettings(
      themePreset: 'material_3',
      m3SeedColor: '#E11D48',
      animationsEnabled: false,
    );
    final decoded = AppUserSettings.fromJson(initial.toJson());
    expect(decoded.themePreset, 'material_3');
    expect(decoded.m3SeedColor, '#E11D48');
    expect(decoded.animationsEnabled, isFalse);
  });
}
