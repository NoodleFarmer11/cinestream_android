import '../../core/profile/profile_customization.dart';
import 'movie_models.dart';

class AppUser {
  final String id;
  final String email;
  final String fullName;
  final String avatarUrl;
  final String role;
  final bool isAdmin;
  final ProfileCustomization profileCustom;
  final List<String> linkedProviders;

  const AppUser({
    required this.id,
    required this.email,
    required this.fullName,
    this.avatarUrl = '',
    this.role = 'user',
    this.isAdmin = false,
    this.profileCustom = const ProfileCustomization(),
    this.linkedProviders = const [],
  });

  AppUser copyWith({
    String? id,
    String? email,
    String? fullName,
    String? avatarUrl,
    String? role,
    bool? isAdmin,
    ProfileCustomization? profileCustom,
    List<String>? linkedProviders,
  }) {
    return AppUser(
      id: id ?? this.id,
      email: email ?? this.email,
      fullName: fullName ?? this.fullName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      role: role ?? this.role,
      isAdmin: isAdmin ?? this.isAdmin,
      profileCustom: profileCustom ?? this.profileCustom,
      linkedProviders: linkedProviders ?? this.linkedProviders,
    );
  }

  String get initials {
    final trimmed = fullName.trim();
    if (trimmed.isEmpty) return 'CS';
    return trimmed.substring(0, trimmed.length >= 2 ? 2 : 1).toUpperCase();
  }
}

class WatchlistItem {
  final String slug;
  final String status; // watching | completed | planning | on_hold | dropped
  final int progress;
  final int totalEpisodes;
  final int score; // 0..10
  final String note;
  final int lastServer;
  final String lastEpSlug;
  final String lastEpName;
  final MovieSummary movie;
  final int updatedAtMs;

  const WatchlistItem({
    required this.slug,
    required this.status,
    this.progress = 0,
    this.totalEpisodes = 0,
    this.score = 0,
    this.note = '',
    this.lastServer = 0,
    this.lastEpSlug = '',
    this.lastEpName = '',
    required this.movie,
    required this.updatedAtMs,
  });

  factory WatchlistItem.fromJson(Map<String, dynamic> json) {
    final movieMap = json['movie_data'] is Map
        ? Map<String, dynamic>.from(json['movie_data'] as Map)
        : json;
    final slug = (json['movie_slug'] ?? json['slug'] ?? movieMap['slug'] ?? '').toString();
    int ts = DateTime.now().millisecondsSinceEpoch;
    final rawUpdated = json['updated_at'] ?? json['updatedAt'];
    if (rawUpdated is num) {
      ts = rawUpdated.toInt();
    } else if (rawUpdated is String) {
      ts = DateTime.tryParse(rawUpdated)?.millisecondsSinceEpoch ?? ts;
    }

    return WatchlistItem(
      slug: slug,
      status: (json['status'] ?? 'planning').toString(),
      progress: (json['progress'] as num?)?.toInt() ?? 0,
      totalEpisodes: (json['total_episodes'] as num?)?.toInt() ?? 0,
      score: (json['score'] as num?)?.toInt() ?? 0,
      note: (json['note'] ?? '').toString(),
      lastServer: (json['last_server'] as num?)?.toInt() ?? 0,
      lastEpSlug: (json['last_ep_slug'] ?? '').toString(),
      lastEpName: (json['last_ep_name'] ?? '').toString(),
      movie: MovieSummary.fromJson({...movieMap, 'slug': slug}),
      updatedAtMs: ts,
    );
  }

  Map<String, dynamic> toLocalJson() => {
        'slug': slug,
        'status': status,
        'progress': progress,
        'total_episodes': totalEpisodes,
        'score': score,
        'note': note,
        'last_server': lastServer,
        'last_ep_slug': lastEpSlug,
        'last_ep_name': lastEpName,
        'movie_data': movie.toCompactJson(),
        'updatedAt': updatedAtMs,
      };

  WatchlistItem copyWith({
    String? status,
    int? progress,
    int? totalEpisodes,
    int? score,
    String? note,
    int? lastServer,
    String? lastEpSlug,
    String? lastEpName,
    int? updatedAtMs,
  }) {
    return WatchlistItem(
      slug: slug,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      totalEpisodes: totalEpisodes ?? this.totalEpisodes,
      score: score ?? this.score,
      note: note ?? this.note,
      lastServer: lastServer ?? this.lastServer,
      lastEpSlug: lastEpSlug ?? this.lastEpSlug,
      lastEpName: lastEpName ?? this.lastEpName,
      movie: movie,
      updatedAtMs: updatedAtMs ?? DateTime.now().millisecondsSinceEpoch,
    );
  }
}

