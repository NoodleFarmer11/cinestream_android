import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/profile/profile_customization.dart';
import '../../core/storage/local_cache.dart';
import '../models/movie_models.dart';
import '../models/user_models.dart';
import '../sources/nguonc_api.dart';
import '../sources/supabase_source.dart';

final localCacheProvider = Provider<LocalCache>((ref) {
  throw UnimplementedError('localCacheProvider must be overridden in main.dart');
});

final nguoncApiProvider = Provider<NguonCApi>((ref) => NguonCApi());

final supabaseSourceProvider = Provider<SupabaseSource>((ref) => SupabaseSource());

// ---- Site Settings ----
final siteSettingsProvider = FutureProvider<SiteSettings>((ref) async {
  return ref.read(supabaseSourceProvider).fetchSiteSettings();
});

// ---- Theme & User Settings ----
class SettingsController extends StateNotifier<AppUserSettings> {
  final LocalCache _cache;

  SettingsController(this._cache)
      : super(AppUserSettings.fromJson(_cache.readMap(LocalCache.keySettings)));

  Future<void> update(AppUserSettings next) async {
    state = next;
    await _cache.writeMap(LocalCache.keySettings, next.toJson());
  }
}

final settingsControllerProvider =
    StateNotifierProvider<SettingsController, AppUserSettings>((ref) {
  return SettingsController(ref.read(localCacheProvider));
});

// ---- Auth & Server-Verified Admin State ----
class AuthStateModel {
  final AppUser? user;
  final bool adminVerified;
  final bool isAdmin;
  final String syncMode; // local | tables | profile

  const AuthStateModel({
    this.user,
    this.adminVerified = false,
    this.isAdmin = false,
    this.syncMode = 'local',
  });

  AuthStateModel copyWith({
    AppUser? user,
    bool clearUser = false,
    bool? adminVerified,
    bool? isAdmin,
    String? syncMode,
  }) {
    return AuthStateModel(
      user: clearUser ? null : (user ?? this.user),
      adminVerified: adminVerified ?? this.adminVerified,
      isAdmin: isAdmin ?? this.isAdmin,
      syncMode: syncMode ?? this.syncMode,
    );
  }
}

class AuthController extends StateNotifier<AuthStateModel> {
  final SupabaseSource _source;
  StreamSubscription? _sub;

  AuthController(this._source)
      : super(AuthStateModel(user: _source.mapUser(_source.currentRawUser))) {
    _sub = _source.authStateChanges.listen((event) {
      final mapped = _source.mapUser(event.session?.user);
      if (mapped == null) {
        state = const AuthStateModel(user: null, isAdmin: false, adminVerified: false);
      } else if (mapped.id != state.user?.id ||
          mapped.fullName != state.user?.fullName ||
          mapped.email != state.user?.email ||
          mapped.avatarUrl != state.user?.avatarUrl ||
          mapped.linkedProviders.join(',') != state.user?.linkedProviders.join(',') ||
          mapped.profileCustom.nameEffect != state.user?.profileCustom.nameEffect ||
          mapped.profileCustom.avatarFrame != state.user?.profileCustom.avatarFrame ||
          mapped.profileCustom.bannerPreset != state.user?.profileCustom.bannerPreset ||
          mapped.profileCustom.customTitle != state.user?.profileCustom.customTitle) {
        final isNewSignIn = mapped.id != state.user?.id;
        state = AuthStateModel(user: mapped, syncMode: state.syncMode);
        refreshAdminStatus();
        _hydrateAvatarIfMissing();
        if (isNewSignIn) {
          _source.recordSiteVisit();
        }
      }
    });
    if (state.user != null) {
      refreshAdminStatus();
      _hydrateAvatarIfMissing();
    }
  }

  Future<void> _hydrateAvatarIfMissing() async {
    final current = state.user;
    if (current == null || current.avatarUrl.isNotEmpty) return;
    final fromProfile = await _source.fetchProfileAvatar(current.id);
    if (fromProfile.isNotEmpty && state.user?.id == current.id) {
      state = state.copyWith(
        user: state.user!.copyWith(avatarUrl: fromProfile),
      );
    }
  }

  Future<void> refreshAdminStatus() async {
    final current = state.user;
    if (current == null) {
      state = const AuthStateModel(user: null, isAdmin: false, adminVerified: false);
      return;
    }
    try {
      final res = await _source.callAdminApi('?action=session');
      if (state.user?.id != current.id) return;
      final isAdmin = res['ok'] == true && res['isAdmin'] == true;
      state = state.copyWith(adminVerified: true, isAdmin: isAdmin);
    } catch (_) {
      if (state.user?.id != current.id) return;
      state = state.copyWith(adminVerified: true, isAdmin: false);
    }
  }

