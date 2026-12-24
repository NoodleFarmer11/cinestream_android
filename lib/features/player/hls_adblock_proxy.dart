import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';

const double kKkphimAdWindowStartSec = 14 * 60 + 59; // 899s
const double kKkphimAdWindowEndSec = 15 * 60 + 36; // 936s
const double kKkphimMinEpisodeDurationSec = 16 * 60; // 960s

final RegExp _kkphimHostRe = RegExp(
  r'(?:^|\.)(?:kvp\d+\.com|phim1280\.tv|phimapi\.com|kkphim|streamc\.xyz)$',
  caseSensitive: false,
);

final RegExp _explicitAdPathRe = RegExp(
  r'^/v\d+/[0-9a-f]{16,}/',
  caseSensitive: false,
);

final RegExp _explicitAdKeywordRe = RegExp(
  r'(?:^|/)(?:adjump|ad_?break|ad_?seg(?:ment)?|ads?|adv|advert(?:ising)?|preroll|midroll|postroll|sponsor|quangcao|promo_?ad|commercial)(?:/|_|-|\.)',
  caseSensitive: false,
);

final RegExp _adDomainRe = RegExp(
  r'(?:^|\.)(?:doubleclick\.net|googlesyndication\.com|googleadservices\.com|adservice\.google\.|ads\.)',
  caseSensitive: false,
);

final RegExp _convertDirRe = RegExp(
  r'^convertv\d+/',
  caseSensitive: false,
);

final RegExp _sequentialSegmentRe = RegExp(
  r'^segment_?\d+\.(?:ts|m4s|mp4|aac|png|jpg|jpeg|webp)$',
  caseSensitive: false,
);

final RegExp _extinfRe = RegExp(r'^#EXTINF:\s*([0-9.]+)', caseSensitive: false);
final RegExp _uriAttrRe = RegExp(r'URI="([^"]+)"', caseSensitive: false);
final RegExp _methodNoneRe = RegExp(r'METHOD\s*=\s*NONE', caseSensitive: false);
final RegExp _absHttpRe = RegExp(r'^https?://', caseSensitive: false);

Uri? _safeParseUri(String raw, [String? baseUrl]) {
  try {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (baseUrl != null && baseUrl.isNotEmpty) {
      final base = Uri.parse(baseUrl.trim());
      return base.resolve(trimmed);
    }
    return Uri.parse(trimmed);
  } catch (_) {
    return null;
  }
}

bool isKkphimUrl(String url) {
  if (url.trim().isEmpty) return false;
  final parsed = _safeParseUri(url);
  final host = parsed?.host.toLowerCase() ?? '';
  return host.isNotEmpty && _kkphimHostRe.hasMatch(host);
}

String _getDirPath(String pathname) {
  final idx = pathname.lastIndexOf('/');
  return idx >= 0 ? pathname.substring(0, idx + 1) : '/';
}

String _getBasename(String str) {
  final clean = str.split('?').first.split('#').first;
  final idx = clean.lastIndexOf('/');
  return idx >= 0 ? clean.substring(idx + 1) : clean;
}

class _HlsSegment {
  final String uri;
  final double duration;
  final List<String> lines;
  final bool isAbsoluteUrl;
  final bool isRootPath;
  final bool isConvertDir;
  final String host;
  final String dirKey;
  final bool isExplicitAd;
  final bool isSequentialSegmentName;
  double rawStart = 0;
  double rawEnd = 0;
  String? stripReason;

  _HlsSegment({
    required this.uri,
    required this.duration,
    required this.lines,
    required this.isAbsoluteUrl,
    required this.isRootPath,
    required this.isConvertDir,
    required this.host,
    required this.dirKey,
    required this.isExplicitAd,
    required this.isSequentialSegmentName,
  });
}

class _HlsBlock {
  final List<_HlsSegment> segments = [];
  final List<String> tags = [];
  double totalDuration = 0;
  bool hasKeyNone = false;
  bool hasCueOut;
  String dominantDirKey = '.';

  _HlsBlock({this.hasCueOut = false});

