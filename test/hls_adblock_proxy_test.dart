import 'package:flutter_test/flutter_test.dart';
import 'package:cinestream_android/core/ota/ota_updater.dart';
import 'package:cinestream_android/features/player/hls_adblock_proxy.dart';

void main() {
  group('stripHlsAds', () {
    test('removes SSAI discontinuity ad block while keeping convertv7 segments', () {
      const playlist = '''
#EXTM3U
#EXT-X-VERSION:3
#EXT-X-TARGETDURATION:6
#EXTINF:5.0,
convertv7/seg_000.ts
#EXTINF:5.0,
convertv7/seg_001.ts
#EXT-X-DISCONTINUITY
#EXT-X-KEY:METHOD=NONE
#EXTINF:5.0,
/v4/0123456789abcdef0123/segment_0.ts
#EXTINF:5.0,
/v4/0123456789abcdef0123/segment_1.ts
#EXT-X-DISCONTINUITY
#EXTINF:5.0,
convertv7/seg_002.ts
#EXTINF:5.0,
convertv7/seg_003.ts
#EXT-X-ENDLIST
''';
      final res = stripHlsAds(playlist, playlistUrl: 'https://s1.phim1280.tv/hls/index.m3u8');
      expect(res.removedBlocks, 1);
      expect(res.removedSegments, 2);
      expect(res.manifest, contains('convertv7/seg_000.ts'));
      expect(res.manifest, contains('convertv7/seg_003.ts'));
      expect(res.manifest, isNot(contains('0123456789abcdef0123')));
    });

    test('trims KKPhim 14:59–15:36 window for episodes >= 16 minutes', () {
      final sb = StringBuffer()
        ..writeln('#EXTM3U')
        ..writeln('#EXT-X-VERSION:3')
        ..writeln('#EXT-X-TARGETDURATION:10');
      // 120 segments * 10s = 1200s (20 minutes)
      for (var i = 0; i < 120; i++) {
        sb.writeln('#EXTINF:10.0,');
        sb.writeln('convertv7/seg_${i.toString().padLeft(3, '0')}.ts');
      }
      sb.writeln('#EXT-X-ENDLIST');

      final res = stripHlsAds(
        sb.toString(),
        playlistUrl: 'https://s2.phim1280.tv/ep1/index.m3u8',
        forceKkphimWindowTrim: true,
      );
      expect(res.appliedKkphimTrim, isTrue);
      expect(res.removedByWindowCount, greaterThanOrEqualTo(3));
      // Segment 90 covers 900s..910s (inside 899s..936s)
      expect(res.manifest, isNot(contains('seg_090.ts')));
      expect(res.manifest, isNot(contains('seg_091.ts')));
      expect(res.manifest, isNot(contains('seg_092.ts')));
      // Adjacent kept movie chunks remain
      expect(res.manifest, contains('seg_088.ts'));
      expect(res.manifest, contains('seg_095.ts'));
      expect(res.manifest, contains('#EXT-X-DISCONTINUITY'));
    });

    test('does not trim episodes shorter than 16 minutes', () {
      final sb = StringBuffer()
        ..writeln('#EXTM3U')
        ..writeln('#EXT-X-VERSION:3')
        ..writeln('#EXT-X-TARGETDURATION:10');
      // 92 segments * 10s = 920s (~15:20 < 16m)
      for (var i = 0; i < 92; i++) {
        sb.writeln('#EXTINF:10.0,');
        sb.writeln('convertv7/seg_${i.toString().padLeft(3, '0')}.ts');
      }
      sb.writeln('#EXT-X-ENDLIST');

      final res = stripHlsAds(
        sb.toString(),
        playlistUrl: 'https://s2.phim1280.tv/short/index.m3u8',
        forceKkphimWindowTrim: true,
      );
      expect(res.appliedKkphimTrim, isFalse);
      expect(res.removedSegments, 0);
      expect(res.manifest, contains('seg_090.ts'));
    });
  });

  group('rewritePlaylistUrlsToAbsolute', () {
    test('resolves relative segment and key URIs', () {
      const playlist = '''
#EXTM3U
#EXT-X-KEY:METHOD=AES-128,URI="keys/enc.key"
#EXTINF:6.0,
convertv7/seg_000.ts
''';
      final abs = rewritePlaylistUrlsToAbsolute(
        playlist,
        'https://cdn.example.com/movie/ep1/index.m3u8',
      );
      expect(abs, contains('URI="https://cdn.example.com/movie/ep1/keys/enc.key"'));
      expect(abs, contains('https://cdn.example.com/movie/ep1/convertv7/seg_000.ts'));
    });
  });

  group('isNewerSemver', () {
    test('compares release tags accurately', () {
      expect(isNewerSemver('v1.0.5', '1.0.4'), isTrue);
      expect(isNewerSemver('v1.0.5', '1.0.5'), isFalse);
      expect(isNewerSemver('1.0.4', '1.0.5'), isFalse);
      expect(isNewerSemver('v1.1.0', '1.0.9+5'), isTrue);
    });
  });
}