  void setSyncMode(String mode) {
    state = state.copyWith(syncMode: mode);
  }

  Future<AppUser?> signIn(String email, String password) async {
    final user = await _source.signIn(email, password);
    state = AuthStateModel(user: user);
    await refreshAdminStatus();
    await _hydrateAvatarIfMissing();
    return state.user;
  }

  Future<({AppUser? user, bool needsEmailConfirm})> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final res = await _source.signUp(
      fullName: fullName,
      email: email,
      password: password,
    );
    if (res.user != null) {
      state = AuthStateModel(user: res.user, isAdmin: false, adminVerified: false);
    }
    return res;
  }

  Future<void> signOut() async {
    await _source.signOut();
    state = const AuthStateModel(user: null, isAdmin: false, adminVerified: false, syncMode: 'local');
  }

  Future<void> updateDisplayName(String fullName) async {
    final updated = await _source.updateDisplayName(fullName);
    if (updated != null) state = state.copyWith(user: updated);
  }

  Future<void> updateEmail(String email) async {
    final updated = await _source.updateEmail(email);
    if (updated != null) state = state.copyWith(user: updated);
  }

  Future<void> updatePassword(String newPassword) => _source.updatePassword(newPassword);

  Future<void> updateAvatar(String dataUrl) async {
    final updated = await _source.updateAvatar(dataUrl);
    if (updated != null) {
      state = state.copyWith(user: updated);
    } else if (state.user != null) {
      state = state.copyWith(
        user: state.user!.copyWith(avatarUrl: dataUrl.trim()),
      );
    }
  }

  Future<void> removeAvatar() => updateAvatar('');

  Future<void> resetPassword(String email) => _source.resetPassword(email);

  Future<bool> signInWithGoogle() => _source.signInWithGoogle();

  Future<bool> linkGoogleAccount() => _source.linkGoogleAccount();

  Future<void> unlinkGoogleAccount() async {
    await _source.unlinkGoogleAccount();
    final mapped = _source.mapUser(_source.currentRawUser);
    if (mapped != null) state = state.copyWith(user: mapped);
  }

  Future<void> updateProfileCustom(ProfileCustomization custom) async {
    final updated = await _source.updateProfileCustom(custom);
    if (updated != null) {
      state = state.copyWith(user: updated);
    } else if (state.user != null) {
      state = state.copyWith(user: state.user!.copyWith(profileCustom: custom));
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

final authControllerProvider =
    StateNotifierProvider<AuthController, AuthStateModel>((ref) {
  return AuthController(ref.read(supabaseSourceProvider));
});

// ---- Offline-First User Library (Watchlist, History, Favorites, Watched Eps) ----
class LibraryState {
  final List<WatchlistItem> watchlist;
  final List<HistoryItem> history;
  final List<MovieSummary> favorites;
  final Map<String, List<String>> watchedEps;
  final bool syncing;
  final bool pendingSync;

  const LibraryState({
    this.watchlist = const [],
    this.history = const [],
    this.favorites = const [],
    this.watchedEps = const {},
    this.syncing = false,
    this.pendingSync = false,
  });

  WatchlistItem? findWatchlist(String slug) {
    for (final w in watchlist) {
      if (w.slug == slug) return w;
    }
    return null;
  }

  bool isFavorite(String slug) => favorites.any((m) => m.slug == slug);

  bool isEpisodeWatched(String slug, String epSlug) =>
      watchedEps[slug]?.contains(epSlug) ?? false;

  HistoryItem? findHistory(String slug) {
    for (final h in history) {
      if (h.slug == slug) return h;
    }
    return null;
  }

  LibraryState copyWith({
    List<WatchlistItem>? watchlist,
    List<HistoryItem>? history,
    List<MovieSummary>? favorites,
    Map<String, List<String>>? watchedEps,
    bool? syncing,
    bool? pendingSync,
  }) {
    return LibraryState(
      watchlist: watchlist ?? this.watchlist,
      history: history ?? this.history,
      favorites: favorites ?? this.favorites,
      watchedEps: watchedEps ?? this.watchedEps,
      syncing: syncing ?? this.syncing,
      pendingSync: pendingSync ?? this.pendingSync,
    );
  }
}

class LibraryController extends StateNotifier<LibraryState> {
  final LocalCache _cache;
  final SupabaseSource _source;
  final Ref _ref;
  StreamSubscription? _connSub;

  LibraryController(this._cache, this._source, this._ref)
      : super(
          LibraryState(
            watchlist: _cache
                .readList(LocalCache.keyWatchlist)
                .map(WatchlistItem.fromJson)
                .toList(),
            history: _cache
                .readList(LocalCache.keyHistory)
                .map(HistoryItem.fromJson)
                .toList(),
            favorites: _cache
                .readList(LocalCache.keyFavorites)
                .map(MovieSummary.fromJson)
                .toList(),
            watchedEps: _cache.readMap(LocalCache.keyWatchedEps).map(
                  (k, v) => MapEntry(
                    k,
                    v is List ? v.map((e) => e.toString()).toList() : <String>[],
                  ),
                ),
            pendingSync: _cache.getPendingSync(),
          ),
        ) {
    _connSub = Connectivity().onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online && _ref.read(authControllerProvider).user != null && state.pendingSync) {
        syncFromCloud();
      }
    });
    _ref.listen<AuthStateModel>(authControllerProvider, (prev, next) {
      if (next.user != null && next.user!.id != prev?.user?.id) {
        syncFromCloud();
      }
    });
  }

  Future<void> _persistLocal() async {
    await _cache.writeList(
      LocalCache.keyWatchlist,
      state.watchlist.map((e) => e.toLocalJson()).toList(),
    );
    await _cache.writeList(
      LocalCache.keyHistory,
      state.history.map((e) => e.toLocalJson()).toList(),
    );
    await _cache.writeList(
      LocalCache.keyFavorites,
      state.favorites.map((e) => e.toCompactJson()).toList(),
    );
    await _cache.writeMap(LocalCache.keyWatchedEps, state.watchedEps);
  }

  Future<void> syncFromCloud() async {
    final user = _ref.read(authControllerProvider).user;
    if (user == null || state.syncing) return;
    state = state.copyWith(syncing: true);
    try {
      final remote = await _source.fetchLibrary(user.id);
      if (!remote.tablesReady) {
        _ref.read(authControllerProvider.notifier).setSyncMode('profile');
        state = state.copyWith(syncing: false);
        return;
      }
      _ref.read(authControllerProvider.notifier).setSyncMode('tables');

      // Flush local pending changes first if any
      if (state.pendingSync) {
        for (final w in state.watchlist) {
          await _source.upsertWatchlist(user.id, w).catchError((_) {});
        }
        for (final h in state.history) {
          await _source.upsertHistory(user.id, h).catchError((_) {});
        }
        for (final f in state.favorites) {
          await _source.upsertFavorite(user.id, f).catchError((_) {});
        }
        await _cache.setPendingSync(false);
      }

      // Merge remote over local by updatedAtMs
      final wlMap = <String, WatchlistItem>{for (final i in state.watchlist) i.slug: i};
      for (final r in remote.watchlist) {
        final local = wlMap[r.slug];
        if (local == null || r.updatedAtMs >= local.updatedAtMs) {
          wlMap[r.slug] = r;
        }
      }
      final mergedWl = wlMap.values.toList()
        ..sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));

      final hMap = <String, HistoryItem>{for (final i in state.history) i.slug: i};
      for (final r in remote.history) {
        final local = hMap[r.slug];
        if (local == null || r.updatedAtMs >= local.updatedAtMs) {
          hMap[r.slug] = r;
        }
      }
      final mergedHist = hMap.values.toList()
        ..sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));

      final favMap = <String, MovieSummary>{for (final f in state.favorites) f.slug: f};
      for (final r in remote.favorites) {
        favMap[r.slug] = r;
      }

      final mergedEps = Map<String, List<String>>.from(state.watchedEps);
      remote.watchedEps.forEach((slug, list) {
        final set = {...(mergedEps[slug] ?? const []), ...list};
        mergedEps[slug] = set.toList();
      });

      state = state.copyWith(
        watchlist: mergedWl,
        history: mergedHist,
        favorites: favMap.values.toList(),
        watchedEps: mergedEps,
        syncing: false,
        pendingSync: false,
      );
      await _persistLocal();
    } catch (_) {
      state = state.copyWith(syncing: false);
    }
  }

  Future<void> setWatchlistStatus(MovieSummary movie, String status) async {
    final existing = state.findWatchlist(movie.slug);
    final nextItem = (existing ??
            WatchlistItem(
              slug: movie.slug,
              status: status,
              totalEpisodes: movie.totalEpisodes,
              movie: movie,
              updatedAtMs: DateTime.now().millisecondsSinceEpoch,
            ))
        .copyWith(status: status);

    final nextList = [
      nextItem,
      ...state.watchlist.where((w) => w.slug != movie.slug),
    ];
    state = state.copyWith(watchlist: nextList);
    await _persistLocal();

    final user = _ref.read(authControllerProvider).user;
    if (user != null) {
      try {
        await _source.upsertWatchlist(user.id, nextItem);
      } catch (_) {
        await _cache.setPendingSync(true);
        state = state.copyWith(pendingSync: true);
      }
    }
  }

  Future<void> updateWatchlistItem(WatchlistItem updated) async {
    final nextList = [
      updated.copyWith(updatedAtMs: DateTime.now().millisecondsSinceEpoch),
      ...state.watchlist.where((w) => w.slug != updated.slug),
    ];
    state = state.copyWith(watchlist: nextList);
    await _persistLocal();

    final user = _ref.read(authControllerProvider).user;
    if (user != null) {
      try {
        await _source.upsertWatchlist(user.id, nextList.first);
      } catch (_) {
        await _cache.setPendingSync(true);
        state = state.copyWith(pendingSync: true);
      }
    }
  }

  Future<void> removeWatchlist(String slug) async {
    state = state.copyWith(
      watchlist: state.watchlist.where((w) => w.slug != slug).toList(),
    );
    await _persistLocal();
    final user = _ref.read(authControllerProvider).user;
    if (user != null) {
      await _source.deleteWatchlist(user.id, slug).catchError((_) {});
    }
  }

  Future<void> toggleFavorite(MovieSummary movie) async {
    final isFav = state.isFavorite(movie.slug);
    final nextFavs = isFav
        ? state.favorites.where((m) => m.slug != movie.slug).toList()
        : [movie, ...state.favorites];
    state = state.copyWith(favorites: nextFavs);
    await _persistLocal();

    final user = _ref.read(authControllerProvider).user;
    if (user != null) {
      try {
        if (isFav) {
          await _source.deleteFavorite(user.id, movie.slug);
        } else {
          await _source.upsertFavorite(user.id, movie);
        }
      } catch (_) {
        await _cache.setPendingSync(true);
        state = state.copyWith(pendingSync: true);
      }
    }
  }

  Future<void> saveWatchProgress({
    required MovieSummary movie,
    required int serverIndex,
    required String epSlug,
    required String epName,
    required int progressSec,
    required int durationSec,
  }) async {
    final item = HistoryItem(
      slug: movie.slug,
      lastServer: serverIndex,
      lastEpSlug: epSlug,
      lastEpName: epName,
      progressSec: progressSec,
      durationSec: durationSec,
      movie: movie,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );

    final nextHist = [
      item,
      ...state.history.where((h) => h.slug != movie.slug),
    ];
    final nextEps = Map<String, List<String>>.from(state.watchedEps);
    if (epSlug.isNotEmpty) {
      final existing = {...(nextEps[movie.slug] ?? const []), epSlug};
      nextEps[movie.slug] = existing.toList();
    }

    state = state.copyWith(history: nextHist, watchedEps: nextEps);
    await _persistLocal();

    final user = _ref.read(authControllerProvider).user;
    if (user != null) {
      try {
        await _source.upsertHistory(user.id, item);
        if (epSlug.isNotEmpty) {
          await _source.upsertWatchedEpisode(user.id, movie.slug, epSlug);
        }
      } catch (_) {
        await _cache.setPendingSync(true);
        state = state.copyWith(pendingSync: true);
      }
    }
  }

  Future<void> removeHistory(String slug) async {
    state = state.copyWith(
      history: state.history.where((h) => h.slug != slug).toList(),
    );
    await _persistLocal();
    final user = _ref.read(authControllerProvider).user;
    if (user != null) {
      await _source.deleteHistory(user.id, slug).catchError((_) {});
    }
  }

  Future<void> clearAllLocal() async {
    await _cache.clearLibraryData();
    state = const LibraryState();
  }

  @override
  void dispose() {
    _connSub?.cancel();
    super.dispose();
  }
}

final libraryControllerProvider =
    StateNotifierProvider<LibraryController, LibraryState>((ref) {
  return LibraryController(
    ref.read(localCacheProvider),
    ref.read(supabaseSourceProvider),
    ref,
  );
});
