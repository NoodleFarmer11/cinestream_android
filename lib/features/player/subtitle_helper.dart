import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/models/user_models.dart';

class SubtitleCue {
  final Duration start;
  final Duration end;
  final String text;

  const SubtitleCue({
    required this.start,
    required this.end,
    required this.text,
  });
}

Duration? _parseTimestamp(String raw) {
  final clean = raw.trim().replaceAll(',', '.');
  final parts = clean.split(':');
  if (parts.length < 2 || parts.length > 3) return null;

  int h = 0;
  int m = 0;
  double s = 0;
  if (parts.length == 3) {
    h = int.tryParse(parts[0]) ?? 0;
    m = int.tryParse(parts[1]) ?? 0;
    s = double.tryParse(parts[2]) ?? 0;
  } else {
    m = int.tryParse(parts[0]) ?? 0;
    s = double.tryParse(parts[1]) ?? 0;
  }

  final wholeSec = s.floor();
  final ms = ((s - wholeSec) * 1000).round();
  return Duration(hours: h, minutes: m, seconds: wholeSec, milliseconds: ms);
}

List<SubtitleCue> parseSubtitleText(String raw) {
  final normalized = raw
      .replaceAll('\uFEFF', '')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n');
  final blocks = normalized.split(RegExp(r'\n{2,}'));
  final cues = <SubtitleCue>[];
  final htmlTagRegex = RegExp(r'<[^>]+>');

  for (final block in blocks) {
    final lines = block.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    if (lines.isEmpty) continue;
    if (lines.first.startsWith('WEBVTT') || lines.first.startsWith('NOTE')) continue;

    final timeIdx = lines.indexWhere((l) => l.contains('-->'));
    if (timeIdx < 0) continue;

    final timeLine = lines[timeIdx];
    final arrowParts = timeLine.split('-->');
    if (arrowParts.length < 2) continue;

    final start = _parseTimestamp(arrowParts[0]);
    final endRaw = arrowParts[1].trim().split(RegExp(r'\s+')).first;
    final end = _parseTimestamp(endRaw);
    if (start == null || end == null || end <= start) continue;

    final textLines = lines
        .sublist(timeIdx + 1)
        .map((l) => l.replaceAll(htmlTagRegex, '').trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (textLines.isEmpty) continue;

    cues.add(SubtitleCue(start: start, end: end, text: textLines.join('\n')));
  }

  cues.sort((a, b) => a.start.compareTo(b.start));
  return cues;
}

String? activeCueAt(List<SubtitleCue> cues, Duration position, double delaySec) {
  if (cues.isEmpty) return null;
  final shifted = position - Duration(milliseconds: (delaySec * 1000).round());
  if (shifted.isNegative) return null;

  for (final cue in cues) {
    if (shifted >= cue.start && shifted <= cue.end) {
      return cue.text;
    }
    if (cue.start > shifted) break;
  }
  return null;
}

TextStyle resolveSubtitleTextStyle(
  SubtitleStyleSettings style, {
  required double scaleFactor,
  Paint? foreground,
  Color? color,
  List<Shadow>? shadows,
}) {
  final weight = style.isBold ? FontWeight.w700 : FontWeight.w500;
  final size = (style.fontSize * scaleFactor).clamp(10.0, 42.0);
  switch (style.fontFamily) {
    case 'serif':
      return GoogleFonts.merriweather(
        fontSize: size,
        fontWeight: weight,
        color: foreground == null ? color : null,
        foreground: foreground,
        shadows: shadows,
        height: 1.28,
      );
    case 'rounded':
      return GoogleFonts.nunito(
        fontSize: size,
        fontWeight: weight,
        color: foreground == null ? color : null,
        foreground: foreground,
        shadows: shadows,
        height: 1.25,
      );
    case 'mono':
      return GoogleFonts.jetBrainsMono(
        fontSize: size * 0.9,
        fontWeight: weight,
        color: foreground == null ? color : null,
        foreground: foreground,
        shadows: shadows,
        height: 1.28,
      );
    case 'sans':
    default:
      return GoogleFonts.inter(
        fontSize: size,
        fontWeight: weight,
        color: foreground == null ? color : null,
        foreground: foreground,
        shadows: shadows,
        height: 1.25,
      );
  }
}

class StyledSubtitleOverlay extends StatelessWidget {
  final String text;
  final SubtitleStyleSettings style;
  final double maxWidth;
  final bool compact;

  const StyledSubtitleOverlay({
    super.key,
    required this.text,
    required this.style,
    required this.maxWidth,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    if (!style.enabled || text.trim().isEmpty) return const SizedBox.shrink();

    final scale = compact ? 0.72 : 1.0;
    final edgeColor = Color(style.edgeColor);
    final fillColor = Color(style.textColor);
    final bgColor = Color(style.bgColor).withOpacity(style.bgOpacity);

    List<Shadow>? shadows;
    if (style.edgeStyle == 'shadow') {
      shadows = [
        Shadow(
          color: edgeColor.withOpacity(0.92),
          blurRadius: (2.5 + style.edgeWidth * 1.4) * scale,
          offset: Offset(1.5 * scale, 1.8 * scale),
        ),
      ];
    } else if (style.edgeStyle == 'raised') {
      final d = (1.2 + style.edgeWidth * 0.55) * scale;
      shadows = [
        Shadow(color: edgeColor.withOpacity(0.95), offset: Offset(d, d), blurRadius: 1.2),
        Shadow(color: edgeColor.withOpacity(0.65), offset: Offset(d * 1.6, d * 1.6), blurRadius: 2.8),
      ];
    }

    Widget textWidget;
    if (style.edgeStyle == 'outline' && style.edgeWidth > 0.05) {
      final strokePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = style.edgeWidth * 1.6 * scale
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = edgeColor;
      textWidget = Stack(
        alignment: Alignment.center,
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: resolveSubtitleTextStyle(
              style,
              scaleFactor: scale,
              foreground: strokePaint,
            ),
          ),
          Text(
            text,
            textAlign: TextAlign.center,
            style: resolveSubtitleTextStyle(
              style,
              scaleFactor: scale,
              color: fillColor,
            ),
          ),
        ],
      );
    } else {
      textWidget = Text(
        text,
        textAlign: TextAlign.center,
        style: resolveSubtitleTextStyle(
          style,
          scaleFactor: scale,
          color: fillColor,
          shadows: shadows,
        ),
      );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth * 0.9),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: style.bgOpacity > 0.02 ? (compact ? 8 : 12) : 4,
          vertical: style.bgOpacity > 0.02 ? (compact ? 3 : 5) : 2,
        ),
        decoration: BoxDecoration(
          color: style.bgOpacity > 0.02 ? bgColor : Colors.transparent,
          borderRadius: BorderRadius.circular(compact ? 6 : 8),
        ),
        child: textWidget,
      ),
    );
  }
}
