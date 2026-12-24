import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/launch_splash_overlay.dart';
import 'data/repositories/app_providers.dart';

class CineStreamApp extends ConsumerStatefulWidget {
  const CineStreamApp({super.key});

  @override
  ConsumerState<CineStreamApp> createState() => _CineStreamAppState();
}

class _CineStreamAppState extends ConsumerState<CineStreamApp> {
  bool _showLaunch = true;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    setActiveMaterial3Seed(settings.m3SeedColor);
    final preset = findThemePreset(
      settings.themePreset,
      seedHex: settings.m3SeedColor,
    );
    final router = ref.watch(appRouterProvider);
    final site = ref.watch(siteSettingsProvider).valueOrNull;
    final auth = ref.watch(authControllerProvider);

    final showMaintenance =
        site != null && site.maintenanceMode && !auth.isAdmin;
    final showSplash = _showLaunch && settings.animationsEnabled;

    return MaterialApp.router(
      title: 'CineStream',
      debugShowCheckedModeBanner: false,
      theme: buildThemeData(preset),
      routerConfig: router,
      builder: (context, child) {
        if (showMaintenance) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.build_circle_outlined, size: 54, color: preset.accent),
                    const SizedBox(height: 16),
                    const Text(
                      'CineStream đang nâng cấp',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      site.maintenanceMessage,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: preset.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        return Stack(
          children: [
            child ?? const SizedBox.shrink(),
            if (showSplash)
              LaunchSplashOverlay(
                preset: preset,
                christmasMode: settings.isChristmasActive,
                onFinished: () {
                  if (mounted) setState(() => _showLaunch = false);
                },
              ),
          ],
        );
      },
    );
  }
}
