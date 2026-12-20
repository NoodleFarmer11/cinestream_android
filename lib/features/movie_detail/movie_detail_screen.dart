import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../core/config/app_constants.dart';
import '../../core/config/env.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/glass_widgets.dart';
import '../../data/models/movie_models.dart';
import '../../data/models/user_models.dart';
import '../../data/repositories/app_providers.dart';

class MovieDetailScreen extends ConsumerStatefulWidget {
  final String slug;
  const MovieDetailScreen({super.key, required this.slug});

  @override
  ConsumerState<MovieDetailScreen> createState() => _MovieDetailScreenState();
}

class _MovieDetailScreenState extends ConsumerState<MovieDetailScreen> {
  MovieDetail? _detail;
  TmdbCreditsInfo _credits = const TmdbCreditsInfo();
  double? _imdbScore;
  String? _trailerKey;
  MovieRatingSummary _rating = const MovieRatingSummary();
  List<MovieComment> _comments = [];
  bool _loading = true;
  bool _expandDesc = false;
  int _communityTab = 0; // 0 = Bình luận, 1 = Đánh giá
  final _commentCtrl = TextEditingController();
  bool _posting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final api = ref.read(nguoncApiProvider);
      final sb = ref.read(supabaseSourceProvider);
      final user = ref.read(authControllerProvider).user;

      final det = await api.getFilmDetail(widget.slug);
      if (det == null) {
        if (mounted) setState(() => _loading = false);
        return;
      }

      if (mounted) {
        setState(() {
          _detail = det;
          _loading = false;
        });
      }

      final extras = await Future.wait([
        api.getTmdbCredits(det.summary),
        api.getImdbScore(det.summary),
        api.getTmdbTrailerKey(det.summary),
        sb.fetchMovieRating(widget.slug, user?.id),
        sb.fetchComments(widget.slug, user?.id),
      ]);

