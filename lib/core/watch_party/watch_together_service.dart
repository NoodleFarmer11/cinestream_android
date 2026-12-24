import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:crypto/crypto.dart';
import '../config/env.dart';

/// Canonical room code normalizer matching CineStream Web (`js/watch-party.js`).
String normalizeWatchRoomCode(String raw) {
  final cleaned = raw.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9-]'), '');
  return cleaned.length > 20 ? cleaned.substring(0, 20) : cleaned;
}

String generateWatchRoomCode() {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final rng = math.Random();
  final buf = StringBuffer('CS-');
  for (var i = 0; i < 4; i++) {
    buf.write(chars[rng.nextInt(chars.length)]);
  }
  return buf.toString();
}

/// Canonical cross-platform password hash: lowercase SHA-256 hex of `${cleanRoom}:${password}`.
String hashWatchRoomPassword(String roomCode, String password) {
  final cleanRoom = normalizeWatchRoomCode(roomCode);
  if (cleanRoom.isEmpty || password.isEmpty) return '';
  final bytes = utf8.encode('$cleanRoom:$password');
  return sha256.convert(bytes).toString().toLowerCase();
}

String buildWatchTogetherShareUrl({
  required String movieSlug,
  int serverIdx = 0,
  String epSlug = '',
  required String roomCode,
}) {
  final clean = normalizeWatchRoomCode(roomCode);
  final s = Uri.encodeComponent(movieSlug);
  final ep = Uri.encodeComponent(epSlug);
  final base = '${Env.siteUrl.replaceAll(RegExp(r'/+$'), '')}/#/xem/$s/$serverIdx/$ep';
  return clean.isNotEmpty ? '$base?party=${Uri.encodeComponent(clean)}' : base;
}

String _realtimeWsUrl() {
  final wsBase = Env.supabaseUrl.replaceFirst(RegExp(r'^http', caseSensitive: false), 'ws');
  return '$wsBase/realtime/v1/websocket?apikey=${Uri.encodeComponent(Env.supabasePublishableKey)}&vsn=1.0.0';
}

class WatchRoomInfo {
  final String roomId;
  final String hostName;
  final String movieSlug;
  final String movieTitle;
  final String epSlug;
  final String epName;
  final int serverIdx;
  final String poster;
  final bool hasPassword;
  final bool isPublic;
  final int count;
  final DateTime lastSeen;

  const WatchRoomInfo({
    required this.roomId,
    required this.hostName,
    required this.movieSlug,
    required this.movieTitle,
    required this.epSlug,
    required this.epName,
    required this.serverIdx,
    required this.poster,
    required this.hasPassword,
    required this.isPublic,
    required this.count,
    required this.lastSeen,
  });

  factory WatchRoomInfo.fromPayload(Map<String, dynamic> d) => WatchRoomInfo(
        roomId: normalizeWatchRoomCode(d['roomId']?.toString() ?? d['roomCode']?.toString() ?? ''),
        hostName: (d['hostName']?.toString() ?? 'Host').trim(),
        movieSlug: d['movieSlug']?.toString() ?? '',
        movieTitle: (d['movieTitle']?.toString() ?? 'Đang chiếu').trim(),
        epSlug: d['epSlug']?.toString() ?? '',
        epName: d['epName']?.toString() ?? '1',
        serverIdx: int.tryParse(d['serverIdx']?.toString() ?? '') ?? 0,
        poster: d['poster']?.toString() ?? '',
        hasPassword: d['hasPassword'] == true,
        isPublic: d['isPublic'] != false,
        count: math.max(1, int.tryParse(d['count']?.toString() ?? '') ?? 1),
        lastSeen: DateTime.now(),
      );
}

class WatchPartyMember {
  final String id;
  final String name;
  final bool isHost;
  final DateTime lastSeen;

  const WatchPartyMember({
    required this.id,
    required this.name,
    required this.isHost,
    required this.lastSeen,
  });
}

class WatchPartyChatMsg {
  final String senderName;
  final String text;
  final bool isSelf;
  final bool isSystem;
  final DateTime ts;

  const WatchPartyChatMsg({
    required this.senderName,
    required this.text,
    this.isSelf = false,
    this.isSystem = false,
    required this.ts,
  });
}

/// Public lobby listener for Home "Watch Together™" active rooms list.
class WatchLobbyService {
  static const String _topic = 'realtime:watchparty:lobby';
  WebSocket? _ws;
  Timer? _heartbeat;
  Timer? _prune;
  int _ref = 1;
  bool _destroyed = false;
  final Map<String, WatchRoomInfo> _rooms = {};
  final void Function(List<WatchRoomInfo> rooms)? onRoomsUpdate;

