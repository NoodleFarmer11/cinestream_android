class MovieSummary {
  final String slug;
  final String name;
  final String originalName;
  final String thumbUrl;
  final String posterUrl;
  final String currentEpisode;
  final int totalEpisodes;
  final String quality;
  final String language;
  final String year;
  final String time;
  final String categoryText;
  final String imdbId;
  final String tmdbId;
  final String tmdbType;
  final double? imdbScore;

  const MovieSummary({
    required this.slug,
    required this.name,
    this.originalName = '',
    this.thumbUrl = '',
    this.posterUrl = '',
    this.currentEpisode = '',
    this.totalEpisodes = 0,
    this.quality = 'HD',
    this.language = '',
    this.year = '',
    this.time = '',
    this.categoryText = '',
    this.imdbId = '',
    this.tmdbId = '',
    this.tmdbType = 'tv',
    this.imdbScore,
  });

  String get verticalPoster => thumbUrl.isNotEmpty ? thumbUrl : posterUrl;
  String get backdrop => posterUrl.isNotEmpty ? posterUrl : thumbUrl;

  factory MovieSummary.fromJson(Map<String, dynamic> json) {
    final imdbMap = json['imdb'] is Map ? json['imdb'] as Map : null;
    final tmdbMap = json['tmdb'] is Map ? json['tmdb'] as Map : null;
    final rawTotal = json['total_episodes'];
    final parsedTotal = rawTotal is num
        ? rawTotal.toInt()
        : int.tryParse(rawTotal?.toString() ?? '') ?? 0;

    double? score;
    if (json['imdbScore'] is num) {
      score = (json['imdbScore'] as num).toDouble();
    } else if (imdbMap?['vote_average'] is num) {
      score = (imdbMap!['vote_average'] as num).toDouble();
    } else if (tmdbMap?['vote_average'] is num) {
      score = (tmdbMap!['vote_average'] as num).toDouble();
    }

    String extractYear() {
      if (json['year'] != null && json['year'].toString().trim().isNotEmpty) {
        return json['year'].toString().trim();
      }
      final cat = json['category'];
      if (cat is Map && cat['3'] is Map) {
        final list = cat['3']['list'];
        if (list is List && list.isNotEmpty && list.first is Map) {
          return list.first['name']?.toString() ?? '';
        }
      }
      return '';
    }

    String extractCategoryText() {
      if (json['categoryText'] is String && (json['categoryText'] as String).isNotEmpty) {
        return json['categoryText'] as String;
      }
      final cat = json['category'];
      if (cat is Map && cat['2'] is Map && cat['2']['list'] is List) {
        final names = (cat['2']['list'] as List)
            .whereType<Map>()
            .map((e) => e['name']?.toString() ?? '')
            .where((s) => s.isNotEmpty)
            .take(2)
            .toList();
        return names.join(', ');
      }
      return '';
    }

    return MovieSummary(
      slug: (json['slug'] ?? '').toString(),
      name: (json['name'] ?? json['title'] ?? '').toString(),
      originalName: (json['original_name'] ?? '').toString(),
      thumbUrl: (json['thumb_url_webp'] ?? json['thumb_url'] ?? '').toString(),
      posterUrl: (json['poster_url_webp'] ?? json['poster_url'] ?? '').toString(),
      currentEpisode: (json['current_episode'] ?? '').toString(),
      totalEpisodes: parsedTotal,
      quality: (json['quality'] ?? 'HD').toString(),
      language: (json['language'] ?? '').toString(),
      year: extractYear(),
      time: (json['time'] ?? '').toString(),
      categoryText: extractCategoryText(),
      imdbId: (imdbMap?['id'] ?? '').toString(),
      tmdbId: (tmdbMap?['id'] ?? '').toString(),
      tmdbType: (tmdbMap?['type'] ?? 'tv').toString(),
      imdbScore: score,
    );
  }

  Map<String, dynamic> toCompactJson() => {
        'slug': slug,
        'name': name,
        'original_name': originalName,
        'thumb_url': thumbUrl,
        'poster_url': posterUrl,
        'current_episode': currentEpisode,
        'total_episodes': totalEpisodes,
        'quality': quality,
        'language': language,
        'year': year,
        'time': time,
        'categoryText': categoryText,
        if (imdbId.isNotEmpty || imdbScore != null)
          'imdb': {'id': imdbId, if (imdbScore != null) 'vote_average': imdbScore},
        if (tmdbId.isNotEmpty) 'tmdb': {'id': tmdbId, 'type': tmdbType},
      };

  MovieSummary copyWith({double? imdbScore, String? year, String? categoryText}) {
    return MovieSummary(
      slug: slug,
      name: name,
      originalName: originalName,
      thumbUrl: thumbUrl,
      posterUrl: posterUrl,
      currentEpisode: currentEpisode,
      totalEpisodes: totalEpisodes,
      quality: quality,
      language: language,
      year: year ?? this.year,
      time: time,
      categoryText: categoryText ?? this.categoryText,
      imdbId: imdbId,
      tmdbId: tmdbId,
      tmdbType: tmdbType,
      imdbScore: imdbScore ?? this.imdbScore,
    );
  }
}

