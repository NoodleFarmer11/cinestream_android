import 'dart:io';
import 'dart:ui';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../data/repositories/app_providers.dart';
import '../storage/local_cache.dart';
import '../theme/app_theme.dart';

const String kFallbackAppVersion = '1.0.2';
const String kGithubLatestReleaseApi =
    'https://api.github.com/repos/NoodleFarmer11/cinestream_android/releases/latest';
const String kGithubReleasesPageUrl =
    'https://github.com/NoodleFarmer11/cinestream_android/releases';

enum OtaStatus {
  idle,
  checking,
  available,
  downloading,
  readyToInstall,
  upToDate,
  error,
}

class OtaReleaseInfo {
  final String tagName;
  final String title;
  final String notes;
  final String htmlUrl;
  final String assetName;
  final String downloadUrl;
  final int assetSizeBytes;

  const OtaReleaseInfo({
    required this.tagName,
    required this.title,
    required this.notes,
    required this.htmlUrl,
    required this.assetName,
    required this.downloadUrl,
    required this.assetSizeBytes,
  });

  String get formattedSize {
    if (assetSizeBytes <= 0) return '';
    final mb = assetSizeBytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }
}

class OtaUpdateState {
  final OtaStatus status;
  final String currentVersion;
  final List<String> supportedAbis;
  final String cacheDir;
  final OtaReleaseInfo? release;
  final double downloadProgress;
  final String? downloadedFilePath;
  final String? message;
  final bool bannerDismissedForSession;

  const OtaUpdateState({
    this.status = OtaStatus.idle,
    this.currentVersion = kFallbackAppVersion,
    this.supportedAbis = const [],
    this.cacheDir = '',
    this.release,
    this.downloadProgress = 0.0,
    this.downloadedFilePath,
    this.message,
    this.bannerDismissedForSession = false,
  });

  bool get shouldShowBanner =>
      !bannerDismissedForSession &&
      (status == OtaStatus.available ||
          status == OtaStatus.downloading ||
          status == OtaStatus.readyToInstall);

  OtaUpdateState copyWith({
    OtaStatus? status,
    String? currentVersion,
    List<String>? supportedAbis,
    String? cacheDir,
    OtaReleaseInfo? release,
    bool clearRelease = false,
    double? downloadProgress,
    String? downloadedFilePath,
    bool clearDownloadedFile = false,
    String? message,
    bool clearMessage = false,
    bool? bannerDismissedForSession,
  }) {
    return OtaUpdateState(
      status: status ?? this.status,
      currentVersion: currentVersion ?? this.currentVersion,
      supportedAbis: supportedAbis ?? this.supportedAbis,
      cacheDir: cacheDir ?? this.cacheDir,
      release: clearRelease ? null : (release ?? this.release),
      downloadProgress: downloadProgress ?? this.downloadProgress,
      downloadedFilePath:
          clearDownloadedFile ? null : (downloadedFilePath ?? this.downloadedFilePath),
      message: clearMessage ? null : (message ?? this.message),
      bannerDismissedForSession:
          bannerDismissedForSession ?? this.bannerDismissedForSession,
    );
  }
}

/// Compare semantic versions (ignoring leading 'v'/'V' and build metadata '+...').
bool isNewerSemver(String latestRaw, String currentRaw) {
  List<int> parse(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '').split('+').first.split('-').first;
    final parts = cleaned.split('.');
    return List<int>.generate(
      3,
      (i) => i < parts.length ? (int.tryParse(parts[i].trim()) ?? 0) : 0,
    );
  }

  final latest = parse(latestRaw);
  final current = parse(currentRaw);
  for (var i = 0; i < 3; i++) {
    if (latest[i] > current[i]) return true;
    if (latest[i] < current[i]) return false;
  }
  return false;
}

class OtaUpdateController extends StateNotifier<OtaUpdateState> {
  static const MethodChannel _channel =
      MethodChannel('io.qzz.kawaihost.cinestream/ota_updater');

