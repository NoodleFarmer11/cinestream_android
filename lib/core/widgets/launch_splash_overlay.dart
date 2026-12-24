import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'glass_widgets.dart';

/// 3-Act Launch Splash Overlay synced 1:1 with CineStream Web:
/// - Act 1 (0..1760ms): Pitch-black 4-beat hard-cut strobe typography.
/// - Act 2 (1760..3610ms): Expanding circular aperture + additive (`BlendMode.plus`)
///   triangles burning into pure white + untouched minimalist CineStream logo
///   (Santa hat only in Christmas mode, zero copied textures).
/// - Act 3 (3060..3610ms ramp -> 3610..4230ms reveal): Full-screen overexposure white-out
///   that dissolves directly into the live Home screen.
class LaunchSplashOverlay extends StatefulWidget {
  final AppThemePreset preset;
  final bool christmasMode;
  final VoidCallback onFinished;

  const LaunchSplashOverlay({
    super.key,
    required this.preset,
    required this.christmasMode,
    required this.onFinished,
  });

  @override
  State<LaunchSplashOverlay> createState() => _LaunchSplashOverlayState();
}

class _LaunchSplashOverlayState extends State<LaunchSplashOverlay>
    with SingleTickerProviderStateMixin {
  static const int _act1EndMs = 1760;
  static const int _beatDurMs = 440;
  static const int _beatOnMs = 215;
  static const int _act2DurMs = 1850;
  static const int _climaxMs = _act1EndMs + _act2DurMs; // 3610ms
  static const int _whiteRampStartMs = 3060;
  static const int _revealDurMs = 620;
  static const int _totalMs = _climaxMs + _revealDurMs; // 4230ms

  static const _normalSlogans = [
    'lights off.',
    'screen on.',
    'press play.',
    'cinestream.',
  ];

  static const _christmasSlogans = [
    'lights off.',
    'press play.',
    'merry christmas!',
    'merry cinemas!',
  ];

  late final AnimationController _ctrl;
  late final List<_AdditiveShard> _shards;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    final rng = math.Random(20261224);
    _shards = List.generate(105, (i) {
      final angle = rng.nextDouble() * math.pi * 2;
      final dist = math.sqrt(rng.nextDouble()) * 0.94;
      final spawnP = math.pow(i / 105.0, 1 / 2.35).toDouble();
      return _AdditiveShard(
        nx: math.cos(angle) * dist,
        ny: math.sin(angle) * dist,
        sizeRatio: 0.14 + rng.nextDouble() * 0.24,
        vyRatio: 0.045 + rng.nextDouble() * 0.085,
        tone: i % 4,
        spawnAtP: spawnP,
      );
    });

    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _totalMs),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && !_completed) {
          _completed = true;
          if (mounted) widget.onFinished();
        }
      });
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _skipNow() {
    if (_completed) return;
    final elapsedMs = _ctrl.value * _totalMs;
    if (elapsedMs < _climaxMs) {
      _ctrl.value = _climaxMs / _totalMs;
      _ctrl.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final maxAperture = math.min(340.0, math.min(screen.width, screen.height) * 0.72);
    final slogans = widget.christmasMode ? _christmasSlogans : _normalSlogans;

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final elapsedMs = _ctrl.value * _totalMs;
        final isRevealing = elapsedMs >= _climaxMs;

        // Act 1 Strobe evaluation
        final isAct1 = elapsedMs < _act1EndMs;
        String strobeText = '';
        bool strobeVisible = false;
        double strobeScale = 0.985;
        if (isAct1) {
          final beatIdx = (elapsedMs ~/ _beatDurMs).clamp(0, 3);
          final localMs = elapsedMs - beatIdx * _beatDurMs;
          strobeVisible = localMs < _beatOnMs;
          strobeText = slogans[beatIdx];
          strobeScale = 0.985 + (localMs / _beatOnMs).clamp(0.0, 1.0) * 0.025;
        }

        // Act 2 Aperture + Additive Shards evaluation
        final p2 = isAct1
            ? 0.0
            : ((elapsedMs - _act1EndMs) / _act2DurMs).clamp(0.0, 1.0);
        final easeGrow = 1.0 - math.pow(1.0 - p2, 2.2).toDouble();
        final lateSurge =
            p2 > 0.72 ? math.pow((p2 - 0.72) / 0.28, 2).toDouble() * 0.14 : 0.0;
        final apertureScale = 0.26 + easeGrow * 0.74 + lateSurge;
        final curDiam = maxAperture * apertureScale;

        // Act 3 White-out exposure & dissolve
        double whiteOpacity = 0.0;
        if (elapsedMs >= _whiteRampStartMs && elapsedMs < _climaxMs) {
          final wp = ((elapsedMs - _whiteRampStartMs) /
                  (_climaxMs - _whiteRampStartMs))
              .clamp(0.0, 1.0);
          whiteOpacity = math.pow(wp, 2.65).toDouble();
        } else if (isRevealing) {
          final rp = ((elapsedMs - _climaxMs) / _revealDurMs).clamp(0.0, 1.0);
          final dissolve = Curves.easeOutExpo.transform(rp);
          whiteOpacity = (1.0 - dissolve).clamp(0.0, 1.0);
        }

        final palette = widget.christmasMode
            ? const [
                Color(0xFFE12D39),
                Color(0xFF22A84C),
                Color(0xFFEF4444),
                Color(0xFF16A34A),
              ]
            : [
                widget.preset.accent,
                widget.preset.accent.withOpacity(0.82),
                const Color(0xFFC4E0FF),
                Colors.white.withOpacity(0.75),
              ];

        return IgnorePointer(
          ignoring: isRevealing,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _skipNow,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Pitch-black stage (instantly vanishes underneath peak white at _climaxMs)
                if (!isRevealing)
                  const ColoredBox(color: Color(0xFF000000)),

                // Act 1: Hard-cut strobe typography
                if (!isRevealing && isAct1 && strobeVisible)
                  Center(
                    child: Transform.scale(
                      scale: strobeScale,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Text(
                          strobeText,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w300,
                            letterSpacing: 5.5,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                  ),

                // Act 2: Expanding circular aperture + additive shards + pure CineStream logo
                if (!isRevealing && !isAct1)
                  Center(
                    child: SizedBox(
                      width: curDiam,
                      height: curDiam,
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          CustomPaint(
                            size: Size(curDiam, curDiam),
                            painter: _AdditiveAperturePainter(
                              p2: p2,
                              shards: _shards,
                              palette: palette,
                            ),
                          ),
                          // Pure untouched CineStream minimalist logo (Santa hat ONLY in Christmas mode)
                          Opacity(
                            opacity: (0.45 + p2 * 0.85).clamp(0.0, 1.0),
                            child: CineStreamLogo(
                              size: curDiam,
                              christmasHat: widget.christmasMode,
                              backgroundColor: Colors.transparent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Act 3: Full-screen white-out exposure -> dissolves cleanly into website/home
                if (whiteOpacity > 0.002)
                  IgnorePointer(
                    child: ColoredBox(
                      color: Colors.white.withOpacity(whiteOpacity),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AdditiveShard {
  final double nx;
  final double ny;
  final double sizeRatio;
  final double vyRatio;
  final int tone;
  final double spawnAtP;

  const _AdditiveShard({
    required this.nx,
    required this.ny,
    required this.sizeRatio,
    required this.vyRatio,
    required this.tone,
    required this.spawnAtP,
  });
}

class _AdditiveAperturePainter extends CustomPainter {
  final double p2;
  final List<_AdditiveShard> shards;
  final List<Color> palette;

  const _AdditiveAperturePainter({
    required this.p2,
    required this.shards,
    required this.palette,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;

    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: center, radius: r)));
    // Isolated layer so BlendMode.plus adds shards cleanly against black disc
    canvas.saveLayer(Offset.zero & size, Paint());

    for (final sh in shards) {
      if (p2 < sh.spawnAtP) continue;
      final age = ((p2 - sh.spawnAtP) * 1.85).clamp(0.0, 4.0);
      final pop = (age / 0.11).clamp(0.0, 1.0);
      final popEase = 1.0 - math.pow(1.0 - pop, 3).toDouble();
      final yOff = ((sh.ny - age * sh.vyRatio + 1.3) % 2.6) - 1.3;
      final sx = center.dx + sh.nx * r;
      final sy = center.dy + yOff * r;
      final s = r * sh.sizeRatio * (0.45 + 0.55 * popEase);

      final path = Path()
        ..moveTo(sx, sy - s * 0.62)
        ..lineTo(sx - s * 0.56, sy + s * 0.42)
        ..lineTo(sx + s * 0.56, sy + s * 0.42)
        ..close();

      canvas.drawPath(
        path,
        Paint()
          ..color = palette[sh.tone % palette.length].withOpacity(0.84)
          ..blendMode = BlendMode.plus,
      );
    }

    if (p2 > 0.66) {
      final coreP = ((p2 - 0.66) / 0.34).clamp(0.0, 1.0);
      final coreAlpha = math.pow(coreP, 2.2).toDouble() * 0.92;
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = Colors.white.withOpacity(coreAlpha)
          ..blendMode = BlendMode.plus,
      );
    }

    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AdditiveAperturePainter oldDelegate) =>
      oldDelegate.p2 != p2;
}
