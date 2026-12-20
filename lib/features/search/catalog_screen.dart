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

class CatalogScreen extends ConsumerStatefulWidget {
  final String type;
  final String slug;
  final String? title;

  const CatalogScreen({
    super.key,
    required this.type,
    required this.slug,
    this.title,
  });

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  int _page = 1;
  RangeValues _imdbRange = const RangeValues(0.0, 10.0);
  String _sort = 'default';
  bool _loading = true;
  PaginatedMovies? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final api = ref.read(nguoncApiProvider);
      final settings = ref.read(settingsControllerProvider);
      final res = await api.fetchVirtualPage(
        type: widget.type,
        slug: widget.slug,
        page: _page,
        itemsPerPage: settings.itemsPerPage,
        minImdb: _imdbRange.start,
        maxImdb: _imdbRange.end,
        sort: _sort,
      );
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  void _openCatalogRandom(AppThemePreset preset, bool hapticEnabled) {
    final items = _data?.items ?? const <MovieSummary>[];
    if (items.isEmpty) return;
    AppHaptics.light(hapticEnabled);
    showRandomMovieSheet(
      context,
      initialPool: items,
      preset: preset,
      hapticEnabled: hapticEnabled,
      onReshuffle: () async {
        final maxPages = (_data?.totalPages ?? 1).clamp(1, 5);
        if (maxPages <= 1) return items;
        final randomPage = (DateTime.now().millisecond % maxPages) + 1;
        final api = ref.read(nguoncApiProvider);
        final settings = ref.read(settingsControllerProvider);
        final res = await api.fetchVirtualPage(
          type: widget.type,
          slug: widget.slug,
          page: randomPage,
          itemsPerPage: settings.itemsPerPage,
          minImdb: _imdbRange.start,
          maxImdb: _imdbRange.end,
          sort: _sort,
        );
        return res.items.isNotEmpty ? res.items : items;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    final preset = findThemePreset(settings.themePreset);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title ?? widget.slug),
        actions: [
          IconButton(
            icon: Icon(Icons.casino_outlined, color: preset.accent),
            tooltip: 'Quay ngẫu nhiên 3×3',
            onPressed: (_data != null && _data!.items.isNotEmpty)
                ? () => _openCatalogRandom(preset, settings.hapticEnabled)
                : null,
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.sort_rounded),
            onSelected: (v) {
              setState(() {
                _sort = v;
                _page = 1;
              });
              _load();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'default', child: Text('Mới cập nhật')),
              PopupMenuItem(value: 'imdb-desc', child: Text('IMDb cao nhất')),
              PopupMenuItem(value: 'imdb-asc', child: Text('IMDb thấp nhất')),
              PopupMenuItem(value: 'year-desc', child: Text('Năm mới nhất')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
            child: Row(
              children: [
                Text(
                  (_imdbRange.start <= 0 && _imdbRange.end >= 10.0)
                      ? 'IMDb: Tất cả'
                      : 'IMDb ${_imdbRange.start.toStringAsFixed(1)}–${_imdbRange.end.toStringAsFixed(1)}',
                  style: TextStyle(fontSize: 12.2, fontWeight: FontWeight.w700, color: preset.accent),
                ),
                Expanded(
                  child: RangeSlider(
                    values: _imdbRange,
                    min: 0.0,
                    max: 10.0,
                    divisions: 20,
                    activeColor: preset.accent,
                    labels: RangeLabels(
                      _imdbRange.start.toStringAsFixed(1),
                      _imdbRange.end.toStringAsFixed(1),
                    ),
                    onChanged: (v) => setState(() => _imdbRange = v),
                    onChangeEnd: (_) {
                      _page = 1;
                      _load();
                    },
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
            child: Row(
              children: [
                Text('Hiển thị:', style: TextStyle(fontSize: 12, color: preset.textSecondary)),
                const SizedBox(width: 8),
                ...kPageSizes.map((sz) {
                  final active = settings.itemsPerPage == sz;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: GestureDetector(
                      onTap: () {
                        ref
                            .read(settingsControllerProvider.notifier)
                            .update(settings.copyWith(itemsPerPage: sz));
                        _page = 1;
                        _load();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: active ? preset.accent : preset.surface,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$sz',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: active ? preset.accentInk : preset.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? Center(child: CircularProgressIndicator(color: preset.accent))
                : (_data == null || _data!.items.isEmpty)
                    ? Center(
                        child: Text(
                          'Không có phim nào phù hợp.',
                          style: TextStyle(color: preset.textSecondary),
                        ),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          childAspectRatio: 0.56,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 14,
                        ),
                        itemCount: _data!.items.length,
                        itemBuilder: (_, i) {
                          final m = _data!.items[i];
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
          if (_data != null && _data!.totalPages > 1)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton.icon(
                      onPressed: _page > 1
                          ? () {
                              setState(() => _page -= 1);
                              _load();
                            }
                          : null,
                      icon: const Icon(Icons.chevron_left_rounded),
                      label: const Text('Trang trước'),
                    ),
                    Text('$_page / ${_data!.totalPages}'),
                    TextButton.icon(
                      onPressed: _page < _data!.totalPages
                          ? () {
                              setState(() => _page += 1);
                              _load();
                            }
                          : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                      label: const Text('Trang sau'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
