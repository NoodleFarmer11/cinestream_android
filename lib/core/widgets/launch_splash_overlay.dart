import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'glass_widgets.dart';

/// osu!lazer-inspired Launch Splash Overlay with rising triangles inside a
/// circular stage, dual orbital rings, central CineStream emblem bloom, bottom
/// tip pill, and a smooth shrink-to-corner-logo morph on finish.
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
    with TickerProviderStateMixin {
  late final AnimationController _loopCtrl;
  late final AnimationController _morphCtrl;
  late final List<_LaunchTri> _tris;
  Timer? _startMorphTimer;
  Timer? _tipTimer;
  int _tipIdx = 0;
  bool _morphing = false;

  static const _tips = [
    'Mẹo: Nhấn nút Watch Together™ để xem phim đồng bộ cùng bạn bè',
    'Mẹo: Có thể đặt mật khẩu phòng hoặc để mở cho mọi người vào',
    'Mẹo: Dùng Lặp A–B trong cài đặt trình phát để xem lại cảnh hay',
    'Mẹo: Hỗ trợ đồng bộ tài khoản, lịch sử và avatar với bản Web',
  ];

  @override
  void initState() {
    super.initState();
    final rng = math.Random(2026);
    _tris = List.generate(
      20,
      (i) => _LaunchTri(
        x: rng.nextDouble(),
        y: rng.nextDouble(),
        size: 14 + rng.nextDouble() * 26,
        speed: 0.14 + rng.nextDouble() * 0.22,
        alpha: 0.16 + rng.nextDouble() * 0.34,
        tone: i % 3,
      ),
    );
    _loopCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6000),
    )..repeat();
    _morphCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _tipTimer = Timer.periodic(const Duration(milliseconds: 1400), (_) {
      if (!mounted) return;
      setState(() => _tipIdx = (_tipIdx + 1) % _tips.length);
    });
    _startMorphTimer = Timer(const Duration(milliseconds: 1650), () {
      if (!mounted) return;
      setState(() => _morphing = true);
      _morphCtrl.forward().whenComplete(() {
        if (mounted) widget.onFinished();
      });
    });
  }

  @override
  void dispose() {
    _startMorphTimer?.cancel();
    _tipTimer?.cancel();
    _loopCtrl.dispose();
    _morphCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    // Corner logo target matching Home top bar left logo (padding 18, top + 12, size 36)
    final targetDx = (18 + 18) - size.width / 2;
    final targetDy = (pad.top + 12 + 18) - size.height / 2;

    return AnimatedBuilder(
      animation: Listenable.merge([_loopCtrl, _morphCtrl]),
      builder: (context, _) {
        final m = Curves.easeOutCubic.transform(_morphCtrl.value);
        final bgOpacity = (1.0 - m * 1.15).clamp(0.0, 1.0);
        final stageScale = lerpDouble(1.0, 0.16, m) ?? 1.0;
        final stageTx = lerpDouble(0.0, targetDx, m) ?? 0.0;
        final stageTy = lerpDouble(0.0, targetDy, m) ?? 0.0;
        final stageAlpha = (1.0 - math.max(0.0, (m - 0.65) / 0.35)).clamp(0.0, 1.0);
        final chromeAlpha = _morphing ? (1.0 - m * 2.4).clamp(0.0, 1.0) : 1.0;

        final palette = widget.christmasMode
            ? const [Color(0xFFEF4444), Color(0xFF22C55E), Color(0xFFFACC15)]
            : [widget.preset.accent, Colors.white, const Color(0xFF64748B)];

        return IgnorePointer(
          ignoring: _morphing,
          child: Material(
            color: const Color(0xFF050609).withOpacity(bgOpacity),
            child: Stack(
              children: [
                Center(
                  child: Transform.translate(
                    offset: Offset(stageTx, stageTy),
                    child: Transform.scale(
                      scale: stageScale,
                      child: Opacity(
                        opacity: stageAlpha,
                        child: SizedBox(
                          width: 224,
                          height: 224,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              CustomPaint(
                                size: const Size(224, 224),
                                painter: _LaunchTrianglesPainter(
                                  t: _loopCtrl.value,
                                  tris: _tris,
                                  palette: palette,
                                  christmasMode: widget.christmasMode,
                                ),
                              ),
                              CineStreamLogo(
                                size: 92,
                                christmasHat: widget.christmasMode,
                                backgroundColor: const Color(0xFF0E111A),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 24,
                  right: 24,
                  top: size.height / 2 + 132,
                  child: Opacity(
                    opacity: chromeAlpha,
                    child: Column(
                      children: [
                        const Text(
                          'CineStream',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: SizedBox(
                            width: 170,
                            height: 3.5,
                            child: LinearProgressIndicator(
                              backgroundColor: Colors.white.withOpacity(0.14),
                              color: widget.christmasMode
                                  ? const Color(0xFFEF4444)
                                  : widget.preset.accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: pad.bottom + 28,
                  child: Opacity(
                    opacity: chromeAlpha,
                    child: Center(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.08),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.16),
                              ),
                            ),
                            child: Text(
                              _tips[_tipIdx],
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.86),
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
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

class _LaunchTri {
  final double x;
  final double y;
  final double size;
  final double speed;
  final double alpha;
  final int tone;

  const _LaunchTri({
    required this.x,
    required this.y,
    required this.size,
    required this.speed,
    required this.alpha,
    required this.tone,
  });
}

class _LaunchTrianglesPainter extends CustomPainter {
  final double t;
  final List<_LaunchTri> tris;
  final List<Color> palette;
  final bool christmasMode;

  const _LaunchTrianglesPainter({
    required this.t,
    required this.tris,
    required this.palette,
    required this.christmasMode,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;

    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: center, radius: radius)));

    // Rising translucent triangles inside circular stage
    for (final tri in tris) {
      final yNorm = (tri.y - t * tri.speed * 4.0) % 1.25;
      final cy = (yNorm < -0.1 ? yNorm + 1.25 : yNorm) * size.height;
      final cx = tri.x * size.width;
      final s = tri.size;
      final path = Path()
        ..moveTo(cx, cy - s * 0.6)
        ..lineTo(cx - s * 0.56, cy + s * 0.42)
        ..lineTo(cx + s * 0.56, cy + s * 0.42)
        ..close();
      canvas.drawPath(
        path,
        Paint()..color = palette[tri.tone].withOpacity(tri.alpha),
      );
    }
    canvas.restore();

    // Outer white ring
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withOpacity(0.84)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // Inner counter-rotating subtle ring arcs
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-t * math.pi * 2);
    final innerRect = Rect.fromCircle(center: Offset.zero, radius: radius - 14);
    final innerPaint = Paint()
      ..color = Colors.white.withOpacity(0.32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (var i = 0; i < 6; i++) {
      canvas.drawArc(innerRect, i * (math.pi / 3), 0.55, false, innerPaint);
    }
    canvas.restore();

    // Outer accent spinning arc
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(t * math.pi * 6);
    final arcRect = Rect.fromCircle(center: Offset.zero, radius: radius + 8);
    canvas.drawArc(
      arcRect,
      0,
      math.pi * 0.68,
      false,
      Paint()
        ..color = christmasMode ? const Color(0xFFEF4444) : palette.first
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawArc(
      arcRect,
      math.pi,
      math.pi * 0.45,
      false,
      Paint()
        ..color = christmasMode
            ? const Color(0xFF22C55E)
            : Colors.white.withOpacity(0.42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LaunchTrianglesPainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.christmasMode != christmasMode;
}
