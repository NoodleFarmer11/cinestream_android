import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cinestream_android/core/watch_party/qr_parser.dart';
import 'package:cinestream_android/core/watch_party/watch_together_service.dart';

void main() {
  test('normalizeWatchRoomCode matches Web normalization', () {
    expect(normalizeWatchRoomCode(' cs-ab12! '), 'CS-AB12');
    expect(normalizeWatchRoomCode('room_99?'), 'ROOM99');
  });

  test('hashWatchRoomPassword matches canonical SHA-256 hex of CLEANROOM:password', () {
    final expected = sha256.convert(utf8.encode('CS-AB12:secret99')).toString();
    expect(hashWatchRoomPassword(' cs-ab12 ', 'secret99'), expected);
    expect(hashWatchRoomPassword('CS-AB12', ''), '');
  });

  test('buildWatchTogetherShareUrl includes party query parameter', () {
    final url = buildWatchTogetherShareUrl(
      movieSlug: 'frieren',
      serverIdx: 1,
      epSlug: 'tap-5',
      roomCode: 'cs-xy89',
    );
    expect(url, contains('/#/xem/frieren/1/tap-5?party=CS-XY89'));
  });

  test('parseWatchTogetherQr parses web links, deep links, and raw room codes', () {
    final wt = parseWatchTogetherQr('https://kawaihost.qzz.io/#/watch-together/cs-ab12');
    expect(wt?.roomCode, 'CS-AB12');

    final xem = parseWatchTogetherQr('https://kawaihost.qzz.io/#/xem/frieren/1/tap-5?party=CS-XY89&pw=1234');
    expect(xem?.roomCode, 'CS-XY89');
    expect(xem?.movieSlug, 'frieren');
    expect(xem?.serverIdx, 1);
    expect(xem?.epSlug, 'tap-5');
    expect(xem?.password, '1234');

    final deep = parseWatchTogetherQr('cinestream://watch-together/CS-DEEP');
    expect(deep?.roomCode, 'CS-DEEP');

    final raw = parseWatchTogetherQr('cs-99zz');
    expect(raw?.roomCode, 'CS-99ZZ');
  });
}