class HistoryItem {
  final String slug;
  final int lastServer;
  final String lastEpSlug;
  final String lastEpName;
  final int progressSec;
  final int durationSec;
  final MovieSummary movie;
  final int updatedAtMs;

  const HistoryItem({
    required this.slug,
    this.lastServer = 0,
    this.lastEpSlug = '',
    this.lastEpName = '',
    this.progressSec = 0,
    this.durationSec = 0,
    required this.movie,
    required this.updatedAtMs,
  });

  double? get progressFraction {
    if (durationSec <= 0 || progressSec <= 0) return null;
    return (progressSec / durationSec).clamp(0.0, 1.0);
  }

  factory HistoryItem.fromJson(Map<String, dynamic> json) {
    final movieMap = json['movie_data'] is Map
        ? Map<String, dynamic>.from(json['movie_data'] as Map)
        : json;
    final slug = (json['movie_slug'] ?? json['slug'] ?? movieMap['slug'] ?? '').toString();
    int ts = DateTime.now().millisecondsSinceEpoch;
    final rawUpdated = json['updated_at'] ?? json['updatedAt'];
    if (rawUpdated is num) {
      ts = rawUpdated.toInt();
    } else if (rawUpdated is String) {
      ts = DateTime.tryParse(rawUpdated)?.millisecondsSinceEpoch ?? ts;
    }

    final prog = (json['progress_sec'] as num?)?.toInt() ??
        (movieMap['_progress_sec'] as num?)?.toInt() ??
        0;
    final dur = (json['duration_sec'] as num?)?.toInt() ??
        (movieMap['_duration_sec'] as num?)?.toInt() ??
        0;

    return HistoryItem(
      slug: slug,
      lastServer: (json['last_server'] as num?)?.toInt() ?? 0,
      lastEpSlug: (json['last_ep_slug'] ?? '').toString(),
      lastEpName: (json['last_ep_name'] ?? '').toString(),
      progressSec: prog,
      durationSec: dur,
      movie: MovieSummary.fromJson({...movieMap, 'slug': slug}),
      updatedAtMs: ts,
    );
  }

  Map<String, dynamic> toLocalJson() => {
        'slug': slug,
        'last_server': lastServer,
        'last_ep_slug': lastEpSlug,
        'last_ep_name': lastEpName,
        'progress_sec': progressSec,
        'duration_sec': durationSec,
        'movie_data': {
          ...movie.toCompactJson(),
          '_progress_sec': progressSec,
          '_duration_sec': durationSec,
        },
        'updatedAt': updatedAtMs,
      };
}

class MovieComment {
  final String id;
  final String movieSlug;
  final String userId;
  final String authorName;
  final String content;
  final int rating;
  final int likeCount;
  final bool likedByMe;
  final DateTime createdAt;

  const MovieComment({
    required this.id,
    required this.movieSlug,
    required this.userId,
    required this.authorName,
    required this.content,
    this.rating = 0,
    this.likeCount = 0,
    this.likedByMe = false,
    required this.createdAt,
  });
}

class MovieRatingSummary {
  final double average;
  final int count;
  final int userRating;

  const MovieRatingSummary({
    this.average = 0,
    this.count = 0,
    this.userRating = 0,
  });
}

class SiteSettings {
  final bool announcementEnabled;
  final String announcementText;
  final String announcementType;
  final String announcementLink;
  final bool maintenanceMode;
  final String maintenanceMessage;
  final bool allowRegistration;
  final bool allowComments;
  final List<String> featuredSlugs;
  final List<String> hiddenSlugs;

  const SiteSettings({
    this.announcementEnabled = false,
    this.announcementText = '',
    this.announcementType = 'info',
    this.announcementLink = '',
    this.maintenanceMode = false,
    this.maintenanceMessage =
        'Hệ thống đang bảo trì nâng cấp. Vui lòng quay lại sau ít phút.',
    this.allowRegistration = true,
    this.allowComments = true,
    this.featuredSlugs = const [],
    this.hiddenSlugs = const [],
  });

