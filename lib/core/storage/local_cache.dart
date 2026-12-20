import 'dart:convert';
import 'package:hive_flutter/hive_flutter.dart';

/// Lightweight Hive-backed offline store mirroring CineStream web localStorage keys.
class LocalCache {
  static const String _boxName = 'cinestream_cache_v1';
  static const String keyFavorites = 'favorites';
  static const String keyHistory = 'history';
  static const String keyWatchlist = 'watchlist';
  static const String keyWatchedEps = 'watched_eps';
  static const String keySettings = 'settings';
  static const String keyPendingSync = 'pending_sync';
  static const String keySyncedUid = 'synced_uid';
  static const String keySearchHistory = 'search_history';
  static const String keyDismissedUpdateTag = 'dismissed_update_tag';

  Box<String>? _box;

  Future<void> init() async {
    _box = await Hive.openBox<String>(_boxName);
  }

  Box<String> get _requireBox {
    final b = _box;
    if (b == null || !b.isOpen) {
      throw StateError('LocalCache has not been initialized.');
    }
    return b;
  }

  List<Map<String, dynamic>> readList(String key) {
    final raw = _requireBox.get(key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<void> writeList(String key, List<Map<String, dynamic>> value) async {
    await _requireBox.put(key, jsonEncode(value));
  }

  Map<String, dynamic> readMap(String key) {
    final raw = _requireBox.get(key);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
      return {};
    } catch (_) {
      return {};
    }
  }

  Future<void> writeMap(String key, Map<String, dynamic> value) async {
    await _requireBox.put(key, jsonEncode(value));
  }

  String getString(String key, [String fallback = '']) {
    return _requireBox.get(key) ?? fallback;
  }

  Future<void> setString(String key, String value) async {
    await _requireBox.put(key, value);
  }

  bool getPendingSync() => _requireBox.get(keyPendingSync) == '1';

  Future<void> setPendingSync(bool pending) async {
    await _requireBox.put(keyPendingSync, pending ? '1' : '0');
  }

  List<String> readSearchHistory() {
    final raw = _requireBox.get(keySearchHistory);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).where((s) => s.trim().isNotEmpty).toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<void> addSearchHistory(String keyword) async {
    final clean = keyword.trim();
    if (clean.length < 2) return;
    final list = readSearchHistory()
        .where((s) => s.toLowerCase() != clean.toLowerCase())
        .toList();
    list.insert(0, clean);
    await _requireBox.put(keySearchHistory, jsonEncode(list.take(12).toList()));
  }

  Future<void> removeSearchHistory(String keyword) async {
    final list = readSearchHistory()
        .where((s) => s.toLowerCase() != keyword.toLowerCase())
        .toList();
    await _requireBox.put(keySearchHistory, jsonEncode(list));
  }

  Future<void> clearSearchHistory() async {
    await _requireBox.delete(keySearchHistory);
  }

  Future<void> clearLibraryData() async {
    await _requireBox.delete(keyFavorites);
    await _requireBox.delete(keyHistory);
    await _requireBox.delete(keyWatchlist);
    await _requireBox.delete(keyWatchedEps);
    await _requireBox.delete(keyPendingSync);
  }

  String exportFullJson() {
    final payload = {
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'watchlist': readList(keyWatchlist),
      'favorites': readList(keyFavorites),
      'history': readList(keyHistory),
      'watchedEpisodes': readMap(keyWatchedEps),
      'settings': readMap(keySettings),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<int> importFullJson(String rawJson) async {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) throw const FormatException('Dữ liệu JSON không hợp lệ.');
    int count = 0;
    if (decoded['watchlist'] is List) {
      final list = (decoded['watchlist'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      await writeList(keyWatchlist, list);
      count += list.length;
    }
    if (decoded['favorites'] is List) {
      final list = (decoded['favorites'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      await writeList(keyFavorites, list);
      count += list.length;
    }
    if (decoded['history'] is List) {
      final list = (decoded['history'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      await writeList(keyHistory, list);
      count += list.length;
    }
    if (decoded['watchedEpisodes'] is Map) {
      await writeMap(
        keyWatchedEps,
        Map<String, dynamic>.from(decoded['watchedEpisodes'] as Map),
      );
    }
    if (decoded['settings'] is Map) {
      await writeMap(
        keySettings,
        Map<String, dynamic>.from(decoded['settings'] as Map),
      );
    }
    await setPendingSync(true);
    return count;
  }

  double approximateSizeKb() {
    int total = 0;
    for (final k in _requireBox.keys) {
      final v = _requireBox.get(k);
      if (v != null) total += v.length;
    }
    return total / 1024.0;
  }
}