  void computeDominantDirKey() {
    if (segments.isEmpty) {
      dominantDirKey = '.';
      return;
    }
    final counts = <String, int>{};
    for (final seg in segments) {
      counts[seg.dirKey] = (counts[seg.dirKey] ?? 0) + 1;
    }
    var best = segments.first.dirKey;
    var bestCount = 0;
    counts.forEach((k, v) {
      if (v > bestCount) {
        best = k;
        bestCount = v;
      }
    });
    dominantDirKey = best;
  }
}

class HlsRemovedRange {
  final double rawStart;
  final double rawEnd;
  final double duration;
  final String reason;

  const HlsRemovedRange({
    required this.rawStart,
    required this.rawEnd,
    required this.duration,
    required this.reason,
  });
}

class HlsStripResult {
  final String manifest;
  final int removedSegments;
  final double removedDuration;
  final int removedBlocks;
  final int removedByWindowCount;
  final int totalSegments;
  final bool appliedKkphimTrim;
  final List<HlsRemovedRange> removedRanges;

  const HlsStripResult({
    required this.manifest,
    this.removedSegments = 0,
    this.removedDuration = 0,
    this.removedBlocks = 0,
    this.removedByWindowCount = 0,
    this.totalSegments = 0,
    this.appliedKkphimTrim = false,
    this.removedRanges = const [],
  });
}

/// Converts a local playback timestamp (on a possibly trimmed playlist) back into
/// the canonical untrimmed raw media timeline used for cross-client Watch Together™ sync.
double localTimeToCanonicalRawTime(
  double localSec,
  List<HlsRemovedRange> removedRanges,
) {
  var raw = localSec < 0 ? 0.0 : localSec;
  if (removedRanges.isEmpty) return raw;
  final sorted = [...removedRanges]
    ..sort((a, b) => a.rawStart.compareTo(b.rawStart));
  for (final r in sorted) {
    final dur = r.duration > 0 ? r.duration : (r.rawEnd - r.rawStart);
    if (dur > 0 && raw >= r.rawStart - 0.001) {
      raw += dur;
    }
  }
  return raw;
}

/// Converts a canonical untrimmed raw media timestamp into the local player's actual
/// playlist timeline (subtracting removed ranges before rawSec, clamping across cuts).
double canonicalRawTimeToLocalTime(
  double rawSec,
  List<HlsRemovedRange> removedRanges,
) {
  final target = rawSec < 0 ? 0.0 : rawSec;
  if (removedRanges.isEmpty) return target;
  final sorted = [...removedRanges]
    ..sort((a, b) => a.rawStart.compareTo(b.rawStart));
  var removedBefore = 0.0;
  for (final r in sorted) {
    final re = r.rawEnd >= r.rawStart ? r.rawEnd : r.rawStart + r.duration;
    final dur = re - r.rawStart;
    if (dur <= 0) continue;
    if (target <= r.rawStart) break;
    if (target >= re) {
      removedBefore += dur;
    } else {
      removedBefore += target - r.rawStart;
      break;
    }
  }
  final local = target - removedBefore;
  return local < 0 ? 0.0 : local;
}

_HlsSegment _analyzeSegment(
  String uri,
  double duration,
  List<String> lines,
  String playlistUrl,
) {
  final trimmed = uri.trim();
  final isAbsoluteUrl = _absHttpRe.hasMatch(trimmed) || trimmed.startsWith('//');
  final isRootPath = trimmed.startsWith('/') && !trimmed.startsWith('//');
  final isConvertDir = _convertDirRe.hasMatch(trimmed);
  final resolved = _safeParseUri(trimmed, playlistUrl);
  final host = resolved?.host.toLowerCase() ?? '';
  final pathname = resolved?.path ?? trimmed.split('?').first;
  final basename = _getBasename(trimmed);

  String dirKey = '.';
  if (isAbsoluteUrl) {
    dirKey = host.isNotEmpty
        ? '$host${_getDirPath(pathname)}'
        : _getDirPath(trimmed.split('?').first);
  } else if (isRootPath) {
    dirKey = _getDirPath(trimmed.split('?').first);
  } else {
    final clean = trimmed.split('?').first;
    final slashIdx = clean.lastIndexOf('/');
    dirKey = slashIdx >= 0 ? clean.substring(0, slashIdx + 1) : '.';
  }

  final isExplicitAd = _explicitAdPathRe.hasMatch(trimmed) ||
      _explicitAdPathRe.hasMatch(pathname) ||
      _explicitAdKeywordRe.hasMatch(trimmed) ||
      _explicitAdKeywordRe.hasMatch(pathname) ||
      (host.isNotEmpty && _adDomainRe.hasMatch(host));

  final isSequentialSegmentName = _sequentialSegmentRe.hasMatch(basename);

  return _HlsSegment(
    uri: trimmed,
    duration: duration.isFinite && duration > 0 ? duration : 0,
    lines: lines,
    isAbsoluteUrl: isAbsoluteUrl,
    isRootPath: isRootPath,
    isConvertDir: isConvertDir,
    host: host,
    dirKey: dirKey,
    isExplicitAd: isExplicitAd,
    isSequentialSegmentName: isSequentialSegmentName,
  );
}