  factory SiteSettings.fromJson(Map<String, dynamic> json) {
    List<String> toStrList(dynamic v) => v is List
        ? v.map((e) => e.toString().toLowerCase().trim()).where((s) => s.isNotEmpty).toList()
        : const [];

    return SiteSettings(
      announcementEnabled: json['announcement_enabled'] == true,
      announcementText: (json['announcement_text'] ?? '').toString(),
      announcementType: (json['announcement_type'] ?? 'info').toString(),
      announcementLink: (json['announcement_link'] ?? '').toString(),
      maintenanceMode: json['maintenance_mode'] == true,
      maintenanceMessage: (json['maintenance_message'] ??
              'Hệ thống đang bảo trì nâng cấp. Vui lòng quay lại sau ít phút.')
          .toString(),
      allowRegistration: json['allow_registration'] != false,
      allowComments: json['allow_comments'] != false,
      featuredSlugs: toStrList(json['featured_slugs']),
      hiddenSlugs: toStrList(json['hidden_slugs']),
    );
  }
}

class ScreenDefectLine {
  final String id;
  final bool isVertical;
  final double position; // 0.02..0.98 normalized across viewport
  final double thickness; // 0.015..0.15 normalized

  const ScreenDefectLine({
    required this.id,
    required this.isVertical,
    required this.position,
    this.thickness = 0.04,
  });

  factory ScreenDefectLine.fromJson(Map<String, dynamic> json) {
    return ScreenDefectLine(
      id: (json['id'] ?? DateTime.now().microsecondsSinceEpoch.toString()).toString(),
      isVertical: json['isVertical'] != false,
      position: ((json['position'] as num?)?.toDouble() ?? 0.5).clamp(0.02, 0.98),
      thickness: ((json['thickness'] as num?)?.toDouble() ?? 0.04).clamp(0.015, 0.15),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'isVertical': isVertical,
        'position': position,
        'thickness': thickness,
      };

  ScreenDefectLine copyWith({
    bool? isVertical,
    double? position,
    double? thickness,
  }) {
    return ScreenDefectLine(
      id: id,
      isVertical: isVertical ?? this.isVertical,
      position: (position ?? this.position).clamp(0.02, 0.98),
      thickness: (thickness ?? this.thickness).clamp(0.015, 0.15),
    );
  }
}

class SubtitleStyleSettings {
  final bool enabled;
  final double fontSize; // 12..34
  final String fontFamily; // sans | serif | rounded | mono
  final bool isBold;
  final int textColor;
  final String edgeStyle; // none | outline | shadow | raised
  final int edgeColor;
  final double edgeWidth; // 0..4
  final int bgColor;
  final double bgOpacity; // 0..0.9
  final double bottomOffset; // 0.04..0.30
  final double delaySec; // -5..5

  const SubtitleStyleSettings({
    this.enabled = true,
    this.fontSize = 18.0,
    this.fontFamily = 'sans',
    this.isBold = true,
    this.textColor = 0xFFFFFFFF,
    this.edgeStyle = 'outline',
    this.edgeColor = 0xFF000000,
    this.edgeWidth = 2.0,
    this.bgColor = 0xFF000000,
    this.bgOpacity = 0.45,
    this.bottomOffset = 0.08,
    this.delaySec = 0.0,
  });