  WatchLobbyService({this.onRoomsUpdate}) {
    _connect();
  }

  void _emit() {
    final cutoff = DateTime.now().subtract(const Duration(seconds: 32));
    _rooms.removeWhere((_, r) => r.lastSeen.isBefore(cutoff));
    final list = _rooms.values.where((r) => r.isPublic).toList()
      ..sort((a, b) => b.count.compareTo(a.count));
    onRoomsUpdate?.call(list);
  }

  void _send(String event, Map<String, dynamic> payload, [String topic = _topic]) {
    final ws = _ws;
    if (ws == null || ws.readyState != WebSocket.open) return;
    _ref += 1;
    ws.add(jsonEncode({
      'topic': topic,
      'event': event,
      'payload': payload,
      'ref': '$_ref',
    }));
  }

  Future<void> _connect() async {
    if (_destroyed) return;
    try {
      _ws = await WebSocket.connect(_realtimeWsUrl());
      if (_destroyed) {
        await _ws?.close();
        return;
      }
      _send('phx_join', {
        'config': {
          'broadcast': {'self': false, 'ack': false},
          'presence': {'key': ''},
        },
      });
      _heartbeat = Timer.periodic(
        const Duration(seconds: 25),
        (_) => _send('heartbeat', {}, 'phoenix'),
      );
      _prune = Timer.periodic(const Duration(seconds: 10), (_) => _emit());
      _ws!.listen(
        (raw) {
          if (_destroyed) return;
          Map<String, dynamic>? msg;
          try {
            msg = jsonDecode(raw.toString()) as Map<String, dynamic>;
          } catch (_) {
            return;
          }
          if (msg['event'] == 'broadcast') {
            final payload = msg['payload'] as Map<String, dynamic>?;
            final inner = payload?['event']?.toString();
            final data = payload?['payload'] as Map<String, dynamic>?;
            if (data == null) return;
            final code = normalizeWatchRoomCode(
              data['roomId']?.toString() ?? data['roomCode']?.toString() ?? '',
            );
            if (code.isEmpty) return;
            if (inner == 'room_beacon') {
              _rooms[code] = WatchRoomInfo.fromPayload(data);
              _emit();
            } else if (inner == 'room_closed') {
              _rooms.remove(code);
              _emit();
            }
          }
        },
        onError: (_) {},
        onDone: () {
          _heartbeat?.cancel();
          _prune?.cancel();
        },
      );
    } catch (_) {
      // silent offline fallback
    }
  }

  void dispose() {
    _destroyed = true;
    _heartbeat?.cancel();
    _prune?.cancel();
    _ws?.close();
    _ws = null;
  }
}

/// Resolve an active room by code over the lobby channel.
Future<WatchRoomInfo?> lookupWatchRoom(String rawCode,
    {Duration timeout = const Duration(milliseconds: 3400)}) async {
  final code = normalizeWatchRoomCode(rawCode);
  if (code.isEmpty) return null;
  final completer = Completer<WatchRoomInfo?>();
  WebSocket? ws;
  Timer? timer;
  void done(WatchRoomInfo? info) {
    if (!completer.isCompleted) completer.complete(info);
    timer?.cancel();
    ws?.close();
  }

  timer = Timer(timeout, () => done(null));
  try {
    ws = await WebSocket.connect(_realtimeWsUrl());
    const topic = 'realtime:watchparty:lobby';
    ws.add(jsonEncode({
      'topic': topic,
      'event': 'phx_join',
      'payload': {
        'config': {
          'broadcast': {'self': false, 'ack': false},
          'presence': {'key': ''},
        },
      },
      'ref': '1',
    }));
    ws.listen((raw) {
      Map<String, dynamic>? msg;
      try {
        msg = jsonDecode(raw.toString()) as Map<String, dynamic>;
      } catch (_) {
        return;
      }
      if (msg['event'] == 'phx_reply' &&
          msg['topic'] == topic &&
          msg['payload']?['status'] == 'ok') {
        ws?.add(jsonEncode({
          'topic': topic,
          'event': 'broadcast',
          'payload': {
            'type': 'broadcast',
            'event': 'room_ping',
            'payload': {'roomId': code},
          },
          'ref': '2',
        }));
      } else if (msg['event'] == 'broadcast' &&
          msg['payload']?['event'] == 'room_beacon') {
        final d = msg['payload']?['payload'] as Map<String, dynamic>?;
        if (d != null &&
            normalizeWatchRoomCode(d['roomId']?.toString() ?? '') == code) {
          done(WatchRoomInfo.fromPayload(d));
        }
      }
    }, onError: (_) => done(null));
  } catch (_) {
    done(null);
  }
  return completer.future;
}