/// Strips injected SSAI ad blocks AND (for KKPhim streams >= 16m) trims the fixed
/// 14:59–15:36 raw-timeline window from an HLS media playlist (.m3u8).
HlsStripResult stripHlsAds(
  String manifestText, {
  String playlistUrl = '',
  bool forceKkphimWindowTrim = false,
  double trimStartSec = kKkphimAdWindowStartSec,
  double trimEndSec = kKkphimAdWindowEndSec,
}) {
  final isKkphim = forceKkphimWindowTrim || isKkphimUrl(playlistUrl);
  final emptyResult = HlsStripResult(manifest: manifestText);

  if (!manifestText.contains('#EXTM3U')) {
    return emptyResult;
  }

  // Master playlist passthrough
  if (manifestText.contains('#EXT-X-STREAM-INF') &&
      !manifestText.contains('#EXTINF')) {
    return emptyResult;
  }

  final lineBreak = manifestText.contains('\r\n') ? '\r\n' : '\n';
  final rawLines = manifestText.split(RegExp(r'\r?\n'));

  final headerLines = <String>[];
  final footerLines = <String>[];
  final blocks = <_HlsBlock>[];

  var inBody = false;
  var inFooter = false;
  var inCueOut = false;
  _HlsBlock? currentBlock;
  var pendingLines = <String>[];
  double pendingDuration = 0;

  void flushBlock() {
    if (currentBlock != null &&
        (currentBlock!.segments.isNotEmpty || currentBlock!.tags.isNotEmpty)) {
      currentBlock!.computeDominantDirKey();
      blocks.add(currentBlock!);
    }
    currentBlock = null;
  }

  _HlsBlock ensureBlock([bool? cueOut]) {
    final cue = cueOut ?? inCueOut;
    if (currentBlock == null) {
      currentBlock = _HlsBlock(hasCueOut: cue);
    } else if (cue) {
      currentBlock!.hasCueOut = true;
    }
    return currentBlock!;
  }

  for (final raw in rawLines) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) continue;

    if (trimmed.startsWith('#EXT-X-ENDLIST')) {
      inFooter = true;
      inBody = true;
      if (pendingLines.isNotEmpty) {
        ensureBlock().tags.addAll(pendingLines);
        pendingLines = [];
        pendingDuration = 0;
      }
      flushBlock();
      footerLines.add(trimmed);
      continue;
    }

    if (inFooter) {
      footerLines.add(trimmed);
      continue;
    }

    if (trimmed.startsWith('#EXT-X-DISCONTINUITY') &&
        !trimmed.startsWith('#EXT-X-DISCONTINUITY-SEQUENCE')) {
      inBody = true;
      if (pendingLines.isNotEmpty) {
        ensureBlock().tags.addAll(pendingLines);
        pendingLines = [];
        pendingDuration = 0;
      }
      flushBlock();
      continue;
    }

    if (trimmed.startsWith('#EXT-X-CUE-OUT')) {
      inBody = true;
      if (pendingLines.isNotEmpty) {
        ensureBlock().tags.addAll(pendingLines);
        pendingLines = [];
        pendingDuration = 0;
      }
      flushBlock();
      inCueOut = true;
      ensureBlock(true).tags.add(trimmed);
      continue;
    }

    if (trimmed.startsWith('#EXT-X-CUE-IN')) {
      inBody = true;
      currentBlock?.tags.add(trimmed);
      inCueOut = false;
      flushBlock();
      continue;
    }

    if (!inBody) {
      final isSegmentStart =
          trimmed.startsWith('#EXTINF:') || !trimmed.startsWith('#');
      if (isSegmentStart) {
        inBody = true;
      } else {
        headerLines.add(trimmed);
        continue;
      }
    }

    if (trimmed.startsWith('#EXT-X-KEY')) {
      final b = ensureBlock();
      if (_methodNoneRe.hasMatch(trimmed)) {
        b.hasKeyNone = true;
      }
      pendingLines.add(trimmed);
      continue;
    }

    if (trimmed.startsWith('#EXTINF:')) {
      final m = _extinfRe.firstMatch(trimmed);
      pendingDuration = m != null ? (double.tryParse(m.group(1) ?? '') ?? 0) : 0;
      pendingLines.add(trimmed);
      continue;
    }

    if (trimmed.startsWith('#')) {
      pendingLines.add(trimmed);
      continue;
    }

    final segLines = [...pendingLines, trimmed];
    pendingLines = [];
    final seg = _analyzeSegment(trimmed, pendingDuration, segLines, playlistUrl);
    pendingDuration = 0;
    final b = ensureBlock();
    b.segments.add(seg);
    b.totalDuration += seg.duration;
  }

  if (pendingLines.isNotEmpty) {
    if (currentBlock != null) {
      currentBlock!.tags.addAll(pendingLines);
    } else {
      footerLines.addAll(pendingLines);
    }
  }
  flushBlock();

  final segBlocks = blocks.where((b) => b.segments.isNotEmpty).toList();
  final allSegments = <_HlsSegment>[];
  double runningTime = 0;
  for (final b in segBlocks) {
    for (final s in b.segments) {
      s.rawStart = runningTime;
      runningTime += s.duration;
      s.rawEnd = runningTime;
      allSegments.add(s);
    }
  }
  final totalDuration = runningTime;
  final totalSegments = allSegments.length;

  if (totalSegments == 0) {
    return emptyResult;
  }

  final hostCounts = <String, int>{};
  final dirCounts = <String, int>{};
  var relativeCount = 0;

  for (final seg in allSegments) {
    if (seg.host.isNotEmpty) {
      hostCounts[seg.host] = (hostCounts[seg.host] ?? 0) + 1;
    }
    dirCounts[seg.dirKey] = (dirCounts[seg.dirKey] ?? 0) + 1;
    if (!seg.isAbsoluteUrl && !seg.isRootPath) relativeCount++;
  }

  var dominantHost = '';
  var dominantHostCount = 0;
  hostCounts.forEach((h, c) {
    if (c > dominantHostCount) {
      dominantHost = h;
      dominantHostCount = c;
    }
  });
  if (dominantHostCount / totalSegments < 0.6) dominantHost = '';

  var dominantDirKey = '';
  var dominantDirCount = 0;
  dirCounts.forEach((d, c) {
    if (c > dominantDirCount) {
      dominantDirKey = d;
      dominantDirCount = c;
    }
  });
  if (dominantDirCount / totalSegments < 0.6) dominantDirKey = '';

  final dominantIsRelative = relativeCount / totalSegments >= 0.65;

  // Layer 1: Classify SSAI discontinuity ad blocks (preserving convertv7/convertv9 movie chunks)
  final isAdBlock = List<bool>.filled(segBlocks.length, false);
  var removedBlocks = 0;

  for (var i = 0; i < segBlocks.length; i++) {
    final b = segBlocks[i];
    final segCount = b.segments.length;
    if (segCount == 0) continue;
    if (b.totalDuration > 240) continue;
    if (totalDuration > 0 && b.totalDuration / totalDuration > 0.35) continue;

    final explicitAdCount = b.segments.where((s) => s.isExplicitAd).length;
    final allConvert = b.segments.every((s) => s.isConvertDir);

    if (allConvert && !b.hasCueOut && explicitAdCount / segCount < 0.5) {
      continue;
    }

    final rule1CueOut = b.hasCueOut;
    final rule2ExplicitAd = explicitAdCount / segCount >= 0.5;
    final rule3ForeignHost = segBlocks.length > 1 &&
        dominantHost.isNotEmpty &&
        b.segments.every((s) => s.host.isNotEmpty && s.host != dominantHost);
    final rule4RootPathInRelative = segBlocks.length > 1 &&
        dominantIsRelative &&
        b.segments.every((s) => s.isRootPath);
    final rule5KeyNoneForeignSeq = segBlocks.length > 1 &&
        b.hasKeyNone &&
        dominantDirKey.isNotEmpty &&
        b.segments.every(
          (s) =>
              s.dirKey != dominantDirKey &&
              (s.isSequentialSegmentName || s.isRootPath || s.isAbsoluteUrl),
        );

    if (rule1CueOut ||
        rule2ExplicitAd ||
        rule3ForeignHost ||
        rule4RootPathInRelative ||
        rule5KeyNoneForeignSeq) {
      isAdBlock[i] = true;
      removedBlocks++;
      for (final s in b.segments) {
        s.stripReason = 'ssai';
      }
    }
  }

  // Layer 2: Guaranteed KKPhim 14:59–15:36 raw-timeline window trim (no double-cutting)
  final appliedKkphimTrim =
      isKkphim && totalDuration >= kKkphimMinEpisodeDurationSec;
  var removedByWindowCount = 0;

  if (appliedKkphimTrim) {
    for (var i = 0; i < segBlocks.length; i++) {
      if (isAdBlock[i]) continue;
      for (final s in segBlocks[i].segments) {
        if (s.stripReason != null) continue;
        final midpoint = (s.rawStart + s.rawEnd) / 2;
        final overlapStart = s.rawStart > trimStartSec ? s.rawStart : trimStartSec;
        final overlapEnd = s.rawEnd < trimEndSec ? s.rawEnd : trimEndSec;
        final overlap = overlapEnd > overlapStart ? overlapEnd - overlapStart : 0;
        if ((midpoint >= trimStartSec && midpoint <= trimEndSec) ||
            (s.duration > 0 && overlap / s.duration >= 0.5)) {
          s.stripReason = 'kkphim-window';
          removedByWindowCount++;
        }
      }
    }
  }

  var removedSegments = 0;
  double removedDuration = 0;
  final removedRanges = <HlsRemovedRange>[];
  for (final s in allSegments) {
    if (s.stripReason != null) {
      removedSegments++;
      removedDuration += s.duration;
      final reason = s.stripReason!;
      if (removedRanges.isNotEmpty &&
          (s.rawStart - removedRanges.last.rawEnd).abs() < 0.05) {
        final prev = removedRanges.removeLast();
        final newEnd = s.rawEnd;
        removedRanges.add(HlsRemovedRange(
          rawStart: prev.rawStart,
          rawEnd: newEnd,
          duration: (newEnd - prev.rawStart) > 0 ? (newEnd - prev.rawStart) : 0,
          reason: reason == 'kkphim-window' ? 'kkphim-window' : prev.reason,
        ));
      } else {
        final dur = (s.rawEnd - s.rawStart) > 0 ? (s.rawEnd - s.rawStart) : 0.0;
        removedRanges.add(HlsRemovedRange(
          rawStart: s.rawStart,
          rawEnd: s.rawEnd,
          duration: dur,
          reason: reason,
        ));
      }
    }
  }

  if (removedSegments == 0 ||
      removedSegments >= totalSegments ||
      (totalDuration > 0 && removedDuration / totalDuration > 0.35)) {
    return HlsStripResult(
      manifest: manifestText,
      totalSegments: totalSegments,
      appliedKkphimTrim: false,
    );
  }

  final out = <String>[...headerLines];
  _HlsSegment? prevKeptSeg;
  var prevKeptBlockIdx = -1;
  var skippedAny = false;
  var skippedWindowTrim = false;

  for (var i = 0; i < segBlocks.length; i++) {
    final b = segBlocks[i];
    for (var j = 0; j < b.segments.length; j++) {
      final seg = b.segments[j];
      if (seg.stripReason != null) {
        skippedAny = true;
        if (seg.stripReason == 'kkphim-window') skippedWindowTrim = true;
        continue;
      }

      if (prevKeptSeg != null) {
        final crossedBlockBoundary = prevKeptBlockIdx != i;
        if (!skippedAny) {
          if (crossedBlockBoundary) {
            out.add('#EXT-X-DISCONTINUITY');
          }
        } else {
          if (skippedWindowTrim || prevKeptSeg.dirKey != seg.dirKey) {
            out.add('#EXT-X-DISCONTINUITY');
          }
        }
      }

      out.addAll(seg.lines);
      prevKeptSeg = seg;
      prevKeptBlockIdx = i;
      skippedAny = false;
      skippedWindowTrim = false;
    }

    if (!isAdBlock[i] && b.tags.isNotEmpty) {
      for (final tag in b.tags) {
        if (!tag.startsWith('#EXT-X-CUE-')) out.add(tag);
      }
    }
  }

  out.addAll(footerLines);

  return HlsStripResult(
    manifest: out.join(lineBreak) + (manifestText.endsWith('\n') ? lineBreak : ''),
    removedSegments: removedSegments,
    removedDuration: removedDuration,
    removedBlocks: removedBlocks,
    removedByWindowCount: removedByWindowCount,
    totalSegments: totalSegments,
    appliedKkphimTrim: appliedKkphimTrim,
    removedRanges: removedRanges,
  );
}

