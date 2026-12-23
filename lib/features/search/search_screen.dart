import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/config/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/haptics.dart';
import '../../core/widgets/glass_widgets.dart';
import '../../data/models/movie_models.dart';
import '../../data/repositories/app_providers.dart';
import '../home/random_movie_sheet.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  String _keyword = '';
  String _genre = '';
  String _country = '';
  String _year = '';
  String _lang = '';
  RangeValues _imdbRange = const RangeValues(0.0, 10.0);
  String _sort = 'default';
  int _page = 1;
  bool _loading = false;
  PaginatedMovies? _result;
  List<String> _recentSearches = [];

  @override
  void initState() {
    super.initState();
    _recentSearches = ref.read(localCacheProvider).readSearchHistory();
    _runQuery();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  (String, String) _resolveQueryTarget() {
    if (_keyword.trim().isNotEmpty) {
      return ('tim-kiem', _keyword.trim());
    } else if (_genre.isNotEmpty) {
      return ('the-loai', _genre);
    } else if (_country.isNotEmpty) {
      return ('quoc-gia', _country);
    } else if (_year.isNotEmpty) {
      return ('nam', _year);
    } else if (_lang.isNotEmpty) {
      return ('ngon-ngu', _lang);
    } else {
      return ('danh-sach', 'phim-moi-cap-nhat');
    }
  }

  void _openFilteredRandom(AppThemePreset preset, bool hapticEnabled) {
    final items = _result?.items ?? const <MovieSummary>[];
    if (items.isEmpty) return;
    AppHaptics.light(hapticEnabled);
    showRandomMovieSheet(
      context,
      initialPool: items,
      preset: preset,
      hapticEnabled: hapticEnabled,
      onReshuffle: () async {
        final maxPages = (_result?.totalPages ?? 1).clamp(1, 5);
        if (maxPages <= 1) return items;
        final randomPage = (DateTime.now().millisecond % maxPages) + 1;
        final api = ref.read(nguoncApiProvider);
        final settings = ref.read(settingsControllerProvider);
        final site = ref.read(siteSettingsProvider).valueOrNull;
        final hidden = site?.hiddenSlugs.toSet() ?? const <String>{};
        final target = _resolveQueryTarget();
        final res = await api.fetchVirtualPage(
          type: target.$1,
          slug: target.$2,
          page: randomPage,
          itemsPerPage: settings.itemsPerPage,
          genre: _genre,
          country: _country,
          year: _year,
          lang: _lang,
          minImdb: _imdbRange.start,
          maxImdb: _imdbRange.end,
          sort: _sort,
          hiddenSlugs: hidden,
        );
        return res.items.isNotEmpty ? res.items : items;
      },
    );
  }

  Future<void> _runQuery({bool resetPage = false}) async {
    if (resetPage) _page = 1;
    setState(() => _loading = true);
    try {
      final api = ref.read(nguoncApiProvider);
      final settings = ref.read(settingsControllerProvider);
      final site = ref.read(siteSettingsProvider).valueOrNull;
      final hidden = site?.hiddenSlugs.toSet() ?? const <String>{};

      final target = _resolveQueryTarget();

      final res = await api.fetchVirtualPage(
        type: target.$1,
        slug: target.$2,
        page: _page,
        itemsPerPage: settings.itemsPerPage,
        genre: _genre,
        country: _country,
        year: _year,
        lang: _lang,
        minImdb: _imdbRange.start,
        maxImdb: _imdbRange.end,
        sort: _sort,
        hiddenSlugs: hidden,
      );
      if (!mounted) return;
      setState(() {
        _result = res;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  void _openFilterSheet(AppThemePreset preset) {
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: preset.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        var tmpGenre = _genre;
        var tmpCountry = _country;
        var tmpYear = _year;
        var tmpLang = _lang;
        var tmpRange = _imdbRange;
        var tmpSort = _sort;
        var tmpPageSize = ref.read(settingsControllerProvider).itemsPerPage;

        return StatefulBuilder(
          builder: (context, setModal) {
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.78,
              maxChildSize: 0.92,
              minChildSize: 0.45,
              builder: (_, sc) => Column(
                children: [
                  Expanded(
                    child: ListView(
                      controller: sc,
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                      children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.22),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Bộ lọc phim',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                      TextButton(
                        onPressed: () => setModal(() {
                          tmpGenre = '';
                          tmpCountry = '';
                          tmpYear = '';
                          tmpLang = '';
                          tmpRange = const RangeValues(0.0, 10.0);
                          tmpSort = 'default';
                        }),
                        child: Text('Đặt lại', style: TextStyle(color: preset.accent)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Khoảng điểm IMDb (Min – Max)',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5B800),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          (tmpRange.start <= 0 && tmpRange.end >= 10.0)
                              ? 'Tất cả'
                              : '${tmpRange.start.toStringAsFixed(1)} – ${tmpRange.end.toStringAsFixed(1)}',
                          style: const TextStyle(
                            color: Color(0xFF0D111E),
                            fontWeight: FontWeight.w800,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                  RangeSlider(
                    values: tmpRange,
                    min: 0.0,
                    max: 10.0,
                    divisions: 20,
                    activeColor: preset.accent,
                    labels: RangeLabels(
                      tmpRange.start.toStringAsFixed(1),
                      tmpRange.end.toStringAsFixed(1),
                    ),
                    onChanged: (v) => setModal(() => tmpRange = v),
                  ),
                  const SizedBox(height: 10),
                  const Text('Số phim / trang', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: kPageSizes.map((sz) {
                      final active = sz == tmpPageSize;
                      return ChoiceChip(
                        label: Text('$sz phim'),
                        selected: active,
                        selectedColor: preset.accent,
                        labelStyle: TextStyle(
                          color: active ? preset.accentInk : preset.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                        onSelected: (_) => setModal(() => tmpPageSize = sz),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Text('Sắp xếp', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: const [
                      ('default', 'Mới cập nhật'),
                      ('imdb-desc', 'IMDb cao nhất'),
                      ('imdb-asc', 'IMDb thấp nhất'),
                      ('year-desc', 'Năm mới nhất'),
                    ].map((pair) {
                      final active = tmpSort == pair.$1;
                      return ChoiceChip(
                        label: Text(pair.$2),
                        selected: active,
                        selectedColor: preset.accent,
                        labelStyle: TextStyle(
                          color: active ? preset.accentInk : preset.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                        onSelected: (_) => setModal(() => tmpSort = pair.$1),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Text('Thể loại', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: kGenres.map((g) {
                      final active = tmpGenre == g.slug;
                      return ChoiceChip(
                        label: Text(g.name),
                        selected: active,
                        selectedColor: preset.accent,
                        labelStyle: TextStyle(
                          color: active ? preset.accentInk : preset.textPrimary,
                        ),
                        onSelected: (sel) => setModal(() => tmpGenre = sel ? g.slug : ''),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Text('Quốc gia', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: kCountries.map((c) {
                      final active = tmpCountry == c.slug;
                      return ChoiceChip(
                        label: Text(c.name),
                        selected: active,
                        selectedColor: preset.accent,
                        labelStyle: TextStyle(
                          color: active ? preset.accentInk : preset.textPrimary,
                        ),
                        onSelected: (sel) => setModal(() => tmpCountry = sel ? c.slug : ''),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Text('Ngôn ngữ', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: kLanguages.map((l) {
                      final active = tmpLang == l.slug;
                      return ChoiceChip(
                        label: Text(l.name),
                        selected: active,
                        selectedColor: preset.accent,
                        labelStyle: TextStyle(
                          color: active ? preset.accentInk : preset.textPrimary,
                        ),
                        onSelected: (sel) => setModal(() => tmpLang = sel ? l.slug : ''),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Text('Năm phát hành', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: kYears.take(12).map((y) {
                      final active = tmpYear == y;
                      return ChoiceChip(
                        label: Text(y),
                        selected: active,
                        selectedColor: preset.accent,
                        labelStyle: TextStyle(
                          color: active ? preset.accentInk : preset.textPrimary,
                        ),
                        onSelected: (sel) => setModal(() => tmpYear = sel ? y : ''),
                      );
                      }).toList(),
                    ),
                      ],
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: preset.surface,
                      border: Border(
                        top: BorderSide(color: Colors.white.withOpacity(0.08)),
                      ),
                    ),
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                        child: FilledButton(
                          onPressed: () {
                            final curSettings = ref.read(settingsControllerProvider);
                            if (curSettings.itemsPerPage != tmpPageSize) {
                              ref
                                  .read(settingsControllerProvider.notifier)
                                  .update(curSettings.copyWith(itemsPerPage: tmpPageSize));
                            }
                            setState(() {
                              _genre = tmpGenre;
                              _country = tmpCountry;
                              _year = tmpYear;
                              _lang = tmpLang;
                              _imdbRange = tmpRange;
                              _sort = tmpSort;
                            });
                            Navigator.pop(ctx);
                            _runQuery(resetPage: true);
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: preset.accent,
                            foregroundColor: preset.accentInk,
                            minimumSize: const Size.fromHeight(48),
                            shape: const StadiumBorder(),
                          ),
                          child: const Text(
                            'Áp dụng bộ lọc',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    final preset = findThemePreset(settings.themePreset);

    final activeChips = <({String label, VoidCallback onRemove})>[
      if (_genre.isNotEmpty)
        (
          label: kGenres.firstWhere((e) => e.slug == _genre, orElse: () => NamedSlug(_genre, _genre)).name,
          onRemove: () {
            setState(() => _genre = '');
            _runQuery(resetPage: true);
          },
        ),
      if (_country.isNotEmpty)
        (
          label: kCountries.firstWhere((e) => e.slug == _country, orElse: () => NamedSlug(_country, _country)).name,
          onRemove: () {
            setState(() => _country = '');
            _runQuery(resetPage: true);
          },
        ),
      if (_lang.isNotEmpty)
        (
          label: kLanguages.firstWhere((e) => e.slug == _lang, orElse: () => NamedSlug(_lang, _lang)).name,
          onRemove: () {
            setState(() => _lang = '');
            _runQuery(resetPage: true);
          },
        ),
      if (_year.isNotEmpty)
        (
          label: 'Năm $_year',
          onRemove: () {
            setState(() => _year = '');
            _runQuery(resetPage: true);
          },
        ),
      if (_imdbRange.start > 0 || _imdbRange.end < 10.0)
        (
          label: 'IMDb ${_imdbRange.start.toStringAsFixed(1)}–${_imdbRange.end.toStringAsFixed(1)}',
          onRemove: () {
            setState(() => _imdbRange = const RangeValues(0.0, 10.0));
            _runQuery(resetPage: true);
          },
        ),
    ];

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    onChanged: (v) {
                      _debounce?.cancel();
                      _debounce = Timer(const Duration(milliseconds: 380), () {
                        setState(() => _keyword = v);
                        _runQuery(resetPage: true);
                      });
                    },
                    onSubmitted: (v) async {
                      _debounce?.cancel();
                      await ref.read(localCacheProvider).addSearchHistory(v);
                      setState(() {
                        _keyword = v;
                        _recentSearches = ref.read(localCacheProvider).readSearchHistory();
                      });
                      _runQuery(resetPage: true);
                    },
                    decoration: InputDecoration(
                      hintText: 'Tìm kiếm phim, diễn viên...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _ctrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () {
                                _ctrl.clear();
                                setState(() => _keyword = '');
                                _runQuery(resetPage: true);
                              },
                            )
                          : null,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                InkWell(
                  onTap: () => _openFilterSheet(preset),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: activeChips.isNotEmpty
                          ? preset.accent
                          : preset.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: activeChips.isNotEmpty
                            ? preset.accent
                            : preset.border,
                      ),
                    ),
                    child: Icon(
                      Icons.tune_rounded,
                      color: activeChips.isNotEmpty
                          ? preset.accentInk
                          : preset.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (_ctrl.text.isEmpty && _recentSearches.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Tìm kiếm gần đây', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: preset.textSecondary)),
                      GestureDetector(
                        onTap: () async {
                          await ref.read(localCacheProvider).clearSearchHistory();
                          setState(() => _recentSearches = []);
                        },
                        child: Text('Xóa tất cả', style: TextStyle(fontSize: 11.5, color: preset.accent)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 32,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _recentSearches.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 6),
                      itemBuilder: (_, i) {
                        final kw = _recentSearches[i];
                        return InputChip(
                          label: Text(kw, style: const TextStyle(fontSize: 11.5)),
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            _ctrl.text = kw;
                            setState(() => _keyword = kw);
                            _runQuery(resetPage: true);
                          },
                          onDeleted: () async {
                            await ref.read(localCacheProvider).removeSearchHistory(kw);
                            setState(() {
                              _recentSearches = ref.read(localCacheProvider).readSearchHistory();
                            });
                          },
                          deleteIcon: const Icon(Icons.close_rounded, size: 13),
                          backgroundColor: preset.surface,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),

          if (activeChips.isNotEmpty)
            SizedBox(
              height: 36,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                scrollDirection: Axis.horizontal,
                itemCount: activeChips.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final c = activeChips[i];
                  return InputChip(
                    label: Text(c.label, style: const TextStyle(fontSize: 12)),
                    onDeleted: c.onRemove,
                    deleteIcon: const Icon(Icons.close_rounded, size: 15),
                    backgroundColor: preset.surfaceElevated,
                  );
                },
              ),
            ),

          if (_result != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_result!.items.length} phim • Trang $_page/${_result!.totalPages}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: preset.textSecondary, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (_result!.items.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Material(
                      color: activeChips.isNotEmpty
                          ? preset.accent.withOpacity(0.18)
                          : preset.surface,
                      borderRadius: BorderRadius.circular(999),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => _openFilteredRandom(preset, settings.hapticEnabled),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: activeChips.isNotEmpty
                                  ? preset.accent.withOpacity(0.65)
                                  : preset.border,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.casino_outlined,
                                size: 15,
                                color: activeChips.isNotEmpty
                                    ? preset.accent
                                    : preset.textPrimary,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'Quay 3×3',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: activeChips.isNotEmpty
                                      ? preset.accent
                                      : preset.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

          Expanded(
            child: _loading
                ? Center(child: CircularProgressIndicator(color: preset.accent))
                : (_result == null || _result!.items.isEmpty)
                    ? Center(
                        child: Text(
                          'Không tìm thấy phim phù hợp.',
                          style: TextStyle(color: preset.textSecondary),
                        ),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(18, 8, 18, 128),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          childAspectRatio: 0.56,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 14,
                        ),
                        itemCount: _result!.items.length,
                        itemBuilder: (_, i) {
                          final m = _result!.items[i];
                          return MoviePosterCard(
                            title: m.name,
                            subtitle: m.year.isNotEmpty ? m.year : m.quality,
                            imageUrl: m.verticalPoster,
                            width: double.infinity,
                            aspectRatio: 0.68,
                            borderRadius: 14,
                            imdbScore: m.imdbScore,
                            episodeBadge: m.currentEpisode.isNotEmpty ? m.currentEpisode : null,
                            preset: preset,
                            onTap: () => context.push('/movie/${Uri.encodeComponent(m.slug)}'),
                          );
                        },
                      ),
          ),

          if (_result != null && _result!.totalPages > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 88),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _page > 1
                        ? () {
                            setState(() => _page -= 1);
                            _runQuery();
                          }
                        : null,
                    icon: const Icon(Icons.chevron_left_rounded, size: 18),
                    label: const Text('Trước'),
                  ),
                  const SizedBox(width: 14),
                  OutlinedButton.icon(
                    onPressed: _page < _result!.totalPages
                        ? () {
                            setState(() => _page += 1);
                            _runQuery();
                          }
                        : null,
                    icon: const Icon(Icons.chevron_right_rounded, size: 18),
                    label: const Text('Sau'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