  final LocalCache _cache;
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(minutes: 5),
      headers: const {'Accept': 'application/vnd.github+json'},
    ),
  );

  bool _appInfoLoaded = false;
  CancelToken? _cancelToken;
  DateTime _lastProgressEmit = DateTime.fromMillisecondsSinceEpoch(0);
  double _lastProgressVal = -1;

  OtaUpdateController(this._cache) : super(const OtaUpdateState());

  Future<void> loadAppInfo() async {
    if (_appInfoLoaded) return;
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('getAppInfo');
      if (raw != null) {
        final abis = (raw['supportedAbis'] is List)
            ? (raw['supportedAbis'] as List).map((e) => e.toString()).toList()
            : const <String>[];
        state = state.copyWith(
          currentVersion: (raw['versionName'] ?? kFallbackAppVersion).toString(),
          supportedAbis: abis,
          cacheDir: (raw['cacheDir'] ?? '').toString(),
        );
      }
      _appInfoLoaded = true;
    } catch (_) {
      _appInfoLoaded = true;
    }
  }

  Map<String, dynamic>? _pickBestApkAsset(
    List<dynamic> assets,
    List<String> supportedAbis,
  ) {
    final apks = assets
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((e) => (e['name'] ?? '').toString().toLowerCase().endsWith('.apk'))
        .toList();
    if (apks.isEmpty) return null;

    for (final abi in supportedAbis) {
      final needle = abi.toLowerCase();
      for (final asset in apks) {
        final name = (asset['name'] ?? '').toString().toLowerCase();
        if (name.contains(needle)) return asset;
      }
    }

    for (final asset in apks) {
      final name = (asset['name'] ?? '').toString().toLowerCase();
      if (name.contains('universal')) return asset;
    }

    return apks.first;
  }

  Future<void> checkForUpdates({bool silent = false}) async {
    if (state.status == OtaStatus.downloading) return;
    await loadAppInfo();

    if (!silent) {
      state = state.copyWith(
        status: OtaStatus.checking,
        clearMessage: true,
      );
    }

    try {
      final res = await _dio.get<dynamic>(
        kGithubLatestReleaseApi,
        options: Options(receiveTimeout: const Duration(seconds: 12)),
      );
      if (res.data is! Map) {
        if (!silent) {
          state = state.copyWith(
            status: OtaStatus.error,
            message: 'Phản hồi từ GitHub không hợp lệ.',
          );
        }
        return;
      }

      final data = Map<String, dynamic>.from(res.data as Map);
      final tagName = (data['tag_name'] ?? '').toString().trim();
      if (tagName.isEmpty) {
        if (!silent) {
          state = state.copyWith(
            status: OtaStatus.upToDate,
            message: 'Bạn đang dùng phiên bản mới nhất (v${state.currentVersion}).',
          );
        }
        return;
      }

      if (!isNewerSemver(tagName, state.currentVersion)) {
        state = state.copyWith(
          status: silent ? OtaStatus.idle : OtaStatus.upToDate,
          clearRelease: true,
          clearDownloadedFile: true,
          message: silent
              ? null
              : 'Bạn đang dùng phiên bản mới nhất (v${state.currentVersion}).',
        );
        return;
      }

      final dismissed = _cache.getString(LocalCache.keyDismissedUpdateTag);
      if (silent && dismissed.isNotEmpty && dismissed == tagName) {
        return;
      }

      final assets = (data['assets'] is List) ? data['assets'] as List : const [];
      final chosen = _pickBestApkAsset(assets, state.supportedAbis);
      final htmlUrl = (data['html_url'] ?? kGithubReleasesPageUrl).toString();

      if (chosen == null) {
        if (!silent) {
          state = state.copyWith(
            status: OtaStatus.error,
            message: 'Phát hiện $tagName nhưng chưa có file APK đính kèm.',
          );
        }
        return;
      }

      final releaseInfo = OtaReleaseInfo(
        tagName: tagName,
        title: (data['name'] ?? 'CineStream $tagName').toString(),
        notes: (data['body'] ?? '').toString().trim(),
        htmlUrl: htmlUrl,
        assetName: (chosen['name'] ?? 'CineStream.apk').toString(),
        downloadUrl: (chosen['browser_download_url'] ?? '').toString(),
        assetSizeBytes: (chosen['size'] as num?)?.toInt() ?? 0,
      );

      if (releaseInfo.downloadUrl.isEmpty) {
        if (!silent) {
          state = state.copyWith(
            status: OtaStatus.error,
            message: 'Không tìm thấy đường dẫn tải APK cho $tagName.',
          );
        }
        return;
      }

      state = state.copyWith(
        status: OtaStatus.available,
        release: releaseInfo,
        downloadProgress: 0.0,
        clearDownloadedFile: true,
        bannerDismissedForSession: false,
        message: 'Đã có phiên bản mới $tagName (${releaseInfo.formattedSize}).',
      );
    } on DioException catch (e) {
      if (silent) return;
      final is404 = e.response?.statusCode == 404;
      state = state.copyWith(
        status: is404 ? OtaStatus.upToDate : OtaStatus.error,
        message: is404
            ? 'Chưa có bản phát hành mới trên GitHub.'
            : 'Không kiểm tra được cập nhật. Vui lòng kiểm tra kết nối mạng.',
      );
    } catch (_) {
      if (silent) return;
      state = state.copyWith(
        status: OtaStatus.error,
        message: 'Đã xảy ra lỗi khi kiểm tra cập nhật.',
      );
    }
  }

  Future<void> startFlexibleDownload() async {
    final release = state.release;
    if (release == null || state.status == OtaStatus.downloading) return;
    await loadAppInfo();

    final baseCache = state.cacheDir;
    if (baseCache.isEmpty) {
      state = state.copyWith(
        status: OtaStatus.error,
        message: 'Không xác định được thư mục bộ nhớ đệm ứng dụng.',
      );
      return;
    }

    final otaDir = Directory('$baseCache/ota');
    try {
      if (!otaDir.existsSync()) {
        otaDir.createSync(recursive: true);
      } else {
        for (final entity in otaDir.listSync()) {
          if (entity is File && entity.path.toLowerCase().endsWith('.apk')) {
            try {
              entity.deleteSync();
            } catch (_) {}
          }
        }
      }
    } catch (_) {}

    final safeTag = release.tagName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final destPath = '${otaDir.path}/cinestream_$safeTag.apk';

    _cancelToken?.cancel();
    _cancelToken = CancelToken();
    _lastProgressEmit = DateTime.fromMillisecondsSinceEpoch(0);
    _lastProgressVal = -1;

    state = state.copyWith(
      status: OtaStatus.downloading,
      downloadProgress: 0.0,
      bannerDismissedForSession: false,
      message: 'Đang tải ${release.tagName} ở chế độ nền...',
    );

    try {
      await _dio.download(
        release.downloadUrl,
        destPath,
        cancelToken: _cancelToken,
        onReceiveProgress: (received, total) {
          final effectiveTotal = total > 0 ? total : release.assetSizeBytes;
          if (effectiveTotal <= 0) return;
          final progress = (received / effectiveTotal).clamp(0.0, 1.0);
          final now = DateTime.now();
          final shouldEmit = (progress - _lastProgressVal).abs() >= 0.02 ||
              now.difference(_lastProgressEmit).inMilliseconds >= 150 ||
              progress >= 1.0;
          if (shouldEmit && mounted) {
            _lastProgressEmit = now;
            _lastProgressVal = progress;
            state = state.copyWith(downloadProgress: progress);
          }
        },
      );

      final file = File(destPath);
      if (!file.existsSync() || file.lengthSync() <= 0) {
        state = state.copyWith(
          status: OtaStatus.error,
          message: 'File APK tải về bị lỗi hoặc trống.',
        );
        return;
      }

      if (!mounted) return;
      state = state.copyWith(
        status: OtaStatus.readyToInstall,
        downloadProgress: 1.0,
        downloadedFilePath: destPath,
        bannerDismissedForSession: false,
        message: 'Đã tải xong ${release.tagName}. Sẵn sàng cài đặt.',
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        try {
          final f = File(destPath);
          if (f.existsSync()) f.deleteSync();
        } catch (_) {}
        if (!mounted) return;
        state = state.copyWith(
          status: OtaStatus.available,
          downloadProgress: 0.0,
          message: 'Đã hủy tải bản cập nhật.',
        );
        return;
      }
      if (!mounted) return;
      state = state.copyWith(
        status: OtaStatus.error,
        downloadProgress: 0.0,
        message: 'Tải bản cập nhật thất bại. Vui lòng thử lại.',
      );
    } catch (_) {
      if (!mounted) return;
      state = state.copyWith(
        status: OtaStatus.error,
        downloadProgress: 0.0,
        message: 'Không thể lưu file APK cập nhật.',
      );
    }
  }

  void cancelDownload() {
    _cancelToken?.cancel('user_cancelled');
  }

  Future<void> installDownloadedApk() async {
    final path = state.downloadedFilePath;
    if (path == null || path.isEmpty) return;

    try {
      final allowed =
          await _channel.invokeMethod<bool>('canRequestPackageInstalls') ?? false;
      if (!allowed) {
        state = state.copyWith(
          message:
              'Hãy cấp quyền "Cài đặt ứng dụng không xác định" cho CineStream, sau đó quay lại bấm Cài đặt ngay.',
        );
        await _channel.invokeMethod<bool>('openInstallSettings');
        return;
      }
      await _channel.invokeMethod<bool>('installApk', {'path': path});
    } on PlatformException catch (e) {
      state = state.copyWith(
        message: e.message ?? 'Không thể mở trình cài đặt APK.',
      );
    } catch (_) {
      state = state.copyWith(
        message: 'Không thể mở trình cài đặt APK.',
      );
    }
  }

  void dismissForSession() {
    state = state.copyWith(bannerDismissedForSession: true);
  }

  Future<void> skipReleaseVersion() async {
    final tag = state.release?.tagName;
    if (tag != null && tag.isNotEmpty) {
      await _cache.setString(LocalCache.keyDismissedUpdateTag, tag);
    }
    state = state.copyWith(
      status: OtaStatus.idle,
      bannerDismissedForSession: true,
      clearRelease: true,
      clearMessage: true,
    );
  }
}