/// Resolves all relative segment and attribute URIs in an HLS playlist to absolute URLs
/// so ExoPlayer downloads media chunks directly from the upstream CDN at full speed.
String rewritePlaylistUrlsToAbsolute(String manifestText, String playlistUrl) {
  final lineBreak = manifestText.contains('\r\n') ? '\r\n' : '\n';
  final lines = manifestText.split(RegExp(r'\r?\n'));
  final mapped = lines.map((line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return line;
    if (trimmed.startsWith('#')) {
      return trimmed.replaceAllMapped(_uriAttrRe, (m) {
        final rel = m.group(1) ?? '';
        final abs = _safeParseUri(rel, playlistUrl);
        return abs != null ? 'URI="$abs"' : m.group(0)!;
      });
    }
    final abs = _safeParseUri(trimmed, playlistUrl);
    return abs != null ? abs.toString() : trimmed;
  });
  return mapped.join(lineBreak);
}

/// Lightweight loopback HTTP server that proxies ONLY `.m3u8` text playlists so
/// ExoPlayer receives ad-stripped & KKPhim-trimmed manifests while downloading
/// `.ts`/`.m4s` media segments directly from the CDN.
class HlsAdBlockProxy {
  static const String _ua =
      'Mozilla/5.0 (Linux; Android 13; Mobile) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 15),
      responseType: ResponseType.plain,
      headers: const {'User-Agent': _ua, 'Accept': '*/*'},
    ),
  );

  HttpServer? _server;
  int? _port;
  final Map<String, bool> _trimmedByUpstreamUrl = {};
  final Map<String, int> _removedSegmentsByUpstreamUrl = {};
  final Map<String, List<HlsRemovedRange>> _removedRangesByUpstreamUrl = {};

  Future<void> _ensureStarted() async {
    if (_server != null) return;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    _port = server.port;
    server.listen(
      _handleRequest,
      onError: (_) {},
      cancelOnError: false,
    );
  }

  bool wasTrimmed(String upstreamUrl) =>
      _trimmedByUpstreamUrl[upstreamUrl] == true;

  int removedCount(String upstreamUrl) =>
      _removedSegmentsByUpstreamUrl[upstreamUrl] ?? 0;

  List<HlsRemovedRange> removedRanges(String upstreamUrl) =>
      _removedRangesByUpstreamUrl[upstreamUrl] ?? const [];

  Future<String> buildProxyUrl(
    String upstreamUrl, {
    bool forceKkphimWindowTrim = false,
  }) async {
    await _ensureStarted();
    final port = _port!;
    final encoded = Uri.encodeQueryComponent(upstreamUrl);
    final kkFlag = forceKkphimWindowTrim ? '1' : '0';
    return 'http://127.0.0.1:$port/playlist.m3u8?u=$encoded&kk=$kkFlag&r=$encoded';
  }

  String _rewriteMasterPlaylist(
    String manifestText,
    String resolvedMasterUrl,
    bool forceKkphim,
    String rootKey,
  ) {
    final port = _port!;
    final kkFlag = forceKkphim ? '1' : '0';
    final rootEnc = Uri.encodeQueryComponent(rootKey);
    final lineBreak = manifestText.contains('\r\n') ? '\r\n' : '\n';
    final lines = manifestText.split(RegExp(r'\r?\n'));
    var nextLineIsVariant = false;

    final out = lines.map((raw) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return raw;

      if (trimmed.startsWith('#EXT-X-STREAM-INF')) {
        nextLineIsVariant = true;
        return trimmed;
      }

      if (trimmed.startsWith('#')) {
        return trimmed.replaceAllMapped(_uriAttrRe, (m) {
          final rel = m.group(1) ?? '';
          final abs = _safeParseUri(rel, resolvedMasterUrl);
          if (abs == null) return m.group(0)!;
          final absStr = abs.toString();
          if (absStr.toLowerCase().contains('.m3u8') ||
              trimmed.startsWith('#EXT-X-MEDIA')) {
            final enc = Uri.encodeQueryComponent(absStr);
            return 'URI="http://127.0.0.1:$port/playlist.m3u8?u=$enc&kk=$kkFlag&r=$rootEnc"';
          }
          return 'URI="$absStr"';
        });
      }

      final abs = _safeParseUri(trimmed, resolvedMasterUrl);
      final absStr = abs?.toString() ?? trimmed;
      if (nextLineIsVariant || absStr.toLowerCase().contains('.m3u8')) {
        nextLineIsVariant = false;
        final enc = Uri.encodeQueryComponent(absStr);
        return 'http://127.0.0.1:$port/playlist.m3u8?u=$enc&kk=$kkFlag&r=$rootEnc';
      }
      return absStr;
    });

    return out.join(lineBreak);
  }

  Future<void> _handleRequest(HttpRequest req) async {
    try {
      final target = req.uri.queryParameters['u'] ?? '';
      final forceKk = req.uri.queryParameters['kk'] == '1';
      final rootKey = (req.uri.queryParameters['r'] ?? '').isNotEmpty
          ? req.uri.queryParameters['r']!
          : target;
      if (target.isEmpty) {
        req.response.statusCode = HttpStatus.badRequest;
        req.response.write('Missing upstream URL');
        await req.response.close();
        return;
      }

      final res = await _dio.get<String>(target);
      final rawText = res.data ?? '';
      final resolvedUrl = res.realUri.toString().isNotEmpty
          ? res.realUri.toString()
          : target;

      if (!rawText.contains('#EXTM3U')) {
        req.response.statusCode = HttpStatus.badGateway;
        req.response.write('Invalid HLS playlist');
        await req.response.close();
        return;
      }

      String output;
      if (rawText.contains('#EXT-X-STREAM-INF') &&
          !rawText.contains('#EXTINF')) {
        output = _rewriteMasterPlaylist(rawText, resolvedUrl, forceKk, rootKey);
      } else {
        final cleaned = stripHlsAds(
          rawText,
          playlistUrl: resolvedUrl,
          forceKkphimWindowTrim: forceKk,
        );
        final trimmedWindow =
            cleaned.appliedKkphimTrim && cleaned.removedSegments > 0;
        for (final key in {rootKey, target, resolvedUrl}) {
          _trimmedByUpstreamUrl[key] = trimmedWindow;
          _removedSegmentsByUpstreamUrl[key] = cleaned.removedSegments;
          _removedRangesByUpstreamUrl[key] = cleaned.removedRanges;
        }
        output = rewritePlaylistUrlsToAbsolute(cleaned.manifest, resolvedUrl);
      }

      req.response.statusCode = HttpStatus.ok;
      req.response.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/vnd.apple.mpegurl; charset=utf-8',
      );
      req.response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      req.response.add(utf8.encode(output));
      await req.response.close();
    } catch (e) {
      try {
        req.response.statusCode = HttpStatus.badGateway;
        req.response.write('Proxy fetch error');
        await req.response.close();
      } catch (_) {}
    }
  }

  Future<void> dispose() async {
    final s = _server;
    _server = null;
    _port = null;
    _dio.close(force: true);
    if (s != null) {
      try {
        await s.close(force: true);
      } catch (_) {}
    }
  }
}
