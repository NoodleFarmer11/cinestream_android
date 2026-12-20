import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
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