final otaUpdateProvider =
    StateNotifierProvider<OtaUpdateController, OtaUpdateState>((ref) {
  return OtaUpdateController(ref.watch(localCacheProvider));
});

void showOtaReleaseNotesDialog(
  BuildContext context,
  OtaReleaseInfo release,
  AppThemePreset preset,
) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: preset.surfaceElevated,
      title: Text(release.title),
      content: SingleChildScrollView(
        child: Text(
          release.notes.isNotEmpty
              ? release.notes
              : 'Bản cập nhật ${release.tagName} (${release.formattedSize}).',
          style: TextStyle(color: preset.textSecondary, fontSize: 13.5, height: 1.45),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(ctx);
            launchUrl(
              Uri.parse(release.htmlUrl),
              mode: LaunchMode.externalApplication,
            );
          },
          child: const Text('Xem trên GitHub'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: preset.accent,
            foregroundColor: preset.accentInk,
          ),
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Đóng'),
        ),
      ],
    ),
  );
}

class OtaUpdateBanner extends ConsumerWidget {
  const OtaUpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ota = ref.watch(otaUpdateProvider);
    if (!ota.shouldShowBanner || ota.release == null) {
      return const SizedBox.shrink();
    }
    final settings = ref.watch(settingsControllerProvider);
    final preset = findThemePreset(settings.themePreset);
    final notifier = ref.read(otaUpdateProvider.notifier);
    final release = ota.release!;

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            decoration: BoxDecoration(
              color: preset.surfaceElevated.withOpacity(0.92),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: preset.accent.withOpacity(0.65), width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.45),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: preset.accent.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        ota.status == OtaStatus.readyToInstall
                            ? Icons.install_mobile_rounded
                            : Icons.system_update_rounded,
                        color: preset.accent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => showOtaReleaseNotesDialog(context, release, preset),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ota.status == OtaStatus.downloading
                                  ? 'Đang tải ${release.tagName} • ${(ota.downloadProgress * 100).round()}%'
                                  : ota.status == OtaStatus.readyToInstall
                                      ? 'Đã tải xong ${release.tagName}'
                                      : 'Cập nhật mới ${release.tagName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              ota.status == OtaStatus.downloading
                                  ? 'Bạn vẫn có thể xem phim bình thường'
                                  : ota.status == OtaStatus.readyToInstall
                                      ? 'Nhấn Cài đặt ngay để hoàn tất'
                                      : '${release.formattedSize.isNotEmpty ? "${release.formattedSize} • " : ""}Nhấn để xem thay đổi',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.2,
                                color: preset.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (ota.status == OtaStatus.available) ...[
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: Size.zero,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        ),
                        onPressed: notifier.dismissForSession,
                        child: Text(
                          'Để sau',
                          style: TextStyle(color: preset.textSecondary, fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 4),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: preset.accent,
                          foregroundColor: preset.accentInk,
                          minimumSize: Size.zero,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          shape: const StadiumBorder(),
                        ),
                        onPressed: notifier.startFlexibleDownload,
                        child: const Text(
                          'Tải nền',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Bỏ qua bản này',
                        icon: Icon(Icons.close_rounded, size: 17, color: preset.textSecondary),
                        onPressed: notifier.skipReleaseVersion,
                      ),
                    ] else if (ota.status == OtaStatus.downloading) ...[
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: Size.zero,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        onPressed: notifier.cancelDownload,
                        child: const Text(
                          'Hủy',
                          style: TextStyle(color: Color(0xFFF87171), fontSize: 12),
                        ),
                      ),
                    ] else if (ota.status == OtaStatus.readyToInstall) ...[
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: preset.accent,
                          foregroundColor: preset.accentInk,
                          minimumSize: Size.zero,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          shape: const StadiumBorder(),
                        ),
                        onPressed: notifier.installDownloadedApk,
                        child: const Text(
                          'Cài đặt ngay',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Ẩn',
                        icon: Icon(Icons.close_rounded, size: 17, color: preset.textSecondary),
                        onPressed: notifier.dismissForSession,
                      ),
                    ],
                  ],
                ),
                if (ota.status == OtaStatus.downloading) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: ota.downloadProgress > 0 ? ota.downloadProgress : null,
                      minHeight: 4,
                      backgroundColor: Colors.white12,
                      valueColor: AlwaysStoppedAnimation<Color>(preset.accent),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