class WatchPlaybackState {
  final double time;
  final double rawTime;
  final bool isPlaying;
  final double rate;

  const WatchPlaybackState({
    required this.time,
    required this.rawTime,
    required this.isPlaying,
    this.rate = 1.0,
  });
}

class WatchRemoteSyncEvent {
  final String action;
  final double? time;
  final double? rawTime;
  final double rate;
  final bool? isPlaying;
  final DateTime receivedAt;

  const WatchRemoteSyncEvent({
    required this.action,
    this.time,
    this.rawTime,
    this.rate = 1.0,
    this.isPlaying,
    required this.receivedAt,
  });
}

class WatchTogetherController {
  final String roomId;
  final bool isHost;
  final String userName;
  final String movieSlug;
  final String movieTitle;
  final String epSlug;
  final String epName;
  final int serverIdx;
  final String poster;
  final String passwordHash;
  final bool isPublic;

  final void Function(String status)? onStatusChange;
  final void Function(List<WatchPartyMember> members)? onMembersChange;
  final void Function(String type, String name, int count)? onMemberEvent;
  final void Function(bool ok)? onAuthResult;
  final void Function(WatchRemoteSyncEvent event)? onRemoteSync;
  final WatchPlaybackState? Function()? getPlaybackState;
  final void Function(WatchPartyChatMsg msg)? onChat;
  final void Function(String kind, String senderName)? onReaction;
  final void Function(int seconds)? onCountdown;

  late final String _clientId;
  late final String _topic;
  static const String _lobbyTopic = 'realtime:watchparty:lobby';
  WebSocket? _ws;
  Timer? _heartbeat;
  Timer? _announce;
  Timer? _lobbyBeacon;
  int _ref = 1;
  bool _destroyed = false;
  bool _joined = false;
  bool _lobbyJoined = false;
  late bool _authorized;
  DateTime _suppressUntil = DateTime.fromMillisecondsSinceEpoch(0);
  final Map<String, WatchPartyMember> _members = {};

  WatchTogetherController({
    required String roomId,
    required this.isHost,
    required this.userName,
    this.movieSlug = '',
    this.movieTitle = '',
    this.epSlug = '',
    this.epName = '1',
    this.serverIdx = 0,
    this.poster = '',
    this.passwordHash = '',
    this.isPublic = true,
    this.onStatusChange,
    this.onMembersChange,
    this.onMemberEvent,
    this.onAuthResult,
    this.onRemoteSync,
    this.getPlaybackState,
    this.onChat,
    this.onReaction,
    this.onCountdown,
  })  : roomId = normalizeWatchRoomCode(roomId),
        _clientId = 'a_${math.Random().nextInt(99999999).toRadixString(36)}' {
    _topic = 'realtime:watchparty:${this.roomId}';
    _authorized = isHost || passwordHash.isEmpty;
    _connect();
  }

  bool get canBroadcastLocal =>
      _joined && _authorized && DateTime.now().isAfter(_suppressUntil);

  void _emitMembers() {
    final cutoff = DateTime.now().subtract(const Duration(seconds: 45));
    final expired = _members.entries
        .where((e) => e.key != _clientId && e.value.lastSeen.isBefore(cutoff))
        .toList();
    for (final e in expired) {
      _members.remove(e.key);
      onMemberEvent?.call('leave', e.value.name, _members.length);
    }
    onMembersChange?.call(_members.values.toList());
  }

  void _sendFrame(String event, Map<String, dynamic> payload,
      [String? targetTopic]) {
    final ws = _ws;
    if (ws == null || ws.readyState != WebSocket.open) return;
    _ref += 1;
    ws.add(jsonEncode({
      'topic': targetTopic ?? _topic,
      'event': event,
      'payload': payload,
      'ref': '$_ref',
    }));
  }

  void _broadcast(String event, Map<String, dynamic> payload,
      [String? targetTopic]) {
    final t = targetTopic ?? _topic;
    if (t == _topic && !_joined) return;
    if (t == _lobbyTopic && !_lobbyJoined) return;
    _sendFrame(
      'broadcast',
      {
        'type': 'broadcast',
        'event': event,
        'payload': {
          ...payload,
          'senderId': _clientId,
          'senderName': userName,
          'ts': DateTime.now().millisecondsSinceEpoch,
        },
      },
      t,
    );
  }

