import 'dart:convert';
import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

class FeaturedMoviePin {
  final String slug;
  final String name;
  final String poster;
  final String year;

  const FeaturedMoviePin({
    required this.slug,
    required this.name,
    this.poster = '',
    this.year = '',
  });

  factory FeaturedMoviePin.fromJson(Map<String, dynamic> json) {
    return FeaturedMoviePin(
      slug: (json['slug'] ?? '').toString().trim(),
      name: (json['name'] ?? json['slug'] ?? '').toString().trim(),
      poster: _safeHttpsUrl((json['poster'] ?? json['thumb_url'] ?? '').toString()),
      year: (json['year'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'slug': slug,
        'name': name,
        'poster': poster,
        'year': year,
      };
}

String _safeHttpsUrl(String raw) {
  final s = raw.trim();
  if (s.isEmpty || s.startsWith('data:image/')) return '';
  final uri = Uri.tryParse(s);
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) return '';
  return s.length > 400 ? s.substring(0, 400) : s;
}

class ProfileOptionMeta {
  final String id;
  final String label;
  const ProfileOptionMeta(this.id, this.label);
}

class ProfileBannerMeta {
  final String id;
  final String label;
  final List<Color> colors;
  const ProfileBannerMeta(this.id, this.label, this.colors);
}

class ProfileBadgeMeta {
  final String id;
  final String label;
  final IconData icon;
  final Color color;
  const ProfileBadgeMeta(this.id, this.label, this.icon, this.color);
}

const kNameEffects = <ProfileOptionMeta>[
  ProfileOptionMeta('none', 'Mặc định'),
  ProfileOptionMeta('gradient-gold', 'Hoàng kim'),
  ProfileOptionMeta('neon-cyan', 'Neon Cyan'),
  ProfileOptionMeta('rainbow-flow', 'Cầu vồng'),
  ProfileOptionMeta('sakura-glow', 'Anh đào'),
  ProfileOptionMeta('fire-ember', 'Hỏa diễm'),
  ProfileOptionMeta('ice-crystal', 'Băng tuyết'),
  ProfileOptionMeta('glitch-matrix', 'Cyber Matrix'),
];

const kAvatarFrames = <ProfileOptionMeta>[
  ProfileOptionMeta('none', 'Mặc định'),
  ProfileOptionMeta('gold-ring', 'Vòng Hoàng Kim'),
  ProfileOptionMeta('neon-pulse', 'Neon Nhịp Thở'),
  ProfileOptionMeta('aurora-spin', 'Cực Quang Xoay'),
  ProfileOptionMeta('sakura-petals', 'Viền Anh Đào'),
  ProfileOptionMeta('cyber-hex', 'Cyber Viền Kép'),
  ProfileOptionMeta('christmas-wreath', 'Vòng Giáng Sinh'),
];

const kBannerPresets = <ProfileBannerMeta>[
  ProfileBannerMeta('cinema-noir', 'Rạp Đêm', [Color(0xFF0B1220), Color(0xFF1D2B4F), Color(0xFF0D1629)]),
  ProfileBannerMeta('sunset-boulevard', 'Hoàng Hôn', [Color(0xFF2B102F), Color(0xFF9B304F), Color(0xFFE88B4F)]),
  ProfileBannerMeta('cyber-tokyo', 'Cyber Tokyo', [Color(0xFF0A1026), Color(0xFF3D1666), Color(0xFF0E7490)]),
  ProfileBannerMeta('aurora-borealis', 'Cực Quang', [Color(0xFF071925), Color(0xFF0F5257), Color(0xFF4C1D95)]),
  ProfileBannerMeta('crimson-velvet', 'Nhung Đỏ', [Color(0xFF1B0A0E), Color(0xFF6B1426), Color(0xFFB91C1C)]),
  ProfileBannerMeta('sakura-night', 'Đêm Anh Đào', [Color(0xFF191326), Color(0xFF642C57), Color(0xFFC06C9B)]),
  ProfileBannerMeta('deep-ocean', 'Đại Dương', [Color(0xFF041526), Color(0xFF0A3C63), Color(0xFF0284C7)]),
  ProfileBannerMeta('winter-frost', 'Sương Giá', [Color(0xFF0D192B), Color(0xFF244061), Color(0xFF67B2D6)]),
];

const kCardStyles = <ProfileOptionMeta>[
  ProfileOptionMeta('glass', 'Spatial Glass'),
  ProfileOptionMeta('cyber-grid', 'Lưới Cyber'),
  ProfileOptionMeta('cinema-grain', 'Ánh Đèn Rạp'),
];

const kTitlePresets = <String>[
  'Mọt phim chính hiệu',
  'Đạo diễn bóng đêm',
  'Cú đêm cày bộ',
  'Nhà phê bình',
  'Tín đồ Anime',
  'Khách VIP Rạp',
  'Thợ săn Plot Twist',
];

const kProfileBadges = <ProfileBadgeMeta>[
  ProfileBadgeMeta('first_watch', 'Khởi hành', Icons.play_arrow_rounded, Color(0xFF38BDF8)),
  ProfileBadgeMeta('binge_10', 'Cày đêm', Icons.nightlight_round, Color(0xFFA78BFA)),
  ProfileBadgeMeta('cinephile_50', 'Mọt phim', Icons.movie_outlined, Color(0xFFF59E0B)),
  ProfileBadgeMeta('critic', 'Nhà phê bình', Icons.star_rounded, Color(0xFFFB7185)),
  ProfileBadgeMeta('curator', 'Sưu tầm', Icons.bookmark_rounded, Color(0xFF34D399)),
  ProfileBadgeMeta('night_owl', 'Cú đêm', Icons.schedule_rounded, Color(0xFF60A5FA)),
  ProfileBadgeMeta('party_host', 'Chủ phòng', Icons.groups_rounded, Color(0xFFC084FC)),
  ProfileBadgeMeta('loyal_visitor', 'Khách quen', Icons.workspace_premium_rounded, Color(0xFFFACC15)),
];

class ProfileCustomization {
  final String nameEffect;
  final String avatarFrame;
  final String bannerPreset;
  final String bannerUrl;
  final String customTitle;
  final String bio;
  final String moodStatus;
  final String profileAccent;
  final String cardStyle;
  final List<String> pinnedBadges;
  final List<FeaturedMoviePin> featuredMovies;

  const ProfileCustomization({
    this.nameEffect = 'none',
    this.avatarFrame = 'none',
    this.bannerPreset = 'cinema-noir',
    this.bannerUrl = '',
    this.customTitle = '',
    this.bio = '',
    this.moodStatus = '',
    this.profileAccent = '',
    this.cardStyle = 'glass',
    this.pinnedBadges = const [],
    this.featuredMovies = const [],
  });

  factory ProfileCustomization.fromJson(dynamic raw) {
    if (raw is! Map) return const ProfileCustomization();
    final map = Map<String, dynamic>.from(raw);
    final fxIds = kNameEffects.map((e) => e.id).toSet();
    final frIds = kAvatarFrames.map((e) => e.id).toSet();
    final bnIds = kBannerPresets.map((e) => e.id).toSet();
    final stIds = kCardStyles.map((e) => e.id).toSet();
    final bdIds = kProfileBadges.map((e) => e.id).toSet();

    final fx = (map['nameEffect'] ?? 'none').toString();
    final fr = (map['avatarFrame'] ?? 'none').toString();
    final bn = (map['bannerPreset'] ?? 'cinema-noir').toString();
    final st = (map['cardStyle'] ?? 'glass').toString();
    final accent = (map['profileAccent'] ?? '').toString().trim();

    final badges = map['pinnedBadges'] is List
        ? (map['pinnedBadges'] as List)
            .map((e) => e.toString())
            .where((id) => bdIds.contains(id))
            .toSet()
            .take(3)
            .toList()
        : <String>[];

    final movies = map['featuredMovies'] is List
        ? (map['featuredMovies'] as List)
            .whereType<Map>()
            .map((e) => FeaturedMoviePin.fromJson(Map<String, dynamic>.from(e)))
            .where((m) => m.slug.isNotEmpty)
            .take(3)
            .toList()
        : <FeaturedMoviePin>[];

    String clampStr(dynamic v, int maxLen) {
      final s = (v ?? '').toString().trim();
      return s.length > maxLen ? s.substring(0, maxLen) : s;
    }

    return ProfileCustomization(
      nameEffect: fxIds.contains(fx) ? fx : 'none',
      avatarFrame: frIds.contains(fr) ? fr : 'none',
      bannerPreset: bnIds.contains(bn) ? bn : 'cinema-noir',
      bannerUrl: _safeHttpsUrl((map['bannerUrl'] ?? '').toString()),
      customTitle: clampStr(map['customTitle'], 28),
      bio: clampStr(map['bio'], 160),
      moodStatus: clampStr(map['moodStatus'], 60),
      profileAccent: RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(accent) ? accent.toLowerCase() : '',
      cardStyle: stIds.contains(st) ? st : 'glass',
      pinnedBadges: badges,
      featuredMovies: movies,
    );
  }

  Map<String, dynamic> toJson() => {
        'nameEffect': nameEffect,
        'avatarFrame': avatarFrame,
        'bannerPreset': bannerPreset,
        'bannerUrl': bannerUrl,
        'customTitle': customTitle,
        'bio': bio,
        'moodStatus': moodStatus,
        'profileAccent': profileAccent,
        'cardStyle': cardStyle,
        'pinnedBadges': pinnedBadges,
        'featuredMovies': featuredMovies.map((e) => e.toJson()).toList(),
      };

  ProfileCustomization copyWith({
    String? nameEffect,
    String? avatarFrame,
    String? bannerPreset,
    String? bannerUrl,
    String? customTitle,
    String? bio,
    String? moodStatus,
    String? profileAccent,
    String? cardStyle,
    List<String>? pinnedBadges,
    List<FeaturedMoviePin>? featuredMovies,
  }) {
    return ProfileCustomization(
      nameEffect: nameEffect ?? this.nameEffect,
      avatarFrame: avatarFrame ?? this.avatarFrame,
      bannerPreset: bannerPreset ?? this.bannerPreset,
      bannerUrl: bannerUrl ?? this.bannerUrl,
      customTitle: customTitle ?? this.customTitle,
      bio: bio ?? this.bio,
      moodStatus: moodStatus ?? this.moodStatus,
      profileAccent: profileAccent ?? this.profileAccent,
      cardStyle: cardStyle ?? this.cardStyle,
      pinnedBadges: pinnedBadges ?? this.pinnedBadges,
      featuredMovies: featuredMovies ?? this.featuredMovies,
    );
  }

  Color? get parsedAccent {
    if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(profileAccent)) return null;
    return Color(int.parse('FF${profileAccent.substring(1)}', radix: 16));
  }
}

class MemberLevelInfo {
  final int level;
  final String title;
  final Color color;
  final int xp;
  final int nextXp;
  final double progress;

