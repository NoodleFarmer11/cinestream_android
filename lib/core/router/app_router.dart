import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../data/repositories/app_providers.dart';
import '../ota/ota_updater.dart';
import '../utils/haptics.dart';
import '../../features/home/home_screen.dart';
import '../../features/movie_detail/movie_detail_screen.dart';
import '../../features/player/player_screen.dart';
import '../../features/profile/admin_screen.dart';
import '../../features/profile/auth_screen.dart';
import '../../features/profile/profile_customize_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/profile/public_profile_screen.dart';
import '../../features/profile/settings_screen.dart';
import '../../features/leaderboard/leaderboard_screen.dart';
import '../../features/search/catalog_screen.dart';
import '../../features/search/search_screen.dart';
import '../../features/watchlist/favorites_screen.dart';
import '../../features/watchlist/history_screen.dart';
import '../../features/watchlist/watchlist_screen.dart';
import '../theme/app_theme.dart';
import '../widgets/christmas_effects.dart';

CustomTransitionPage<void> _buildSmoothPage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: const Duration(milliseconds: 280),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.035),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Resolves external OAuth callbacks and kawaihost.qzz.io App Links into
/// valid in-app GoRouter paths so deep links never hit GoException.
String? resolveDeepLinkRedirect(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  final host = uri.host.toLowerCase();
  final pathLower = uri.path.toLowerCase();
  final q = uri.queryParameters;

  final isAuthCallback = scheme == 'cinestream' ||
      host == 'login-callback' ||
      pathLower == '/login-callback' ||
      pathLower.startsWith('/login-callback/') ||
      ((q.containsKey('code') ||
              q.containsKey('access_token') ||
              q.containsKey('refresh_token') ||
              q.containsKey('error_description')) &&
          !pathLower.startsWith('/movie') &&
          !pathLower.startsWith('/player'));

  if (isAuthCallback) {
    return '/profile';
  }

  if (host == 'kawaihost.qzz.io' || host == 'www.kawaihost.qzz.io') {
    final target = uri.fragment.isNotEmpty ? uri.fragment : uri.path;
    final clean = target.startsWith('/') ? target : '/$target';
    final segments = clean.split('?').first.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty) return '/home';
    if (segments[0] == 'phim' && segments.length >= 2) {
      return '/movie/${Uri.encodeComponent(segments[1])}';
    }
    if (segments[0] == 'ho-so' && segments.length >= 2) {
      return '/profile/${Uri.encodeComponent(segments[1])}';
    }
    if (segments[0] == 'bang-xep-hang') {
      return '/leaderboard';
    }
    if (segments[0] == 'watchlist') {
      return '/watchlist';
    }
    return '/home';
  }

  return null;
}

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/home',
    redirect: (context, state) => resolveDeepLinkRedirect(state.uri),
    errorBuilder: (context, state) => _DeepLinkFallbackScreen(uri: state.uri),
    routes: [
      GoRoute(
        path: '/login-callback',
        redirect: (_, __) => '/profile',
      ),
      StatefulShellRoute(
        navigatorContainerBuilder: (context, navigationShell, children) {
          return Consumer(
            builder: (_, ref, __) => AnimatedBranchContainer(
              currentIndex: navigationShell.currentIndex,
              animationsEnabled:
                  ref.watch(settingsControllerProvider).animationsEnabled,
              children: children,
            ),
          );
        },
        builder: (context, state, navigationShell) {
          return _FloatingNavScaffold(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (_, __) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/search',
                builder: (_, __) => const SearchScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/watchlist',
                builder: (_, __) => const WatchlistScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (_, __) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/movie/:slug',
        pageBuilder: (_, state) => _buildSmoothPage(
          state,
          MovieDetailScreen(slug: state.pathParameters['slug'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/player/:slug',
        pageBuilder: (_, state) {
          final slug = state.pathParameters['slug'] ?? '';
          final server = int.tryParse(state.uri.queryParameters['server'] ?? '') ?? 0;
          final ep = state.uri.queryParameters['ep'] ?? '';
          final party = state.uri.queryParameters['party'] ?? '';
          final passHash = state.extra is String ? state.extra as String : '';
          return _buildSmoothPage(
            state,
            PlayerScreen(
              slug: slug,
              initialServer: server,
              initialEpSlug: ep,
              initialPartyCode: party,
              initialPartyPasswordHash: passHash,
            ),
          );
        },
      ),
      GoRoute(
        path: '/catalog/:type/:slug',
        pageBuilder: (_, state) => _buildSmoothPage(
          state,
          CatalogScreen(
            type: state.pathParameters['type'] ?? 'danh-sach',
            slug: state.pathParameters['slug'] ?? 'phim-moi-cap-nhat',
            title: state.uri.queryParameters['title'],
          ),
        ),
      ),
      GoRoute(
        path: '/favorites',
        pageBuilder: (_, state) => _buildSmoothPage(state, const FavoritesScreen()),
      ),
      GoRoute(
        path: '/history',
        pageBuilder: (_, state) => _buildSmoothPage(state, const HistoryScreen()),
      ),
      GoRoute(
        path: '/settings',
        pageBuilder: (_, state) => _buildSmoothPage(state, const SettingsScreen()),
      ),
      GoRoute(
        path: '/auth',
        pageBuilder: (_, state) => _buildSmoothPage(state, const AuthScreen()),
      ),
      GoRoute(
        path: '/admin',
        pageBuilder: (_, state) => _buildSmoothPage(state, const AdminScreen()),
      ),
      GoRoute(
        path: '/leaderboard',
        pageBuilder: (_, state) => _buildSmoothPage(state, const LeaderboardScreen()),
      ),
      GoRoute(
        path: '/profile/customize',
        pageBuilder: (_, state) => _buildSmoothPage(state, const ProfileCustomizeScreen()),
      ),
      GoRoute(
        path: '/profile/:userId',
        pageBuilder: (_, state) => _buildSmoothPage(
          state,
          PublicProfileScreen(userId: state.pathParameters['userId'] ?? ''),
        ),
      ),
    ],
  );
});

class _DeepLinkFallbackScreen extends StatefulWidget {
  final Uri uri;
  const _DeepLinkFallbackScreen({required this.uri});

  @override
  State<_DeepLinkFallbackScreen> createState() => _DeepLinkFallbackScreenState();
}

class _DeepLinkFallbackScreenState extends State<_DeepLinkFallbackScreen> {
  @override
  void initState() {
    super.initState();
    final target = resolveDeepLinkRedirect(widget.uri) ?? '/home';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.go(target);
    });
  }

  @override
  Widget build(BuildContext context) {
    final target = resolveDeepLinkRedirect(widget.uri) ?? '/home';
    final accent = Theme.of(context).colorScheme.primary;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: accent),
              const SizedBox(height: 16),
              const Text(
                'Đang chuyển hướng...',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () => context.go(target),
                child: const Text('Về Trang chủ'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AnimatedBranchContainer extends StatefulWidget {
  final int currentIndex;
  final List<Widget> children;
  final bool animationsEnabled;

  const AnimatedBranchContainer({
    super.key,
    required this.currentIndex,
    required this.children,
    this.animationsEnabled = true,
  });

  @override
  State<AnimatedBranchContainer> createState() =>
      _AnimatedBranchContainerState();
}

class _AnimatedBranchContainerState extends State<AnimatedBranchContainer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  int _outgoingIndex = -1;
  double _direction = 1.0;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      value: 1.0,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed &&
            _outgoingIndex != -1 &&
            mounted) {
          setState(() => _outgoingIndex = -1);
        }
      });
  }

  @override
  void didUpdateWidget(covariant AnimatedBranchContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentIndex != oldWidget.currentIndex) {
      if (!widget.animationsEnabled) {
        _outgoingIndex = -1;
        _ctrl.value = 1.0;
        return;
      }
      _outgoingIndex = oldWidget.currentIndex;
      _direction = widget.currentIndex > oldWidget.currentIndex ? 1.0 : -1.0;
      _ctrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.children.isEmpty) return const SizedBox.shrink();
    final safeIndex = widget.currentIndex.clamp(0, widget.children.length - 1);

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        final t = Curves.easeOutCubic.transform(_ctrl.value);
        final animating = _outgoingIndex != -1 && _ctrl.isAnimating;

        return Stack(
          fit: StackFit.expand,
          children: List.generate(widget.children.length, (i) {
            final isCurrent = i == safeIndex;
            final isOutgoing = i == _outgoingIndex && animating;
            final visible = isCurrent || isOutgoing;

            final double opacity = isCurrent
                ? (animating ? t : 1.0)
                : (isOutgoing ? (1.0 - t) : 0.0);
            final double dx = isCurrent
                ? (animating ? (1.0 - t) * 0.035 * _direction : 0.0)
                : (isOutgoing ? -t * 0.035 * _direction : 0.0);
            final double scale = isCurrent
                ? (animating ? (0.988 + 0.012 * t) : 1.0)
                : 1.0;

            return Offstage(
              offstage: !visible,
              child: IgnorePointer(
                ignoring: !isCurrent,
                child: Opacity(
                  opacity: opacity.clamp(0.0, 1.0),
                  child: FractionalTranslation(
                    translation: Offset(dx, 0),
                    child: Transform.scale(
                      scale: scale,
                      child: TickerMode(
                        enabled: isCurrent,
                        child: widget.children[i],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

class _FloatingNavScaffold extends ConsumerStatefulWidget {
  final StatefulNavigationShell navigationShell;

  const _FloatingNavScaffold({required this.navigationShell});

  @override
  ConsumerState<_FloatingNavScaffold> createState() => _FloatingNavScaffoldState();
}

class _FloatingNavScaffoldState extends ConsumerState<_FloatingNavScaffold>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _pillCtrl;
  double _fromIndex = 0;
  double _toIndex = 0;
  int _prevBranch = 0;
  DateTime? _lastOtaCheck;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _prevBranch = widget.navigationShell.currentIndex;
    _fromIndex = _prevBranch.toDouble();
    _toIndex = _prevBranch.toDouble();
    _pillCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      value: 1.0,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(otaUpdateProvider.notifier).loadAppInfo();
        _triggerSilentOtaCheck();
      }
    });
  }

  void _triggerSilentOtaCheck() {
    _lastOtaCheck = DateTime.now();
    ref.read(otaUpdateProvider.notifier).checkForUpdates(silent: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      final otaStatus = ref.read(otaUpdateProvider).status;
      final elapsed = _lastOtaCheck == null
          ? const Duration(hours: 1)
          : DateTime.now().difference(_lastOtaCheck!);
      if (elapsed >= const Duration(minutes: 10) || otaStatus == OtaStatus.idle) {
        _triggerSilentOtaCheck();
      }
    }
  }

  @override
  void didUpdateWidget(covariant _FloatingNavScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.navigationShell.currentIndex;
    if (next != _prevBranch) {
      _animateTo(next);
    }
  }

  void _animateTo(int nextIndex) {
    final animate = ref.read(settingsControllerProvider).animationsEnabled;
    if (!animate) {
      _fromIndex = nextIndex.toDouble();
      _toIndex = nextIndex.toDouble();
      _prevBranch = nextIndex;
      _pillCtrl.value = 1.0;
      return;
    }
    final t = Curves.easeOutCubic.transform(_pillCtrl.value);
    final currentPos = lerpDouble(_fromIndex, _toIndex, t) ?? _toIndex;
    _fromIndex = currentPos;
    _toIndex = nextIndex.toDouble();
    _prevBranch = nextIndex;
    _pillCtrl.forward(from: 0.0);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pillCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    final preset = findThemePreset(settings.themePreset, seedHex: settings.m3SeedColor);
    final m3 = preset.isMaterial3 ? preset.m3Tokens : null;
    final currentIndex = widget.navigationShell.currentIndex;
    final christmasActive = settings.isChristmasActive;

    const items = [
      (icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: 'Trang chủ'),
      (icon: Icons.search_rounded, activeIcon: Icons.search_rounded, label: 'Tìm kiếm'),
      (icon: Icons.favorite_border_rounded, activeIcon: Icons.favorite_rounded, label: 'Watchlist'),
      (icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded, label: 'Tài khoản'),
    ];

    return Scaffold(
      extendBody: true,
      body: Stack(
        children: [
          widget.navigationShell,
          // Pure-black bottom fade behind floating nav pill so Android's black nav bar blends seamlessly
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 163 + MediaQuery.paddingOf(context).bottom,
            child: const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    stops: [0.0, 0.24, 0.54, 0.80, 1.0],
                    colors: [
                      Colors.black,
                      Color(0xEB000000),
                      Color(0x8C000000),
                      Color(0x2E000000),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          const Positioned(
            left: 16,
            right: 16,
            bottom: 107,
            child: OtaUpdateBanner(),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(22, 0, 22, 29),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: BackdropFilter(
            filter: m3 != null
                ? ImageFilter.blur(sigmaX: 0, sigmaY: 0)
                : ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              height: 64,
              decoration: BoxDecoration(
                color: m3 != null
                    ? m3.surfaceContainer
                    : preset.surfaceElevated.withOpacity(
                        christmasActive ? 0.80 : 0.76,
                      ),
                borderRadius: BorderRadius.circular(32),
                border: Border.all(
                  color: christmasActive
                      ? const Color(0x99D8F0FF)
                      : (m3 != null
                          ? m3.outlineVariant
                          : Colors.white.withOpacity(0.16)),
                  width: christmasActive ? 1.2 : 1.0,
                ),
                boxShadow: m3 != null
                    ? [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.28),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ]
                    : [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.42),
                          blurRadius: 24,
                          offset: const Offset(0, 10),
                        ),
                        if (christmasActive)
                          const BoxShadow(
                            color: Color(0x33A8DCFF),
                            blurRadius: 18,
                            spreadRadius: 1,
                          ),
                      ],
              ),
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final maxWidth = constraints.maxWidth;
                        final slotWidth = maxWidth / items.length;
                        return Stack(
                          alignment: Alignment.centerLeft,
                          children: [
                            // Shared elastic liquid sliding pill
                            AnimatedBuilder(
                              animation: _pillCtrl,
                              builder: (_, __) {
                                final t = Curves.easeOutCubic.transform(_pillCtrl.value);
                                final travel = (_toIndex - _fromIndex).abs();
                                final stretch = math.sin(t * math.pi) *
                                    math.min(slotWidth * 0.42, slotWidth * 0.22 * travel);
                                final center = lerpDouble(_fromIndex, _toIndex, t) ?? _toIndex;
                                final pillWidth = (slotWidth - 8) + stretch;
                                final double pillLeft = ((center + 0.5) * slotWidth - pillWidth / 2)
                                    .clamp(0.0, math.max(0.0, maxWidth - pillWidth))
                                    .toDouble();
                                return Positioned(
                                  left: pillLeft,
                                  top: 0,
                                  bottom: 0,
                                  width: pillWidth,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: m3 != null
                                          ? m3.secondaryContainer
                                          : preset.accent.withOpacity(0.20),
                                      borderRadius: BorderRadius.circular(24),
                                      border: m3 != null
                                          ? null
                                          : Border.all(
                                              color: preset.accent.withOpacity(0.48),
                                              width: 1.1,
                                            ),
                                      boxShadow: m3 != null
                                          ? null
                                          : [
                                              BoxShadow(
                                                color: preset.accent.withOpacity(0.22),
                                                blurRadius: 12,
                                              ),
                                            ],
                                    ),
                                  ),
                                );
                              },
                            ),
                            Row(
                              children: List.generate(items.length, (i) {
                                final active = i == currentIndex;
                                final item = items[i];
                                final iconColor = m3 != null
                                    ? (active
                                        ? m3.onSecondaryContainer
                                        : m3.onSurfaceVariant)
                                    : (active
                                        ? preset.accent
                                        : Colors.white.withOpacity(0.75));
                                return Expanded(
                                  child: InkWell(
                                    onTap: () {
                                      AppHaptics.selection(settings.hapticEnabled);
                                      _animateTo(i);
                                      widget.navigationShell.goBranch(
                                        i,
                                        initialLocation: i == currentIndex,
                                      );
                                    },
                                    borderRadius: BorderRadius.circular(24),
                                    child: Center(
                                      child: AnimatedScale(
                                        scale: (active && settings.animationsEnabled) ? 1.1 : 1.0,
                                        duration: const Duration(milliseconds: 220),
                                        curve: Curves.easeOutCubic,
                                        child: Icon(
                                          active ? item.activeIcon : item.icon,
                                          color: iconColor,
                                          size: 25,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  if (christmasActive)
                    const Positioned.fill(
                      child: ChristmasNavFrostOverlay(borderRadius: 32),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
