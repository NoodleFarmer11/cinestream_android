import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../core/config/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/haptics.dart';
import '../../core/watch_party/qr_parser.dart';
import '../../core/watch_party/watch_together_service.dart';
import '../../core/watch_party/watch_together_sheet.dart';
import '../../core/widgets/christmas_effects.dart';
import '../../core/widgets/glass_widgets.dart';
import '../../data/models/movie_models.dart';
import '../../data/repositories/app_providers.dart';
import 'random_movie_sheet.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final PageController _heroCtrl = PageController(viewportFraction: 0.62);
  Timer? _heroTimer;
  int _heroIndex = 0;
  bool _playingInlineTrailer = false;
  WebViewController? _heroWebCtrl;

  // 0: Tất cả | 1: Phim Lẻ | 2: Phim Bộ | 3: Hoạt Hình | 4: TV Shows
  int _topTab = 0;
  String _selectedCat = 'all';
  bool _loading = true;
  bool _loadingCat = false;
  bool _tabSwitching = false;
  String? _error;
  bool _dismissedBanner = false;

  // Completely isolated per-tab sources (fixes Phim Lẻ vs Phim Bộ identical feed)
  final Map<int, List<MovieSummary>> _tabPrimaryLists = {};
  final Map<int, List<HeroSlideItem>> _tabHeroSlides = {};
  final Set<int> _enrichingTabs = {};

  List<MovieSummary> _newReleases = [];
  List<MovieSummary> _categoryMovies = [];
  List<MovieSummary> _moviesList = [];
  List<MovieSummary> _seriesList = [];
  List<MovieSummary> _animeList = [];
  List<MovieSummary> _tvShowsList = [];
  WatchLobbyService? _lobbyService;
  List<WatchRoomInfo> _activeRooms = [];

  static const List<(int, String)> _tabs = [
    (0, 'Tất cả'),
    (1, 'Phim Lẻ'),
    (2, 'Phim Bộ'),
    (3, 'Hoạt Hình'),
    (4, 'TV Shows'),
  ];

  @override
  void initState() {
    super.initState();
    _loadHome();
    ref.read(supabaseSourceProvider).recordSiteVisit();
    _lobbyService = WatchLobbyService(
      onRoomsUpdate: (rooms) {
        if (mounted) setState(() => _activeRooms = rooms);
      },
    );
  }

  @override
  void dispose() {
    _lobbyService?.dispose();
    _heroTimer?.cancel();
    _heroCtrl.dispose();
    super.dispose();
  }

  List<HeroSlideItem> get _activeSlides => _tabHeroSlides[_topTab] ?? const [];

  void _startHeroAutoScroll() {
    _heroTimer?.cancel();
    if (_activeSlides.length <= 1 || _playingInlineTrailer) return;
    _heroTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!mounted || _playingInlineTrailer || _activeSlides.length <= 1) return;
      final next = (_heroIndex + 1) % _activeSlides.length;
      if (_heroCtrl.hasClients) {
        _heroCtrl.animateToPage(
          next,
          duration: const Duration(milliseconds: 520),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _toggleInlineTrailer(HeroSlideItem slide) {
    if (_playingInlineTrailer) {
      setState(() {
        _playingInlineTrailer = false;
        _heroWebCtrl = null;
      });
      _startHeroAutoScroll();
      return;
    }
    if (slide.trailerKey.isEmpty) {
      _openTrailerSheet(slide.movie.name, slide.trailerKey);
      return;
    }
    _heroTimer?.cancel();
    final url =
        'https://www.youtube.com/embed/${slide.trailerKey}?autoplay=1&rel=0&modestbranding=1&playsinline=1';
    final wc = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..loadRequest(Uri.parse(url));
    setState(() {
      _heroWebCtrl = wc;
      _playingInlineTrailer = true;
    });
  }

  void _openTrailerSheet(String title, String trailerKey) {
    if (trailerKey.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Hiện chưa có trailer cho "$title".')),
      );
      return;
    }
    final webCtrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..loadRequest(
        Uri.parse('https://www.youtube.com/embed/$trailerKey?autoplay=1&rel=0&playsinline=1'),
      );
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.black,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SafeArea(
        child: SizedBox(
          height: 300,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Trailer • $title',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                    ),
                  ],
                ),
              ),
              Expanded(child: WebViewWidget(controller: webCtrl)),
            ],
          ),
        ),
      ),
    );
  }

  List<MovieSummary> _dedup(List<MovieSummary> items, Set<String> hidden) {
    final seen = <String>{};
    final out = <MovieSummary>[];
    for (final m in items) {
      final key = m.slug.toLowerCase();
      if (key.isEmpty || hidden.contains(key) || !seen.add(key)) continue;
      out.add(m);
    }
    return out;
  }

  List<HeroSlideItem> _placeholderSlides(List<MovieSummary> pool) {
    return pool
        .take(6)
        .map((m) => HeroSlideItem(movie: m, imdbScore: m.imdbScore))
        .toList();
  }

  Future<void> _enrichTabHero(int tab) async {
    if (_enrichingTabs.contains(tab)) return;
    final pool = _tabPrimaryLists[tab] ?? const [];
    if (pool.isEmpty) return;
    _enrichingTabs.add(tab);
    try {
      final api = ref.read(nguoncApiProvider);
      final slides = await api.resolveHeroSlides(pool, limit: 6);
      if (!mounted || slides.isEmpty) return;
      setState(() {
        _tabHeroSlides[tab] = slides;
        if (_topTab == tab && _heroIndex >= slides.length) {
          _heroIndex = 0;
        }
      });
      if (_topTab == tab) _startHeroAutoScroll();
    } catch (_) {
    } finally {
      _enrichingTabs.remove(tab);
    }
  }

  Future<void> _loadHome() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ref.read(nguoncApiProvider);
      final site = ref.read(siteSettingsProvider).valueOrNull;
      final hidden = site?.hiddenSlugs.map((e) => e.toLowerCase()).toSet() ?? const <String>{};

      final results = await Future.wait([
        api.getLatestFilms(page: 1),
        api.getFilmsByList('phim-le', page: 1),
        api.getFilmsByList('phim-le', page: 2),
        api.getFilmsByList('phim-bo', page: 1),
        api.getFilmsByList('phim-bo', page: 2),
        api.getFilmsByList('hoat-hinh', page: 1),
        api.getFilmsByList('tv-shows', page: 1),
      ]);

      final latest = _dedup(results[0].items, hidden);
      final movies = _dedup([...results[1].items, ...results[2].items], hidden);
      final series = _dedup([...results[3].items, ...results[4].items], hidden);
      final anime = _dedup(results[5].items, hidden);
      final tvShows = _dedup(results[6].items, hidden);
      final mixed = _dedup([...latest.take(6), ...movies.take(6), ...series.take(6)], hidden);

      if (!mounted) return;
      setState(() {
        _newReleases = latest;
        _moviesList = movies;
        _seriesList = series;
        _animeList = anime;
        _tvShowsList = tvShows;
        _categoryMovies = latest;

        _tabPrimaryLists[0] = mixed;
        _tabPrimaryLists[1] = movies;
        _tabPrimaryLists[2] = series;
        _tabPrimaryLists[3] = anime;
        _tabPrimaryLists[4] = tvShows;

        // Seed instant placeholders for every tab
        for (final entry in _tabPrimaryLists.entries) {
          _tabHeroSlides[entry.key] = _placeholderSlides(entry.value);
        }
        _heroIndex = 0;
        _loading = false;
      });
      _startHeroAutoScroll();

      // Enrich active tab first (then preload Phim Lẻ & Phim Bộ logos/trailers)
      unawaited(_enrichTabHero(_topTab));
      if (_topTab != 1) unawaited(_enrichTabHero(1));
      if (_topTab != 2) unawaited(_enrichTabHero(2));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Không thể tải danh sách phim. Hãy kiểm tra kết nối mạng.';
      });
    }
  }

  void _switchTab(int nextTab) {
    if (_topTab == nextTab || _tabSwitching) return;
    final haptic = ref.read(settingsControllerProvider).hapticEnabled;
    AppHaptics.selection(haptic);
    _tabSwitching = true;
    _heroTimer?.cancel();
    setState(() {
      _topTab = nextTab;
      _heroIndex = 0;
      _playingInlineTrailer = false;
      _heroWebCtrl = null;
    });
    if (_heroCtrl.hasClients) {
      _heroCtrl.jumpToPage(0);
    }
    _startHeroAutoScroll();
    unawaited(_enrichTabHero(nextTab));
    Future.delayed(const Duration(milliseconds: 120), () {
      _tabSwitching = false;
    });
  }

  Future<void> _selectCategory(String slug) async {
    final haptic = ref.read(settingsControllerProvider).hapticEnabled;
    AppHaptics.selection(haptic);
    setState(() {
      _selectedCat = slug;
      _loadingCat = true;
    });
    try {
      final api = ref.read(nguoncApiProvider);
      final res = slug == 'all'
          ? await api.getLatestFilms(page: 1)
          : await api.getFilmsByGenre(slug, page: 1);
      if (!mounted) return;
      setState(() {
        _categoryMovies = res.items;
        _loadingCat = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingCat = false);
    }
  }

  void _openRandomRoulette(AppThemePreset preset, bool hapticEnabled) {
    AppHaptics.light(hapticEnabled);
    final activePool = _tabPrimaryLists[_topTab] ?? _newReleases;
    showRandomMovieSheet(
      context,
      initialPool: activePool,
      preset: preset,
      hapticEnabled: hapticEnabled,
      onReshuffle: () async {
        final api = ref.read(nguoncApiProvider);
        final listSlug = switch (_topTab) {
          1 => 'phim-le',
          2 => 'phim-bo',
          3 => 'hoat-hinh',
          4 => 'tv-shows',
          _ => 'phim-moi-cap-nhat',
        };
        final page = (DateTime.now().millisecond % 5) + 1;
        final res = await api.getFilmsByList(listSlug, page: page);
        return res.items.isNotEmpty ? res.items : activePool;
      },
    );
  }

  Widget _buildAmbientBackdrop(AppThemePreset preset) {
    final slides = _activeSlides;
    if (slides.isEmpty) return const SizedBox.shrink();
    final active = slides[_heroIndex.clamp(0, slides.length - 1)];
    final imgUrl = active.movie.verticalPoster;
    final bgHeight = math.max(740.0, MediaQuery.sizeOf(context).height * 0.88);

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      height: bgHeight,
      child: IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRect(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 480),
                child: imgUrl.isEmpty
                    ? const SizedBox.shrink(key: ValueKey('empty_bg'))
                    : Opacity(
                        key: ValueKey('bg_${active.movie.slug}'),
                        opacity: 0.56,
                        child: ImageFiltered(
                          imageFilter: ImageFilter.blur(
                            sigmaX: 44,
                            sigmaY: 44,
                            tileMode: TileMode.clamp,
                          ),
                          child: Transform.scale(
                            scale: 1.18,
                            child: CachedNetworkImage(
                              imageUrl: imgUrl,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              height: double.infinity,
                              errorWidget: (_, __, ___) => const SizedBox.shrink(),
                            ),
                          ),
                        ),
                      ),
              ),
            ),
            // Smooth multi-stop fade directly into preset.background (no ShaderMask seam)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.28, 0.54, 0.74, 0.88, 1.0],
                  colors: [
                    preset.background.withOpacity(0.12),
                    preset.background.withOpacity(0.34),
                    preset.background.withOpacity(0.68),
                    preset.background.withOpacity(0.94),
                    preset.background,
                    preset.background,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCineviaHeader(AppThemePreset preset, bool hapticEnabled) {
    final auth = ref.watch(authControllerProvider);
    final christmasActive = ref.watch(settingsControllerProvider).isChristmasActive;
    final user = auth.user;

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
      child: Row(
        children: [
          // Minimalist CineStream Emblem matching Web (+ Santa Hat in Christmas Mode)
          CineStreamLogo(size: 36, christmasHat: christmasActive),
          const SizedBox(width: 9),
          const Text(
            'CineStream',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const Spacer(),
          Material(
            color: preset.surfaceElevated.withOpacity(0.8),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => _scanAndJoinQr(preset, hapticEnabled),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withOpacity(0.14)),
                ),
                child: Icon(Icons.qr_code_scanner_rounded, color: preset.textPrimary, size: 19),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: preset.surfaceElevated.withOpacity(0.8),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => _openWatchTogetherJoin(preset, hapticEnabled),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withOpacity(0.14)),
                ),
                child: Icon(Icons.groups_rounded, color: preset.textPrimary, size: 20),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: preset.surfaceElevated.withOpacity(0.8),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => _openRandomRoulette(preset, hapticEnabled),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withOpacity(0.14)),
                ),
                child: Icon(Icons.casino_outlined, color: preset.accent, size: 20),
              ),
            ),
          ),
          const SizedBox(width: 10),
          UserAvatarBadge(
            avatarUrl: user?.avatarUrl ?? '',
            fallbackName: user?.fullName ?? '',
            size: 38,
            preset: preset,
            onTap: () {
              AppHaptics.selection(hapticEnabled);
              context.go('/profile');
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryPills(AppThemePreset preset) {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        scrollDirection: Axis.horizontal,
        itemCount: _tabs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final item = _tabs[i];
          final active = _topTab == item.$1;
          return GestureDetector(
            onTap: () => _switchTab(item.$1),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: active
                    ? preset.accent.withOpacity(0.22)
                    : Colors.white.withOpacity(0.06),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: active
                      ? preset.accent.withOpacity(0.75)
                      : Colors.white.withOpacity(0.12),
                  width: active ? 1.3 : 1,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                item.$2,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  color: active ? preset.accent : Colors.white.withOpacity(0.84),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCoverflowCarousel(AppThemePreset preset, bool hapticEnabled) {
    final slides = _activeSlides;
    if (slides.isEmpty) {
      if (_loading) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Center(
            child: Container(
              width: 220,
              height: 310,
              decoration: BoxDecoration(
                color: preset.surface,
                borderRadius: BorderRadius.circular(24),
              ),
            ),
          ),
        );
      }
      return const SizedBox.shrink();
    }

    final library = ref.watch(libraryControllerProvider);
    final activeSlide = slides[_heroIndex.clamp(0, slides.length - 1)];
    final isSaved = library.findWatchlist(activeSlide.movie.slug) != null;

    return Column(
      children: [
        const SizedBox(height: 14),
        SizedBox(
          height: 330,
          child: _playingInlineTrailer && _heroWebCtrl != null
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        WebViewWidget(controller: _heroWebCtrl!),
                        Positioned(
                          top: 10,
                          right: 10,
                          child: Material(
                            color: Colors.black.withOpacity(0.72),
                            shape: const CircleBorder(),
                            child: IconButton(
                              icon: const Icon(Icons.close_rounded, color: Colors.white),
                              onPressed: () => _toggleInlineTrailer(activeSlide),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : PageView.builder(
                  controller: _heroCtrl,
                  clipBehavior: Clip.none,
                  itemCount: slides.length,
                  onPageChanged: (idx) {
                    if (!mounted) return;
                    AppHaptics.selection(hapticEnabled);
                    setState(() => _heroIndex = idx);
                    _startHeroAutoScroll();
                  },
                  itemBuilder: (_, idx) {
                    final s = slides[idx];
                    return AnimatedBuilder(
                      animation: _heroCtrl,
                      builder: (context, child) {
                        double page = _heroIndex.toDouble();
                        if (_heroCtrl.hasClients && _heroCtrl.position.haveDimensions) {
                          page = _heroCtrl.page ?? page;
                        }
                        final diff = (page - idx);
                        final absDiff = diff.abs().clamp(0.0, 1.0);
                        final scale = 1.0 - (absDiff * 0.16);
                        final opacity = 1.0 - (absDiff * 0.42);
                        final tiltY = (diff * 0.18).clamp(-0.22, 0.22);

                        return Center(
                          child: Transform(
                            alignment: Alignment.center,
                            transform: Matrix4.identity()
                              ..setEntry(3, 2, 0.001)
                              ..rotateY(tiltY)
                              ..scale(scale, scale),
                            child: Opacity(
                              opacity: opacity,
                              child: GestureDetector(
                                onTap: () {
                                  if (idx == _heroIndex) {
                                    context.push('/movie/${Uri.encodeComponent(s.movie.slug)}');
                                  } else if (_heroCtrl.hasClients) {
                                    _heroCtrl.animateToPage(
                                      idx,
                                      duration: const Duration(milliseconds: 380),
                                      curve: Curves.easeOutCubic,
                                    );
                                  }
                                },
                                child: Container(
                                  margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(
                                      color: absDiff < 0.35
                                          ? preset.accent.withOpacity(0.85)
                                          : Colors.white.withOpacity(0.14),
                                      width: absDiff < 0.35 ? 1.8 : 1.0,
                                    ),
                                    boxShadow: absDiff < 0.35
                                        ? [
                                            BoxShadow(
                                              color: preset.accent.withOpacity(0.24),
                                              blurRadius: 20,
                                              offset: const Offset(0, 8),
                                            ),
                                          ]
                                        : [
                                            BoxShadow(
                                              color: Colors.black.withOpacity(0.32),
                                              blurRadius: 12,
                                              offset: const Offset(0, 5),
                                            ),
                                          ],
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(22.5),
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        CachedNetworkImage(
                                          imageUrl: s.movie.verticalPoster,
                                          fit: BoxFit.cover,
                                          fadeInDuration: const Duration(milliseconds: 260),
                                          errorWidget: (_, __, ___) =>
                                              Container(color: preset.surface),
                                        ),
                                        if (s.imdbScore != null && s.imdbScore! > 0)
                                          Positioned(
                                            top: 10,
                                            left: 10,
                                            child: ImdbBadge(score: s.imdbScore!),
                                          ),
                                        if (s.trailerKey.isNotEmpty && absDiff < 0.35)
                                          Positioned(
                                            top: 8,
                                            right: 8,
                                            child: Material(
                                              color: Colors.black.withOpacity(0.62),
                                              shape: const CircleBorder(),
                                              child: InkWell(
                                                customBorder: const CircleBorder(),
                                                onTap: () => _toggleInlineTrailer(s),
                                                child: const Padding(
                                                  padding: EdgeInsets.all(7),
                                                  child: Icon(
                                                    Icons.play_circle_outline_rounded,
                                                    color: Colors.white,
                                                    size: 20,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
        const SizedBox(height: 12),
        // Cross-fading Movie Logo / Title & Metadata
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.14),
                  end: Offset.zero,
                ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
                child: child,
              ),
            ),
            child: Column(
              key: ValueKey('meta_${_topTab}_${activeSlide.movie.slug}'),
              children: [
                if (activeSlide.logoUrl.isNotEmpty)
                  SizedBox(
                    height: 44,
                    child: CachedNetworkImage(
                      imageUrl: activeSlide.logoUrl,
                      fit: BoxFit.contain,
                      errorWidget: (_, __, ___) => Text(
                        activeSlide.movie.name,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
                      ),
                    ),
                  )
                else
                  Text(
                    activeSlide.movie.name,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
                  ),
                const SizedBox(height: 6),
                Text(
                  [
                    if (activeSlide.movie.year.isNotEmpty) activeSlide.movie.year,
                    if (activeSlide.imdbScore != null && activeSlide.imdbScore! > 0)
                      'IMDb ${activeSlide.imdbScore!.toStringAsFixed(1)}',
                    if (activeSlide.movie.categoryText.isNotEmpty)
                      activeSlide.movie.categoryText,
                    if (activeSlide.movie.currentEpisode.isNotEmpty)
                      activeSlide.movie.currentEpisode,
                  ].join('  •  '),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.2,
                    fontWeight: FontWeight.w600,
                    color: preset.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        // Cinevia-style dual CTA pills + Watchlist toggle
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Row(
            children: [
              Expanded(
                flex: 5,
                child: FilledButton.icon(
                  onPressed: () {
                    AppHaptics.light(hapticEnabled);
                    context.push('/player/${Uri.encodeComponent(activeSlide.movie.slug)}');
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: preset.accent,
                    foregroundColor: preset.accentInk,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 22),
                  label: const Text(
                    'Xem ngay',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 4,
                child: OutlinedButton(
                  onPressed: () {
                    AppHaptics.selection(hapticEnabled);
                    context.push('/movie/${Uri.encodeComponent(activeSlide.movie.slug)}');
                  },
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white.withOpacity(0.08),
                    foregroundColor: Colors.white,
                    side: BorderSide(color: Colors.white.withOpacity(0.18)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  child: const Text(
                    'Chi tiết',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: isSaved
                    ? preset.accent.withOpacity(0.22)
                    : Colors.white.withOpacity(0.08),
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () {
                    AppHaptics.light(hapticEnabled);
                    final notifier = ref.read(libraryControllerProvider.notifier);
                    if (isSaved) {
                      notifier.removeWatchlist(activeSlide.movie.slug);
                    } else {
                      notifier.setWatchlistStatus(activeSlide.movie, 'watching');
                    }
                  },
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSaved
                            ? preset.accent.withOpacity(0.65)
                            : Colors.white.withOpacity(0.18),
                      ),
                    ),
                    child: Icon(
                      isSaved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                      color: isSaved ? preset.accent : Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Expanding indicator dots
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(slides.length, (i) {
            final active = i == _heroIndex;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: active ? 20 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: active ? preset.accent : Colors.white.withOpacity(0.28),
                borderRadius: BorderRadius.circular(999),
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildTrailersStrip(AppThemePreset preset) {
    final withTrailers = _activeSlides.where((s) => s.trailerKey.isNotEmpty).toList();
    if (withTrailers.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        children: [
          SectionHeader(
            title: 'Trailer Mới',
            actionLabel: 'Xem thêm',
            onAction: () => context.push('/catalog/danh-sach/phim-moi-cap-nhat?title=Mới+cập+nhật'),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 112,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              scrollDirection: Axis.horizontal,
              itemCount: withTrailers.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final s = withTrailers[i];
                return GestureDetector(
                  onTap: () => _openTrailerSheet(s.movie.name, s.trailerKey),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(
                      width: 196,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CachedNetworkImage(
                            imageUrl: s.movie.backdrop.isNotEmpty
                                ? s.movie.backdrop
                                : s.movie.verticalPoster,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) => Container(color: preset.surface),
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.black.withOpacity(0.1),
                                  Colors.black.withOpacity(0.78),
                                ],
                              ),
                            ),
                          ),
                          if (s.imdbScore != null && s.imdbScore! > 0)
                            Positioned(
                              top: 8,
                              left: 8,
                              child: ImdbBadge(score: s.imdbScore!, compact: true),
                            ),
                          Positioned(
                            left: 10,
                            right: 10,
                            bottom: 8,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    s.movie.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: preset.accent,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.play_arrow_rounded,
                                    color: preset.accentInk,
                                    size: 16,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHorizontalShelf({
    required String title,
    required List<MovieSummary> items,
    required AppThemePreset preset,
    required String listSlug,
    double width = 144,
    double aspectRatio = 0.68,
  }) {
    if (!_loading && items.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        const SizedBox(height: 22),
        SectionHeader(
          title: title,
          actionLabel: 'Xem tất cả',
          onAction: () => context.push(
            '/catalog/danh-sach/$listSlug?title=${Uri.encodeQueryComponent(title)}',
          ),
        ),
        const SizedBox(height: 12),
        _loading
            ? ShimmerPosterRow(cardWidth: width, aspectRatio: aspectRatio)
            : SizedBox(
                height: (width / aspectRatio) + 46,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  scrollDirection: Axis.horizontal,
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, i) {
                    final m = items[i];
                    return MoviePosterCard(
                      title: m.name,
                      subtitle: [m.year, m.quality].where((s) => s.isNotEmpty).join(' • '),
                      imageUrl: m.verticalPoster,
                      width: width,
                      aspectRatio: aspectRatio,
                      borderRadius: 18,
                      imdbScore: m.imdbScore,
                      episodeBadge: m.currentEpisode.isNotEmpty ? m.currentEpisode : null,
                      preset: preset,
                      onTap: () => context.push('/movie/${Uri.encodeComponent(m.slug)}'),
                    );
                  },
                ),
              ),
      ],
    );
  }

  Widget _buildContinueWatching(AppThemePreset preset, LibraryState library) {
    if (library.history.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        const SizedBox(height: 22),
        SectionHeader(
          title: 'Tiếp tục xem',
          actionLabel: 'Xem tất cả',
          onAction: () => context.push('/history'),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 184,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            scrollDirection: Axis.horizontal,
            itemCount: library.history.take(12).length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final h = library.history[i];
              final prog = h.durationSec > 0
                  ? (h.progressSec / h.durationSec).clamp(0.0, 1.0)
                  : null;
              return MoviePosterCard(
                title: h.movie.name,
                subtitle: h.lastEpName.isNotEmpty
                    ? 'Tập ${h.lastEpName}'
                    : h.movie.year,
                imageUrl: h.movie.backdrop.isNotEmpty
                    ? h.movie.backdrop
                    : h.movie.verticalPoster,
                width: 192,
                aspectRatio: 16 / 10,
                borderRadius: 16,
                progressFraction: prog,
                preset: preset,
                onTap: () => context.push(
                  '/player/${Uri.encodeComponent(h.slug)}?server=${h.lastServer}&ep=${Uri.encodeQueryComponent(h.lastEpSlug)}',
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _scanAndJoinQr(AppThemePreset preset, bool hapticEnabled) async {
    AppHaptics.selection(hapticEnabled);
    final parsed = await QrScannerBridge.scanWatchTogetherQr(context, preset: preset);
    if (parsed == null || !mounted) return;
    final passHash = (parsed.password != null && parsed.password!.isNotEmpty)
        ? hashWatchRoomPassword(parsed.roomCode, parsed.password!)
        : '';
    if (parsed.movieSlug != null && parsed.movieSlug!.isNotEmpty && parsed.epSlug != null) {
      context.push(
        '/player/${Uri.encodeComponent(parsed.movieSlug!)}?server=${parsed.serverIdx}&ep=${Uri.encodeComponent(parsed.epSlug!)}&party=${Uri.encodeComponent(parsed.roomCode)}',
        extra: passHash,
      );
      return;
    }
    final found = await lookupWatchRoom(parsed.roomCode);
    if (!mounted) return;
    if (found == null || found.movieSlug.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Chưa tìm thấy phòng ${parsed.roomCode} đang hoạt động.')),
      );
      return;
    }
    if (found.hasPassword && passHash.isEmpty) {
      _openWatchTogetherJoin(preset, hapticEnabled, initialCode: parsed.roomCode);
      return;
    }
    context.push(
      '/player/${Uri.encodeComponent(found.movieSlug)}?server=${found.serverIdx}&ep=${Uri.encodeComponent(found.epSlug)}&party=${Uri.encodeComponent(parsed.roomCode)}',
      extra: passHash,
    );
  }

  Future<void> _openWatchTogetherJoin(
    AppThemePreset preset,
    bool hapticEnabled, {
    String initialCode = '',
  }) async {
    AppHaptics.selection(hapticEnabled);
    final res = await showWatchTogetherSheet(
      context,
      preset: preset,
      canCreate: false,
      isLoggedIn: ref.read(authControllerProvider).user != null,
      onRequireAuth: () => context.push('/auth'),
      initialCode: initialCode,
    );
    if (res == null || !mounted) return;
    final found = await lookupWatchRoom(res.roomCode);
    if (!mounted) return;
    if (found == null || found.movieSlug.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Chưa tìm thấy phòng ${res.roomCode} đang hoạt động.')),
      );
      return;
    }
    context.push(
      '/player/${Uri.encodeComponent(found.movieSlug)}?server=${found.serverIdx}&ep=${Uri.encodeComponent(found.epSlug)}&party=${Uri.encodeComponent(res.roomCode)}',
      extra: res.passwordHash,
    );
  }

  Widget _buildWatchTogetherStrip(AppThemePreset preset, bool hapticEnabled) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
      child: GlassPanel(
        padding: const EdgeInsets.all(14),
        borderRadius: 20,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFF22C55E),
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Watch Together™',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _openWatchTogetherJoin(preset, hapticEnabled),
                  icon: Icon(Icons.login_rounded, size: 16, color: preset.accent),
                  label: Text(
                    'Nhập mã',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: preset.accent,
                    ),
                  ),
                ),
              ],
            ),
            if (_activeRooms.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Chưa có phòng công khai nào. Mở một bộ phim và nhấn Watch Together™ để tạo phòng!',
                  style: TextStyle(fontSize: 12, color: preset.textSecondary),
                ),
              )
            else ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 70,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _activeRooms.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, i) {
                    final r = _activeRooms[i];
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        if (r.hasPassword) {
                          _openWatchTogetherJoin(preset, hapticEnabled,
                              initialCode: r.roomId);
                        } else {
                          context.push(
                            '/player/${Uri.encodeComponent(r.movieSlug)}?server=${r.serverIdx}&ep=${Uri.encodeComponent(r.epSlug)}&party=${Uri.encodeComponent(r.roomId)}',
                          );
                        }
                      },
                      child: Container(
                        width: 210,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white.withOpacity(0.12)),
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: r.poster.isNotEmpty
                                  ? CachedNetworkImage(
                                      imageUrl: r.poster,
                                      width: 38,
                                      height: 52,
                                      fit: BoxFit.cover,
                                      errorWidget: (_, __, ___) => Container(
                                        width: 38,
                                        height: 52,
                                        color: preset.surfaceElevated,
                                      ),
                                    )
                                  : Container(
                                      width: 38,
                                      height: 52,
                                      color: preset.surfaceElevated,
                                    ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        r.roomId,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: preset.accent,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        r.hasPassword
                                            ? Icons.lock_rounded
                                            : Icons.lock_open_rounded,
                                        size: 11,
                                        color: preset.textSecondary,
                                      ),
                                    ],
                                  ),
                                  Text(
                                    r.movieTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    '${r.count} đang xem • Tập ${r.epName}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: preset.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMoodPicker(AppThemePreset preset) {
    const moods = <(String, String)>[
      ('Hài hước', 'hai-huoc'),
      ('Hành động', 'hanh-dong'),
      ('Chữa lành', 'tinh-cam'),
      ('Kinh dị đêm', 'kinh-di'),
      ('Viễn tưởng', 'khoa-hoc-vien-tuong'),
      ('Cổ trang', 'co-trang'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 18),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 18),
          child: Text(
            'Hôm nay xem gì?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 9),
        SizedBox(
          height: 36,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            scrollDirection: Axis.horizontal,
            itemCount: moods.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final m = moods[i];
              return ActionChip(
                label: Text(m.$1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                backgroundColor: Colors.white.withOpacity(0.06),
                side: BorderSide(color: Colors.white.withOpacity(0.14)),
                shape: const StadiumBorder(),
                onPressed: () => context.push('/catalog/the-loai/${m.$2}?title=${Uri.encodeComponent(m.$1)}'),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildGenreQuickSection(AppThemePreset preset) {
    return Column(
      children: [
        const SizedBox(height: 22),
        SectionHeader(
          title: 'Khám phá thể loại',
          actionLabel: 'Bộ lọc',
          onAction: () => context.go('/search'),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 36,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            scrollDirection: Axis.horizontal,
            itemCount: kHomeQuickCategories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final cat = kHomeQuickCategories[i];
              final active = _selectedCat == cat.slug;
              return GestureDetector(
                onTap: () => _selectCategory(cat.slug),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: active ? preset.accent : preset.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: active ? preset.accent : preset.border,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    cat.name,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: active ? preset.accentInk : preset.textPrimary,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        _loadingCat
            ? const ShimmerPosterRow(cardWidth: 138, aspectRatio: 0.68)
            : SizedBox(
                height: 248,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  scrollDirection: Axis.horizontal,
                  itemCount: _categoryMovies.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, i) {
                    final m = _categoryMovies[i];
                    return MoviePosterCard(
                      title: m.name,
                      subtitle: m.year.isNotEmpty ? m.year : m.quality,
                      imageUrl: m.verticalPoster,
                      width: 138,
                      aspectRatio: 0.68,
                      borderRadius: 18,
                      imdbScore: m.imdbScore,
                      episodeBadge: m.currentEpisode.isNotEmpty ? m.currentEpisode : null,
                      preset: preset,
                      onTap: () => context.push('/movie/${Uri.encodeComponent(m.slug)}'),
                    );
                  },
                ),
              ),
      ],
    );
  }

  List<Widget> _buildTabShelves(AppThemePreset preset, LibraryState library) {
    switch (_topTab) {
      case 1: // Phim Lẻ ONLY
        final page1 = _moviesList.take(12).toList();
        final page2 = _moviesList.skip(12).toList();
        return [
          _buildHorizontalShelf(
            title: 'Phim Lẻ Mới Nhất',
            items: page1,
            preset: preset,
            listSlug: 'phim-le',
            width: 152,
          ),
          _buildContinueWatching(preset, library),
          _buildTrailersStrip(preset),
          if (page2.isNotEmpty)
            _buildHorizontalShelf(
              title: 'Phim Lẻ Tuyển Chọn',
              items: page2,
              preset: preset,
              listSlug: 'phim-le',
              width: 140,
            ),
        ];
      case 2: // Phim Bộ ONLY
        final page1 = _seriesList.take(12).toList();
        final page2 = _seriesList.skip(12).toList();
        return [
          _buildHorizontalShelf(
            title: 'Phim Bộ Đang Hot',
            items: page1,
            preset: preset,
            listSlug: 'phim-bo',
            width: 152,
          ),
          _buildContinueWatching(preset, library),
          _buildTrailersStrip(preset),
          if (page2.isNotEmpty)
            _buildHorizontalShelf(
              title: 'Phim Bộ Mới Cập Nhật',
              items: page2,
              preset: preset,
              listSlug: 'phim-bo',
              width: 140,
            ),
        ];
      case 3: // Hoạt Hình ONLY
        return [
          _buildHorizontalShelf(
            title: 'Hoạt Hình Mới Nhất',
            items: _animeList,
            preset: preset,
            listSlug: 'hoat-hinh',
            width: 152,
          ),
          _buildContinueWatching(preset, library),
          _buildTrailersStrip(preset),
        ];
      case 4: // TV Shows ONLY
        return [
          _buildHorizontalShelf(
            title: 'TV Shows Nổi Bật',
            items: _tvShowsList,
            preset: preset,
            listSlug: 'tv-shows',
            width: 152,
          ),
          _buildContinueWatching(preset, library),
          _buildTrailersStrip(preset),
        ];
      default: // Tất cả
        return [
          _buildHorizontalShelf(
            title: 'Đề cử cho bạn',
            items: _newReleases,
            preset: preset,
            listSlug: 'phim-moi-cap-nhat',
            width: 150,
          ),
          _buildContinueWatching(preset, library),
          _buildTrailersStrip(preset),
          _buildWatchTogetherStrip(preset, ref.read(settingsControllerProvider).hapticEnabled),
          _buildMoodPicker(preset),
          _buildGenreQuickSection(preset),
          _buildHorizontalShelf(
            title: 'Phim Lẻ Đặc Sắc',
            items: _moviesList.take(12).toList(),
            preset: preset,
            listSlug: 'phim-le',
          ),
          _buildHorizontalShelf(
            title: 'Phim Bộ Đang Hot',
            items: _seriesList.take(12).toList(),
            preset: preset,
            listSlug: 'phim-bo',
          ),
          _buildHorizontalShelf(
            title: 'Hoạt Hình',
            items: _animeList,
            preset: preset,
            listSlug: 'hoat-hinh',
          ),
          _buildHorizontalShelf(
            title: 'TV Shows',
            items: _tvShowsList,
            preset: preset,
            listSlug: 'tv-shows',
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    final preset = findThemePreset(settings.themePreset);
    final library = ref.watch(libraryControllerProvider);
    final site = ref.watch(siteSettingsProvider).valueOrNull;

    return Stack(
      children: [
        Container(color: preset.background),
        _buildAmbientBackdrop(preset),
        SafeArea(
          bottom: false,
          child: RefreshIndicator(
            color: preset.accent,
            backgroundColor: preset.surface,
            onRefresh: () async {
              ref.invalidate(siteSettingsProvider);
              await _loadHome();
              await ref.read(libraryControllerProvider.notifier).syncFromCloud();
            },
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: _buildCineviaHeader(preset, settings.hapticEnabled),
                ),
                SliverToBoxAdapter(
                  child: _buildCategoryPills(preset),
                ),
                if (site != null &&
                    site.announcementEnabled &&
                    site.announcementText.isNotEmpty &&
                    !_dismissedBanner)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: site.announcementType == 'warning'
                              ? const Color(0xFFF59E0B).withOpacity(0.16)
                              : preset.accent.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: site.announcementType == 'warning'
                                ? const Color(0xFFF59E0B).withOpacity(0.45)
                                : preset.accent.withOpacity(0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              site.announcementType == 'warning'
                                  ? Icons.warning_amber_rounded
                                  : Icons.campaign_rounded,
                              color: site.announcementType == 'warning'
                                  ? const Color(0xFFFBBF24)
                                  : preset.accent,
                              size: 18,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  final link = site.announcementLink;
                                  if (link.startsWith('http')) {
                                    launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
                                  }
                                },
                                child: Text(
                                  site.announcementText,
                                  style: const TextStyle(fontSize: 12.5, height: 1.35),
                                ),
                              ),
                            ),
                            IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              icon: const Icon(Icons.close_rounded, size: 17),
                              onPressed: () => setState(() => _dismissedBanner = true),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (_error != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: GlassPanel(
                        child: Column(
                          children: [
                            Icon(Icons.wifi_off_rounded, color: preset.accent, size: 36),
                            const SizedBox(height: 10),
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: _loadHome,
                              style: FilledButton.styleFrom(
                                backgroundColor: preset.accent,
                                foregroundColor: preset.accentInk,
                              ),
                              child: const Text('Thử lại'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else ...[
                  SliverToBoxAdapter(
                    child: _buildCoverflowCarousel(preset, settings.hapticEnabled),
                  ),
                  SliverToBoxAdapter(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      child: Column(
                        key: ValueKey('shelves_$_topTab'),
                        children: _buildTabShelves(preset, library),
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 130)),
                ],
              ],
            ),
          ),
        ),
        if (settings.isChristmasActive)
          const Positioned.fill(
            child: ChristmasSnowfallOverlay(),
          ),
      ],
    );
  }
}
