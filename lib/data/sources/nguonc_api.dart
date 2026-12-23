import 'dart:math';
import 'package:dio/dio.dart';
import '../../core/config/app_constants.dart';
import '../../core/config/env.dart';
import '../models/movie_models.dart';

class _CacheEntry {
  final DateTime ts;
  final dynamic data;
  _CacheEntry(this.ts, this.data);
}

class NguonCApi {
  final Dio _dio;
  final Map<String, _CacheEntry> _cache = {};
  static const Duration _ttl = Duration(minutes: 3);
  static const Duration _kkTtl = Duration(minutes: 10);

  NguonCApi([Dio? dio])
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 12),
                headers: {'Accept': 'application/json'},
              ),
            );

  Future<Map<String, dynamic>> _getJson(
    String url, {
    Duration ttl = _ttl,
    Duration? timeout,
  }) async {
    final now = DateTime.now();
    final hit = _cache[url];
    if (hit != null && now.difference(hit.ts) < ttl) {
      return hit.data as Map<String, dynamic>;
    }
    final res = await _dio.get<Map<String, dynamic>>(
      url,
      options: timeout != null ? Options(receiveTimeout: timeout) : null,
    );
    final data = res.data ?? <String, dynamic>{};
    _cache[url] = _CacheEntry(now, data);
    return data;
  }

  PaginatedMovies _parseList(Map<String, dynamic> data, int fallbackPage) {
    final rawItems = data['items'] is List ? data['items'] as List : [];
    final items = rawItems
        .whereType<Map>()
        .map((e) => MovieSummary.fromJson(Map<String, dynamic>.from(e)))
        .where((m) => m.slug.isNotEmpty)
        .toList();
    final pag = data['paginate'] is Map ? data['paginate'] as Map : const {};
    return PaginatedMovies(
      items: items,
      currentPage: (pag['current_page'] as num?)?.toInt() ?? fallbackPage,
      totalPages: (pag['total_page'] as num?)?.toInt() ?? 1,
      totalItems: (pag['total_items'] as num?)?.toInt() ?? items.length,
    );
  }

  Future<PaginatedMovies> getLatestFilms({int page = 1}) async {
    final data = await _getJson('${Env.nguoncApiBase}/films/phim-moi-cap-nhat?page=$page');
    return _parseList(data, page);
  }

  Future<PaginatedMovies> getFilmsByList(String slug, {int page = 1}) async {
    if (slug == 'phim-moi-cap-nhat') return getLatestFilms(page: page);
    final enc = Uri.encodeComponent(slug);
    final data = await _getJson('${Env.nguoncApiBase}/films/danh-sach/$enc?page=$page');
    return _parseList(data, page);
  }

  Future<PaginatedMovies> getFilmsByGenre(String slug, {int page = 1}) async {
    final enc = Uri.encodeComponent(slug);
    final data = await _getJson('${Env.nguoncApiBase}/films/the-loai/$enc?page=$page');
    return _parseList(data, page);
  }

  Future<PaginatedMovies> getFilmsByCountry(String slug, {int page = 1}) async {
    final enc = Uri.encodeComponent(slug);
    final data = await _getJson('${Env.nguoncApiBase}/films/quoc-gia/$enc?page=$page');
    return _parseList(data, page);
  }

  Future<PaginatedMovies> getFilmsByYear(String year, {int page = 1}) async {
    final enc = Uri.encodeComponent(year);
    final data = await _getJson('${Env.nguoncApiBase}/films/nam-phat-hanh/$enc?page=$page');
    return _parseList(data, page);
  }

  Future<PaginatedMovies> getFilmsByLanguage(String slug, {int page = 1}) async {
    final enc = Uri.encodeComponent(slug);
    final data = await _getJson('${Env.nguoncApiBase}/films/ngon-ngu/$enc?page=$page');
    return _parseList(data, page);
  }

  Future<PaginatedMovies> searchFilms(String keyword, {int page = 1}) async {
    final enc = Uri.encodeQueryComponent(keyword);
    final data = await _getJson('${Env.nguoncApiBase}/films/search?keyword=$enc&page=$page');
    return _parseList(data, page);
  }

  Future<MovieDetail?> getFilmDetail(String slug) async {
    final enc = Uri.encodeComponent(slug);
    final data = await _getJson('${Env.nguoncApiBase}/film/$enc');
    final movie = data['movie'];
    if (movie is Map) {
      return MovieDetail.fromJson(Map<String, dynamic>.from(movie));
    }
    return null;
  }

  Future<MovieSummary?> getRandomMovie({Set<String> excludeSlugs = const {}}) async {
    final page = 1 + Random().nextInt(5);
    final res = await getLatestFilms(page: page);
    final candidates = res.items.where((m) => !excludeSlugs.contains(m.slug)).toList();
    if (candidates.isEmpty) return res.items.isNotEmpty ? res.items.first : null;
    return candidates[Random().nextInt(candidates.length)];
  }

  /// Fetches a virtual page of 12 / 24 / 36 / 48 movies from NguonC's 10-item/page API,
  /// applying optional secondary filters (genre, country, year, minImdb, sort).
  Future<PaginatedMovies> fetchVirtualPage({
    required String type,
    required String slug,
    int page = 1,
    int itemsPerPage = 24,
    String genre = '',
    String country = '',
    String year = '',
    String lang = '',
    double minImdb = 0,
    double maxImdb = 10.0,
    String sort = 'default',
    Set<String> hiddenSlugs = const {},
  }) async {
    Future<PaginatedMovies> fetchApiPage(int p) {
      switch (type) {
        case 'the-loai':
          return getFilmsByGenre(slug, page: p);
        case 'quoc-gia':
          return getFilmsByCountry(slug, page: p);
        case 'nam':
          return getFilmsByYear(slug, page: p);
        case 'ngon-ngu':
          return getFilmsByLanguage(slug, page: p);
        case 'tim-kiem':
          return searchFilms(slug, page: p);
        default:
          return getFilmsByList(slug, page: p);
      }
    }

    const apiPerPage = 10;
    final hasImdbFilter = minImdb > 0 || maxImdb < 10.0;
    final hasSecondaryFilter = (genre.isNotEmpty && type != 'the-loai') ||
        (country.isNotEmpty && type != 'quoc-gia') ||
        (year.isNotEmpty && type != 'nam') ||
        (lang.isNotEmpty && type != 'ngon-ngu') ||
        hasImdbFilter ||
        sort == 'imdb-desc' ||
        sort == 'imdb-asc';

    final startIdx = (page - 1) * itemsPerPage;
    final startApiPage = (startIdx ~/ apiPerPage) + 1;
    final apiPagesNeeded = hasSecondaryFilter
        ? max(4, (itemsPerPage / apiPerPage).ceil() + 2)
        : ((startIdx + itemsPerPage - 1) ~/ apiPerPage) + 1 - startApiPage + 1;

    final pagesToFetch = List.generate(apiPagesNeeded, (i) => startApiPage + i);
    final results = await Future.wait(
      pagesToFetch.map((p) => fetchApiPage(p).catchError(
            (_) => const PaginatedMovies(
              items: [],
              currentPage: 1,
              totalPages: 1,
              totalItems: 0,
            ),
          )),
    );

    final totalApiItems = results.isNotEmpty ? results.first.totalItems : 0;
    final seen = <String>{};
    var pool = <MovieSummary>[];
    for (final r in results) {
      for (final m in r.items) {
        if (!seen.contains(m.slug) && !hiddenSlugs.contains(m.slug.toLowerCase())) {
          seen.add(m.slug);
          pool.add(m);
        }
      }
    }

    if (lang.isNotEmpty && type != 'ngon-ngu') {
      final normLang = slugifyVietnamese(lang);
      pool = pool.where((m) => slugifyVietnamese(m.language).contains(normLang)).toList();
    }

    if (year.isNotEmpty && type != 'nam') {
      pool = pool.where((m) => m.year.contains(year)).toList();
    }

    if ((genre.isNotEmpty && type != 'the-loai') ||
        (country.isNotEmpty && type != 'quoc-gia')) {
      final matched = <MovieSummary>[];
      for (var i = 0; i < pool.length; i += 6) {
        final chunk = pool.sublist(i, min(i + 6, pool.length));
        final details = await Future.wait(
          chunk.map((m) => getFilmDetail(m.slug).catchError((_) => null)),
        );
        for (var j = 0; j < chunk.length; j++) {
          final det = details[j];
          if (det == null) continue;
          var ok = true;
          if (genre.isNotEmpty && type != 'the-loai') {
            final gs = det.genres.map(slugifyVietnamese).toList();
            if (!gs.any((g) => g == genre || g.contains(genre))) ok = false;
          }
          if (ok && country.isNotEmpty && type != 'quoc-gia') {
            final cs = det.countries.map(slugifyVietnamese).toList();
            if (!cs.any((c) => c == country || c.contains(country))) ok = false;
          }
          if (ok) matched.add(chunk[j]);
        }
      }
      pool = matched;
    }

    if (hasImdbFilter || sort == 'imdb-desc' || sort == 'imdb-asc') {
      final scored = <MovieSummary>[];
      for (var i = 0; i < pool.length; i += 6) {
        final chunk = pool.sublist(i, min(i + 6, pool.length));
        final scores = await Future.wait(
          chunk.map((m) => getImdbScore(m)),
        );
        for (var j = 0; j < chunk.length; j++) {
          final s = scores[j] ?? mScoreFallback(chunk[j]);
          final updated = s != null ? chunk[j].copyWith(imdbScore: s) : chunk[j];
          if (!hasImdbFilter || (s != null && s >= minImdb && s <= maxImdb)) {
            scored.add(updated);
          }
        }
      }
      pool = scored;
    }

    if (sort == 'imdb-desc') {
      pool.sort((a, b) => (b.imdbScore ?? -1).compareTo(a.imdbScore ?? -1));
    } else if (sort == 'imdb-asc') {
      pool.sort((a, b) => (a.imdbScore ?? 99).compareTo(b.imdbScore ?? 99));
    } else if (sort == 'year-desc') {
      pool.sort((a, b) => (int.tryParse(b.year) ?? 0).compareTo(int.tryParse(a.year) ?? 0));
    }

    final offsetInPool = hasSecondaryFilter
        ? 0
        : max(0, startIdx - (startApiPage - 1) * apiPerPage);
    final sliced = pool.skip(offsetInPool).take(itemsPerPage).toList();
    final totalPages = max(1, (totalApiItems / itemsPerPage).ceil());

    return PaginatedMovies(
      items: sliced,
      currentPage: page,
      totalPages: totalPages,
      totalItems: totalApiItems,
    );
  }

  double? mScoreFallback(MovieSummary m) => m.imdbScore;

  String _extractEpNum(String raw) {
    final clean = raw.trim().toLowerCase();
    if (clean.isEmpty) return '';
    if (clean.contains('full')) return 'full';
    final match = RegExp(r'(\d+)').firstMatch(clean);
    return match != null ? int.parse(match.group(1)!).toString() : clean;
  }

  bool _hasPlayableEpisodes(Map<String, dynamic>? data) {
    if (data == null || data['episodes'] is! List) return false;
    final servers = data['episodes'] as List;
    for (final srv in servers.whereType<Map>()) {
      final items = srv['server_data'] is List ? srv['server_data'] as List : [];
      for (final raw in items.whereType<Map>()) {
        if ((raw['link_m3u8'] ?? '').toString().isNotEmpty) return true;
      }
    }
    return false;
  }

  Future<Map<String, dynamic>?> _searchKkphimBestMatch({
    required String targetSlug,
    required String movieName,
    required String originalName,
    required String year,
  }) async {
    final normOrig = slugifyVietnamese(originalName);
    final normName = slugifyVietnamese(movieName);
    final normTargetSlug = slugifyVietnamese(targetSlug);
    final targetYear = int.tryParse(year.trim());

    final queries = <String>[
      if (originalName.trim().length >= 2) originalName.trim(),
      if (movieName.trim().length >= 2 &&
          slugifyVietnamese(movieName) != normOrig)
        movieName.trim(),
    ];
    if (queries.isEmpty) return null;

    String? bestSlug;
    var bestScore = 0;

    for (final q in queries) {
      try {
        final enc = Uri.encodeQueryComponent(q);
        final res = await _getJson(
          'https://phimapi.com/v1/api/tim-kiem?keyword=$enc&limit=10',
          ttl: _kkTtl,
          timeout: const Duration(seconds: 5),
        );
        final dataObj = res['data'] is Map ? res['data'] as Map : const {};
        final items = dataObj['items'] is List ? dataObj['items'] as List : [];
        for (final raw in items.whereType<Map>()) {
          final cSlug = (raw['slug'] ?? '').toString().trim();
          if (cSlug.isEmpty) continue;
          final cOrig = slugifyVietnamese((raw['origin_name'] ?? '').toString());
          final cName = slugifyVietnamese((raw['name'] ?? '').toString());
          final cSlugNorm = slugifyVietnamese(cSlug);
          final cYear = int.tryParse((raw['year'] ?? '').toString().trim());
          final yearMatch = targetYear == null ||
              cYear == null ||
              (cYear - targetYear).abs() <= 1;

          var score = 0;
          if ((normOrig.isNotEmpty && cOrig == normOrig) ||
              (normName.isNotEmpty && cName == normName)) {
            score = yearMatch ? 100 : 80;
          } else if (normTargetSlug.isNotEmpty &&
              (cSlugNorm == normTargetSlug ||
                  (normTargetSlug.length >= 6 &&
                      cSlugNorm.contains(normTargetSlug)))) {
            score = 85;
          } else if (normOrig.length >= 4 &&
              cSlugNorm.contains(normOrig) &&
              yearMatch) {
            score = 85;
          } else if (yearMatch &&
              ((normOrig.length >= 4 && cOrig.contains(normOrig)) ||
                  (normName.length >= 4 && cName.contains(normName)))) {
            score = 75;
          }

          if (score > bestScore) {
            bestScore = score;
            bestSlug = cSlug;
          }
        }
        if (bestScore >= 100) break;
      } catch (_) {}
    }

    if (bestSlug == null || bestScore < 75) return null;
    try {
      final det = await _getJson(
        '${Env.kkphimApiBase}/${Uri.encodeComponent(bestSlug)}',
        ttl: _kkTtl,
        timeout: const Duration(seconds: 5),
      );
      return _hasPlayableEpisodes(det) ? det : null;
    } catch (_) {
      return null;
    }
  }

  String _detectAudioKind(String raw) {
    final norm = slugifyVietnamese(raw);
    if (norm.isEmpty) return '';
    if (norm.contains('long-tieng') || norm.contains('longtieng')) {
      return 'long-tieng';
    }
    if (norm.contains('thuyet-minh') || norm.contains('thuyetminh')) {
      return 'thuyet-minh';
    }
    if (norm.contains('vietsub') || norm.contains('phu-de')) {
      return 'vietsub';
    }
    return '';
  }

  /// Resolves a direct HLS `.m3u8` stream via 3-tier lookup:
  /// 1) KKPhim exact slug  2) KKPhim title search (origin_name / name + year)
  /// 3) OPhim exact slug — dramatically reducing fallback to `streamc.xyz` embeds.
  Future<DirectStreamResult?> getDirectM3u8Stream(
    String slug, {
    String movieName = '',
    String originalName = '',
    String year = '',
    String epSlug = '',
    String epName = '',
    int epIndex = 0,
    String preferredServerName = '',
  }) async {
    if (slug.isEmpty) return null;
    Map<String, dynamic>? data;
    var provider = 'kkphim';

    // Tier 1: KKPhim exact slug
    try {
      final exact = await _getJson(
        '${Env.kkphimApiBase}/${Uri.encodeComponent(slug)}',
        ttl: _kkTtl,
        timeout: const Duration(seconds: 5),
      );
      if (_hasPlayableEpisodes(exact)) {
        data = exact;
        provider = 'kkphim';
      }
    } catch (_) {}

    // Tier 2: KKPhim title search (handles differing slugs between NguonC & KKPhim)
    if (data == null) {
      final searched = await _searchKkphimBestMatch(
        targetSlug: slug,
        movieName: movieName,
        originalName: originalName,
        year: year,
      );
      if (searched != null) {
        data = searched;
        provider = 'kkphim';
      }
    }

    // Tier 3: OPhim exact slug
    if (data == null) {
      try {
        final op = await _getJson(
          'https://ophim1.com/phim/${Uri.encodeComponent(slug)}',
          ttl: _kkTtl,
          timeout: const Duration(seconds: 5),
        );
        if (_hasPlayableEpisodes(op)) {
          data = op;
          provider = 'ophim';
        }
      } catch (_) {}
    }

    if (data == null) return null;
    final rawServers = data['episodes'] is List ? data['episodes'] as List : [];
    final servers = rawServers.whereType<Map>().toList();
    if (servers.isEmpty) return null;

    // Order servers to prefer matching audio track (Vietsub / Thuyết minh / Lồng tiếng)
    final preferredAudio = _detectAudioKind(preferredServerName);
    if (preferredAudio.isNotEmpty && servers.length > 1) {
      servers.sort((a, b) {
        final aKind = _detectAudioKind((a['server_name'] ?? '').toString());
        final bKind = _detectAudioKind((b['server_name'] ?? '').toString());
        final aMatch = aKind == preferredAudio ? 0 : 1;
        final bMatch = bKind == preferredAudio ? 0 : 1;
        return aMatch.compareTo(bMatch);
      });
    }

    final targetSlug = epSlug.toLowerCase();
    final targetNum = _extractEpNum(epSlug.isNotEmpty ? epSlug : epName);

    // Pass 1: exact slug or episode number match
    for (final srv in servers) {
      final serverName = (srv['server_name'] ?? 'HLS').toString();
      final items = srv['server_data'] is List ? srv['server_data'] as List : [];
      for (final raw in items.whereType<Map>()) {
        final m3u8 = (raw['link_m3u8'] ?? '').toString();
        if (m3u8.isEmpty) continue;
        final itSlug = (raw['slug'] ?? '').toString().toLowerCase();
        final itName = (raw['name'] ?? '').toString();
        if ((targetSlug.isNotEmpty && itSlug == targetSlug) ||
            (targetNum.isNotEmpty &&
                (_extractEpNum(itSlug) == targetNum || _extractEpNum(itName) == targetNum))) {
          return DirectStreamResult(
            m3u8: m3u8,
            embed: (raw['link_embed'] ?? '').toString(),
            serverName: serverName,
            provider: provider,
          );
        }
      }
    }

    // Pass 2: index or single-item movie fallback
    for (final srv in servers) {
      final serverName = (srv['server_name'] ?? 'HLS').toString();
      final items = srv['server_data'] is List ? srv['server_data'] as List : [];
      if (items.length == 1 && items.first is Map) {
        final m3u8 = (items.first['link_m3u8'] ?? '').toString();
        if (m3u8.isNotEmpty) {
          return DirectStreamResult(
            m3u8: m3u8,
            embed: (items.first['link_embed'] ?? '').toString(),
            serverName: serverName,
            provider: provider,
          );
        }
      }
      if (epIndex >= 0 && epIndex < items.length && items[epIndex] is Map) {
        final raw = items[epIndex] as Map;
        final m3u8 = (raw['link_m3u8'] ?? '').toString();
        if (m3u8.isNotEmpty) {
          return DirectStreamResult(
            m3u8: m3u8,
            embed: (raw['link_embed'] ?? '').toString(),
            serverName: serverName,
            provider: provider,
          );
        }
      }
    }
    return null;
  }

  Future<double?> getImdbScore(MovieSummary movie) async {
    if (movie.imdbScore != null && movie.imdbScore! > 0) return movie.imdbScore;
    if (movie.tmdbId.isEmpty || Env.tmdbApiKey.isEmpty) return null;
    final type = movie.tmdbType == 'movie' ? 'movie' : 'tv';
    try {
      final data = await _getJson(
        '${Env.tmdbApiBase}/$type/${Uri.encodeComponent(movie.tmdbId)}?api_key=${Env.tmdbApiKey}',
        ttl: const Duration(minutes: 20),
        timeout: const Duration(seconds: 5),
      );
      final vote = data['vote_average'];
      if (vote is num && vote > 0) return double.parse(vote.toStringAsFixed(1));
    } catch (_) {}
    return null;
  }

  Future<String?> getTmdbTrailerKey(MovieSummary movie) async {
    if (movie.tmdbId.isEmpty || Env.tmdbApiKey.isEmpty) return null;
    final type = movie.tmdbType == 'movie' ? 'movie' : 'tv';
    try {
      final data = await _getJson(
        '${Env.tmdbApiBase}/$type/${Uri.encodeComponent(movie.tmdbId)}/videos?api_key=${Env.tmdbApiKey}&include_video_language=en,vi,ko,ja,zh,null',
        ttl: const Duration(minutes: 20),
        timeout: const Duration(seconds: 5),
      );
      final results = (data['results'] is List ? data['results'] as List : [])
          .whereType<Map>()
          .where((v) => v['site'] == 'YouTube' && (v['key'] ?? '').toString().isNotEmpty)
          .toList();
      if (results.isEmpty) return null;
      Map picked = results.firstWhere(
        (v) => v['type'] == 'Trailer' && v['official'] == true,
        orElse: () => results.firstWhere(
          (v) => v['type'] == 'Trailer',
          orElse: () => results.first,
        ),
      );
      return picked['key']?.toString();
    } catch (_) {
      return null;
    }
  }

  /// Resolves a transparent PNG title logo via TMDB images API with Metahub fallback.
  Future<String> getTmdbLogoUrl(MovieSummary movie) async {
    if (movie.tmdbId.isNotEmpty && Env.tmdbApiKey.isNotEmpty) {
      final type = movie.tmdbType == 'movie' ? 'movie' : 'tv';
      try {
        final data = await _getJson(
          '${Env.tmdbApiBase}/$type/${Uri.encodeComponent(movie.tmdbId)}/images?api_key=${Env.tmdbApiKey}&include_image_language=vi,en,null',
          ttl: const Duration(minutes: 30),
          timeout: const Duration(seconds: 5),
        );
        final logos = (data['logos'] is List ? data['logos'] as List : [])
            .whereType<Map>()
            .where((l) => (l['file_path'] ?? '').toString().isNotEmpty)
            .toList();
        if (logos.isNotEmpty) {
          Map pick(String lang) => logos.firstWhere(
                (l) => l['iso_639_1'] == lang,
                orElse: () => const {},
              );
          final vi = pick('vi');
          final en = pick('en');
          final chosen = vi.isNotEmpty ? vi : (en.isNotEmpty ? en : logos.first);
          final path = (chosen['file_path'] ?? '').toString();
          if (path.isNotEmpty) return 'https://image.tmdb.org/t/p/w500$path';
        }
      } catch (_) {}
    }
    if (movie.imdbId.startsWith('tt')) {
      return 'https://live.metahub.space/logo/medium/${movie.imdbId}/img';
    }
    return '';
  }

  /// Builds up to [limit] rich Hero carousel slides with backdrop, PNG logo, trailer key, IMDb & synopsis.
  Future<List<HeroSlideItem>> resolveHeroSlides(
    List<MovieSummary> pool, {
    int limit = 6,
  }) async {
    final seen = <String>{};
    final candidates = <MovieSummary>[];
    for (final m in pool) {
      if (m.slug.isEmpty || seen.contains(m.slug)) continue;
      if (m.backdrop.isEmpty) continue;
      seen.add(m.slug);
      candidates.add(m);
      if (candidates.length >= limit) break;
    }
    if (candidates.isEmpty) return const [];

    return Future.wait(
      candidates.map((m) async {
        final results = await Future.wait([
          getFilmDetail(m.slug).catchError((_) => null),
          getTmdbLogoUrl(m),
          getTmdbTrailerKey(m),
          getImdbScore(m),
        ]);
        final det = results[0] as MovieDetail?;
        final logo = results[1] as String;
        final trailer = (results[2] as String?) ?? '';
        final imdb = (results[3] as double?) ?? m.imdbScore;
        return HeroSlideItem(
          movie: det?.summary ?? m,
          logoUrl: logo,
          trailerKey: trailer,
          imdbScore: imdb,
          description: det?.description ?? '',
        );
      }),
    );
  }

  Future<TmdbCreditsInfo> getTmdbCredits(MovieSummary movie) async {
    if (movie.tmdbId.isEmpty || Env.tmdbApiKey.isEmpty) {
      return const TmdbCreditsInfo();
    }
    final type = movie.tmdbType == 'movie' ? 'movie' : 'tv';
    try {
      final data = await _getJson(
        '${Env.tmdbApiBase}/$type/${Uri.encodeComponent(movie.tmdbId)}/credits?api_key=${Env.tmdbApiKey}&language=vi-VN',
        ttl: const Duration(minutes: 20),
        timeout: const Duration(seconds: 5),
      );
      final crew = (data['crew'] is List ? data['crew'] as List : []).whereType<Map>();
      String joinJobs(Set<String> jobs) {
        final names = <String>{};
        for (final c in crew) {
          final job = (c['job'] ?? '').toString();
          final name = (c['name'] ?? '').toString().trim();
          if (jobs.contains(job) && name.isNotEmpty) names.add(name);
          if (names.length >= 4) break;
        }
        return names.join(', ');
      }

      final castList = (data['cast'] is List ? data['cast'] as List : [])
          .whereType<Map>()
          .take(16)
          .map((c) {
            final path = (c['profile_path'] ?? '').toString();
            return CastMember(
              id: (c['id'] as num?)?.toInt() ?? 0,
              name: (c['name'] ?? '').toString(),
              character: (c['character'] ?? '').toString(),
              profileUrl: path.isNotEmpty ? 'https://image.tmdb.org/t/p/w185$path' : '',
            );
          })
          .where((c) => c.name.isNotEmpty)
          .toList();

      return TmdbCreditsInfo(
        director: joinJobs({'Director'}),
        producer: joinJobs({'Producer', 'Executive Producer'}),
        writer: joinJobs({'Writer', 'Screenplay', 'Story'}),
        cast: castList,
      );
    } catch (_) {
      return const TmdbCreditsInfo();
    }
  }

  Future<PersonDetail?> getPersonDetail(int id, {String fallbackName = ''}) async {
    if (id <= 0 || Env.tmdbApiKey.isEmpty) return null;
    try {
      final data = await _getJson(
        '${Env.tmdbApiBase}/person/$id?api_key=${Env.tmdbApiKey}&append_to_response=combined_credits',
        ttl: const Duration(minutes: 30),
        timeout: const Duration(seconds: 6),
      );
      final profilePath = (data['profile_path'] ?? '').toString();
      final cc = data['combined_credits'] is Map ? data['combined_credits'] as Map : const {};
      final castWorks = (cc['cast'] is List ? cc['cast'] as List : [])
          .whereType<Map>()
          .take(10)
          .map((w) => (w['title'] ?? w['name'] ?? '').toString())
          .where((s) => s.isNotEmpty)
          .toSet()
          .toList();
      return PersonDetail(
        id: id,
        name: (data['name'] ?? fallbackName).toString(),
        profileUrl: profilePath.isNotEmpty ? 'https://image.tmdb.org/t/p/w300$profilePath' : '',
        birthday: (data['birthday'] ?? '').toString(),
        placeOfBirth: (data['place_of_birth'] ?? '').toString(),
        biography: (data['biography'] ?? '').toString(),
        knownForTitles: castWorks,
      );
    } catch (_) {
      return null;
    }
  }
}
