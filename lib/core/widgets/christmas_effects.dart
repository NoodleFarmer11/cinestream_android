import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Gentle multi-depth falling snow overlay for the Home screen when
/// "Chế độ Merry Christmas" is enabled.
class ChristmasSnowfallOverlay extends StatefulWidget {
  const ChristmasSnowfallOverlay({super.key});

  @override
  State<ChristmasSnowfallOverlay> createState() =>
      _ChristmasSnowfallOverlayState();
}

class _ChristmasSnowfallOverlayState extends State<ChristmasSnowfallOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_Snowflake> _flakes;

  @override
  void initState() {
    super.initState();
    final rng = math.Random(20261225);
    _flakes = List.generate(48, (i) {
      final depth = i / 48.0; // 0 = far/small, 1 = near/large
      return _Snowflake(
        x: rng.nextDouble(),
        y: rng.nextDouble(),
        radius: 1.2 + depth * 3.0 + rng.nextDouble() * 0.4,
        speed: 0.04 + depth * 0.11 + rng.nextDouble() * 0.025,
        swayAmp: 0.012 + rng.nextDouble() * 0.026,
        swayFreq: 0.8 + rng.nextDouble() * 1.4,
        phase: rng.nextDouble() * math.pi * 2,
        opacity: 0.28 + depth * 0.56,
        isCrystal: depth > 0.84 && rng.nextBool(),
      );
    });
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (_, __) => CustomPaint(
            painter: _SnowfallPainter(
              flakes: _flakes,
              t: _controller.value,
            ),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _Snowflake {
  final double x;
  final double y;
  final double radius;
  final double speed;
  final double swayAmp;
  final double swayFreq;
  final double phase;
  final double opacity;
  final bool isCrystal;

  const _Snowflake({
    required this.x,
    required this.y,
    required this.radius,
    required this.speed,
    required this.swayAmp,
    required this.swayFreq,
    required this.phase,
    required this.opacity,
    required this.isCrystal,
  });
}

class _SnowfallPainter extends CustomPainter {
  final List<_Snowflake> flakes;
  final double t;

  const _SnowfallPainter({required this.flakes, required this.t});

  @override
  void paint(Canvas canvas, Size size) {
    final haloPaint = Paint()..style = PaintingStyle.fill;
    final corePaint = Paint()..style = PaintingStyle.fill;
    final crystalPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 0.85;

    final elapsedSec = t * 12.0;

    for (final f in flakes) {
      final yNorm = (f.y + elapsedSec * f.speed) % 1.08 - 0.04;
      final sway = math.sin(elapsedSec * f.swayFreq + f.phase) * f.swayAmp;
      final xNorm = (f.x + sway) % 1.0;
      final cx = xNorm * size.width;
      final cy = yNorm * size.height;

      if (f.radius >= 2.6) {
        haloPaint.color = const Color(0xFFD8F0FF).withOpacity(f.opacity * 0.28);
        canvas.drawCircle(Offset(cx, cy), f.radius * 2.1, haloPaint);
      }

      if (f.isCrystal) {
        crystalPaint.color = Colors.white.withOpacity(f.opacity * 0.92);
        final arm = f.radius * 1.45;
        for (int a = 0; a < 3; a++) {
          final angle = (a * math.pi / 3.0) + elapsedSec * 0.22 + f.phase;
          final dx = math.cos(angle) * arm;
          final dy = math.sin(angle) * arm;
          canvas.drawLine(
            Offset(cx - dx, cy - dy),
            Offset(cx + dx, cy + dy),
            crystalPaint,
          );
        }
        corePaint.color = Colors.white.withOpacity(f.opacity);
        canvas.drawCircle(Offset(cx, cy), f.radius * 0.45, corePaint);
      } else {
        corePaint.color = Colors.white.withOpacity(f.opacity);
        canvas.drawCircle(Offset(cx, cy), f.radius, corePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SnowfallPainter oldDelegate) =>
      oldDelegate.t != t;
}

/// Frosty snow-capped & crystalline ice-corner overlay drawn on top of the
/// floating pill navigation bar when "Chế độ Merry Christmas" is enabled.
class ChristmasNavFrostOverlay extends StatelessWidget {
  final double borderRadius;

  const ChristmasNavFrostOverlay({
    super.key,
    this.borderRadius = 32,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        painter: _NavFrostPainter(borderRadius: borderRadius),
        size: Size.infinite,
      ),
    );
  }
}

class _NavFrostPainter extends CustomPainter {
  final double borderRadius;

  const _NavFrostPainter({required this.borderRadius});

  void _drawFrostCorner(
    Canvas canvas,
    Size size, {
    required bool isLeft,
  }) {
    final centerX = isLeft ? 2.0 : size.width - 2.0;
    final centerY = size.height * 0.48;
    final origin = Offset(centerX, centerY);
    final dir = isLeft ? 1.0 : -1.0;

    // Soft icy radial frost mist fading softly into the dark glass pill
    final mistRect = Rect.fromCenter(
      center: origin,
      width: 92,
      height: size.height * 1.45,
    );
    final mistPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0x66E4F4FF),
          const Color(0x2EA6DCFF),
          const Color(0x008ECDF8),
        ],
        stops: const [0.0, 0.5, 1.0],
      ).createShader(mistRect);
    canvas.drawOval(mistRect, mistPaint);

    // Delicate crystalline frost filaments fanning inward from the curved cap
    final veinPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 0.85;

    final angles = [-1.05, -0.78, -0.52, -0.26, 0.0, 0.28, 0.56, 0.84, 1.08];
    final lengths = [30.0, 38.0, 34.0, 44.0, 36.0, 42.0, 32.0, 37.0, 26.0];

    for (int i = 0; i < angles.length; i++) {
      final a = angles[i];
      final len = lengths[i];
      final vx = math.cos(a) * dir;
      final vy = math.sin(a);
      final end = Offset(centerX + vx * len, centerY + vy * len);

      veinPaint.color = const Color(0xFFEAF6FF).withOpacity(0.24 + (i % 3) * 0.08);
      canvas.drawLine(origin, end, veinPaint);

      // Tiny crystalline fern barbs along each radial branch
      for (final frac in const [0.42, 0.68, 0.86]) {
        final bx = centerX + vx * len * frac;
        final by = centerY + vy * len * frac;
        final barbLen = (1.0 - frac * 0.52) * 9.5;
        for (final sign in const [-1.0, 1.0]) {
          final ba = a + sign * 0.62;
          final bEnd = Offset(
            bx + math.cos(ba) * dir * barbLen,
            by + math.sin(ba) * barbLen,
          );
          veinPaint.color = const Color(0xFFCDE9FF).withOpacity(0.22);
          canvas.drawLine(Offset(bx, by), bEnd, veinPaint);
        }
      }
    }

    // Small crisp frost sparkles nestled along the curved outer arc
    final dotPaint = Paint()..style = PaintingStyle.fill;
    final rng = math.Random(isLeft ? 101 : 202);
    for (int i = 0; i < 16; i++) {
      final a = -1.25 + rng.nextDouble() * 2.5;
      final d = 5.0 + rng.nextDouble() * 28.0;
      dotPaint.color = Colors.white.withOpacity(0.18 + rng.nextDouble() * 0.34);
      canvas.drawCircle(
        Offset(centerX + math.cos(a) * dir * d, centerY + math.sin(a) * d),
        0.7 + rng.nextDouble() * 1.1,
        dotPaint,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    // 1. Crystalline frost filigree at left & right rounded caps
    _drawFrostCorner(canvas, size, isLeft: true);
    _drawFrostCorner(canvas, size, isLeft: false);

    // 2. Soft icy mist wash right beneath the snow cap
    final underGlow = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, 16)
      ..lineTo(0, 16)
      ..close();
    canvas.drawPath(
      underGlow,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0x55DDF2FF),
            Color(0x1EA6DBFF),
            Color(0x00A6DBFF),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, 16)),
    );

    // 3. Undulating top snow blanket following the pill width
    final snowPath = Path()..moveTo(-2, 0);
    snowPath.lineTo(-2, 7.5);
    const segments = 9;
    final segW = (w + 4) / segments;
    final heights = [8.2, 5.4, 7.6, 4.8, 8.8, 5.6, 7.8, 5.0, 8.0];
    for (int i = 0; i < segments; i++) {
      final x0 = -2 + i * segW;
      final x1 = x0 + segW;
      final midX = (x0 + x1) * 0.5;
      final crestY = heights[i % heights.length];
      final troughY = crestY - 2.6 + (i.isEven ? 0.6 : -0.4);
      snowPath.cubicTo(
        x0 + segW * 0.28,
        crestY + 1.4,
        midX - segW * 0.12,
        troughY,
        x1,
        heights[(i + 1) % heights.length] - 1.2,
      );
    }
    snowPath.lineTo(w + 2, 0);
    snowPath.close();

    // Soft underside shadow beneath the snow cap
    canvas.save();
    canvas.translate(0, 1.8);
    canvas.drawPath(
      snowPath,
      Paint()
        ..color = const Color(0x40A8DCFF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0),
    );
    canvas.restore();

    // Snow blanket vertical gradient (pure white crest -> cool ice-blue underside)
    canvas.drawPath(
      snowPath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0.0, 0.58, 1.0],
          colors: [
            Color(0xFFFFFFFF),
            Color(0xFFF0F8FF),
            Color(0xFFCDE8FF),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, 10)),
    );

    // 4. Crisp specular snow rim & micro sparkles along the top curve
    final rimPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = Colors.white.withOpacity(0.92);
    final rng = math.Random(2512);
    for (int i = 0; i < 18; i++) {
      final sx = 18.0 + rng.nextDouble() * math.max(10.0, w - 36.0);
      final sy = 1.5 + rng.nextDouble() * 4.0;
      canvas.drawCircle(Offset(sx, sy), 0.7 + rng.nextDouble() * 0.9, rimPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _NavFrostPainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius;
}
