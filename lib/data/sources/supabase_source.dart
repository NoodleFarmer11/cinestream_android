import 'package:dio/dio.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/config/env.dart';
import '../../core/profile/profile_customization.dart';
import '../models/movie_models.dart';
import '../models/user_models.dart';

/// Reads & writes the EXACT same tables and RLS policies used by CineStream web:
/// `profiles`, `user_watchlist`, `user_history`, `user_favorites`,
/// `user_watched_episodes`, `movie_ratings`, `movie_comments`, `comment_likes`,
/// `site_settings`.
class SupabaseSource {
  SupabaseClient get _client => Supabase.instance.client;
  final Dio _http = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 12),
      headers: {'Accept': 'application/json'},
    ),
  );

  bool _isMissingTable(Object e) {
    final msg = e.toString().toLowerCase();
    return msg.contains('pgrst205') ||
        msg.contains('42p01') ||
        msg.contains('does not exist') ||
        msg.contains('status: 404');
  }

  bool _isMissingColumn(Object e) {
    final msg = e.toString().toLowerCase();
    return msg.contains('pgrst204') ||
        msg.contains('42703') ||
        msg.contains('progress_sec') ||
        msg.contains('duration_sec');
  }

  User? get currentRawUser => _client.auth.currentUser;
  String? get accessToken => _client.auth.currentSession?.accessToken;
  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  AppUser? mapUser(User? user) {
    if (user == null) return null;
    final meta = user.userMetadata ?? {};
    final appMeta = user.appMetadata;
    final name = (meta['full_name'] ?? meta['name'] ?? '').toString().trim();
    final avatarUrl = (meta['avatar_url'] ?? meta['picture'] ?? '').toString().trim();
    final role = (appMeta['role'] ?? 'user').toString().toLowerCase();
    final providers = (user.identities ?? const [])
        .map((id) => id.provider.toLowerCase())
        .where((p) => p.isNotEmpty)
        .toSet()
        .toList();
    return AppUser(
      id: user.id,
      email: user.email ?? '',
      fullName: name.isNotEmpty
          ? name
          : (user.email?.split('@').first ?? 'Thành viên'),
      avatarUrl: avatarUrl,
      role: role,
      isAdmin: role == 'admin',
      profileCustom: ProfileCustomization.fromJson(meta['profile_custom']),
      linkedProviders: providers,
    );
  }

  Future<AppUser?> signIn(String email, String password) async {
    final res = await _client.auth.signInWithPassword(
      email: email.trim().toLowerCase(),
      password: password,
    );
    return mapUser(res.user);
  }

  Future<({AppUser? user, bool needsEmailConfirm})> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final res = await _client.auth.signUp(
      email: email.trim().toLowerCase(),
      password: password,
      data: {'full_name': fullName.trim()},
      emailRedirectTo: Env.authCallbackUrl,
    );
    final hasSession = res.session != null;
    return (
      user: hasSession ? mapUser(res.user) : null,
      needsEmailConfirm: !hasSession,
    );
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  Future<void> resetPassword(String email) async {
    await _client.auth.resetPasswordForEmail(
      email.trim().toLowerCase(),
      redirectTo: Env.authCallbackUrl,
    );
  }

  Future<AppUser?> updateDisplayName(String fullName) async {
    final res = await _client.auth.updateUser(
      UserAttributes(data: {'full_name': fullName.trim()}),
    );
    return mapUser(res.user);
  }

  Future<AppUser?> updateEmail(String newEmail) async {
    final res = await _client.auth.updateUser(
      UserAttributes(email: newEmail.trim().toLowerCase()),
      emailRedirectTo: Env.authCallbackUrl,
    );
    return mapUser(res.user);
  }

  Future<void> updatePassword(String newPassword) async {
    await _client.auth.updateUser(UserAttributes(password: newPassword));
  }

  Future<String> fetchProfileAvatar(String userId) async {
    try {
      final rows = await _client
          .from('profiles')
          .select('avatar_url')
          .eq('id', userId)
          .limit(1);
      if (rows.isNotEmpty) {
        return (rows.first['avatar_url'] ?? '').toString().trim();
      }
    } catch (_) {}
    return '';
  }

  Future<AppUser?> updateAvatar(String dataUrl) async {
    final cleanUrl = dataUrl.trim();
    final res = await _client.auth.updateUser(
      UserAttributes(data: {'avatar_url': cleanUrl}),
    );
    final mapped = mapUser(res.user);
    if (mapped != null && mapped.id.isNotEmpty) {
      try {
        await _client.from('profiles').upsert({
          'id': mapped.id,
          'full_name': mapped.fullName,
          'email': mapped.email,
          'avatar_url': cleanUrl,
          'updated_at': DateTime.now().toIso8601String(),
        });
      } catch (_) {}
    }
    return mapped;
  }

  // ---- Site Settings (Global announcement / Maintenance / Toggles) ----
  Future<SiteSettings> fetchSiteSettings() async {
    try {
      final rows = await _client
          .from('site_settings')
          .select()
          .eq('id', 'global')
          .limit(1);
      if (rows.isNotEmpty) {
        return SiteSettings.fromJson(Map<String, dynamic>.from(rows.first));
      }
    } catch (_) {}
    return const SiteSettings();
  }

  // ---- Library Sync (Watchlist, History, Favorites, Watched Episodes) ----
  Future<({
    bool tablesReady,
    List<WatchlistItem> watchlist,
    List<HistoryItem> history,
    List<MovieSummary> favorites,
    Map<String, List<String>> watchedEps,
  })> fetchLibrary(String userId) async {
    try {
      final results = await Future.wait([
        _client
            .from('user_watchlist')
            .select()
            .eq('user_id', userId)
            .order('updated_at', ascending: false),
        _client
            .from('user_history')
            .select()
            .eq('user_id', userId)
            .order('updated_at', ascending: false),
        _client
            .from('user_favorites')
            .select()
            .eq('user_id', userId)
            .order('created_at', ascending: false),
        _client.from('user_watched_episodes').select().eq('user_id', userId),
      ]);

      final wl = (results[0] as List)
          .whereType<Map>()
          .map((r) => WatchlistItem.fromJson(Map<String, dynamic>.from(r)))
          .where((i) => i.slug.isNotEmpty)
          .toList();

      final hist = (results[1] as List)
          .whereType<Map>()
          .map((r) => HistoryItem.fromJson(Map<String, dynamic>.from(r)))
          .where((i) => i.slug.isNotEmpty)
          .toList();

      final favs = (results[2] as List).whereType<Map>().map((r) {
        final m = r['movie_data'] is Map
            ? Map<String, dynamic>.from(r['movie_data'] as Map)
            : <String, dynamic>{};
        return MovieSummary.fromJson({...m, 'slug': r['movie_slug'] ?? m['slug'] ?? ''});
      }).where((m) => m.slug.isNotEmpty).toList();

      final eps = <String, List<String>>{};
      for (final row in (results[3] as List).whereType<Map>()) {
        final slug = (row['movie_slug'] ?? '').toString();
        final ep = (row['ep_slug'] ?? '').toString();
        if (slug.isEmpty || ep.isEmpty) continue;
        eps.putIfAbsent(slug, () => []).add(ep);
      }

      return (
        tablesReady: true,
        watchlist: wl,
        history: hist,
        favorites: favs,
        watchedEps: eps,
      );
    } catch (e) {
      if (_isMissingTable(e)) {
        return (
          tablesReady: false,
          watchlist: <WatchlistItem>[],
          history: <HistoryItem>[],
          favorites: <MovieSummary>[],
          watchedEps: <String, List<String>>{},
        );
      }
      rethrow;
    }
  }

  Future<void> upsertWatchlist(String userId, WatchlistItem item) async {
    await _client.from('user_watchlist').upsert({
      'user_id': userId,
      'movie_slug': item.slug,
      'status': item.status,
      'progress': item.progress,
      'total_episodes': item.totalEpisodes,
      'score': item.score,
      'note': item.note,
      'last_server': item.lastServer,
      'last_ep_slug': item.lastEpSlug,
      'last_ep_name': item.lastEpName,
      'movie_data': item.movie.toCompactJson(),
      'updated_at': DateTime.fromMillisecondsSinceEpoch(item.updatedAtMs).toIso8601String(),
    });
  }

  Future<void> deleteWatchlist(String userId, String slug) async {
    await _client
        .from('user_watchlist')
        .delete()
        .eq('user_id', userId)
        .eq('movie_slug', slug);
  }

  Future<void> upsertHistory(String userId, HistoryItem item) async {
    final movieData = {
      ...item.movie.toCompactJson(),
      '_progress_sec': item.progressSec,
      '_duration_sec': item.durationSec,
    };
    final basePayload = {
      'user_id': userId,
      'movie_slug': item.slug,
      'last_server': item.lastServer,
      'last_ep_slug': item.lastEpSlug,
      'last_ep_name': item.lastEpName,
      'movie_data': movieData,
      'updated_at': DateTime.fromMillisecondsSinceEpoch(item.updatedAtMs).toIso8601String(),
    };
    try {
      await _client.from('user_history').upsert({
        ...basePayload,
        'progress_sec': item.progressSec,
        'duration_sec': item.durationSec,
      });
    } catch (e) {
      if (_isMissingColumn(e)) {
        // Fallback when progress_sec/duration_sec migration has not been run yet
        await _client.from('user_history').upsert(basePayload);
      } else {
        rethrow;
      }
    }
  }

  Future<void> deleteHistory(String userId, String slug) async {
    await _client
        .from('user_history')
        .delete()
        .eq('user_id', userId)
        .eq('movie_slug', slug);
  }

  Future<void> upsertFavorite(String userId, MovieSummary movie) async {
    await _client.from('user_favorites').upsert({
      'user_id': userId,
      'movie_slug': movie.slug,
      'movie_data': movie.toCompactJson(),
    });
  }

  Future<void> deleteFavorite(String userId, String slug) async {
    await _client
        .from('user_favorites')
        .delete()
        .eq('user_id', userId)
        .eq('movie_slug', slug);
  }

  Future<void> upsertWatchedEpisode(String userId, String slug, String epSlug) async {
    await _client.from('user_watched_episodes').upsert({
      'user_id': userId,
      'movie_slug': slug,
      'ep_slug': epSlug,
    });
  }

  // ---- Community Comments & Ratings ----
  Future<MovieRatingSummary> fetchMovieRating(String slug, String? userId) async {
    try {
      final rows = await _client
          .from('movie_ratings')
          .select('user_id,score')
          .eq('movie_slug', slug);
      if (rows.isEmpty) return const MovieRatingSummary();
      var sum = 0;
      var mine = 0;
      for (final r in rows) {
        final s = (r['score'] as num?)?.toInt() ?? 0;
        sum += s;
        if (userId != null && r['user_id'] == userId) mine = s;
      }
      return MovieRatingSummary(
        average: sum / rows.length,
        count: rows.length,
        userRating: mine,
      );
    } catch (_) {
      return const MovieRatingSummary();
    }
  }

  Future<void> submitMovieRating(String slug, String userId, int score) async {
    await _client.from('movie_ratings').upsert({
      'movie_slug': slug,
      'user_id': userId,
      'score': score.clamp(1, 5),
      'updated_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<MovieComment>> fetchComments(String slug, String? userId) async {
    try {
      final rows = await _client
          .from('movie_comments')
          .select()
          .eq('movie_slug', slug)
          .order('created_at', ascending: false)
          .limit(60);
      final likesRows = await _client.from('comment_likes').select('comment_id,user_id');
      final likeCounts = <String, int>{};
      final likedByMeSet = <String>{};
      for (final l in likesRows) {
        final cid = (l['comment_id'] ?? '').toString();
        likeCounts[cid] = (likeCounts[cid] ?? 0) + 1;
        if (userId != null && l['user_id'] == userId) likedByMeSet.add(cid);
      }

      return rows.map((r) {
        final id = (r['id'] ?? '').toString();
        return MovieComment(
          id: id,
          movieSlug: slug,
          userId: (r['user_id'] ?? '').toString(),
          authorName: (r['author_name'] ?? 'Thành viên').toString(),
          content: (r['content'] ?? '').toString(),
          rating: (r['rating'] as num?)?.toInt() ?? 0,
          likeCount: likeCounts[id] ?? 0,
          likedByMe: likedByMeSet.contains(id),
          createdAt: DateTime.tryParse((r['created_at'] ?? '').toString()) ?? DateTime.now(),
        );
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> postComment({
    required String slug,
    required AppUser user,
    required String content,
    int rating = 0,
  }) async {
    await _client.from('movie_comments').insert({
      'movie_slug': slug,
      'user_id': user.id,
      'author_name': user.fullName,
      'content': content.trim(),
      'rating': rating.clamp(0, 5),
    });
  }

  Future<void> deleteComment(String commentId) async {
    await _client.from('movie_comments').delete().eq('id', commentId);
  }

  Future<void> toggleCommentLike(String commentId, String userId, bool currentlyLiked) async {
    if (currentlyLiked) {
      await _client
          .from('comment_likes')
          .delete()
          .eq('comment_id', commentId)
          .eq('user_id', userId);
    } else {
      await _client.from('comment_likes').upsert({
        'comment_id': commentId,
        'user_id': userId,
      });
    }
  }

  // ---- Google OAuth & Account Linking ----
  Future<bool> signInWithGoogle() {
    return _client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: Env.authCallbackUrl,
      authScreenLaunchMode: LaunchMode.externalApplication,
    );
  }

  Future<bool> linkGoogleAccount() {
    return _client.auth.linkIdentity(
      OAuthProvider.google,
      redirectTo: Env.authCallbackUrl,
      authScreenLaunchMode: LaunchMode.externalApplication,
    );
  }

  Future<List<UserIdentity>> getLinkedIdentities() async {
    try {
      return await _client.auth.getUserIdentities();
    } catch (_) {
      return _client.auth.currentUser?.identities ?? const [];
    }
  }

  Future<void> unlinkGoogleAccount() async {
    final ids = await getLinkedIdentities();
    if (ids.length <= 1) {
      throw Exception('Không thể hủy phương thức đăng nhập duy nhất.');
    }
    final googleId = ids.where((e) => e.provider.toLowerCase() == 'google').toList();
    if (googleId.isEmpty) {
      throw Exception('Tài khoản chưa liên kết với Google.');
    }
    await _client.auth.unlinkIdentity(googleId.first);
    await _client.auth.refreshSession();
  }

  Future<AppUser?> updateProfileCustom(ProfileCustomization custom) async {
    final payload = custom.toJson();
    final res = await _client.auth.updateUser(
      UserAttributes(data: {'profile_custom': payload}),
    );
    final mapped = mapUser(res.user);
    if (mapped != null && mapped.id.isNotEmpty) {
      try {
        await _client.from('profiles').upsert({
          'id': mapped.id,
          'full_name': mapped.fullName,
          'email': mapped.email,
          'avatar_url': mapped.avatarUrl,
          'profile_custom': payload,
          'updated_at': DateTime.now().toIso8601String(),
        });
      } catch (_) {}
    }
    return mapped;
  }

  // ---- Visit Tracking, Leaderboard & Public Profile ----
  Future<void> recordSiteVisit() async {
    try {
      await _client.rpc('record_site_visit', params: {'p_platform': 'android'});
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> fetchVisitLeaderboard({int limit = 50}) async {
    final res = await _client.rpc(
      'get_visit_leaderboard',
      params: {'p_limit': limit.clamp(1, 100)},
    );
    if (res is List) {
      return res.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return const [];
  }

  Future<Map<String, dynamic>?> fetchPublicProfile(String userId) async {
    final res = await _client.rpc(
      'get_public_profile',
      params: {'p_user_id': userId.trim()},
    );
    if (res is Map) {
      return Map<String, dynamic>.from(res);
    }
    return null;
  }

  // ---- Server-Verified Admin API (no service_role in app) ----
  Future<Map<String, dynamic>> callAdminApi(
    String query, {
    String method = 'GET',
    Map<String, dynamic>? body,
  }) async {
    final token = accessToken;
    if (token == null || token.isEmpty) {
      return {'ok': false, 'isAdmin': false, 'error': 'Chưa đăng nhập'};
    }
    final res = await _http.request<Map<String, dynamic>>(
      '${Env.siteUrl}/api/admin$query',
      data: body,
      options: Options(
        method: method,
        headers: {'Authorization': 'Bearer $token'},
        validateStatus: (s) => s != null && s < 600,
      ),
    );
    return res.data ?? {'ok': false};
  }
}
