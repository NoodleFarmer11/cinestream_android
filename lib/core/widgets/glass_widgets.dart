import 'dart:convert';
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shimmer/shimmer.dart';
import '../theme/app_theme.dart';

class GlassPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final double blur;
  final Color? color;
  final Color? borderColor;

  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.borderRadius = 20,
    this.blur = 18,
    this.color,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final flags = Theme.of(context).extension<CineStreamThemeFlags>();
    if (flags?.isMaterial3 == true && flags?.m3Tokens != null) {
      final m3 = flags!.m3Tokens!;
      final radius = borderRadius >= 20 ? 16.0 : borderRadius;
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          color: color ?? m3.surfaceContainerLow,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: borderColor ?? m3.outlineVariant),
        ),
        child: child,
      );
    }

    final bg = color ?? Colors.white.withOpacity(0.065);
    final border = borderColor ?? Colors.white.withOpacity(0.14);
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(color: border),
          ),
          child: child,
        ),
      ),
    );
  }
}

class ImdbBadge extends StatelessWidget {
  final double score;
  final bool compact;

  const ImdbBadge({super.key, required this.score, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2.5 : 3.5,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFF5B800),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        compact ? score.toStringAsFixed(1) : 'IMDb ${score.toStringAsFixed(1)}',
        style: TextStyle(
          color: const Color(0xFF0D111E),
          fontWeight: FontWeight.w800,
          fontSize: compact ? 10 : 11,
          height: 1.1,
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontSize: 17,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                actionLabel!,
                style: TextStyle(
                  color: theme.colorScheme.onSurface.withOpacity(0.72),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class MoviePosterCard extends StatefulWidget {
  final String title;
  final String? subtitle;
  final String imageUrl;
  final String? episodeBadge;
  final double? imdbScore;
  final double width;
  final double aspectRatio;
  final double borderRadius;
  final bool showTitleBelow;
  final double? progressFraction;
  final VoidCallback? onTap;
  final AppThemePreset? preset;

  const MoviePosterCard({
    super.key,
    required this.title,
    this.subtitle,
    required this.imageUrl,
    this.episodeBadge,
    this.imdbScore,
    this.width = 148,
    this.aspectRatio = 2 / 3,
    this.borderRadius = 20,
    this.showTitleBelow = true,
    this.progressFraction,
    this.onTap,
    this.preset,
  });

  @override
  State<MoviePosterCard> createState() => _MoviePosterCardState();
}

class _MoviePosterCardState extends State<MoviePosterCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final accent = widget.preset?.accent ?? Theme.of(context).colorScheme.primary;
    final surface = widget.preset?.surface ?? Theme.of(context).colorScheme.surface;
    final textSec = widget.preset?.textSecondary ?? const Color(0xFF9AA4BF);

    return GestureDetector(
      onTapDown: widget.onTap == null ? null : (_) => setState(() => _pressed = true),
      onTapUp: widget.onTap == null ? null : (_) => setState(() => _pressed = false),
      onTapCancel: widget.onTap == null ? null : () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.955 : 1.0,
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeOutCubic,
        child: SizedBox(
          width: widget.width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(widget.borderRadius),
                child: AspectRatio(
                  aspectRatio: widget.aspectRatio,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (widget.imageUrl.isNotEmpty)
                        CachedNetworkImage(
                          imageUrl: widget.imageUrl,
                          fit: BoxFit.cover,
                          fadeInDuration: const Duration(milliseconds: 220),
                          placeholder: (_, __) => Shimmer.fromColors(
                            baseColor: surface,
                            highlightColor: Colors.white.withOpacity(0.1),
                            child: Container(color: surface),
                          ),
                          errorWidget: (_, __, ___) => Container(
                            color: surface,
                            child: Icon(
                              Icons.movie_outlined,
                              color: textSec,
                              size: 30,
                            ),
                          ),
                        )
                      else
                        Container(
                          color: surface,
                          child: Icon(Icons.movie_outlined, color: textSec, size: 30),
                        ),
                      if (widget.imdbScore != null && widget.imdbScore! > 0)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: ImdbBadge(score: widget.imdbScore!, compact: true),
                        ),
                      if (widget.episodeBadge != null && widget.episodeBadge!.trim().isNotEmpty)
                        Positioned(
                          bottom: widget.progressFraction != null ? 10 : 8,
                          left: 8,
                          right: 8,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.68),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.16),
                                ),
                              ),
                              child: Text(
                                widget.episodeBadge!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (widget.progressFraction != null)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: LinearProgressIndicator(
                            value: widget.progressFraction!.clamp(0.0, 1.0),
                            minHeight: 3.5,
                            backgroundColor: Colors.white.withOpacity(0.22),
                            valueColor: AlwaysStoppedAnimation<Color>(accent),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (widget.showTitleBelow) ...[
                const SizedBox(height: 8),
                Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (widget.subtitle != null && widget.subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    widget.subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: textSec),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class ShimmerPosterRow extends StatelessWidget {
  final double cardWidth;
  final double aspectRatio;
  final int count;

  const ShimmerPosterRow({
    super.key,
    this.cardWidth = 152,
    this.aspectRatio = 2 / 3,
    this.count = 4,
  });

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return SizedBox(
      height: (cardWidth / aspectRatio) + 12,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: count,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (_, __) => Shimmer.fromColors(
          baseColor: surface,
          highlightColor: Colors.white.withOpacity(0.09),
          child: Container(
            width: cardWidth,
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(20),
            ),
          ),
        ),
      ),
    );
  }
}

/// Minimalist white circular outline + centered Play emblem matching CineStream Web.
class CineStreamLogo extends StatelessWidget {
  final double size;
  final Color? backgroundColor;
  final bool showBorder;
  final bool christmasHat;

  const CineStreamLogo({
    super.key,
    this.size = 36,
    this.backgroundColor,
    this.showBorder = true,
    this.christmasHat = false,
  });

  @override
  Widget build(BuildContext context) {
    final badge = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: backgroundColor ?? const Color(0xFF141926).withOpacity(0.88),
        border: showBorder
            ? Border.all(
                color: Colors.white.withOpacity(0.86),
                width: (size * 0.048).clamp(1.2, 2.6),
              )
            : null,
      ),
      child: CustomPaint(
        painter: _CineStreamPlayPainter(),
      ),
    );
    if (!christmasHat) return badge;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          badge,
          Positioned(
            top: -size * 0.40,
            left: -size * 0.22,
            width: size * 0.92,
            height: size * 0.70,
            child: IgnorePointer(
              child: Transform.rotate(
                angle: -0.31,
                child: CustomPaint(painter: _SantaHatPainter()),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SantaHatPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 64.0;
    final sy = size.height / 48.0;
    final capPath = Path()
      ..moveTo(12 * sx, 34 * sy)
      ..cubicTo(14 * sx, 14 * sy, 30 * sx, 6 * sy, 48 * sx, 16 * sy)
      ..cubicTo(40 * sx, 16 * sy, 36 * sx, 22 * sy, 39 * sx, 34 * sy)
      ..close();
    canvas.drawPath(capPath, Paint()..color = const Color(0xFFDC2626));

    final hiPath = Path()
      ..moveTo(12 * sx, 34 * sy)
      ..cubicTo(16 * sx, 18 * sy, 28 * sx, 11 * sy, 41 * sx, 14 * sy)
      ..cubicTo(33 * sx, 17 * sy, 29 * sx, 24 * sy, 29 * sx, 34 * sy)
      ..close();
    canvas.drawPath(hiPath, Paint()..color = const Color(0xFFEF4444));

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(8 * sx, 31 * sy, 36 * sx, 9 * sy),
        Radius.circular(4.5 * sy),
      ),
      Paint()..color = const Color(0xFFF8FAFC),
    );
    canvas.drawCircle(
      Offset(52 * sx, 24 * sy),
      6 * sx,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CineStreamPlayPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    // Matches Web SVG path: M8.5 6v12l10-6z (optically centered on 24x24 viewBox)
    final path = Path()
      ..moveTo(9.0 * s, 6.2 * s)
      ..lineTo(9.0 * s, 17.8 * s)
      ..lineTo(18.4 * s, 12.0 * s)
      ..close();
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Native Android picker that center-crops & compresses images to 96×96 WebP/JPEG data URL.
class MediaPickerBridge {
  static const MethodChannel _channel =
      MethodChannel('io.qzz.kawaihost.cinestream/media_picker');

  static Future<String?> pickAndCompressAvatar() async {
    return _channel.invokeMethod<String>('pickAndCompressAvatar');
  }
}

/// Shared user avatar supporting both Base64 data URLs (synced with web) and HTTPS URLs.
class UserAvatarBadge extends StatelessWidget {
  static final Map<String, Uint8List> _decodedCache = {};

  final String avatarUrl;
  final String fallbackName;
  final double size;
  final AppThemePreset preset;
  final VoidCallback? onTap;
  final bool showEditBadge;

  const UserAvatarBadge({
    super.key,
    required this.avatarUrl,
    required this.fallbackName,
    this.size = 38,
    required this.preset,
    this.onTap,
    this.showEditBadge = false,
  });

  static Uint8List? _decodeDataUrl(String url) {
    if (!url.startsWith('data:image/')) return null;
    final cached = _decodedCache[url];
    if (cached != null) return cached;
    final commaIdx = url.indexOf(',');
    if (commaIdx < 0) return null;
    try {
      final bytes = base64Decode(url.substring(commaIdx + 1).trim());
      if (_decodedCache.length > 16) {
        _decodedCache.remove(_decodedCache.keys.first);
      }
      _decodedCache[url] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final trimmedUrl = avatarUrl.trim();
    final initial = fallbackName.trim().isNotEmpty
        ? fallbackName.trim()[0].toUpperCase()
        : '';
    final memBytes = _decodeDataUrl(trimmedUrl);
    final isHttp = trimmedUrl.startsWith('http://') ||
        trimmedUrl.startsWith('https://');

    Widget inner;
    if (memBytes != null) {
      inner = Image.memory(
        memBytes,
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => _fallback(initial),
      );
    } else if (isHttp) {
      inner = CachedNetworkImage(
        imageUrl: trimmedUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorWidget: (_, __, ___) => _fallback(initial),
      );
    } else {
      inner = _fallback(initial);
    }

    final circle = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: preset.surfaceElevated,
        border: Border.all(
          color: preset.accent.withOpacity(0.55),
          width: 1.5,
        ),
      ),
      child: ClipOval(child: inner),
    );

    final Widget badge = showEditBadge
        ? Stack(
            clipBehavior: Clip.none,
            children: [
              circle,
              Positioned(
                right: -1,
                bottom: -1,
                child: Container(
                  width: (size * 0.36).clamp(18.0, 24.0),
                  height: (size * 0.36).clamp(18.0, 24.0),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: preset.accent,
                    border: Border.all(color: preset.surface, width: 2),
                  ),
                  child: Icon(
                    Icons.camera_alt_rounded,
                    size: (size * 0.19).clamp(10.0, 13.0),
                    color: preset.accentInk,
                  ),
                ),
              ),
            ],
          )
        : circle;

    if (onTap == null) return badge;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: badge,
    );
  }

  Widget _fallback(String initial) {
    return Container(
      color: preset.surfaceElevated,
      alignment: Alignment.center,
      child: initial.isNotEmpty
          ? Text(
              initial,
              style: TextStyle(
                color: preset.accent,
                fontWeight: FontWeight.w800,
                fontSize: (size * 0.38).clamp(13.0, 24.0),
              ),
            )
          : Icon(
              Icons.person_rounded,
              color: preset.textPrimary,
              size: (size * 0.52).clamp(18.0, 30.0),
            ),
    );
  }
}

/// Reusable `KK [●───] NC` server toggle pill matching CineStream Web.
class ServerSourceSwitch extends StatelessWidget {
  final String value; // 'kkphim' | 'nguonc'
  final ValueChanged<String> onChanged;
  final AppThemePreset preset;
  final bool compact;

  const ServerSourceSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.preset,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final isKk = value != 'nguonc';
    final pillWidth = compact ? 52.0 : 58.0;
    final pillHeight = compact ? 26.0 : 28.0;
    final thumbSize = compact ? 20.0 : 22.0;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () {
            if (!isKk) onChanged('kkphim');
          },
          child: Text(
            'KK',
            style: TextStyle(
              fontSize: compact ? 12 : 12.5,
              fontWeight: FontWeight.w800,
              color: isKk ? preset.accent : preset.textSecondary.withOpacity(0.65),
              letterSpacing: 0.4,
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () => onChanged(isKk ? 'nguonc' : 'kkphim'),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            width: pillWidth,
            height: pillHeight,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(pillHeight),
              color: isKk
                  ? preset.accent.withOpacity(0.24)
                  : Colors.white.withOpacity(0.12),
              border: Border.all(
                color: isKk
                    ? preset.accent.withOpacity(0.65)
                    : Colors.white.withOpacity(0.24),
              ),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutBack,
              alignment: isKk ? Alignment.centerLeft : Alignment.centerRight,
              child: Container(
                width: thumbSize,
                height: thumbSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isKk ? preset.accent : Colors.white.withOpacity(0.9),
                  boxShadow: [
                    BoxShadow(
                      color: (isKk ? preset.accent : Colors.black).withOpacity(0.35),
                      blurRadius: 6,
                      offset: const Offset(0, 1.5),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () {
            if (isKk) onChanged('nguonc');
          },
          child: Text(
            'NC',
            style: TextStyle(
              fontSize: compact ? 12 : 12.5,
              fontWeight: FontWeight.w800,
              color: !isKk ? Colors.white : preset.textSecondary.withOpacity(0.65),
              letterSpacing: 0.4,
            ),
          ),
        ),
      ],
    );
  }
}