  const MemberLevelInfo({
    required this.level,
    required this.title,
    required this.color,
    required this.xp,
    required this.nextXp,
    required this.progress,
  });
}

MemberLevelInfo computeMemberLevel({
  int visits = 0,
  int watchedEps = 0,
  int watchlistCount = 0,
}) {
  final xp = math.max(0, visits) * 10 +
      math.max(0, watchedEps) * 5 +
      math.max(0, watchlistCount) * 3;
  const tiers = [
    (1, 'Tân binh', Color(0xFF94A3B8), 0, 100),
    (2, 'Khán giả', Color(0xFF38BDF8), 100, 300),
    (3, 'Mọt phim', Color(0xFFA78BFA), 300, 750),
    (4, 'Đạo diễn', Color(0xFFF59E0B), 750, 1500),
    (5, 'Huyền thoại Điện ảnh', Color(0xFFF43F5E), 1500, 3000),
  ];
  var cur = tiers.first;
  for (final t in tiers) {
    if (xp >= t.$4) cur = t;
  }
  final span = math.max(1, cur.$5 - cur.$4);
  final prog = cur.$1 == 5 ? 1.0 : ((xp - cur.$4) / span).clamp(0.0, 1.0);
  return MemberLevelInfo(
    level: cur.$1,
    title: cur.$2,
    color: cur.$3,
    xp: xp,
    nextXp: cur.$5,
    progress: prog,
  );
}

ProfileBadgeMeta? findProfileBadge(String id) {
  for (final b in kProfileBadges) {
    if (b.id == id) return b;
  }
  return null;
}

class ProfileBannerBackground extends StatelessWidget {
  final ProfileCustomization custom;
  final Widget? child;

