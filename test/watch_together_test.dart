import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