class EpisodeItem {
  final String name;
  final String slug;
  final String embed;
  final String m3u8;

  const EpisodeItem({
    required this.name,
    required this.slug,
    required this.embed,
    this.m3u8 = '',
  });

  factory EpisodeItem.fromJson(Map<String, dynamic> json) {
    return EpisodeItem(
      name: (json['name'] ?? '').toString(),
      slug: (json['slug'] ?? '').toString(),
      embed: (json['embed'] ?? json['link_embed'] ?? '').toString(),
      m3u8: (json['m3u8'] ?? json['link_m3u8'] ?? '').toString(),
    );
  }
}

class EpisodeServer {
  final String serverName;
  final List<EpisodeItem> items;

  const EpisodeServer({required this.serverName, required this.items});

  factory EpisodeServer.fromJson(Map<String, dynamic> json) {
    final list = json['items'] is List
        ? json['items'] as List
        : (json['server_data'] is List ? json['server_data'] as List : []);
    return EpisodeServer(
      serverName: (json['server_name'] ?? 'Server').toString(),
      items: list
          .whereType<Map>()
          .map((e) => EpisodeItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class MovieDetail {
  final MovieSummary summary;
  final String description;
  final String director;
  final String castsText;
  final List<String> genres;
  final List<String> countries;
  final List<String> formats;
  final List<EpisodeServer> servers;

  const MovieDetail({
    required this.summary,
    this.description = '',
    this.director = '',
    this.castsText = '',
    this.genres = const [],
    this.countries = const [],
    this.formats = const [],
    this.servers = const [],
  });

  static List<String> _extractGroup(Map<String, dynamic> json, String key) {
    final cat = json['category'];
    if (cat is! Map || cat[key] is! Map) return [];
    final list = cat[key]['list'];
    if (list is! List) return [];
    return list
        .whereType<Map>()
        .map((e) => (e['name'] ?? '').toString().trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  factory MovieDetail.fromJson(Map<String, dynamic> json) {
    final genres = _extractGroup(json, '2');
    final countries = _extractGroup(json, '4');
    final formats = _extractGroup(json, '1');
    final years = _extractGroup(json, '3');
    final rawEpisodes = json['episodes'] is List ? json['episodes'] as List : [];
    final rawDesc = (json['description'] ?? '').toString();
    final cleanDesc = rawDesc.replaceAll(RegExp(r'<[^>]*>'), '').trim();

    final summary = MovieSummary.fromJson(json).copyWith(
      year: years.isNotEmpty ? years.first : null,
      categoryText: genres.take(2).join(', '),
    );

    return MovieDetail(
      summary: summary,
      description: cleanDesc,
      director: (json['director'] ?? '').toString(),
      castsText: (json['casts'] ?? '').toString(),
      genres: genres,
      countries: countries,
      formats: formats,
      servers: rawEpisodes
          .whereType<Map>()
          .map((e) => EpisodeServer.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class DirectStreamResult {
  final String m3u8;
  final String embed;
  final String serverName;
  final String provider; // 'kkphim' | 'ophim'

  const DirectStreamResult({
    required this.m3u8,
    this.embed = '',
    this.serverName = 'HLS',
    this.provider = 'kkphim',
  });
}

class CastMember {
  final int id;
  final String name;
  final String character;
  final String profileUrl;

  const CastMember({
    required this.id,
    required this.name,
    this.character = '',
    this.profileUrl = '',
  });
}

class TmdbCreditsInfo {
  final String director;
  final String producer;
  final String writer;
  final List<CastMember> cast;

  const TmdbCreditsInfo({
    this.director = '',
    this.producer = '',
    this.writer = '',
    this.cast = const [],
  });
}

class PersonDetail {
  final int id;
  final String name;
  final String profileUrl;
  final String birthday;
  final String placeOfBirth;
  final String biography;
  final List<String> knownForTitles;

  const PersonDetail({
    required this.id,
    required this.name,
    this.profileUrl = '',
    this.birthday = '',
    this.placeOfBirth = '',
    this.biography = '',
    this.knownForTitles = const [],
  });
}

class PaginatedMovies {
  final List<MovieSummary> items;
  final int currentPage;
  final int totalPages;
  final int totalItems;

  const PaginatedMovies({
    required this.items,
    required this.currentPage,
    required this.totalPages,
    required this.totalItems,
  });
}

class HeroSlideItem {
  final MovieSummary movie;
  final String logoUrl;
  final String trailerKey;
  final double? imdbScore;
  final String description;

  const HeroSlideItem({
    required this.movie,
    this.logoUrl = '',
    this.trailerKey = '',
    this.imdbScore,
    this.description = '',
  });
}