  factory SubtitleStyleSettings.fromJson(dynamic raw) {
    if (raw is! Map) return const SubtitleStyleSettings();
    final json = Map<String, dynamic>.from(raw);
    final family = (json['fontFamily'] ?? 'sans').toString();
    final edge = (json['edgeStyle'] ?? 'outline').toString();
    return SubtitleStyleSettings(
      enabled: json['enabled'] != false,
      fontSize: ((json['fontSize'] as num?)?.toDouble() ?? 18.0).clamp(12.0, 34.0),
      fontFamily: ['sans', 'serif', 'rounded', 'mono'].contains(family) ? family : 'sans',
      isBold: json['isBold'] != false,
      textColor: (json['textColor'] as num?)?.toInt() ?? 0xFFFFFFFF,
      edgeStyle: ['none', 'outline', 'shadow', 'raised'].contains(edge) ? edge : 'outline',
      edgeColor: (json['edgeColor'] as num?)?.toInt() ?? 0xFF000000,
      edgeWidth: ((json['edgeWidth'] as num?)?.toDouble() ?? 2.0).clamp(0.0, 4.0),
      bgColor: (json['bgColor'] as num?)?.toInt() ?? 0xFF000000,
      bgOpacity: ((json['bgOpacity'] as num?)?.toDouble() ?? 0.45).clamp(0.0, 0.9),
      bottomOffset: ((json['bottomOffset'] as num?)?.toDouble() ?? 0.08).clamp(0.04, 0.30),
      delaySec: ((json['delaySec'] as num?)?.toDouble() ?? 0.0).clamp(-5.0, 5.0),
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'fontSize': fontSize,
        'fontFamily': fontFamily,
        'isBold': isBold,
        'textColor': textColor,
        'edgeStyle': edgeStyle,
        'edgeColor': edgeColor,
        'edgeWidth': edgeWidth,
        'bgColor': bgColor,
        'bgOpacity': bgOpacity,
        'bottomOffset': bottomOffset,
        'delaySec': delaySec,
      };

  SubtitleStyleSettings copyWith({
    bool? enabled,
    double? fontSize,
    String? fontFamily,
    bool? isBold,
    int? textColor,
    String? edgeStyle,
    int? edgeColor,
    double? edgeWidth,
    int? bgColor,
    double? bgOpacity,
    double? bottomOffset,
    double? delaySec,
  }) {
    return SubtitleStyleSettings(
      enabled: enabled ?? this.enabled,
      fontSize: (fontSize ?? this.fontSize).clamp(12.0, 34.0),
      fontFamily: fontFamily ?? this.fontFamily,
      isBold: isBold ?? this.isBold,
      textColor: textColor ?? this.textColor,
      edgeStyle: edgeStyle ?? this.edgeStyle,
      edgeColor: edgeColor ?? this.edgeColor,
      edgeWidth: (edgeWidth ?? this.edgeWidth).clamp(0.0, 4.0),
      bgColor: bgColor ?? this.bgColor,
      bgOpacity: (bgOpacity ?? this.bgOpacity).clamp(0.0, 0.9),
      bottomOffset: (bottomOffset ?? this.bottomOffset).clamp(0.04, 0.30),
      delaySec: (delaySec ?? this.delaySec).clamp(-5.0, 5.0),
    );
  }
}

bool isChristmasSeasonNow([DateTime? now]) {
  final d = now ?? DateTime.now();
  return d.month == 12 && d.day >= 20;
}

class AppUserSettings {
  final String themePreset;
  final int itemsPerPage;
  final double playbackRate;
  final int skipIntroSeconds;
  final bool autoNext;
  final bool preferHls;
  final String defaultSource; // kkphim | nguonc
  final bool hlsAdBlockEnabled;
  final bool avoidLinesEnabled;
  final List<ScreenDefectLine> screenLines;
  final int preferredSafeRegion;
  final bool oledBlackMask;
  final String defaultAspectMode; // contain | wide21 | cover
  final SubtitleStyleSettings subtitleStyle;
  final bool hapticEnabled;
  final bool showSkipIntroButton;
  final bool christmasMode;
  final int? christmasModeOverrideYear;
  final String m3SeedColor;
  final bool animationsEnabled;

  const AppUserSettings({
    this.themePreset = 'cinestream_gold',
    this.itemsPerPage = 24,
    this.playbackRate = 1.0,
    this.skipIntroSeconds = 85,
    this.autoNext = true,
    this.preferHls = true,
    this.defaultSource = 'kkphim',
    this.hlsAdBlockEnabled = true,
    this.avoidLinesEnabled = false,
    this.screenLines = const [],
    this.preferredSafeRegion = 0,
    this.oledBlackMask = true,
    this.defaultAspectMode = 'contain',
    this.subtitleStyle = const SubtitleStyleSettings(),
    this.hapticEnabled = true,
    this.showSkipIntroButton = true,
    this.christmasMode = false,
    this.christmasModeOverrideYear,
    this.m3SeedColor = '#A8C7FA',
    this.animationsEnabled = true,
  });

  bool get isChristmasActive {
    final year = DateTime.now().year;
    if (christmasModeOverrideYear == year) return christmasMode;
    return isChristmasSeasonNow();
  }