  const ProfileBannerBackground({super.key, required this.custom, this.child});

  @override
  Widget build(BuildContext context) {
    final preset = kBannerPresets.firstWhere(
      (b) => b.id == custom.bannerPreset,
      orElse: () => kBannerPresets.first,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: preset.colors,
            ),
          ),
        ),
        if (custom.bannerUrl.isNotEmpty)
          CachedNetworkImage(
            imageUrl: custom.bannerUrl,
            fit: BoxFit.cover,
            errorWidget: (_, __, ___) => const SizedBox.shrink(),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withOpacity(0.10),
                const Color(0xFF0A0E18).withOpacity(0.86),
              ],
            ),
          ),
        ),
        if (child != null) child!,
      ],
    );
  }
}

class StyledUserName extends StatefulWidget {
  final String name;
  final String effect;
  final TextStyle style;
  final int maxLines;

  const StyledUserName({
    super.key,
    required this.name,
    required this.effect,
    required this.style,
    this.maxLines = 1,
  });

  @override
  State<StyledUserName> createState() => _StyledUserNameState();
}

class _StyledUserNameState extends State<StyledUserName>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  bool get _animated => const {
        'gradient-gold',
        'rainbow-flow',
        'fire-ember',
        'ice-crystal',
        'glitch-matrix',
      }.contains(widget.effect);

  @override
  void initState() {
    super.initState();
    _syncCtrl();
  }

  @override
  void didUpdateWidget(covariant StyledUserName oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.effect != widget.effect) _syncCtrl();
  }

  void _syncCtrl() {
    if (_animated) {
      _ctrl ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 3600),
      )..repeat();
    } else {
      _ctrl?.dispose();
      _ctrl = null;
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fx = widget.effect;
    if (fx == 'none') {
      return Text(
        widget.name,
        maxLines: widget.maxLines,
        overflow: TextOverflow.ellipsis,
        style: widget.style,
      );
    }
    if (fx == 'neon-cyan') {
      return Text(
        widget.name,
        maxLines: widget.maxLines,
        overflow: TextOverflow.ellipsis,
        style: widget.style.copyWith(
          color: const Color(0xFF67E8F9),
          shadows: const [
            Shadow(color: Color(0xBB22D3EE), blurRadius: 10),
            Shadow(color: Color(0x773B82F6), blurRadius: 18),
          ],
        ),
      );
    }
    if (fx == 'sakura-glow') {
      return ShaderMask(
        shaderCallback: (bounds) => const LinearGradient(
          colors: [Color(0xFFFBCFE8), Color(0xFFF472B6), Color(0xFFFDA4AF)],
        ).createShader(bounds),
        child: Text(
          widget.name,
          maxLines: widget.maxLines,
          overflow: TextOverflow.ellipsis,
          style: widget.style.copyWith(
            color: Colors.white,
            shadows: const [Shadow(color: Color(0x88F472B6), blurRadius: 10)],
          ),
        ),
      );
    }
    if (fx == 'glitch-matrix') {
      return AnimatedBuilder(
        animation: _ctrl!,
        builder: (_, __) {
          final pulse = math.sin(_ctrl!.value * math.pi * 2);
          final dx = pulse.abs() > 0.9 ? 1.8 : 0.8;
          return Text(
            widget.name,
            maxLines: widget.maxLines,
            overflow: TextOverflow.ellipsis,
            style: widget.style.copyWith(
              color: const Color(0xFFA7F3D0),
              shadows: [
                Shadow(color: const Color(0xFF10B981), offset: Offset(-dx, 0), blurRadius: 4),
                Shadow(color: const Color(0xFF8B5CF6), offset: Offset(dx, 0), blurRadius: 4),
              ],
            ),
          );
        },
      );
    }

    final colors = switch (fx) {
      'gradient-gold' => const [
          Color(0xFFFDE68A),
          Color(0xFFF59E0B),
          Color(0xFFFEF3C7),
          Color(0xFFD97706),
          Color(0xFFFDE68A),
        ],
      'rainbow-flow' => const [
          Color(0xFFF472B6),
          Color(0xFFFB923C),
          Color(0xFFFACC15),
          Color(0xFF34D399),
          Color(0xFF38BDF8),
          Color(0xFFA78BFA),
          Color(0xFFF472B6),
        ],
      'fire-ember' => const [
          Color(0xFFFDE047),
          Color(0xFFF97316),
          Color(0xFFEF4444),
          Color(0xFFF97316),
          Color(0xFFFDE047),
        ],
      'ice-crystal' => const [
          Color(0xFFF0F9FF),
          Color(0xFF7DD3FC),
          Color(0xFFBAE6FD),
          Color(0xFFE0F2FE),
          Color(0xFF7DD3FC),
        ],
      _ => const [Colors.white, Colors.white],
    };

    return AnimatedBuilder(
      animation: _ctrl!,
      builder: (_, __) {
        final shift = _ctrl!.value * 2 - 1;
        return ShaderMask(
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment(-1.5 + shift, 0),
            end: Alignment(0.5 + shift, 0),
            colors: colors,
            tileMode: TileMode.mirror,
          ).createShader(bounds),
          child: Text(
            widget.name,
            maxLines: widget.maxLines,
            overflow: TextOverflow.ellipsis,
            style: widget.style.copyWith(color: Colors.white),
          ),
        );
      },
    );
  }
}

