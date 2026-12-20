import 'dart:math';
import 'package:flutter/material.dart';
import '../../data/models/user_models.dart';

class SafeVideoRegion {
  final Rect rect;
  final double fittedArea;
  final double coveragePercent;

  const SafeVideoRegion({
    required this.rect,
    required this.fittedArea,
    required this.coveragePercent,
  });
}

class _Interval {
  final double start;
  final double end;
  const _Interval(this.start, this.end);
}

List<_Interval> _safeIntervals(List<_Interval> blocked, {double minSpan = 0.08}) {
  if (blocked.isEmpty) return const [_Interval(0.0, 1.0)];

  final sorted = [...blocked]..sort((a, b) => a.start.compareTo(b.start));
  final merged = <_Interval>[];
  for (final b in sorted) {
    final s = b.start.clamp(0.0, 1.0);
    final e = b.end.clamp(0.0, 1.0);
    if (e <= s) continue;
    if (merged.isEmpty || s > merged.last.end) {
      merged.add(_Interval(s, e));
    } else {
      merged[merged.length - 1] = _Interval(
        merged.last.start,
        max(merged.last.end, e),
      );
    }
  }

  final safe = <_Interval>[];
  var cursor = 0.0;
  for (final m in merged) {
    if (m.start - cursor >= minSpan) {
      safe.add(_Interval(cursor, m.start));
    }
    cursor = max(cursor, m.end);
  }
  if (1.0 - cursor >= minSpan) {
    safe.add(_Interval(cursor, 1.0));
  }
  return safe;
}

double _aspectFittedArea(double w, double h, double videoAspect) {
  if (w <= 0 || h <= 0) return 0;
  final aspect = videoAspect > 0 ? videoAspect : (16 / 9);
  final fitW = min(w, h * aspect);
  final fitH = fitW / aspect;
  return fitW * fitH;
}

/// Computes all defect-free rectangular regions inside [viewport] after excluding
/// every user-marked screen line, sorted from largest aspect-fitted video area to smallest.
List<SafeVideoRegion> computeSafeVideoRegions(
  Size viewport,
  List<ScreenDefectLine> lines, {
  double videoAspect = 16 / 9,
}) {
  final fullRect = Offset.zero & viewport;
  final fullFitted = max(1.0, _aspectFittedArea(viewport.width, viewport.height, videoAspect));

  if (lines.isEmpty || viewport.width <= 1 || viewport.height <= 1) {
    return [
      SafeVideoRegion(rect: fullRect, fittedArea: fullFitted, coveragePercent: 100),
    ];
  }

  final blockedX = <_Interval>[];
  final blockedY = <_Interval>[];

  for (final line in lines) {
    final half = line.thickness / 2;
    final interval = _Interval(line.position - half, line.position + half);
    if (line.isVertical) {
      blockedX.add(interval);
    } else {
      blockedY.add(interval);
    }
  }

  final safeX = _safeIntervals(blockedX);
  final safeY = _safeIntervals(blockedY);

  final candidates = <SafeVideoRegion>[];
  for (final ix in safeX) {
    for (final iy in safeY) {
      final rect = Rect.fromLTRB(
        ix.start * viewport.width,
        iy.start * viewport.height,
        ix.end * viewport.width,
        iy.end * viewport.height,
      );
      final fitted = _aspectFittedArea(rect.width, rect.height, videoAspect);
      if (fitted <= 0) continue;
      candidates.add(
        SafeVideoRegion(
          rect: rect,
          fittedArea: fitted,
          coveragePercent: ((fitted / fullFitted) * 100).clamp(0, 100),
        ),
      );
    }
  }

  if (candidates.isEmpty) {
    // Extreme fallback: keep a usable centered region so player never collapses to 0x0
    final w = viewport.width * 0.4;
    final h = viewport.height * 0.4;
    final rect = Rect.fromLTWH(
      (viewport.width - w) / 2,
      (viewport.height - h) / 2,
      w,
      h,
    );
    final fitted = _aspectFittedArea(w, h, videoAspect);
    return [
      SafeVideoRegion(
        rect: rect,
        fittedArea: fitted,
        coveragePercent: ((fitted / fullFitted) * 100).clamp(0, 100),
      ),
    ];
  }

  candidates.sort((a, b) => b.fittedArea.compareTo(a.fittedArea));
  return candidates;
}

/// Rotates all defect line axes between Portrait and Landscape in one tap.
List<ScreenDefectLine> rotateLines90(List<ScreenDefectLine> lines) {
  return lines
      .map(
        (l) => l.copyWith(
          isVertical: !l.isVertical,
          position: l.isVertical ? l.position : (1.0 - l.position),
        ),
      )
      .toList();
}