  factory AppUserSettings.fromJson(Map<String, dynamic> json) {
    final rawPage = (json['itemsPerPage'] as num?)?.toInt() ?? 24;
    final rawLines = json['screenLines'];
    final parsedLines = rawLines is List
        ? rawLines
            .whereType<Map>()
            .map((e) => ScreenDefectLine.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <ScreenDefectLine>[];
    final aspect = (json['defaultAspectMode'] ?? 'contain').toString();
    final rawSource = (json['defaultSource'] ?? 'kkphim').toString();
    return AppUserSettings(
      themePreset: (json['themePreset'] ?? 'cinestream_gold').toString(),
      itemsPerPage: [12, 24, 36, 48].contains(rawPage) ? rawPage : 24,
      playbackRate: (json['playbackRate'] as num?)?.toDouble() ?? 1.0,
      skipIntroSeconds: (json['skipIntroSeconds'] as num?)?.toInt() ?? 85,
      autoNext: json['autoNext'] != false,
      preferHls: json['preferHls'] != false,
      defaultSource: rawSource == 'nguonc' ? 'nguonc' : 'kkphim',
      hlsAdBlockEnabled: json['hlsAdBlockEnabled'] != false,
      avoidLinesEnabled: json['avoidLinesEnabled'] == true,
      screenLines: parsedLines,
      preferredSafeRegion: (json['preferredSafeRegion'] as num?)?.toInt() ?? 0,
      oledBlackMask: json['oledBlackMask'] != false,
      defaultAspectMode:
          ['contain', 'wide21', 'cover'].contains(aspect) ? aspect : 'contain',
      subtitleStyle: SubtitleStyleSettings.fromJson(json['subtitleStyle']),
      hapticEnabled: json['hapticEnabled'] != false,
      showSkipIntroButton: json['showSkipIntroButton'] != false,
      christmasMode: json['christmasMode'] == true,
      christmasModeOverrideYear: (json['christmasModeOverrideYear'] as num?)?.toInt(),
      m3SeedColor: (json['m3SeedColor'] ?? '#A8C7FA').toString(),
      animationsEnabled: json['animationsEnabled'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
        'themePreset': themePreset,
        'itemsPerPage': itemsPerPage,
        'playbackRate': playbackRate,
        'skipIntroSeconds': skipIntroSeconds,
        'autoNext': autoNext,
        'preferHls': preferHls,
        'defaultSource': defaultSource,
        'hlsAdBlockEnabled': hlsAdBlockEnabled,
        'avoidLinesEnabled': avoidLinesEnabled,
        'screenLines': screenLines.map((l) => l.toJson()).toList(),
        'preferredSafeRegion': preferredSafeRegion,
        'oledBlackMask': oledBlackMask,
        'defaultAspectMode': defaultAspectMode,
        'subtitleStyle': subtitleStyle.toJson(),
        'hapticEnabled': hapticEnabled,
        'showSkipIntroButton': showSkipIntroButton,
        'christmasMode': christmasMode,
        'christmasModeOverrideYear': christmasModeOverrideYear,
        'm3SeedColor': m3SeedColor,
        'animationsEnabled': animationsEnabled,
      };

  AppUserSettings copyWith({
    String? themePreset,
    int? itemsPerPage,
    double? playbackRate,
    int? skipIntroSeconds,
    bool? autoNext,
    bool? preferHls,
    String? defaultSource,
    bool? hlsAdBlockEnabled,
    bool? avoidLinesEnabled,
    List<ScreenDefectLine>? screenLines,
    int? preferredSafeRegion,
    bool? oledBlackMask,
    String? defaultAspectMode,
    SubtitleStyleSettings? subtitleStyle,
    bool? hapticEnabled,
    bool? showSkipIntroButton,
    bool? christmasMode,
    int? christmasModeOverrideYear,
    String? m3SeedColor,
    bool? animationsEnabled,
  }) {
    return AppUserSettings(
      themePreset: themePreset ?? this.themePreset,
      itemsPerPage: itemsPerPage ?? this.itemsPerPage,
      playbackRate: playbackRate ?? this.playbackRate,
      skipIntroSeconds: skipIntroSeconds ?? this.skipIntroSeconds,
      autoNext: autoNext ?? this.autoNext,
      preferHls: preferHls ?? this.preferHls,
      defaultSource: defaultSource ?? this.defaultSource,
      hlsAdBlockEnabled: hlsAdBlockEnabled ?? this.hlsAdBlockEnabled,
      avoidLinesEnabled: avoidLinesEnabled ?? this.avoidLinesEnabled,
      screenLines: screenLines ?? this.screenLines,
      preferredSafeRegion: preferredSafeRegion ?? this.preferredSafeRegion,
      oledBlackMask: oledBlackMask ?? this.oledBlackMask,
      defaultAspectMode: defaultAspectMode ?? this.defaultAspectMode,
      subtitleStyle: subtitleStyle ?? this.subtitleStyle,
      hapticEnabled: hapticEnabled ?? this.hapticEnabled,
      showSkipIntroButton: showSkipIntroButton ?? this.showSkipIntroButton,
      christmasMode: christmasMode ?? this.christmasMode,
      christmasModeOverrideYear:
          christmasModeOverrideYear ?? this.christmasModeOverrideYear,
      m3SeedColor: m3SeedColor ?? this.m3SeedColor,
      animationsEnabled: animationsEnabled ?? this.animationsEnabled,
    );
  }
}