class FramedUserAvatar extends StatefulWidget {
  final String avatarUrl;
  final String fallbackName;
  final String frame;
  final double size;

  const FramedUserAvatar({
    super.key,
    required this.avatarUrl,
    required this.fallbackName,
    required this.frame,
    this.size = 52,
  });

  @override
  State<FramedUserAvatar> createState() => _FramedUserAvatarState();
}

class _FramedUserAvatarState extends State<FramedUserAvatar>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  bool get _animated => widget.frame == 'aurora-spin' || widget.frame == 'neon-pulse';

  @override
  void initState() {
    super.initState();
    _syncCtrl();
  }

  @override
  void didUpdateWidget(covariant FramedUserAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.frame != widget.frame) _syncCtrl();
  }

  void _syncCtrl() {
    if (_animated) {
      _ctrl ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 3600),
      )..repeat();
    } else {
      _ctrl?.dispose();
      _ctrl = null;
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  Widget _inner(double innerSize, BorderRadius radius) {
    final initials = widget.fallbackName.trim().isNotEmpty
        ? widget.fallbackName.trim().substring(0, 1).toUpperCase()
        : 'C';
    Widget content;
    if (widget.avatarUrl.startsWith('data:image/')) {
      try {
        final b64 = widget.avatarUrl.split(',').last;
        content = Image.memory(
          base64Decode(b64),
          width: innerSize,
          height: innerSize,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Center(
            child: Text(initials, style: TextStyle(fontSize: innerSize * 0.42, fontWeight: FontWeight.w800)),
          ),
        );
      } catch (_) {
        content = Center(
          child: Text(initials, style: TextStyle(fontSize: innerSize * 0.42, fontWeight: FontWeight.w800)),
        );
      }
    } else if (widget.avatarUrl.startsWith('https://') || widget.avatarUrl.startsWith('http://')) {
      content = CachedNetworkImage(
        imageUrl: widget.avatarUrl,
        width: innerSize,
        height: innerSize,
        fit: BoxFit.cover,
        errorWidget: (_, __, ___) => Center(
          child: Text(initials, style: TextStyle(fontSize: innerSize * 0.42, fontWeight: FontWeight.w800)),
        ),
      );
    } else {
      content = Center(
        child: Text(initials, style: TextStyle(fontSize: innerSize * 0.42, fontWeight: FontWeight.w800)),
      );
    }
    return ClipRRect(
      borderRadius: radius,
      child: Container(
        width: innerSize,
        height: innerSize,
        color: const Color(0xFF161B2A),
        child: content,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.frame;
    final isHex = f == 'cyber-hex';
    final outerRadius = BorderRadius.circular(isHex ? widget.size * 0.28 : widget.size);
    final innerRadius = BorderRadius.circular(isHex ? widget.size * 0.24 : widget.size);
    final pad = f == 'none' ? 1.5 : 3.5;

    Gradient? grad;
    List<BoxShadow>? shadows;
    switch (f) {
      case 'gold-ring':
        grad = const LinearGradient(colors: [Color(0xFFFEF08A), Color(0xFFF59E0B), Color(0xFFB45309)]);
        shadows = [BoxShadow(color: const Color(0xFFF59E0B).withOpacity(0.5), blurRadius: 12)];
        break;
      case 'sakura-petals':
        grad = const LinearGradient(colors: [Color(0xFFFBCFE8), Color(0xFFF472B6), Color(0xFFE11D48)]);
        shadows = [BoxShadow(color: const Color(0xFFF472B6).withOpacity(0.45), blurRadius: 12)];
        break;
      case 'cyber-hex':
        grad = const LinearGradient(colors: [Color(0xFF10B981), Color(0xFF06B6D4), Color(0xFF6366F1)]);
        shadows = [BoxShadow(color: const Color(0xFF10B981).withOpacity(0.42), blurRadius: 12)];
        break;
      case 'christmas-wreath':
        grad = const SweepGradient(colors: [
          Color(0xFFDC2626), Color(0xFFF8FAFC), Color(0xFF16A34A), Color(0xFFDC2626), Color(0xFFF8FAFC), Color(0xFF16A34A), Color(0xFFDC2626),
        ]);
        shadows = [BoxShadow(color: const Color(0xFFDC2626).withOpacity(0.4), blurRadius: 12)];
        break;
      default:
        break;
    }

    if (_animated && _ctrl != null) {
      return AnimatedBuilder(
        animation: _ctrl!,
        builder: (_, __) {
          final isSpin = f == 'aurora-spin';
          final angle = _ctrl!.value * math.pi * 2;
          final glow = isSpin ? 12.0 : (10.0 + math.sin(angle).abs() * 8.0);
          return Container(
            width: widget.size,
            height: widget.size,
            padding: EdgeInsets.all(pad),
            decoration: BoxDecoration(
              borderRadius: outerRadius,
              gradient: isSpin
                  ? SweepGradient(
                      transform: GradientRotation(angle),
                      colors: const [Color(0xFF34D399), Color(0xFF38BDF8), Color(0xFF8B5CF6), Color(0xFFEC4899), Color(0xFF34D399)],
                    )
                  : const LinearGradient(colors: [Color(0xFF22D3EE), Color(0xFF6366F1)]),
              boxShadow: [
                BoxShadow(
                  color: (isSpin ? const Color(0xFF38BDF8) : const Color(0xFF22D3EE)).withOpacity(0.55),
                  blurRadius: glow,
                ),
              ],
            ),
            child: _inner(widget.size - pad * 2, innerRadius),
          );
        },
      );
    }

    return Container(
      width: widget.size,
      height: widget.size,
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        borderRadius: outerRadius,
        gradient: grad,
        color: grad == null ? Colors.white.withOpacity(0.18) : null,
        boxShadow: shadows,
      ),
      child: _inner(widget.size - pad * 2, innerRadius),
    );
  }
}
