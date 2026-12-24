import 'dart:convert';
import 'dart:io';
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

  group('canonical timeline conversion & master proxy tracking', () {
    test('stripHlsAds emits merged removedRanges matching Web conversion helpers', () {
      final sb = StringBuffer()
        ..writeln('#EXTM3U')
        ..writeln('#EXT-X-VERSION:3')
        ..writeln('#EXT-X-TARGETDURATION:10');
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
      expect(res.removedRanges.length, 1);
      final r = res.removedRanges.first;
      expect(r.rawStart, 900);
      expect(r.rawEnd, 940);
      expect(r.duration, 40);

      // Before cut
      expect(localTimeToCanonicalRawTime(600, res.removedRanges), 600);
      expect(canonicalRawTimeToLocalTime(600, res.removedRanges), 600);

      // Inside cut
      expect(canonicalRawTimeToLocalTime(920, res.removedRanges), 900);

      // After cut
      expect(localTimeToCanonicalRawTime(920, res.removedRanges), 960);
      expect(canonicalRawTimeToLocalTime(960, res.removedRanges), 920);

      // Multi-range
      const multi = [
        HlsRemovedRange(rawStart: 100, rawEnd: 120, duration: 20, reason: 'ssai'),
        HlsRemovedRange(rawStart: 900, rawEnd: 937, duration: 37, reason: 'kkphim-window'),
      ];
      expect(localTimeToCanonicalRawTime(943, multi), 1000);
      expect(canonicalRawTimeToLocalTime(1000, multi), 943);
    });

    test('HlsAdBlockProxy tracks wasTrimmed and removedRanges under root master URL', () async {
      final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final variantSb = StringBuffer()
        ..writeln('#EXTM3U')
        ..writeln('#EXT-X-VERSION:3')
        ..writeln('#EXT-X-TARGETDURATION:10');
      for (var i = 0; i < 120; i++) {
        variantSb.writeln('#EXTINF:10.0,');
        variantSb.writeln('convertv7/seg_${i.toString().padLeft(3, '0')}.ts');
      }
      variantSb.writeln('#EXT-X-ENDLIST');
      final variantText = variantSb.toString();

      final masterUrl = 'http://127.0.0.1:${upstream.port}/master.m3u8';
      upstream.listen((req) {
        req.response.headers.contentType =
            ContentType('application', 'vnd.apple.mpegurl', charset: 'utf-8');
        if (req.uri.path == '/master.m3u8') {
          req.response.write(
            '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1500000\n720p/index.m3u8\n',
          );
        } else {
          req.response.write(variantText);
        }
        req.response.close();
      });

      final proxy = HlsAdBlockProxy();
      final client = HttpClient();
      try {
        final proxyMasterUrl = await proxy.buildProxyUrl(
          masterUrl,
          forceKkphimWindowTrim: true,
        );
        final masterReq = await client.getUrl(Uri.parse(proxyMasterUrl));
        final masterRes = await masterReq.close();
        final masterBody = await utf8.decoder.bind(masterRes).join();
        final variantProxyLine = masterBody
            .split(RegExp(r'\r?\n'))
            .firstWhere((l) => l.startsWith('http://127.0.0.1:'));

        final variantReq = await client.getUrl(Uri.parse(variantProxyLine));
        final variantRes = await variantReq.close();
        await variantRes.drain<void>();

        expect(proxy.wasTrimmed(masterUrl), isTrue);
        expect(proxy.removedRanges(masterUrl), isNotEmpty);
        expect(proxy.removedRanges(masterUrl).first.rawStart, 900);
        expect(proxy.removedRanges(masterUrl).first.duration, 40);
      } finally {
        client.close(force: true);
        await proxy.dispose();
        await upstream.close(force: true);
      }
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
