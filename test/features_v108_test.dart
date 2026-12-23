import 'package:flutter_test/flutter_test.dart';
import 'package:cinestream_android/core/profile/profile_customization.dart';
import 'package:cinestream_android/core/watch_party/qr_parser.dart';

void main() {
  group('parseWatchTogetherQr', () {
    test('parses web watch-together hash URL', () {
      final p = parseWatchTogetherQr('https://kawaihost.qzz.io/#/watch-together/CS-AB12');
      expect(p, isNotNull);
      expect(p!.roomCode, 'CS-AB12');
      expect(p.movieSlug, isNull);
    });

    test('parses legacy /xem URL with party query', () {
      final p = parseWatchTogetherQr('https://kawaihost.qzz.io/#/xem/frieren/1/tap-3?party=cs-xy99&pw=1234');
      expect(p, isNotNull);
      expect(p!.roomCode, 'CS-XY99');
      expect(p.movieSlug, 'frieren');
      expect(p.serverIdx, 1);
      expect(p.epSlug, 'tap-3');
      expect(p.password, '1234');
    });

    test('parses cinestream:// deep link and raw room code', () {
      final d = parseWatchTogetherQr('cinestream://watch-together/CS-K7M2');
      expect(d?.roomCode, 'CS-K7M2');

      final r = parseWatchTogetherQr(' cs-99aa ');
      expect(r?.roomCode, 'CS-99AA');

      expect(parseWatchTogetherQr('https://google.com'), isNull);
      expect(parseWatchTogetherQr(''), isNull);
    });
  });

  group('ProfileCustomization & Level', () {
    test('sanitizes invalid fields and round-trips Web JSON schema', () {
      final pc = ProfileCustomization.fromJson({
        'nameEffect': 'invalid-effect',
        'avatarFrame': 'aurora-spin',
        'bannerPreset': 'cyber-tokyo',
        'bannerUrl': 'javascript:alert(1)',
        'customTitle': List.filled(40, 'A').join(),
        'bio': 'Thích xem phim đêm',
        'moodStatus': 'Đang cày Frieren',
        'profileAccent': '#7C5CFF',
        'pinnedBadges': ['first_watch', 'nope', 'binge_10', 'critic', 'curator'],
        'featuredMovies': [
          {'slug': 'frieren', 'name': 'Frieren', 'poster': 'https://img.example/a.jpg', 'year': '2024'},
          {'slug': 'bad', 'name': 'Bad', 'poster': 'data:image/png;base64,xxx'},
        ],
      });

      expect(pc.nameEffect, 'none');
      expect(pc.avatarFrame, 'aurora-spin');
      expect(pc.bannerPreset, 'cyber-tokyo');
      expect(pc.bannerUrl, '');
      expect(pc.customTitle.length, 28);
      expect(pc.profileAccent, '#7c5cff');
      expect(pc.pinnedBadges, ['first_watch', 'binge_10', 'critic']);
      expect(pc.featuredMovies.length, 2);
      expect(pc.featuredMovies[1].poster, '');

      final json = pc.toJson();
      final again = ProfileCustomization.fromJson(json);
      expect(again.avatarFrame, 'aurora-spin');
      expect(again.moodStatus, 'Đang cày Frieren');
    });

    test('computes member level consistently with web', () {
      final lv1 = computeMemberLevel(visits: 0, watchedEps: 0, watchlistCount: 0);
      expect(lv1.level, 1);

      final lv5 = computeMemberLevel(visits: 200, watchedEps: 100, watchlistCount: 50);
      expect(lv5.level, 5);
      expect(lv5.progress, 1.0);
    });
  });
}