      if (!mounted) return;
      setState(() {
        _credits = extras[0] as TmdbCreditsInfo;
        _imdbScore = extras[1] as double?;
        _trailerKey = extras[2] as String?;
        _rating = extras[3] as MovieRatingSummary;
        _comments = extras[4] as List<MovieComment>;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openTrailer(AppThemePreset preset) {
    final key = _trailerKey;
    if (key == null || key.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Hiện chưa có trailer cho phim này.')),
      );
      return;
    }
    final webCtrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..loadRequest(Uri.parse('https://www.youtube.com/embed/$key?autoplay=1&rel=0'));
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.black,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SizedBox(
        height: 300,
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
            Expanded(child: WebViewWidget(controller: webCtrl)),
          ],
        ),
      ),
    );
  }

  void _openWatchlistSheet(MovieSummary movie, AppThemePreset preset) {
    final current = ref.read(libraryControllerProvider).findWatchlist(movie.slug);
    showModalBottomSheet(
      context: context,
      backgroundColor: preset.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Lưu vào MyWatchList',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            ...kWatchlistStatuses.map((s) {
              final active = current?.status == s.id;
              return ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                tileColor: active ? s.color.withOpacity(0.16) : Colors.transparent,
                leading: Icon(s.icon, color: s.color),
                title: Text(s.label, style: TextStyle(fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
                trailing: active ? Icon(Icons.check_rounded, color: s.color) : null,
                onTap: () {
                  ref.read(libraryControllerProvider.notifier).setWatchlistStatus(movie, s.id);
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Đã thêm vào "${s.label}".')),
                  );
                },
              );
            }),
            if (current != null)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded, color: Color(0xFFF87171)),
                title: const Text('Gỡ khỏi danh sách', style: TextStyle(color: Color(0xFFF87171))),
                onTap: () {
                  ref.read(libraryControllerProvider.notifier).removeWatchlist(movie.slug);
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _openActorSheet(CastMember member, AppThemePreset preset) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: preset.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => FutureBuilder<PersonDetail?>(
        future: ref.read(nguoncApiProvider).getPersonDetail(member.id, fallbackName: member.name),
        builder: (ctx, snap) {
          final p = snap.data;
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.62,
            maxChildSize: 0.9,
            builder: (_, sc) => ListView(
              controller: sc,
              padding: const EdgeInsets.all(20),
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 36,
                      backgroundImage: member.profileUrl.isNotEmpty
                          ? CachedNetworkImageProvider(member.profileUrl)
                          : null,
                      child: member.profileUrl.isEmpty
                          ? const Icon(Icons.person_rounded, size: 34)
                          : null,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p?.name ?? member.name,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                          if (member.character.isNotEmpty)
                            Text(
                              'Vai: ${member.character}',
                              style: TextStyle(color: preset.accent, fontSize: 13),
                            ),
                          if ((p?.birthday ?? '').isNotEmpty)
                            Text(
                              'Sinh: ${p!.birthday}',
                              style: TextStyle(color: preset.textSecondary, fontSize: 12),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (snap.connectionState == ConnectionState.waiting)
                  const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
                else ...[
                  if ((p?.placeOfBirth ?? '').isNotEmpty) ...[
                    Text('Nơi sinh: ${p!.placeOfBirth}', style: TextStyle(color: preset.textSecondary)),
                    const SizedBox(height: 10),
                  ],
                  Text(
                    (p?.biography ?? '').isNotEmpty
                        ? p!.biography
                        : 'Chưa có tiểu sử chi tiết cho diễn viên này.',
                    style: const TextStyle(height: 1.55),
                  ),
                  if ((p?.knownForTitles ?? []).isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const Text('Phim nổi bật', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: p!.knownForTitles
                          .map((t) => Chip(label: Text(t, style: const TextStyle(fontSize: 12))))
                          .toList(),
                    ),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _submitComment() async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) {
      context.push('/auth');
      return;
    }
    final text = _commentCtrl.text.trim();
    if (text.length < 2) return;
    setState(() => _posting = true);
    try {
      await ref.read(supabaseSourceProvider).postComment(
            slug: widget.slug,
            user: user,
            content: text,
            rating: _rating.userRating,
          );
      _commentCtrl.clear();
      final updated = await ref.read(supabaseSourceProvider).fetchComments(widget.slug, user.id);
      if (mounted) setState(() => _comments = updated);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không thể gửi bình luận lúc này.')),
        );
      }
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    final preset = findThemePreset(settings.themePreset);
    final library = ref.watch(libraryControllerProvider);
    final site = ref.watch(siteSettingsProvider).valueOrNull;

    if (_loading) {
      return Scaffold(
        body: Center(child: CircularProgressIndicator(color: preset.accent)),
      );
    }
    final det = _detail;
    if (det == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Không tìm thấy thông tin phim.')),
      );
    }

    final movie = det.summary;
    final wlItem = library.findWatchlist(movie.slug);
    final isFav = library.isFavorite(movie.slug);
    final hist = library.findHistory(movie.slug);
    final displayDirector = _credits.director.isNotEmpty ? _credits.director : det.director;

    final startServer = hist?.lastServer ?? 0;
    final startEp = hist?.lastEpSlug ?? '';

    return Scaffold(
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              // Edge-to-edge hero backdrop fading into dark navy canvas
              SliverToBoxAdapter(
                child: Stack(
                  children: [
                    SizedBox(
                      height: MediaQuery.of(context).size.height * 0.56,
                      width: double.infinity,
                      child: CachedNetworkImage(
                        imageUrl: movie.verticalPoster.isNotEmpty ? movie.verticalPoster : movie.backdrop,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => Container(color: preset.surface),
                      ),
                    ),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.0, 0.45, 0.85, 1.0],
                            colors: [
                              Colors.black.withOpacity(0.38),
                              Colors.transparent,
                              preset.background.withOpacity(0.84),
                              preset.background,
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: MediaQuery.of(context).padding.top + 8,
                      left: 14,
                      right: 14,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _CircleGlassBtn(
                            icon: Icons.chevron_left_rounded,
                            onTap: () => context.pop(),
                          ),
                          _CircleGlassBtn(
                            icon: isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                            iconColor: isFav ? const Color(0xFFF87171) : Colors.white,
                            onTap: () => ref.read(libraryControllerProvider.notifier).toggleFavorite(movie),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 18,
                      right: 18,
                      bottom: 8,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            movie.name,
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                              height: 1.15,
                            ),
                          ),
                          if (movie.originalName.isNotEmpty && movie.originalName != movie.name)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                movie.originalName,
                                style: TextStyle(color: preset.textSecondary, fontSize: 13.5),
                              ),
                            ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                decoration: BoxDecoration(
                                  border: Border.all(color: Colors.white.withOpacity(0.65)),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  movie.quality.isNotEmpty ? movie.quality : 'HD',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                                ),
                              ),
                              Text(
                                [
                                  if (movie.year.isNotEmpty) movie.year,
                                  if (det.genres.isNotEmpty) det.genres.take(2).join('/'),
                                  if (movie.time.isNotEmpty) movie.time,
                                ].join(', '),
                                style: TextStyle(color: preset.textSecondary, fontSize: 12.5),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              if (_imdbScore != null && _imdbScore! > 0) ...[
                                ImdbBadge(score: _imdbScore!),
                                const SizedBox(width: 12),
                              ],
                              if (_rating.count > 0) ...[
                                Icon(Icons.star_rounded, color: preset.accent, size: 17),
                                const SizedBox(width: 4),
                                Text(
                                  '${_rating.average.toStringAsFixed(1)}/5 (${_rating.count})',
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                ),
                              ] else if (movie.currentEpisode.isNotEmpty)
                                Text(
                                  movie.currentEpisode,
                                  style: TextStyle(color: preset.accent, fontSize: 12.5, fontWeight: FontWeight.w700),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // 3-Button Glass Action Bar: Trailer | Watchlist | Share
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: _ActionPill(
                          icon: Icons.movie_creation_outlined,
                          label: 'Trailer',
                          onTap: () => _openTrailer(preset),
                          preset: preset,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ActionPill(
                          icon: wlItem != null
                              ? Icons.bookmark_rounded
                              : Icons.bookmark_border_rounded,
                          label: wlItem != null
                              ? findWatchlistStatus(wlItem.status).label
                              : 'Watchlist',
                          active: wlItem != null,
                          onTap: () => _openWatchlistSheet(movie, preset),
                          preset: preset,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ActionPill(
                          icon: Icons.share_outlined,
                          label: 'Chia sẻ',
                          onTap: () => Share.share(
                            'Xem phim "${movie.name}" tại ${Env.siteUrl}/#/phim/${movie.slug}',
                          ),
                          preset: preset,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Synopsis & Credits (Director, Producer, Writer, Cast)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (det.description.isNotEmpty) ...[
                        GestureDetector(
                          onTap: () => setState(() => _expandDesc = !_expandDesc),
                          child: Text(
                            det.description,
                            maxLines: _expandDesc ? 20 : 4,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: preset.textPrimary.withOpacity(0.86),
                              fontSize: 13.5,
                              height: 1.55,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (displayDirector.isNotEmpty)
                        _CreditRow(label: 'Đạo diễn', value: displayDirector, preset: preset),
                      if (_credits.producer.isNotEmpty)
                        _CreditRow(label: 'Sản xuất', value: _credits.producer, preset: preset),
                      if (_credits.writer.isNotEmpty)
                        _CreditRow(label: 'Kịch bản', value: _credits.writer, preset: preset),
                      if (det.countries.isNotEmpty)
                        _CreditRow(label: 'Quốc gia', value: det.countries.join(', '), preset: preset),
                    ],
                  ),
                ),
              ),

              // Cast carousel (tap avatar for Actor detail sheet)
              if (_credits.cast.isNotEmpty) ...[
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(18, 18, 18, 10),
                    child: Text('Diễn viên', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 112,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      scrollDirection: Axis.horizontal,
                      itemCount: _credits.cast.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 12),
                      itemBuilder: (_, i) {
                        final actor = _credits.cast[i];
                        return GestureDetector(
                          onTap: () => _openActorSheet(actor, preset),
                          child: SizedBox(
                            width: 72,
                            child: Column(
                              children: [
                                CircleAvatar(
                                  radius: 28,
                                  backgroundColor: preset.surfaceElevated,
                                  backgroundImage: actor.profileUrl.isNotEmpty
                                      ? CachedNetworkImageProvider(actor.profileUrl)
                                      : null,
                                  child: actor.profileUrl.isEmpty
                                      ? Icon(Icons.person_rounded, color: preset.textSecondary)
                                      : null,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  actor.name,
                                  maxLines: 2,
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, height: 1.2),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],

              // Episodes preview
              if (det.servers.isNotEmpty && det.servers.first.items.isNotEmpty) ...[
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(18, 18, 18, 10),
                    child: Text('Chọn tập nhanh', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 40,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      scrollDirection: Axis.horizontal,
                      itemCount: det.servers.first.items.take(24).length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) {
                        final ep = det.servers.first.items[i];
                        final watched = library.isEpisodeWatched(movie.slug, ep.slug);
                        return GestureDetector(
                          onTap: () => context.push(
                            '/player/${Uri.encodeComponent(movie.slug)}?server=0&ep=${Uri.encodeQueryComponent(ep.slug)}',
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: watched ? preset.accent.withOpacity(0.18) : preset.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: watched ? preset.accent : preset.border,
                              ),
                            ),
                            child: Text(
                              ep.name,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: watched ? preset.accent : preset.textPrimary,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],

              // Community Comments & Ratings
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 22, 18, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ChoiceChip(
                            label: Text('Bình luận (${_comments.length})'),
                            selected: _communityTab == 0,
                            selectedColor: preset.accent,
                            labelStyle: TextStyle(
                              color: _communityTab == 0 ? preset.accentInk : preset.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                            onSelected: (_) => setState(() => _communityTab = 0),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: const Text('Đánh giá'),
                            selected: _communityTab == 1,
                            selectedColor: preset.accent,
                            labelStyle: TextStyle(
                              color: _communityTab == 1 ? preset.accentInk : preset.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                            onSelected: (_) => setState(() => _communityTab = 1),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (_communityTab == 0) ...[
                        if (site?.allowComments == false)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: preset.surface,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              'Bình luận hiện đang tạm đóng bởi quản trị viên.',
                              style: TextStyle(color: preset.textSecondary),
                            ),
                          )
                        else
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _commentCtrl,
                                  decoration: const InputDecoration(hintText: 'Viết bình luận...'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filled(
                                style: IconButton.styleFrom(
                                  backgroundColor: preset.accent,
                                  foregroundColor: preset.accentInk,
                                ),
                                onPressed: _posting ? null : _submitComment,
                                icon: const Icon(Icons.send_rounded, size: 19),
                              ),
                            ],
                          ),
                        const SizedBox(height: 12),
                        if (_comments.isEmpty)
                          Text('Chưa có bình luận nào.', style: TextStyle(color: preset.textSecondary))
                        else
                          ..._comments.map(
                            (c) => Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: preset.surface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: preset.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(c.authorName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                                      if (c.rating > 0)
                                        Text('${c.rating}/5 ★', style: TextStyle(color: preset.accent, fontSize: 11.5)),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  Text(c.content, style: const TextStyle(fontSize: 13, height: 1.4)),
                                ],
                              ),
                            ),
                          ),
                      ] else ...[
                        GlassPanel(
                          child: Column(
                            children: [
                              Text(
                                _rating.count > 0
                                    ? '${_rating.average.toStringAsFixed(1)} / 5 (${_rating.count} lượt)'
                                    : 'Chưa có đánh giá nào',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: List.generate(5, (idx) {
                                  final star = idx + 1;
                                  final filled = star <= _rating.userRating;
                                  return IconButton(
                                    icon: Icon(
                                      filled ? Icons.star_rounded : Icons.star_border_rounded,
                                      color: preset.accent,
                                      size: 32,
                                    ),
                                    onPressed: () async {
                                      final user = ref.read(authControllerProvider).user;
                                      if (user == null) {
                                        context.push('/auth');
                                        return;
                                      }
                                      await ref.read(supabaseSourceProvider).submitMovieRating(widget.slug, user.id, star);
                                      final next = await ref.read(supabaseSourceProvider).fetchMovieRating(widget.slug, user.id);
                                      if (mounted) setState(() => _rating = next);
                                    },
                                  );
                                }),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 104)),
            ],
          ),

          // Sticky bottom wide golden "Watch Now" CTA matching reference mockup
          Positioned(
            left: 18,
            right: 18,
            bottom: MediaQuery.of(context).padding.bottom + 14,
            child: GestureDetector(
              onTap: () => context.push(
                '/player/${Uri.encodeComponent(movie.slug)}?server=$startServer&ep=${Uri.encodeQueryComponent(startEp)}',
              ),
              child: Container(
                height: 58,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: preset.accent,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: preset.accent.withOpacity(0.38),
                      blurRadius: 22,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: preset.accentInk,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.play_arrow_rounded,
                        color: preset.accent,
                        size: 26,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        hist != null && hist.lastEpName.isNotEmpty
                            ? 'Xem tiếp • Tập ${hist.lastEpName}'
                            : 'Xem ngay',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: preset.accentInk,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 42),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleGlassBtn extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;

  const _CircleGlassBtn({
    required this.icon,
    this.iconColor = Colors.white,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.45),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withOpacity(0.2)),
        ),
        child: Icon(icon, color: iconColor, size: 22),
      ),
    );
  }
}

class _ActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final AppThemePreset preset;

  const _ActionPill({
    required this.icon,
    required this.label,
    this.active = false,
    required this.onTap,
    required this.preset,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          color: active ? preset.accent.withOpacity(0.18) : preset.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active ? preset.accent : Colors.white.withOpacity(0.12),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: active ? preset.accent : preset.textPrimary),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: active ? preset.accent : preset.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreditRow extends StatelessWidget {
  final String label;
  final String value;
  final AppThemePreset preset;

  const _CreditRow({
    required this.label,
    required this.value,
    required this.preset,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 82,
            child: Text(
              label,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: preset.textPrimary),
            ),
          ),
          Text(': ', style: TextStyle(color: preset.textSecondary)),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontSize: 13, color: preset.textSecondary, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}