  void _sendHostPlaybackSync([String targetId = '']) {
    if (!isHost || !_joined || _destroyed) return;
    final st = getPlaybackState?.call();
    if (st == null) return;
    _broadcast('sync', {
      'action': st.isPlaying ? 'play' : 'pause',
      'time': st.time,
      'rawTime': st.rawTime,
      'timeline': 'canonical-v1',
      'rate': st.rate,
      'isPlaying': st.isPlaying,
      if (targetId.isNotEmpty) 'targetId': targetId,
    });
  }

  void _sendLobbyBeacon() {
    if (!isHost || !_lobbyJoined || _destroyed) return;
    _broadcast(
      'room_beacon',
      {
        'roomId': roomId,
        'hostName': userName,
        'movieSlug': movieSlug,
        'movieTitle': movieTitle,
        'epSlug': epSlug,
        'epName': epName,
        'serverIdx': serverIdx,
        'poster': poster,
        'hasPassword': passwordHash.isNotEmpty,
        'isPublic': isPublic,
        'count': math.max(1, _members.length),
      },
      _lobbyTopic,
    );
  }

  Future<void> _connect() async {
    onStatusChange?.call('connecting');
    try {
      _ws = await WebSocket.connect(_realtimeWsUrl());
      if (_destroyed) {
        await _ws?.close();
        return;
      }
      _sendFrame('phx_join', {
        'config': {
          'broadcast': {'self': false, 'ack': false},
          'presence': {'key': ''},
        },
      });
      if (isHost) {
        _sendFrame(
          'phx_join',
          {
            'config': {
              'broadcast': {'self': false, 'ack': false},
              'presence': {'key': ''},
            },
          },
          _lobbyTopic,
        );
      }
      _heartbeat = Timer.periodic(
        const Duration(seconds: 25),
        (_) => _sendFrame('heartbeat', {}, 'phoenix'),
      );
      _ws!.listen(
        _handleMessage,
        onError: (_) {
          if (!_destroyed) onStatusChange?.call('error');
        },
        onDone: () {
          _joined = false;
          _lobbyJoined = false;
          _heartbeat?.cancel();
          _announce?.cancel();
          _lobbyBeacon?.cancel();
          if (!_destroyed) onStatusChange?.call('disconnected');
        },
      );
    } catch (_) {
      if (!_destroyed) onStatusChange?.call('error');
    }
  }

  void _handleMessage(dynamic raw) {
    if (_destroyed) return;
    Map<String, dynamic>? msg;
    try {
      msg = jsonDecode(raw.toString()) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    if (msg['event'] == 'phx_reply') {
      final topic = msg['topic']?.toString();
      final ok = msg['payload']?['status'] == 'ok';
      if (topic == _topic) {
        if (ok) {
          _joined = true;
          _members[_clientId] = WatchPartyMember(
            id: _clientId,
            name: userName,
            isHost: isHost,
            lastSeen: DateTime.now(),
          );
          onStatusChange?.call('connected');
          if (!isHost && passwordHash.isNotEmpty) {
            _broadcast('auth_check', {'hash': passwordHash});
          } else {
            _broadcast('hello', {'isHost': isHost, 'movieSlug': movieSlug, 'epSlug': epSlug});
          }
          _emitMembers();
          _announce?.cancel();
          _announce = Timer.periodic(const Duration(seconds: 15), (_) {
            if (_authorized) {
              _broadcast('hello', {'isHost': isHost, 'movieSlug': movieSlug, 'epSlug': epSlug});
            }
            _emitMembers();
          });
        } else {
          onStatusChange?.call('error');
        }
      } else if (topic == _lobbyTopic && ok) {
        _lobbyJoined = true;
        _sendLobbyBeacon();
        _lobbyBeacon?.cancel();
        _lobbyBeacon = Timer.periodic(const Duration(seconds: 10), (_) => _sendLobbyBeacon());
      }
      return;
    }

    if (msg['event'] == 'broadcast') {
      final payload = msg['payload'] as Map<String, dynamic>?;
      final inner = payload?['event']?.toString();
      final data = payload?['payload'] as Map<String, dynamic>?;
      if (inner == null || data == null) return;
      final senderId = data['senderId']?.toString() ?? '';
      if (senderId == _clientId) return;

      if (msg['topic'] == _lobbyTopic) {
        if (isHost &&
            inner == 'room_ping' &&
            normalizeWatchRoomCode(data['roomId']?.toString() ?? '') == roomId) {
          _sendLobbyBeacon();
        }
        return;
      }

      if (inner == 'auth_check' && isHost) {
        final ok = passwordHash.isEmpty || (data['hash']?.toString() ?? '') == passwordHash;
        _broadcast(ok ? 'auth_ok' : 'auth_denied', {'targetId': senderId});
        if (ok) _sendHostPlaybackSync(senderId);
        return;
      }
      if (inner == 'auth_ok' && data['targetId'] == _clientId) {
        _authorized = true;
        onAuthResult?.call(true);
        _broadcast('hello', {'isHost': false, 'movieSlug': movieSlug, 'epSlug': epSlug});
        return;
      }
      if (inner == 'auth_denied' && data['targetId'] == _clientId) {
        _authorized = false;
        onAuthResult?.call(false);
        return;
      }

      if (inner == 'hello') {
        final existed = _members.containsKey(senderId);
        final name = (data['senderName']?.toString() ?? 'Khách').trim();
        _members[senderId] = WatchPartyMember(
          id: senderId,
          name: name,
          isHost: data['isHost'] == true,
          lastSeen: DateTime.now(),
        );
        _emitMembers();
        if (!existed) {
          onMemberEvent?.call('join', name, _members.length);
          if (isHost) {
            _sendHostPlaybackSync(senderId);
            _sendLobbyBeacon();
          }
        }
      } else if (inner == 'sync_request' && isHost && _authorized) {
        _sendHostPlaybackSync(senderId);
      } else if (inner == 'bye') {
        final removed = _members.remove(senderId);
        if (removed != null) {
          _emitMembers();
          onMemberEvent?.call('leave', removed.name, _members.length);
          if (isHost) _sendLobbyBeacon();
        }
      } else if (inner == 'sync' && _authorized) {
        final targetId = data['targetId']?.toString() ?? '';
        if (targetId.isNotEmpty && targetId != _clientId) return;
        _suppressUntil = DateTime.now().add(const Duration(milliseconds: 1200));
        onRemoteSync?.call(
          WatchRemoteSyncEvent(
            action: data['action']?.toString() ?? '',
            time: double.tryParse(data['time']?.toString() ?? ''),
            rawTime: double.tryParse(data['rawTime']?.toString() ?? ''),
            rate: double.tryParse(data['rate']?.toString() ?? '') ?? 1.0,
            isPlaying: data['isPlaying'] is bool ? data['isPlaying'] as bool : null,
            receivedAt: DateTime.now(),
          ),
        );
      } else if (inner == 'chat' && _authorized) {
        onChat?.call(WatchPartyChatMsg(
          senderName: (data['senderName']?.toString() ?? 'Khách').trim(),
          text: data['text']?.toString() ?? '',
          isSelf: false,
          ts: DateTime.now(),
        ));
      } else if (inner == 'react' && _authorized) {
        onReaction?.call(
          data['kind']?.toString() ?? 'heart',
          (data['senderName']?.toString() ?? 'Khách').trim(),
        );
      } else if (inner == 'countdown' && _authorized) {
        onCountdown?.call(int.tryParse(data['seconds']?.toString() ?? '') ?? 3);
      }
    }
  }

  void sendSync(
    String action, {
    double? time,
    double? rawTime,
    double rate = 1.0,
    bool? isPlaying,
  }) {
    if (!canBroadcastLocal) return;
    _broadcast('sync', {
      'action': action,
      if (time != null) 'time': time,
      if (rawTime != null) 'rawTime': rawTime,
      'timeline': 'canonical-v1',
      'rate': rate,
      if (isPlaying != null) 'isPlaying': isPlaying,
    });
  }

  void requestSync() {
    if (!_joined || !_authorized) return;
    _broadcast('sync_request', {});
  }

  void sendChat(String text) {
    final clean = text.trim();
    if (clean.isEmpty || !_authorized) return;
    _broadcast('chat', {'text': clean});
    onChat?.call(WatchPartyChatMsg(
      senderName: userName,
      text: clean,
      isSelf: true,
      ts: DateTime.now(),
    ));
  }

  void sendReaction(String kind) {
    if (!_authorized) return;
    _broadcast('react', {'kind': kind});
    onReaction?.call(kind, userName);
  }

  void sendCountdown([int seconds = 3]) {
    if (!_authorized) return;
    final sec = seconds.clamp(1, 5);
    _broadcast('countdown', {'seconds': sec});
    onCountdown?.call(sec);
  }

  void dispose() {
    _destroyed = true;
    if (_joined) _broadcast('bye', {});
    if (isHost && _lobbyJoined) {
      _broadcast('room_closed', {'roomId': roomId}, _lobbyTopic);
    }
    _heartbeat?.cancel();
    _announce?.cancel();
    _lobbyBeacon?.cancel();
    _ws?.close();
    _ws = null;
  }
}
