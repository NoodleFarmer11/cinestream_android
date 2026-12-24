import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../../core/config/app_constants.dart';
import '../../core/config/env.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/haptics.dart';
import '../../core/watch_party/watch_together_service.dart';
import '../../core/watch_party/watch_together_sheet.dart';
import '../../core/widgets/glass_widgets.dart';
import '../../data/models/movie_models.dart';
import '../../data/models/user_models.dart';
import '../../data/repositories/app_providers.dart';
import 'hls_adblock_proxy.dart';
import 'screen_line_helper.dart';
import 'subtitle_helper.dart';

const String _kMobileBrowserUa =
    'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

const MethodChannel _kDeviceChannel =
    MethodChannel('io.qzz.kawaihost.cinestream/device_controls');

const List<int> _kSubTextColors = [
  0xFFFFFFFF,
  0xFFFDE047,
  0xFF67E8F9,
  0xFF86EFAC,
  0xFFFCA5A5,
  0xFFE2E8F0,
];

const List<int> _kSubBgColors = [
  0xFF000000,
  0xFF0F172A,
  0xFF1E1B4B,
  0xFF450A0A,
  0xFFFFFFFF,
];

class PlayerScreen extends ConsumerStatefulWidget {
  final String slug;
  final int initialServer;
  final String initialEpSlug;
  final String initialPartyCode;
  final String initialPartyPasswordHash;

  const PlayerScreen({
    super.key,
    required this.slug,
    this.initialServer = 0,
    this.initialEpSlug = '',
    this.initialPartyCode = '',
    this.initialPartyPasswordHash = '',
  });

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  MovieDetail? _detail;
  List<MovieSummary> _relatedMovies = [];
  int _serverIdx = 0;
  int _epIdx = 0;
  int _epChunkIdx = 0;
  bool _loadingDetail = true;
  bool _loadingStream = false;
  bool _useEmbed = false;
  String? _embedUrl;
  String _hlsServerName = 'HLS';
  String _activeDirectProvider = 'kkphim'; // 'kkphim' | 'ophim'
  String _rawStreamUrl = '';
  bool _resolvingKk = false;
  bool _kkphimSkipDoneForEp = false;
  bool _embedCustomViewActive = false;
  VoidCallback? _embedCustomViewHideCallback;
  bool _embedToolbarExpanded = false;
  final HlsAdBlockProxy _hlsProxy = HlsAdBlockProxy();
  late final LibraryController _libraryNotifier;

  // Watch Together™ & A–B Loop state
  WatchTogetherController? _wtCtrl;
  WatchRemoteSyncEvent? _pendingRemoteSync;
  List<WatchPartyMember> _wtMembers = [];
  final List<WatchPartyChatMsg> _wtMessages = [];
  bool _wtDrawerOpen = false;
  String? _wtToastText;
  Timer? _wtToastTimer;
  int _wtCountdown = 0;
  Timer? _wtCountdownTimer;
  final TextEditingController _wtChatInput = TextEditingController();
  Duration? _loopA;
  Duration? _loopB;

  VideoPlayerController? _videoCtrl;
  WebViewController? _webCtrl;
  Timer? _progressTimer;
  Timer? _hideControlsTimer;
  Timer? _seekBadgeTimer;
  Timer? _doubleTapResetTimer;
  Timer? _singleTapTimer;
  Timer? _sleepTimer;
  Timer? _hudHideTimer;
  Duration? _sleepRemaining;
  bool _endedTriggered = false;
  DateTime _lastTickUiUpdate = DateTime.fromMillisecondsSinceEpoch(0);
  bool _lastIsPlayingState = false;
  bool _lastIsBufferingState = false;

  // Player UI state
  bool _isFullscreen = false;
  bool _showControls = true;
  bool _locked = false;
  bool _holding2x = false;
  double _baseSpeed = 1.0;
  String _seekFeedback = '';
  String _aspectMode = 'contain'; // contain | wide21 | cover
  bool _showRemainingTime = false;
  bool _synopsisExpanded = false;
  bool _isScrubbing = false;
  double _scrubMs = 0;
  bool _nextEpCancelled = false;

  // Double-tap YouTube-style seek state (conflict-free custom multi-tap)
  String? _doubleTapSide; // 'left' | 'right' | 'center'
  int _doubleTapAccumSec = 0;
  int _doubleTapSeq = 0;
  DateTime? _lastTapUpTime;
  Offset _lastTapUpPos = Offset.zero;

  // Netflix-style vertical swipe Brightness/Volume & horizontal quick-seek peek
  double _brightness = 0.6;
  double _volume = 0.7;
  bool _showBrightnessHud = false;
  bool _showVolumeHud = false;
  String? _activeDragMode; // 'brightness' | 'volume' | 'seek'
  bool _isHorizontalPeeking = false;
  int _dragStartPosMs = 0;
  double _peekTargetMs = 0;
  int _peekDeltaSec = 0;
  Offset _dragStartGlobal = Offset.zero;
  Offset _dragStartLocal = Offset.zero;
  DateTime _lastLivePeekSeek = DateTime.fromMillisecondsSinceEpoch(0);

  // 2-finger pinch-to-zoom & pan state
  double _zoomScale = 1.0;
  double _baseZoomScale = 1.0;
  Offset _panOffset = Offset.zero;
  Offset _lastFocalPoint = Offset.zero;
  bool _isPinching = false;

  // Interactive screen defect line editor ("Né sọc màn hình")
  bool _editingLines = false;
  String? _selectedLineId;

  // Subtitles state
  List<SubtitleCue> _subtitleCues = [];
  bool _previewSubtitle = false;
  bool _subtitleSheetOpen = false;
  String? _externalSubLabel;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    _libraryNotifier = ref.read(libraryControllerProvider.notifier);
    _serverIdx = widget.initialServer;
    final s = ref.read(settingsControllerProvider);
    _baseSpeed = s.playbackRate;
    _aspectMode = s.defaultAspectMode;
    _initDeviceLevels();
    _loadDetail();
    if (widget.initialPartyCode.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _startWatchTogetherRoom(
            roomCode: widget.initialPartyCode,
            isHost: false,
            passwordHash: widget.initialPartyPasswordHash,
          );
        }
      });
    }
  }

  Future<void> _initDeviceLevels() async {
    try {
      final b = await _kDeviceChannel.invokeMethod<double>('getBrightness');
      final v = await _kDeviceChannel.invokeMethod<double>('getVolume');
      if (mounted) {
        setState(() {
          if (b != null) _brightness = b.clamp(0.01, 1.0);
          if (v != null) _volume = v.clamp(0.0, 1.0);
        });
      }
    } catch (_) {}
  }

  Future<void> _setDeviceBrightness(double value) async {
    final clamped = value.clamp(0.01, 1.0);
    setState(() {
      _brightness = clamped;
      _showBrightnessHud = true;
      _showVolumeHud = false;
    });
    _resetHudTimer();
    try {
      await _kDeviceChannel.invokeMethod('setBrightness', {'value': clamped});
    } catch (_) {}
  }

  Future<void> _setDeviceVolume(double value) async {
    final clamped = value.clamp(0.0, 1.0);
    setState(() {
      _volume = clamped;
      _showVolumeHud = true;
      _showBrightnessHud = false;
    });
    _resetHudTimer();
    try {
      await _kDeviceChannel.invokeMethod('setVolume', {'value': clamped});
    } catch (_) {}
  }

  void _resetHudTimer() {
    _hudHideTimer?.cancel();
    _hudHideTimer = Timer(const Duration(milliseconds: 1100), () {
      if (mounted) {
        setState(() {
          _showBrightnessHud = false;
          _showVolumeHud = false;
        });
      }
    });
  }

  @override
  void dispose() {
    try {
      _kDeviceChannel.invokeMethod('resetBrightness');
    } catch (_) {}
    _restoreOrientation();
    _saveCurrentProgress();
    _progressTimer?.cancel();
    _hideControlsTimer?.cancel();
    _seekBadgeTimer?.cancel();
    _doubleTapResetTimer?.cancel();
    _singleTapTimer?.cancel();
    _sleepTimer?.cancel();
    _hudHideTimer?.cancel();
    _wtToastTimer?.cancel();
    _wtCountdownTimer?.cancel();
    _wtCtrl?.dispose();
    _wtChatInput.dispose();
    _disposeVideo();
    _hlsProxy.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  void _restoreOrientation() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
  }

  void _toggleFullscreen() {
    final next = !_isFullscreen;
    setState(() {
      _isFullscreen = next;
      _zoomScale = 1.0;
      _panOffset = Offset.zero;
      _showControls = true;
    });
    if (next) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      _restoreOrientation();
    }
    _scheduleHideControls();
  }

  void _disposeVideo() {
    _videoCtrl?.removeListener(_onVideoTick);
    _videoCtrl?.dispose();
    _videoCtrl = null;
  }

  EpisodeItem? get _currentEp {
    final det = _detail;
    if (det == null || det.servers.isEmpty) return null;
    final srv = det.servers[_serverIdx.clamp(0, det.servers.length - 1)];
    if (srv.items.isEmpty) return null;
    return srv.items[_epIdx.clamp(0, srv.items.length - 1)];
  }

  bool get _hasNextEpisode {
    final det = _detail;
    if (det == null || det.servers.isEmpty) return false;
    return _epIdx + 1 < det.servers[_serverIdx].items.length;
  }

  void _scheduleHideControls() {
    _hideControlsTimer?.cancel();
    if (_editingLines || _useEmbed || _locked || _isScrubbing || _subtitleSheetOpen) return;
    _hideControlsTimer = Timer(const Duration(seconds: 4), () {
      if (mounted &&
          _videoCtrl?.value.isPlaying == true &&
          !_editingLines &&
          !_isScrubbing &&
          !_subtitleSheetOpen) {
        setState(() => _showControls = false);
      }
    });
  }

  void _flashSeekFeedback(String text) {
    _seekBadgeTimer?.cancel();
    setState(() => _seekFeedback = text);
    _seekBadgeTimer = Timer(const Duration(milliseconds: 950), () {
      if (mounted) setState(() => _seekFeedback = '');
    });
  }

  String _findGenreSlug(String genreName) {
    final lower = genreName.trim().toLowerCase();
    for (final g in kGenres) {
      if (g.name.toLowerCase() == lower) return g.slug;
    }
    return '';
  }

  Future<void> _loadRelatedMovies(MovieDetail det) async {
    try {
      final api = ref.read(nguoncApiProvider);
      PaginatedMovies res;
      final genreSlug = det.genres.isNotEmpty ? _findGenreSlug(det.genres.first) : '';
      if (genreSlug.isNotEmpty) {
        res = await api.getFilmsByGenre(genreSlug, page: 1);
      } else {
        res = await api.getLatestFilms(page: 1);
      }
      final list = res.items.where((m) => m.slug != det.summary.slug).take(10).toList();
      if (mounted) {
        setState(() => _relatedMovies = list);
      }
    } catch (_) {}
  }

  Future<void> _loadDetail() async {
    try {
      final det = await ref.read(nguoncApiProvider).getFilmDetail(widget.slug);
      if (!mounted || det == null) {
        if (mounted) setState(() => _loadingDetail = false);
        return;
      }

      if (det.servers.isNotEmpty) {
        _serverIdx = widget.initialServer.clamp(0, det.servers.length - 1);
        final items = det.servers[_serverIdx].items;
        if (widget.initialEpSlug.isNotEmpty) {
          final found = items.indexWhere((e) => e.slug == widget.initialEpSlug);
          if (found >= 0) {
            _epIdx = found;
            _epChunkIdx = found ~/ 40;
          }
        }
      }

      setState(() {
        _detail = det;
        _loadingDetail = false;
      });
      unawaited(_loadRelatedMovies(det));
      await _loadCurrentEpisodeStream();
    } catch (_) {
      if (mounted) setState(() => _loadingDetail = false);
    }
  }

  Future<void> _switchDefaultServer(String targetSource) async {
    final normalized = targetSource == 'nguonc' ? 'nguonc' : 'kkphim';
    final settings = ref.read(settingsControllerProvider);
    AppHaptics.selection(settings.hapticEnabled);
    await ref
        .read(settingsControllerProvider.notifier)
        .update(settings.copyWith(defaultSource: normalized));
    _saveCurrentProgress();
    await _loadCurrentEpisodeStream(
      forceEmbed: normalized == 'nguonc',
      overrideSource: normalized,
    );
  }

  Future<void> _loadCurrentEpisodeStream({
    bool forceEmbed = false,
    String? overrideSource,
  }) async {
    final det = _detail;
    final ep = _currentEp;
    if (det == null || ep == null) return;

    _progressTimer?.cancel();
    _disposeVideo();
    _endedTriggered = false;
    _nextEpCancelled = false;
    _kkphimSkipDoneForEp = false;

    final settings = ref.read(settingsControllerProvider);
    final api = ref.read(nguoncApiProvider);
    final preferredSource =
        overrideSource ?? (forceEmbed ? 'nguonc' : settings.defaultSource);
    final wantDirect = preferredSource != 'nguonc' && !forceEmbed;
    final currentServerName = (det.servers.isNotEmpty)
        ? det.servers[_serverIdx.clamp(0, det.servers.length - 1)].serverName
        : '';

    setState(() {
      _loadingStream = true;
      _resolvingKk = wantDirect && ep.m3u8.isEmpty;
      _useEmbed = !wantDirect;
      _embedUrl = ep.embed;
      _zoomScale = 1.0;
      _panOffset = Offset.zero;
    });

    if (wantDirect) {
      String direct = ep.m3u8;
      String? altEmbed;
      String srvName = 'HLS';
      String provider = isKkphimUrl(direct) ? 'kkphim' : 'ophim';

      if (direct.isEmpty) {
        final resolved = await api.getDirectM3u8Stream(
          det.summary.slug,
          movieName: det.summary.name,
          originalName: det.summary.originalName,
          year: det.summary.year,
          epSlug: ep.slug,
          epName: ep.name,
          epIndex: _epIdx,
          preferredServerName: currentServerName,
        );
        if (resolved != null) {
          direct = resolved.m3u8;
          altEmbed = resolved.embed;
          srvName = resolved.serverName;
          provider = resolved.provider;
        }
      }

      if (!mounted) return;
      setState(() => _resolvingKk = false);
      if (altEmbed != null && altEmbed.isNotEmpty) {
        _embedUrl = altEmbed;
      }

      if (direct.isNotEmpty) {
        try {
          _rawStreamUrl = direct;
          _activeDirectProvider = provider;

          String playUrl = direct;
          if (settings.hlsAdBlockEnabled) {
            try {
              playUrl = await _hlsProxy.buildProxyUrl(
                direct,
                forceKkphimWindowTrim: provider == 'kkphim',
              );
            } catch (_) {
              playUrl = direct;
            }
          }

          final vc = VideoPlayerController.networkUrl(
            Uri.parse(playUrl),
            httpHeaders: const {
              'User-Agent': _kMobileBrowserUa,
            },
          );
          await vc.initialize();
          await vc.setPlaybackSpeed(_baseSpeed);

          final inParty = _wtCtrl != null || widget.initialPartyCode.trim().isNotEmpty;
          final hist = ref.read(libraryControllerProvider).findHistory(det.summary.slug);
          if (!inParty &&
              hist != null &&
              hist.lastEpSlug == ep.slug &&
              hist.progressSec > 5 &&
              hist.progressSec < vc.value.duration.inSeconds - 15) {
            await vc.seekTo(Duration(seconds: hist.progressSec));
          }

          vc.addListener(_onVideoTick);
          await vc.play();

          if (!mounted) {
            vc.dispose();
            return;
          }

          setState(() {
            _videoCtrl = vc;
            _hlsServerName = srvName;
            _useEmbed = false;
            _loadingStream = false;
            _showControls = true;
          });

          if (_pendingRemoteSync != null) {
            final queued = _pendingRemoteSync!;
            _pendingRemoteSync = null;
            _applyRemoteSync(queued);
          }
          if (_wtCtrl != null && !_wtCtrl!.isHost) {
            _wtCtrl!.requestSync();
          }

          _startProgressTimer();
          _scheduleHideControls();
          return;
        } catch (_) {
          // Fall back gracefully to WebView embed if HLS fails
        }
      }
    }

    _rawStreamUrl = '';
    _setupEmbedWebView(_embedUrl ?? ep.embed);
  }

  void _setupEmbedWebView(String url) {
    if (url.isEmpty) {
      if (mounted) {
        setState(() {
          _useEmbed = true;
          _loadingStream = false;
          _resolvingKk = false;
        });
      }
      return;
    }

    final ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(_kMobileBrowserUa)
      ..setBackgroundColor(Colors.black)
      ..addJavaScriptChannel(
        'FullscreenBridge',
        onMessageReceived: (msg) {
          if (!mounted) return;
          if (msg.message == 'enter') {
            if (!_embedCustomViewActive && !_isFullscreen) {
              _toggleFullscreen();
            }
          } else if (msg.message == 'exit') {
            if (_isFullscreen && !_embedCustomViewActive) {
              _toggleFullscreen();
            }
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (req) {
            final target = Uri.tryParse(req.url);
            final origin = Uri.tryParse(url);
            if (target == null) return NavigationDecision.prevent;
            if (req.isMainFrame &&
                req.url != 'about:blank' &&
                origin != null &&
                target.host != origin.host &&
                !target.host.contains('kawaihost.qzz.io') &&
                !target.host.contains('ophim') &&
                !target.host.contains('phimapi') &&
                !target.host.contains('kkphim') &&
                !target.host.contains('streamc')) {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      );

    final platformCtrl = ctrl.platform;
    if (platformCtrl is AndroidWebViewController) {
      platformCtrl.setMediaPlaybackRequiresUserGesture(false);
      platformCtrl.setCustomWidgetCallbacks(
        onShowCustomWidget: (Widget customView, VoidCallback onCustomWidgetHidden) {
          if (!mounted) {
            onCustomWidgetHidden();
            return;
          }
          _embedCustomViewActive = true;
          _embedCustomViewHideCallback = onCustomWidgetHidden;
          SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
          SystemChrome.setPreferredOrientations([
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]);

          Navigator.of(context)
              .push(
                MaterialPageRoute<void>(
                  fullscreenDialog: true,
                  builder: (ctx) {
                    final s = ref.read(settingsControllerProvider);
                    final avoid = s.avoidLinesEnabled && s.screenLines.isNotEmpty;
                    return PopScope(
                      canPop: true,
                      onPopInvokedWithResult: (didPop, _) {
                        if (didPop && _embedCustomViewActive) {
                          _embedCustomViewActive = false;
                          final cb = _embedCustomViewHideCallback;
                          _embedCustomViewHideCallback = null;
                          cb?.call();
                          _restoreOrientation();
                        }
                      },
                      child: Scaffold(
                        backgroundColor: Colors.black,
                        body: avoid
                            ? LayoutBuilder(
                                builder: (_, constraints) {
                                  final size = Size(
                                    constraints.maxWidth,
                                    constraints.maxHeight,
                                  );
                                  final regions = computeSafeVideoRegions(
                                    size,
                                    s.screenLines,
                                  );
                                  final idx = regions.isEmpty
                                      ? 0
                                      : s.preferredSafeRegion
                                          .clamp(0, regions.length - 1);
                                  final rect = regions.isEmpty
                                      ? Offset.zero & size
                                      : regions[idx].rect;
                                  return Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Positioned(
                                        left: rect.left,
                                        top: rect.top,
                                        width: rect.width,
                                        height: rect.height,
                                        child: customView,
                                      ),
                                    ],
                                  );
                                },
                              )
                            : SizedBox.expand(child: customView),
                      ),
                    );
                  },
                ),
              )
              .whenComplete(() {
                if (_embedCustomViewActive) {
                  _embedCustomViewActive = false;
                  final cb = _embedCustomViewHideCallback;
                  _embedCustomViewHideCallback = null;
                  cb?.call();
                  _restoreOrientation();
                }
              });
        },
        onHideCustomWidget: () {
          if (!_embedCustomViewActive) return;
          _embedCustomViewActive = false;
          _embedCustomViewHideCallback = null;
          if (mounted && Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
          _restoreOrientation();
        },
      );
    }

    final safeUrl = const HtmlEscape(HtmlEscapeMode.attribute).convert(url);
    final wrapperHtml = '''
<!doctype html>
<html>
<head>
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<style>
  html,body{margin:0;padding:0;width:100%;height:100%;background:#000;overflow:hidden}
  iframe{border:0;width:100%;height:100%;display:block}
</style>
</head>
<body>
<iframe src="$safeUrl" allowfullscreen webkitallowfullscreen mozallowfullscreen allow="autoplay; fullscreen; encrypted-media; picture-in-picture"></iframe>
<script>
  function notifyFs() {
    var fs = Boolean(document.fullscreenElement || document.webkitFullscreenElement);
    try { FullscreenBridge.postMessage(fs ? 'enter' : 'exit'); } catch (e) {}
  }
  document.addEventListener('fullscreenchange', notifyFs);
  document.addEventListener('webkitfullscreenchange', notifyFs);
</script>
</body>
</html>
''';
    ctrl.loadHtmlString(wrapperHtml, baseUrl: '${Env.siteUrl}/');

    if (mounted) {
      setState(() {
        _webCtrl = ctrl;
        _useEmbed = true;
        _loadingStream = false;
        _resolvingKk = false;
        _showControls = true;
      });
    }
  }

  void _startProgressTimer() {
    _progressTimer?.cancel();
    _progressTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _saveCurrentProgress();
    });
  }

  void _saveCurrentProgress() {
    final det = _detail;
    final ep = _currentEp;
    if (det == null || ep == null) return;
    final pos = _videoCtrl?.value.position.inSeconds ?? 0;
    final dur = _videoCtrl?.value.duration.inSeconds ?? 0;
    _libraryNotifier.saveWatchProgress(
      movie: det.summary,
      serverIndex: _serverIdx,
      epSlug: ep.slug,
      epName: ep.name,
      progressSec: pos,
      durationSec: dur,
    );
  }

  void _seekRelative(int seconds, {bool flash = true}) {
    final vc = _videoCtrl;
    if (vc == null || !vc.value.isInitialized) return;
    final target = vc.value.position + Duration(seconds: seconds);
    final clamped = target < Duration.zero
        ? Duration.zero
        : (target > vc.value.duration ? vc.value.duration : target);
    vc.seekTo(clamped);
    _broadcastLocalSync('seek', overridePos: clamped);
    if (flash) {
      _flashSeekFeedback(seconds > 0 ? '+${seconds}s' : '${seconds}s');
    }
    _scheduleHideControls();
  }

  void _triggerDoubleTapSeek(String side) {
    final delta = side == 'left' ? -10 : 10;
    AppHaptics.selection(ref.read(settingsControllerProvider).hapticEnabled);
    _seekRelative(delta, flash: false);
    _doubleTapResetTimer?.cancel();
    setState(() {
      if (_doubleTapSide == side) {
        _doubleTapAccumSec += delta;
      } else {
        _doubleTapSide = side;
        _doubleTapAccumSec = delta;
      }
      _doubleTapSeq++;
    });
    _doubleTapResetTimer = Timer(const Duration(milliseconds: 800), () {
      if (mounted) {
        setState(() {
          _doubleTapSide = null;
          _doubleTapAccumSec = 0;
        });
      }
    });
  }

  void _handlePlayerTapUp(TapUpDetails details, double viewportWidth) {
    if (_editingLines || _useEmbed || _videoCtrl == null) return;
    _singleTapTimer?.cancel();

    if (_locked) {
      setState(() => _showControls = !_showControls);
      return;
    }

    final now = DateTime.now();
    final x = details.localPosition.dx;
    final side = x < viewportWidth * 0.36
        ? 'left'
        : (x > viewportWidth * 0.64 ? 'right' : 'center');

    // Case 1: Active YouTube double-tap seek window on the SAME side -> stack instantly
    if (_doubleTapSide == side && (side == 'left' || side == 'right')) {
      _lastTapUpTime = now;
      _lastTapUpPos = details.localPosition;
      _triggerDoubleTapSeek(side);
      return;
    }

    // Case 2: Fresh double-tap (<= 280ms and <= 90px apart)
    final isDoubleTap = _lastTapUpTime != null &&
        now.difference(_lastTapUpTime!).inMilliseconds <= 280 &&
        (details.localPosition - _lastTapUpPos).distance <= 90;

    if (isDoubleTap) {
      _lastTapUpTime = null;
      if (side == 'left' || side == 'right') {
        _triggerDoubleTapSeek(side);
      } else {
        _togglePlayPause();
        _flashSeekFeedback(_videoCtrl?.value.isPlaying == true ? 'Tạm dừng' : 'Phát tiếp');
      }
      return;
    }

    // Case 3: Single tap — toggle controls cleanly with instant hide in center
    _lastTapUpTime = now;
    _lastTapUpPos = details.localPosition;
    final delayMs = (_showControls && side == 'center') ? 0 : 170;
    if (delayMs == 0) {
      _hideControlsTimer?.cancel();
      setState(() => _showControls = false);
      return;
    }
    _singleTapTimer = Timer(Duration(milliseconds: delayMs), () {
      if (!mounted) return;
      setState(() => _showControls = !_showControls);
      if (_showControls) {
        _scheduleHideControls();
      } else {
        _hideControlsTimer?.cancel();
      }
    });
  }

  void _showWtToast(String text) {
    _wtToastTimer?.cancel();
    if (!mounted) return;
    setState(() => _wtToastText = text);
    _wtToastTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _wtToastText = null);
    });
  }

  void _startWtCountdown(int seconds) {
    _wtCountdownTimer?.cancel();
    var left = seconds.clamp(1, 5);
    setState(() => _wtCountdown = left);
    _wtCountdownTimer = Timer.periodic(const Duration(milliseconds: 900), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      left -= 1;
      if (left <= 0) {
        t.cancel();
        setState(() => _wtCountdown = 0);
        _videoCtrl?.play();
      } else {
        setState(() => _wtCountdown = left);
      }
    });
  }

  double _currentCanonicalTimeSec(VideoPlayerController vc) {
    final localSec = vc.value.position.inMilliseconds / 1000.0;
    return localTimeToCanonicalRawTime(
      localSec,
      _hlsProxy.removedRanges(_rawStreamUrl),
    );
  }

  double _canonicalToLocalSec(double rawSec, VideoPlayerController vc) {
    final ranges = _hlsProxy.removedRanges(_rawStreamUrl);
    var localSec = canonicalRawTimeToLocalTime(rawSec, ranges);
    final settings = ref.read(settingsControllerProvider);
    if (ranges.isEmpty &&
        settings.hlsAdBlockEnabled &&
        _activeDirectProvider == 'kkphim' &&
        !_hlsProxy.wasTrimmed(_rawStreamUrl) &&
        vc.value.duration.inSeconds >= kKkphimMinEpisodeDurationSec.toInt() &&
        localSec >= kKkphimAdWindowStartSec &&
        localSec < kKkphimAdWindowEndSec) {
      _kkphimSkipDoneForEp = true;
      localSec = kKkphimAdWindowEndSec + 0.2;
    }
    return localSec;
  }

  void _broadcastLocalSync(String action, {Duration? overridePos}) {
    final wt = _wtCtrl;
    final vc = _videoCtrl;
    if (wt == null || vc == null || !vc.value.isInitialized) return;
    if (!wt.canBroadcastLocal) return;
    final pos = overridePos ?? vc.value.position;
    final localSec = pos.inMilliseconds / 1000.0;
    final rawSec = localTimeToCanonicalRawTime(
      localSec,
      _hlsProxy.removedRanges(_rawStreamUrl),
    );
    wt.sendSync(
      action,
      time: localSec,
      rawTime: rawSec,
      rate: _baseSpeed,
      isPlaying: action == 'play'
          ? true
          : (action == 'pause' ? false : vc.value.isPlaying),
    );
  }

  void _applyRemoteSync(WatchRemoteSyncEvent ev) {
    final vc = _videoCtrl;
    if (vc == null || !vc.value.isInitialized) {
      _pendingRemoteSync = ev;
      return;
    }
    final isPlayState = ev.action == 'play' || ev.isPlaying == true;
    final elapsedSec = isPlayState
        ? (DateTime.now().difference(ev.receivedAt).inMilliseconds / 1000.0)
                .clamp(0.0, 12.0) *
            ev.rate
        : 0.0;
    double? targetLocal;
    if (ev.rawTime != null) {
      targetLocal = _canonicalToLocalSec(ev.rawTime! + elapsedSec, vc);
    } else if (ev.time != null) {
      targetLocal = ev.time! + elapsedSec;
    }
    if (targetLocal != null) {
      final durSec = vc.value.duration.inMilliseconds / 1000.0;
      final clamped = durSec > 0 ? targetLocal.clamp(0.0, durSec) : max(0.0, targetLocal);
      final curSec = vc.value.position.inMilliseconds / 1000.0;
      if ((curSec - clamped).abs() > 1.2) {
        vc.seekTo(Duration(milliseconds: (clamped * 1000).round()));
      }
    }
    if (ev.action == 'play') {
      vc.play();
    } else if (ev.action == 'pause') {
      vc.pause();
    }
  }

  void _startWatchTogetherRoom({
    required String roomCode,
    required bool isHost,
    String passwordHash = '',
    bool isPublic = true,
  }) {
    _wtCtrl?.dispose();
    final userName = ref.read(authControllerProvider).user?.fullName ?? 'Khách';
    final det = _detail;
    final ep = _currentEp;
    setState(() {
      _wtMembers = [];
      _wtMessages.clear();
      _wtDrawerOpen = true;
    });
    _wtCtrl = WatchTogetherController(
      roomId: roomCode,
      isHost: isHost,
      userName: userName,
      movieSlug: widget.slug,
      movieTitle: det?.summary.name ?? widget.slug,
      epSlug: ep?.slug ?? widget.initialEpSlug,
      epName: ep?.name ?? '1',
      serverIdx: _serverIdx,
      poster: det?.summary.verticalPoster ?? '',
      passwordHash: passwordHash,
      isPublic: isPublic,
      getPlaybackState: () {
        final vc = _videoCtrl;
        if (vc == null || !vc.value.isInitialized) return null;
        final localSec = vc.value.position.inMilliseconds / 1000.0;
        return WatchPlaybackState(
          time: localSec,
          rawTime: _currentCanonicalTimeSec(vc),
          isPlaying: vc.value.isPlaying,
          rate: _baseSpeed,
        );
      },
      onStatusChange: (st) {
        if (!mounted) return;
        if (st == 'connected') {
          final msg = 'Đã vào phòng ${normalizeWatchRoomCode(roomCode)}';
          _showWtToast(msg);
          setState(() {
            _wtMessages.add(WatchPartyChatMsg(
              senderName: 'Hệ thống',
              text: msg,
              isSystem: true,
              ts: DateTime.now(),
            ));
          });
          if (!isHost && _videoCtrl?.value.isInitialized == true) {
            _wtCtrl?.requestSync();
          }
        }
      },
      onMembersChange: (list) {
        if (mounted) setState(() => _wtMembers = list);
      },
      onMemberEvent: (type, name, count) {
        if (!mounted) return;
        final text = type == 'join'
            ? '$name đã vào phòng ($count)'
            : '$name đã rời phòng ($count)';
        _showWtToast(text);
        setState(() {
          _wtMessages.add(WatchPartyChatMsg(
            senderName: 'Hệ thống',
            text: text,
            isSystem: true,
            ts: DateTime.now(),
          ));
        });
      },
      onAuthResult: (ok) {
        if (!mounted) return;
        if (!ok) {
          _showWtToast('Sai mật khẩu phòng Watch Together™!');
          _leaveWatchTogether();
          final preset = findThemePreset(ref.read(settingsControllerProvider).themePreset);
          showWatchTogetherSheet(
            context,
            preset: preset,
            canCreate: false,
            initialCode: roomCode,
            movieTitle: _detail?.summary.name,
          ).then((res) {
            if (res == null || !mounted) return;
            _startWatchTogetherRoom(
              roomCode: res.roomCode,
              isHost: false,
              passwordHash: res.passwordHash,
            );
          });
        } else {
          _showWtToast('Mật khẩu hợp lệ — đã đồng bộ phòng!');
        }
      },
      onRemoteSync: _applyRemoteSync,
      onChat: (msg) {
        if (mounted) setState(() => _wtMessages.add(msg));
      },
      onReaction: (kind, sender) {
        if (mounted) _showWtToast('$sender thả $kind');
      },
      onCountdown: (sec) {
        if (mounted) {
          _showWtToast('Bắt đầu phát sau $sec giây…');
          _startWtCountdown(sec);
        }
      },
    );
  }

  void _leaveWatchTogether() {
    _wtCtrl?.dispose();
    _wtCtrl = null;
    _pendingRemoteSync = null;
    if (mounted) {
      setState(() {
        _wtDrawerOpen = false;
        _wtMembers = [];
      });
    }
    _showWtToast('Đã rời phòng Watch Together™');
  }

  Future<void> _openWatchTogetherDialog(AppThemePreset preset) async {
    if (_wtCtrl != null) {
      setState(() => _wtDrawerOpen = !_wtDrawerOpen);
      return;
    }
    if (_videoCtrl == null || _useEmbed) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Watch Together™ không hỗ trợ nguồn NguonC — vui lòng chuyển sang máy chủ KKPhim (HLS)!'),
          ),
        );
      }
      return;
    }
    final isLoggedIn = ref.read(authControllerProvider).user != null;
    final res = await showWatchTogetherSheet(
      context,
      preset: preset,
      canCreate: true,
      isLoggedIn: isLoggedIn,
      onRequireAuth: () => context.push('/auth'),
      movieTitle: _detail?.summary.name,
    );
    if (res == null || !mounted) return;
    _startWatchTogetherRoom(
      roomCode: res.roomCode,
      isHost: res.isHost,
      passwordHash: res.passwordHash,
      isPublic: res.isPublic,
    );
  }

  void _togglePlayPause() {
    final vc = _videoCtrl;
    if (vc == null || !vc.value.isInitialized) return;
    if (vc.value.isPlaying) {
      vc.pause();
      _broadcastLocalSync('pause');
      setState(() => _showControls = true);
      _hideControlsTimer?.cancel();
    } else {
      vc.play();
      _broadcastLocalSync('play');
      _scheduleHideControls();
    }
  }

  void _onVideoTick() {
    final vc = _videoCtrl;
    if (vc == null || !mounted || !vc.value.isInitialized) return;
    final dur = vc.value.duration;
    final pos = vc.value.position;

    // A–B Loop clamping
    if (_loopA != null && _loopB != null && _loopB! > _loopA! && pos >= _loopB!) {
      vc.seekTo(_loopA!);
      return;
    }

    final settings = ref.read(settingsControllerProvider);
    // Runtime fallback guard for KKPhim 14:59–15:36 if manifest wasn't trimmed
    if (settings.hlsAdBlockEnabled &&
        !_kkphimSkipDoneForEp &&
        _activeDirectProvider == 'kkphim' &&
        !_hlsProxy.wasTrimmed(_rawStreamUrl) &&
        _hlsProxy.removedRanges(_rawStreamUrl).isEmpty &&
        dur.inSeconds >= kKkphimMinEpisodeDurationSec.toInt() &&
        pos.inSeconds >= kKkphimAdWindowStartSec.toInt() &&
        pos.inSeconds < kKkphimAdWindowEndSec.toInt()) {
      _kkphimSkipDoneForEp = true;
      vc.seekTo(Duration(seconds: kKkphimAdWindowEndSec.toInt()));
      _flashSeekFeedback('Đã bỏ qua quảng cáo 14:59–15:36');
      return;
    }

    if (dur.inSeconds > 20 && pos.inSeconds >= dur.inSeconds - 2 && !_endedTriggered) {
      _endedTriggered = true;
      _saveCurrentProgress();
      if (settings.autoNext && _hasNextEpisode && !_nextEpCancelled) {
        _playNextEpisode();
        return;
      }
    }

    final now = DateTime.now();
    final isPlaying = vc.value.isPlaying;
    final isBuffering = vc.value.isBuffering;
    final stateChanged = isPlaying != _lastIsPlayingState || isBuffering != _lastIsBufferingState;
    if (stateChanged || now.difference(_lastTickUiUpdate).inMilliseconds >= 250) {
      _lastTickUiUpdate = now;
      _lastIsPlayingState = isPlaying;
      _lastIsBufferingState = isBuffering;
      if (mounted) setState(() {});
    }
  }

  void _playPrevEpisode() {
    if (_epIdx <= 0) return;
    _saveCurrentProgress();
    setState(() {
      _epIdx--;
      _epChunkIdx = _epIdx ~/ 40;
    });
    _loadCurrentEpisodeStream();
  }

  void _playNextEpisode() {
    if (!_hasNextEpisode) return;
    _saveCurrentProgress();
    setState(() {
      _epIdx++;
      _epChunkIdx = _epIdx ~/ 40;
    });
    _loadCurrentEpisodeStream();
  }

  void _cycleAspectMode() {
    const modes = ['contain', 'wide21', 'cover'];
    final next = modes[(modes.indexOf(_aspectMode) + 1) % modes.length];
    setState(() => _aspectMode = next);
    const labels = {
      'contain': 'Vừa khung (16:9)',
      'wide21': 'Rạp phim (21:9)',
      'cover': 'Tràn viền',
    };
    _flashSeekFeedback(labels[next] ?? next);
    _scheduleHideControls();
  }

  String _aspectLabel(String mode) {
    switch (mode) {
      case 'wide21':
        return '21:9';
      case 'cover':
        return 'Tràn';
      default:
        return 'Vừa';
    }
  }

  void _setSleepTimer(int minutes) {
    _sleepTimer?.cancel();
    if (minutes <= 0) {
      setState(() => _sleepRemaining = null);
      _flashSeekFeedback('Đã tắt hẹn giờ');
      return;
    }
    setState(() => _sleepRemaining = Duration(minutes: minutes));
    _flashSeekFeedback('Hẹn giờ tắt: $minutes phút');
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _sleepRemaining == null) {
        t.cancel();
        return;
      }
      final next = _sleepRemaining! - const Duration(seconds: 1);
      if (next <= Duration.zero) {
        t.cancel();
        _videoCtrl?.pause();
        setState(() => _sleepRemaining = null);
        _flashSeekFeedback('Đã tạm dừng theo hẹn giờ');
      } else {
        setState(() => _sleepRemaining = next);
      }
    });
  }

  void _addDefectLine(bool isVertical) {
    final settings = ref.read(settingsControllerProvider);
    final id = 'ln_${DateTime.now().microsecondsSinceEpoch}';
    final line = ScreenDefectLine(
      id: id,
      isVertical: isVertical,
      position: isVertical ? 0.25 : 0.72,
      thickness: 0.05,
    );
    final nextLines = [...settings.screenLines, line];
    ref.read(settingsControllerProvider.notifier).update(
          settings.copyWith(
            avoidLinesEnabled: true,
            screenLines: nextLines,
            preferredSafeRegion: 0,
          ),
        );
    setState(() {
      _editingLines = true;
      _selectedLineId = id;
    });
  }

  void _updateDefectLine(ScreenDefectLine updated) {
    final settings = ref.read(settingsControllerProvider);
    final nextLines = settings.screenLines
        .map((l) => l.id == updated.id ? updated : l)
        .toList();
    ref.read(settingsControllerProvider.notifier).update(
          settings.copyWith(screenLines: nextLines),
        );
  }

  void _deleteSelectedLine() {
    if (_selectedLineId == null) return;
    final settings = ref.read(settingsControllerProvider);
    final nextLines = settings.screenLines
        .where((l) => l.id != _selectedLineId)
        .toList();
    ref.read(settingsControllerProvider.notifier).update(
          settings.copyWith(
            screenLines: nextLines,
            avoidLinesEnabled: nextLines.isNotEmpty && settings.avoidLinesEnabled,
            preferredSafeRegion: 0,
          ),
        );
    setState(() {
      _selectedLineId = nextLines.isNotEmpty ? nextLines.first.id : null;
    });
  }

  void _openSubtitleSheet(AppThemePreset preset) {
    _hideControlsTimer?.cancel();
    setState(() {
      _subtitleSheetOpen = true;
      _previewSubtitle = true;
    });
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: preset.surfaceElevated,
      barrierColor: Colors.black.withOpacity(0.28),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Consumer(
        builder: (context, sheetRef, _) {
          final settings = sheetRef.watch(settingsControllerProvider);
          final style = settings.subtitleStyle;
          void updateStyle(SubtitleStyleSettings next) {
            sheetRef
                .read(settingsControllerProvider.notifier)
                .update(settings.copyWith(subtitleStyle: next));
          }

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: _isFullscreen ? 0.85 : 0.58,
            minChildSize: 0.4,
            maxChildSize: 0.9,
            builder: (_, scrollCtrl) => ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.subtitles_rounded, color: preset.accent, size: 22),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Cài đặt phụ đề',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                    ),
                    TextButton(
                      onPressed: () => updateStyle(const SubtitleStyleSettings()),
                      child: Text('Mặc định', style: TextStyle(color: preset.accent)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                // Live preview strip inside sheet for clarity
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.55),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white.withOpacity(0.1)),
                  ),
                  alignment: Alignment.center,
                  child: StyledSubtitleOverlay(
                    text: 'Xin chào! Đây là bản xem trước phụ đề CineStream.',
                    style: style,
                    maxWidth: 320,
                    compact: true,
                  ),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Bật phụ đề tùy chỉnh', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    _subtitleCues.isNotEmpty
                        ? 'Đang nạp ${_subtitleCues.length} dòng (${_externalSubLabel ?? "phụ đề ngoài"})'
                        : 'Chưa nạp file .srt / .vtt — đang xem trước trực tiếp',
                    style: TextStyle(fontSize: 11.5, color: preset.textSecondary),
                  ),
                  value: style.enabled,
                  activeThumbColor: preset.accent,
                  onChanged: (v) => updateStyle(style.copyWith(enabled: v)),
                ),
                const SizedBox(height: 4),
                Text('Font chữ', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: preset.textSecondary)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final f in [
                      ('sans', 'Sans'),
                      ('serif', 'Serif'),
                      ('rounded', 'Tròn'),
                      ('mono', 'Mono'),
                    ])
                      ChoiceChip(
                        label: Text(f.$2),
                        selected: style.fontFamily == f.$1,
                        selectedColor: preset.accent,
                        labelStyle: TextStyle(
                          color: style.fontFamily == f.$1 ? preset.accentInk : preset.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                        onSelected: (_) => updateStyle(style.copyWith(fontFamily: f.$1)),
                      ),
                    FilterChip(
                      label: const Text('In đậm'),
                      selected: style.isBold,
                      selectedColor: preset.accent,
                      labelStyle: TextStyle(
                        color: style.isBold ? preset.accentInk : preset.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                      onSelected: (v) => updateStyle(style.copyWith(isBold: v)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _LabeledSlider(
                  label: 'Cỡ chữ',
                  valueLabel: '${style.fontSize.round()} pt',
                  value: style.fontSize,
                  min: 12,
                  max: 34,
                  accent: preset.accent,
                  onChanged: (v) => updateStyle(style.copyWith(fontSize: v)),
                ),
                const SizedBox(height: 8),
                Text('Màu chữ', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: preset.textSecondary)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  children: _kSubTextColors.map((c) {
                    final selected = style.textColor == c;
                    return GestureDetector(
                      onTap: () => updateStyle(style.copyWith(textColor: c)),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected ? preset.accent : Colors.white24,
                            width: selected ? 3 : 1.5,
                          ),
                        ),
                        child: selected
                            ? const Icon(Icons.check_rounded, size: 16, color: Colors.black87)
                            : null,
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Text('Kiểu viền / Đổ bóng', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: preset.textSecondary)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in [
                      ('none', 'Không'),
                      ('outline', 'Viền'),
                      ('shadow', 'Đổ bóng'),
                      ('raised', 'Nổi 3D'),
                    ])
                      ChoiceChip(
                        label: Text(e.$2),
                        selected: style.edgeStyle == e.$1,
                        selectedColor: preset.accent,
                        labelStyle: TextStyle(
                          color: style.edgeStyle == e.$1 ? preset.accentInk : preset.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                        onSelected: (_) => updateStyle(style.copyWith(edgeStyle: e.$1)),
                      ),
                  ],
                ),
                if (style.edgeStyle != 'none') ...[
                  const SizedBox(height: 10),
                  _LabeledSlider(
                    label: 'Độ dày viền / bóng',
                    valueLabel: style.edgeWidth.toStringAsFixed(1),
                    value: style.edgeWidth,
                    min: 0.0,
                    max: 4.0,
                    accent: preset.accent,
                    onChanged: (v) => updateStyle(style.copyWith(edgeWidth: v)),
                  ),
                  const SizedBox(height: 6),
                  Text('Màu viền / bóng', style: TextStyle(fontSize: 12, color: preset.textSecondary)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    children: _kSubBgColors.map((c) {
                      final selected = style.edgeColor == c;
                      return GestureDetector(
                        onTap: () => updateStyle(style.copyWith(edgeColor: c)),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: Color(c),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected ? preset.accent : Colors.white30,
                              width: selected ? 2.5 : 1.2,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 14),
                Text('Màu nền phụ đề', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: preset.textSecondary)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  children: _kSubBgColors.map((c) {
                    final selected = style.bgColor == c;
                    return GestureDetector(
                      onTap: () => updateStyle(style.copyWith(bgColor: c)),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected ? preset.accent : Colors.white30,
                            width: selected ? 2.5 : 1.2,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                _LabeledSlider(
                  label: 'Độ mờ nền',
                  valueLabel: '${(style.bgOpacity * 100).round()}%',
                  value: style.bgOpacity,
                  min: 0.0,
                  max: 0.9,
                  accent: preset.accent,
                  onChanged: (v) => updateStyle(style.copyWith(bgOpacity: v)),
                ),
                _LabeledSlider(
                  label: 'Vị trí dọc (cách đáy)',
                  valueLabel: '${(style.bottomOffset * 100).round()}%',
                  value: style.bottomOffset,
                  min: 0.04,
                  max: 0.30,
                  accent: preset.accent,
                  onChanged: (v) => updateStyle(style.copyWith(bottomOffset: v)),
                ),
                _LabeledSlider(
                  label: 'Độ trễ đồng bộ',
                  valueLabel: '${style.delaySec >= 0 ? "+" : ""}${style.delaySec.toStringAsFixed(1)}s',
                  value: style.delaySec,
                  min: -5.0,
                  max: 5.0,
                  accent: preset.accent,
                  onChanged: (v) => updateStyle(style.copyWith(delaySec: v)),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.link_rounded, size: 18),
                        label: const Text('Nạp .SRT / .VTT'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: preset.accent,
                          side: BorderSide(color: preset.accent.withOpacity(0.55)),
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _openLoadSubtitleDialog(preset);
                        },
                      ),
                    ),
                    if (_subtitleCues.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        label: const Text('Gỡ phụ đề'),
                        onPressed: () {
                          setState(() {
                            _subtitleCues = [];
                            _externalSubLabel = null;
                          });
                        },
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Lưu ý: Phụ đề gắn cứng (hardsub) trong luồng video Vietsub không thể ẩn hoặc đổi font trực tiếp. Bộ tùy chỉnh áp dụng cho phụ đề rời (.srt / .vtt).',
                  style: TextStyle(fontSize: 11, color: preset.textSecondary, height: 1.35),
                ),
              ],
            ),
          );
        },
      ),
    ).whenComplete(() {
      if (mounted) {
        setState(() {
          _subtitleSheetOpen = false;
          _previewSubtitle = false;
        });
        _scheduleHideControls();
      }
    });
  }

  void _openLoadSubtitleDialog(AppThemePreset preset) {
    final textCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: preset.surfaceElevated,
        title: const Text('Nạp phụ đề ngoài (.srt / .vtt)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Dán URL trực tiếp tới file .srt/.vtt hoặc dán thẳng nội dung phụ đề.',
              style: TextStyle(fontSize: 12.5, color: preset.textSecondary),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: textCtrl,
              maxLines: 5,
              minLines: 2,
              decoration: const InputDecoration(
                hintText: 'https://...sub.srt hoặc nội dung SRT/VTT...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: preset.accent,
              foregroundColor: preset.accentInk,
            ),
            onPressed: () async {
              final raw = textCtrl.text.trim();
              Navigator.pop(ctx);
              if (raw.isEmpty) return;
              try {
                String content = raw;
                String label = 'Nội dung dán';
                if (raw.startsWith('http://') || raw.startsWith('https://')) {
                  final resp = await Dio().get<String>(raw);
                  content = resp.data ?? '';
                  final segs = Uri.tryParse(raw)?.pathSegments;
                  label = (segs != null && segs.isNotEmpty) ? segs.last : 'URL phụ đề';
                }
                final parsed = parseSubtitleText(content);
                if (!mounted) return;
                if (parsed.isEmpty) {
                  _flashSeekFeedback('Không tìm thấy dòng phụ đề hợp lệ');
                } else {
                  setState(() {
                    _subtitleCues = parsed;
                    _externalSubLabel = label;
                  });
                  _flashSeekFeedback('Đã nạp ${parsed.length} dòng phụ đề');
                }
              } catch (_) {
                if (mounted) _flashSeekFeedback('Không tải được file phụ đề');
              }
            },
            child: const Text('Nạp phụ đề'),
          ),
        ],
      ),
    );
  }

  void _openPlayerSettingsSheet(AppThemePreset preset) {
    _hideControlsTimer?.cancel();
    final det = _detail;
    final ep = _currentEp;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: preset.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Consumer(
        builder: (context, sheetRef, _) {
          final settings = sheetRef.watch(settingsControllerProvider);
          final avoidActive = settings.avoidLinesEnabled && settings.screenLines.isNotEmpty;
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: _isFullscreen ? 0.85 : 0.65,
            minChildSize: 0.4,
            maxChildSize: 0.92,
            builder: (_, scrollCtrl) => ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.tune_rounded, color: preset.accent, size: 22),
                    const SizedBox(width: 8),
                    const Text(
                      'Cài đặt phát video',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text('Tốc độ phát', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: preset.textSecondary)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0].map((s) {
                    final active = _baseSpeed == s;
                    return ChoiceChip(
                      label: Text('${s}x'),
                      selected: active,
                      selectedColor: preset.accent,
                      labelStyle: TextStyle(
                        color: active ? preset.accentInk : preset.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                      onSelected: (_) {
                        setState(() => _baseSpeed = s);
                        _videoCtrl?.setPlaybackSpeed(s);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Text('Tỷ lệ khung hình', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: preset.textSecondary)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    ('contain', 'Vừa khung (16:9)'),
                    ('wide21', 'Rạp phim (21:9)'),
                    ('cover', 'Tràn viền'),
                  ].map((m) {
                    final active = _aspectMode == m.$1;
                    return ChoiceChip(
                      label: Text(m.$2),
                      selected: active,
                      selectedColor: preset.accent,
                      labelStyle: TextStyle(
                        color: active ? preset.accentInk : preset.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                      onSelected: (_) => setState(() => _aspectMode = m.$1),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Text('Bỏ qua giới thiệu', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: preset.textSecondary)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [60, 85, 90, 120].map((sec) {
                    final active = settings.skipIntroSeconds == sec;
                    return ChoiceChip(
                      label: Text('${sec}s'),
                      selected: active,
                      selectedColor: preset.accent,
                      labelStyle: TextStyle(
                        color: active ? preset.accentInk : preset.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                      onSelected: (_) => sheetRef
                          .read(settingsControllerProvider.notifier)
                          .update(settings.copyWith(skipIntroSeconds: sec)),
                    );
                    }).toList(),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Hiển thị nút Bỏ qua Intro (+${settings.skipIntroSeconds}s)',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    'Ẩn hoặc hiện nút tua nhanh phần mở đầu trên trình phát',
                    style: TextStyle(fontSize: 12, color: preset.textSecondary),
                  ),
                  value: settings.showSkipIntroButton,
                  activeThumbColor: preset.accent,
                  onChanged: (v) => sheetRef
                      .read(settingsControllerProvider.notifier)
                      .update(settings.copyWith(showSkipIntroButton: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Tự động chuyển tập tiếp theo', style: TextStyle(fontWeight: FontWeight.w600)),
                  value: settings.autoNext,
                  activeThumbColor: preset.accent,
                  onChanged: (v) => sheetRef
                      .read(settingsControllerProvider.notifier)
                      .update(settings.copyWith(autoNext: v)),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.subtitles_rounded, color: preset.accent),
                  title: const Text('Tùy chỉnh phụ đề', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    'Font, màu chữ, viền, nền & đồng bộ .srt/.vtt',
                    style: TextStyle(fontSize: 12, color: preset.textSecondary),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openSubtitleSheet(preset);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.repeat_rounded, color: preset.accent),
                  title: const Text('Lặp đoạn A–B', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    _loopA != null || _loopB != null
                        ? 'A: ${_loopA != null ? formatDurationSeconds(_loopA!.inSeconds) : '--'} • B: ${_loopB != null ? formatDurationSeconds(_loopB!.inSeconds) : '--'}'
                        : 'Chưa đặt điểm lặp',
                    style: TextStyle(fontSize: 12, color: preset.textSecondary),
                  ),
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      TextButton(
                        onPressed: () {
                          final pos = _videoCtrl?.value.position ?? Duration.zero;
                          setState(() {
                            _loopA = pos;
                            if (_loopB != null && _loopB! <= pos) _loopB = null;
                          });
                          _flashSeekFeedback('Điểm A: ${formatDurationSeconds(pos.inSeconds)}');
                          Navigator.pop(ctx);
                        },
                        child: const Text('Đặt A'),
                      ),
                      TextButton(
                        onPressed: () {
                          final pos = _videoCtrl?.value.position ?? Duration.zero;
                          final a = _loopA ?? Duration.zero;
                          if (pos > a + const Duration(milliseconds: 400)) {
                            setState(() {
                              _loopA = a;
                              _loopB = pos;
                            });
                            _flashSeekFeedback('Lặp A–B');
                          }
                          Navigator.pop(ctx);
                        },
                        child: const Text('Đặt B'),
                      ),
                      if (_loopA != null || _loopB != null)
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            setState(() {
                              _loopA = null;
                              _loopB = null;
                            });
                            Navigator.pop(ctx);
                          },
                        ),
                    ],
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.bedtime_outlined, color: preset.accent),
                  title: const Text('Hẹn giờ tắt', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    _sleepRemaining != null
                        ? 'Còn lại ${formatDurationSeconds(_sleepRemaining!.inSeconds)}'
                        : 'Đang tắt',
                    style: TextStyle(fontSize: 12, color: preset.textSecondary),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openSleepSheet(preset);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.view_column_rounded, color: avoidActive ? preset.accent : Colors.white70),
                  title: Text(
                    avoidActive
                        ? 'Né sọc màn hình (${settings.screenLines.length} vạch)'
                        : 'Né sọc màn hình',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    'Kéo vạch đỏ để video né vùng sọc lỗi',
                    style: TextStyle(fontSize: 12, color: preset.textSecondary),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(ctx);
                    if (settings.screenLines.isEmpty) {
                      _addDefectLine(true);
                    } else {
                      setState(() {
                        _editingLines = true;
                        _selectedLineId ??= settings.screenLines.first.id;
                      });
                    }
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Nền đen tuyệt đối OLED', style: TextStyle(fontWeight: FontWeight.w600)),
                  value: settings.oledBlackMask,
                  activeThumbColor: preset.accent,
                  onChanged: (v) => sheetRef
                      .read(settingsControllerProvider.notifier)
                      .update(settings.copyWith(oledBlackMask: v)),
                ),
                const Divider(height: 22),
                Text('Nguồn phát & Server', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: preset.textSecondary)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      avatar: Icon(_useEmbed ? Icons.hd_rounded : Icons.web_rounded, size: 17, color: preset.accent),
                      label: Text(_useEmbed ? 'Chuyển sang HLS Native' : 'Chuyển sang Embed'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _loadCurrentEpisodeStream(forceEmbed: !_useEmbed);
                      },
                    ),
                    if ((_embedUrl ?? ep?.embed ?? '').isNotEmpty)
                      ActionChip(
                        avatar: const Icon(Icons.open_in_browser_rounded, size: 17),
                        label: const Text('Mở trình duyệt'),
                        onPressed: () {
                          final target = _embedUrl ?? ep?.embed ?? '';
                          Navigator.pop(ctx);
                          if (target.isNotEmpty) {
                            launchUrl(Uri.parse(target), mode: LaunchMode.externalApplication);
                          }
                        },
                      ),
                  ],
                ),
                if (det != null && det.servers.length > 1) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(det.servers.length, (i) {
                      final active = i == _serverIdx;
                      return ChoiceChip(
                        label: Text(det.servers[i].serverName),
                        selected: active,
                        selectedColor: preset.accent,
                        labelStyle: TextStyle(
                          color: active ? preset.accentInk : preset.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                        onSelected: (_) {
                          Navigator.pop(ctx);
                          setState(() {
                            _serverIdx = i;
                            _epIdx = 0;
                            _epChunkIdx = 0;
                          });
                          _loadCurrentEpisodeStream();
                        },
                      );
                    }),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    ).whenComplete(_scheduleHideControls);
  }

  void _openSleepSheet(AppThemePreset preset) {
    final options = [
      (0, 'Tắt hẹn giờ'),
      (15, '15 phút'),
      (30, '30 phút'),
      (45, '45 phút'),
      (60, '60 phút'),
    ];
    showModalBottomSheet(
      context: context,
      backgroundColor: preset.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Hẹn giờ tắt trình phát',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              ...options.map((opt) => ListTile(
                    leading: Icon(
                      opt.$1 == 0 ? Icons.timer_off_outlined : Icons.bedtime_outlined,
                      color: preset.accent,
                    ),
                    title: Text(opt.$2),
                    onTap: () {
                      _setSleepTimer(opt.$1);
                      Navigator.pop(ctx);
                    },
                  )),
            ],
          ),
        ),
      ),
    );
  }

  void _openEpisodesDrawer(AppThemePreset preset) {
    final det = _detail;
    if (det == null || det.servers.isEmpty) return;
    final library = ref.read(libraryControllerProvider);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: preset.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (_, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
          children: [
            Text(
              'Chọn tập phim (${det.servers[_serverIdx].items.length})',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            if (det.servers.length > 1) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(det.servers.length, (i) {
                  final active = i == _serverIdx;
                  return ChoiceChip(
                    label: Text(det.servers[i].serverName),
                    selected: active,
                    selectedColor: preset.accent,
                    labelStyle: TextStyle(
                      color: active ? preset.accentInk : preset.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                    onSelected: (_) {
                      Navigator.pop(ctx);
                      setState(() {
                        _serverIdx = i;
                        _epIdx = 0;
                        _epChunkIdx = 0;
                      });
                      _loadCurrentEpisodeStream();
                    },
                  );
                }),
              ),
              const SizedBox(height: 14),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(det.servers[_serverIdx].items.length, (i) {
                final item = det.servers[_serverIdx].items[i];
                final isCurrent = i == _epIdx;
                final isWatched = library.isEpisodeWatched(det.summary.slug, item.slug);
                return GestureDetector(
                  onTap: () {
                    Navigator.pop(ctx);
                    _saveCurrentProgress();
                    setState(() {
                      _epIdx = i;
                      _epChunkIdx = i ~/ 40;
                    });
                    _loadCurrentEpisodeStream();
                  },
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 56),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: isCurrent
                          ? preset.accent
                          : isWatched
                              ? preset.accent.withOpacity(0.16)
                              : preset.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isCurrent || isWatched ? preset.accent : preset.border,
                      ),
                    ),
                    child: Text(
                      item.name,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        color: isCurrent
                            ? preset.accentInk
                            : isWatched
                                ? preset.accent
                                : preset.textPrimary,
                      ),
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideoSurface(AppThemePreset preset, AppUserSettings settings) {
    final vc = _videoCtrl;
    final hasNative = !_useEmbed && vc != null && vc.value.isInitialized;
    final videoAspect = hasNative
        ? (vc.value.aspectRatio > 0 ? vc.value.aspectRatio : 16 / 9)
        : (16 / 9);
    final subStyle = settings.subtitleStyle;

    return LayoutBuilder(
      builder: (context, constraints) {
        final boxSize = Size(constraints.maxWidth, constraints.maxHeight);
        final avoidActive = settings.avoidLinesEnabled && settings.screenLines.isNotEmpty;
        final regions = avoidActive
            ? computeSafeVideoRegions(boxSize, settings.screenLines, videoAspect: videoAspect)
            : [
                SafeVideoRegion(
                  rect: Offset.zero & boxSize,
                  fittedArea: boxSize.width * boxSize.height,
                  coveragePercent: 100,
                ),
              ];
        final regionIdx = settings.preferredSafeRegion % regions.length;
        final activeRegion = regions[regionIdx];

        final position = hasNative ? vc.value.position : Duration.zero;
        final duration = hasNative ? vc.value.duration : Duration.zero;
        final remainingSec = duration.inSeconds - position.inSeconds;
        final activeSub = hasNative
            ? (activeCueAt(_subtitleCues, position, subStyle.delaySec) ??
                (_previewSubtitle
                    ? 'Xin chào! Đây là bản xem trước phụ đề CineStream.'
                    : null))
            : null;
        final showSkipIntro = settings.showSkipIntroButton &&
            hasNative &&
            !_editingLines &&
            !_locked &&
            position.inSeconds >= 0 &&
            position.inSeconds <= 180 &&
            duration.inSeconds > settings.skipIntroSeconds + 20;
        final showNextCard = hasNative &&
            !_editingLines &&
            !_locked &&
            !_nextEpCancelled &&
            _hasNextEpisode &&
            duration.inSeconds > 30 &&
            remainingSec <= 20 &&
            remainingSec > 0;

        Widget mediaContent;
        if (_loadingStream) {
          mediaContent = Center(child: CircularProgressIndicator(color: preset.accent));
        } else if (hasNative) {
          Widget player = AspectRatio(
            aspectRatio: _aspectMode == 'wide21' ? 21 / 9 : videoAspect,
            child: VideoPlayer(vc),
          );
          if (_aspectMode == 'cover') {
            player = SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: vc.value.size.width > 0 ? vc.value.size.width : 1280,
                  height: vc.value.size.height > 0 ? vc.value.size.height : 720,
                  child: VideoPlayer(vc),
                ),
              ),
            );
          } else {
            player = Center(child: player);
          }

          mediaContent = ClipRect(
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..translate(_panOffset.dx, _panOffset.dy)
                ..scale(_zoomScale),
              child: player,
            ),
          );
        } else if (_webCtrl != null) {
          mediaContent = WebViewWidget(controller: _webCtrl!);
        } else {
          mediaContent = const Center(child: Text('Không có nguồn phát khả dụng.'));
        }

        final bgColor = settings.oledBlackMask ? Colors.black : const Color(0xFF0A0D16);
        final bufferedEndMs = (hasNative && vc.value.buffered.isNotEmpty)
            ? vc.value.buffered.last.end.inMilliseconds.toDouble()
            : 0.0;
        final totalMs = max(1.0, duration.inMilliseconds.toDouble());
        final currentMs = _isScrubbing
            ? _scrubMs.clamp(0.0, totalMs)
            : position.inMilliseconds.toDouble().clamp(0.0, totalMs);

        return Container(
          color: bgColor,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Animated video inside the largest defect-free safe rectangle
              AnimatedPositioned(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                left: activeRegion.rect.left,
                top: activeRegion.rect.top,
                width: activeRegion.rect.width,
                height: activeRegion.rect.height,
                child: mediaContent,
              ),

              // Full-viewport conflict-free gesture layer (Portrait & Fullscreen)
              if (hasNative && !_editingLines)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (d) => _handlePlayerTapUp(d, boxSize.width),
                    onLongPressStart: _locked
                        ? null
                        : (_) {
                            if (_activeDragMode != null || _isPinching) return;
                            _holding2x = true;
                            vc.setPlaybackSpeed(2.0);
                            setState(() => _seekFeedback = 'Đang tua 2.0x »');
                          },
                    onLongPressEnd: _locked
                        ? null
                        : (_) {
                            if (_holding2x) {
                              _holding2x = false;
                              vc.setPlaybackSpeed(_baseSpeed);
                              setState(() => _seekFeedback = '');
                            }
                          },
                    onLongPressCancel: () {
                      if (_holding2x) {
                        _holding2x = false;
                        vc.setPlaybackSpeed(_baseSpeed);
                        if (mounted) setState(() => _seekFeedback = '');
                      }
                    },
                    onScaleStart: _locked
                        ? null
                        : (d) {
                            if (_holding2x) {
                              _holding2x = false;
                              vc.setPlaybackSpeed(_baseSpeed);
                              setState(() => _seekFeedback = '');
                            }
                            _baseZoomScale = _zoomScale;
                            _lastFocalPoint = d.focalPoint;
                            _dragStartGlobal = d.focalPoint;
                            _dragStartLocal = d.localFocalPoint;
                            _dragStartPosMs = vc.value.position.inMilliseconds;
                            _isPinching = d.pointerCount >= 2;
                            _activeDragMode = null;
                            _isHorizontalPeeking = false;
                          },
                    onScaleUpdate: _locked
                        ? null
                        : (d) {
                            if (d.pointerCount >= 2 || _isPinching) {
                              _isPinching = true;
                              _isHorizontalPeeking = false;
                              final nextScale = (_baseZoomScale * d.scale).clamp(1.0, 4.0);
                              final delta = d.focalPoint - _lastFocalPoint;
                              _lastFocalPoint = d.focalPoint;
                              final maxPanX = max(0.0, (activeRegion.rect.width * (nextScale - 1)) / 2);
                              final maxPanY = max(0.0, (activeRegion.rect.height * (nextScale - 1)) / 2);
                              setState(() {
                                _zoomScale = nextScale;
                                _panOffset = nextScale <= 1.02
                                    ? Offset.zero
                                    : Offset(
                                        (_panOffset.dx + delta.dx).clamp(-maxPanX, maxPanX),
                                        (_panOffset.dy + delta.dy).clamp(-maxPanY, maxPanY),
                                      );
                              });
                            } else if (_zoomScale > 1.03) {
                              final delta = d.focalPoint - _lastFocalPoint;
                              _lastFocalPoint = d.focalPoint;
                              final maxPanX = (activeRegion.rect.width * (_zoomScale - 1)) / 2;
                              final maxPanY = (activeRegion.rect.height * (_zoomScale - 1)) / 2;
                              setState(() {
                                _panOffset = Offset(
                                  (_panOffset.dx + delta.dx).clamp(-maxPanX, maxPanX),
                                  (_panOffset.dy + delta.dy).clamp(-maxPanY, maxPanY),
                                );
                              });
                            } else {
                              final totalDelta = d.focalPoint - _dragStartGlobal;
                              if (_activeDragMode == null && totalDelta.distance > 12) {
                                if (totalDelta.dx.abs() > totalDelta.dy.abs() * 1.2) {
                                  _activeDragMode = 'seek';
                                  AppHaptics.selection(settings.hapticEnabled);
                                } else if (totalDelta.dy.abs() > totalDelta.dx.abs() * 1.2) {
                                  _activeDragMode = _dragStartLocal.dx < boxSize.width / 2
                                      ? 'brightness'
                                      : 'volume';
                                }
                              }
                              if (_activeDragMode == 'seek') {
                                final maxSpanSec = min(180.0, max(60.0, duration.inSeconds * 0.25));
                                final deltaSec = (totalDelta.dx / max(220.0, boxSize.width)) * maxSpanSec;
                                final targetMs = (_dragStartPosMs + deltaSec * 1000).clamp(0.0, totalMs);
                                setState(() {
                                  _isHorizontalPeeking = true;
                                  _peekTargetMs = targetMs;
                                  _peekDeltaSec = ((targetMs - _dragStartPosMs) / 1000).round();
                                });
                                final now = DateTime.now();
                                if (now.difference(_lastLivePeekSeek).inMilliseconds >= 180) {
                                  _lastLivePeekSeek = now;
                                  vc.seekTo(Duration(milliseconds: targetMs.round()));
                                }
                              } else if (_activeDragMode == 'brightness') {
                                final delta = d.focalPoint - _lastFocalPoint;
                                _lastFocalPoint = d.focalPoint;
                                final change = -delta.dy / max(180.0, boxSize.height * 0.9);
                                _setDeviceBrightness(_brightness + change);
                              } else if (_activeDragMode == 'volume') {
                                final delta = d.focalPoint - _lastFocalPoint;
                                _lastFocalPoint = d.focalPoint;
                                final change = -delta.dy / max(180.0, boxSize.height * 0.9);
                                _setDeviceVolume(_volume + change);
                              }
                            }
                          },
                    onScaleEnd: (_) {
                      if (_isHorizontalPeeking) {
                        final targetDur = Duration(milliseconds: _peekTargetMs.round());
                        vc.seekTo(targetDur);
                        _broadcastLocalSync('seek', overridePos: targetDur);
                        AppHaptics.light(settings.hapticEnabled);
                      }
                      _isPinching = false;
                      _activeDragMode = null;
                      if (_isHorizontalPeeking || _zoomScale < 1.03) {
                        setState(() {
                          _isHorizontalPeeking = false;
                          if (_zoomScale < 1.03) {
                            _zoomScale = 1.0;
                            _panOffset = Offset.zero;
                          }
                        });
                      }
                    },
                    child: const SizedBox.expand(),
                  ),
                ),

              // Sleek Horizontal Swipe Quick-Seek Peek HUD
              if (_isHorizontalPeeking)
                Center(
                  child: IgnorePointer(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                        child: Container(
                          width: 210,
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.76),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: preset.accent.withOpacity(0.7)),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    _peekDeltaSec >= 0
                                        ? Icons.fast_forward_rounded
                                        : Icons.fast_rewind_rounded,
                                    color: preset.accent,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    formatDurationSeconds((_peekTargetMs / 1000).round()),
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                  Text(
                                    ' / ${formatDurationSeconds(duration.inSeconds)}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: Colors.white60,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: preset.accent.withOpacity(0.22),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  '${_peekDeltaSec >= 0 ? "+" : ""}${_peekDeltaSec}s',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: preset.accent,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(99),
                                child: LinearProgressIndicator(
                                  value: (_peekTargetMs / totalMs).clamp(0.0, 1.0),
                                  minHeight: 4,
                                  backgroundColor: Colors.white24,
                                  valueColor: AlwaysStoppedAnimation<Color>(preset.accent),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // Highlight safe zone border while editing defect lines
              if (_editingLines && avoidActive)
                Positioned(
                  left: activeRegion.rect.left + 1,
                  top: activeRegion.rect.top + 1,
                  width: max(0.0, activeRegion.rect.width - 2),
                  height: max(0.0, activeRegion.rect.height - 2),
                  child: IgnorePointer(
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: preset.accent, width: 2),
                      ),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: Container(
                          margin: const EdgeInsets.all(6),
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: preset.accent,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Vùng an toàn • ${activeRegion.coveragePercent.round()}%',
                            style: TextStyle(
                              color: preset.accentInk,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // Live styled subtitle overlay inside active safe region
              if (activeSub != null && subStyle.enabled && !_editingLines)
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  left: activeRegion.rect.left,
                  width: activeRegion.rect.width,
                  bottom: (boxSize.height - activeRegion.rect.bottom) +
                      activeRegion.rect.height *
                          (_showControls && !_locked
                              ? max(subStyle.bottomOffset, _isFullscreen ? 0.20 : 0.28)
                              : subStyle.bottomOffset),
                  child: IgnorePointer(
                    child: Center(
                      child: StyledSubtitleOverlay(
                        text: activeSub,
                        style: subStyle,
                        maxWidth: activeRegion.rect.width,
                        compact: !_isFullscreen,
                      ),
                    ),
                  ),
                ),

              // YouTube-style double-tap ripple feedback
              if (_doubleTapSide == 'left' || _doubleTapSide == 'right')
                Positioned(
                  left: _doubleTapSide == 'left' ? activeRegion.rect.left : activeRegion.rect.center.dx,
                  top: activeRegion.rect.top,
                  width: activeRegion.rect.width / 2,
                  height: activeRegion.rect.height,
                  child: IgnorePointer(
                    child: _DoubleTapRipple(
                      key: ValueKey('dt_$_doubleTapSeq'),
                      isLeft: _doubleTapSide == 'left',
                      seconds: _doubleTapAccumSec.abs(),
                    ),
                  ),
                ),

              // Draggable red guides for every marked screen defect line
              if (avoidActive && _editingLines)
                ...settings.screenLines.map((line) {
                  final selected = line.id == _selectedLineId;
                  if (line.isVertical) {
                    final thickPx = max(12.0, line.thickness * boxSize.width);
                    final leftPx = (line.position * boxSize.width) - thickPx / 2;
                    return Positioned(
                      left: leftPx,
                      top: 0,
                      width: thickPx,
                      height: boxSize.height,
                      child: GestureDetector(
                        onTap: () => setState(() => _selectedLineId = line.id),
                        onHorizontalDragUpdate: (d) {
                          final nextPos = (line.position + d.delta.dx / boxSize.width)
                              .clamp(0.02, 0.98);
                          _selectedLineId = line.id;
                          _updateDefectLine(line.copyWith(position: nextPos));
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444).withOpacity(selected ? 0.55 : 0.36),
                            border: Border.symmetric(
                              vertical: BorderSide(
                                color: selected ? Colors.white : const Color(0xFFF87171),
                                width: selected ? 2 : 1,
                              ),
                            ),
                          ),
                          child: Center(
                            child: Container(
                              width: 18,
                              height: 36,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEF4444),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(color: Colors.white, width: 1.5),
                              ),
                              child: const Icon(Icons.drag_indicator_rounded,
                                  color: Colors.white, size: 12),
                            ),
                          ),
                        ),
                      ),
                    );
                  } else {
                    final thickPx = max(12.0, line.thickness * boxSize.height);
                    final topPx = (line.position * boxSize.height) - thickPx / 2;
                    return Positioned(
                      left: 0,
                      top: topPx,
                      width: boxSize.width,
                      height: thickPx,
                      child: GestureDetector(
                        onTap: () => setState(() => _selectedLineId = line.id),
                        onVerticalDragUpdate: (d) {
                          final nextPos = (line.position + d.delta.dy / boxSize.height)
                              .clamp(0.02, 0.98);
                          _selectedLineId = line.id;
                          _updateDefectLine(line.copyWith(position: nextPos));
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444).withOpacity(selected ? 0.55 : 0.36),
                            border: Border.symmetric(
                              horizontal: BorderSide(
                                color: selected ? Colors.white : const Color(0xFFF87171),
                                width: selected ? 2 : 1,
                              ),
                            ),
                          ),
                          child: Center(
                            child: Container(
                              width: 36,
                              height: 18,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEF4444),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(color: Colors.white, width: 1.5),
                              ),
                              child: const Icon(Icons.drag_handle_rounded,
                                  color: Colors.white, size: 12),
                            ),
                          ),
                        ),
                      ),
                    );
                  }
                }),

              // Brightness / Volume vertical glass HUD
              if (_showBrightnessHud || _showVolumeHud)
                Positioned(
                  right: _showBrightnessHud ? 18 : null,
                  left: _showVolumeHud ? 18 : null,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        opacity: (_showBrightnessHud || _showVolumeHud) ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 160),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                            child: Container(
                              width: 44,
                              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.58),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: Colors.white.withOpacity(0.18)),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _showBrightnessHud
                                        ? Icons.brightness_6_rounded
                                        : (_volume <= 0.01
                                            ? Icons.volume_off_rounded
                                            : Icons.volume_up_rounded),
                                    color: preset.accent,
                                    size: 18,
                                  ),
                                  const SizedBox(height: 8),
                                  SizedBox(
                                    width: 5,
                                    height: 82,
                                    child: RotatedBox(
                                      quarterTurns: 3,
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(99),
                                        child: LinearProgressIndicator(
                                          value: _showBrightnessHud ? _brightness : _volume,
                                          backgroundColor: Colors.white24,
                                          valueColor: AlwaysStoppedAnimation<Color>(preset.accent),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${((_showBrightnessHud ? _brightness : _volume) * 100).round()}%',
                                    style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // Floating Zoom Badge
              if (_zoomScale > 1.03 && !_editingLines)
                Positioned(
                  top: _showControls ? 48 : 10,
                  left: 12,
                  child: GestureDetector(
                    onTap: () => setState(() {
                      _zoomScale = 1.0;
                      _panOffset = Offset.zero;
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.74),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: preset.accent.withOpacity(0.8)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.zoom_in_rounded, color: preset.accent, size: 15),
                          const SizedBox(width: 4),
                          Text(
                            '${_zoomScale.toStringAsFixed(1)}x • Đặt lại',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // Center toast feedback (2x speed / aspect / sleep)
              if (_seekFeedback.isNotEmpty)
                Positioned(
                  top: 44,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: IgnorePointer(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.78),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: preset.accent.withOpacity(0.65)),
                        ),
                        child: Text(
                          _seekFeedback,
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                ),

              // Locked overlay pill
              if (_locked && _showControls)
                Positioned(
                  top: 12,
                  left: 12,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black.withOpacity(0.75),
                      foregroundColor: Colors.white,
                      side: BorderSide(color: preset.accent),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    icon: Icon(Icons.lock_open_rounded, color: preset.accent, size: 18),
                    label: const Text('Mở khóa', style: TextStyle(fontSize: 12)),
                    onPressed: () {
                      setState(() => _locked = false);
                      _scheduleHideControls();
                    },
                  ),
                ),

              // Minimal floating top bar when in Embed mode or loading
              if ((!hasNative || _useEmbed) && !_editingLines)
                Positioned(
                  top: 6,
                  left: 6,
                  right: 6,
                  child: Row(
                    children: [
                      _OverlayCircleBtn(
                        icon: Icons.arrow_back_rounded,
                        onTap: () {
                          if (_isFullscreen) {
                            _toggleFullscreen();
                          } else {
                            context.pop();
                          }
                        },
                      ),
                      const Spacer(),
                      if (_useEmbed && _isFullscreen) ...[
                        if (_embedToolbarExpanded)
                          Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.68),
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(color: Colors.white.withOpacity(0.18)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Tải lại',
                                  icon: const Icon(Icons.refresh_rounded, color: Colors.white, size: 19),
                                  onPressed: () => _setupEmbedWebView(_embedUrl ?? _currentEp?.embed ?? ''),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Tập trước',
                                  icon: Icon(
                                    Icons.skip_previous_rounded,
                                    color: _epIdx > 0 ? Colors.white : Colors.white38,
                                    size: 20,
                                  ),
                                  onPressed: _epIdx > 0 ? _playPrevEpisode : null,
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Tập tiếp',
                                  icon: Icon(
                                    Icons.skip_next_rounded,
                                    color: _hasNextEpisode ? Colors.white : Colors.white38,
                                    size: 20,
                                  ),
                                  onPressed: _hasNextEpisode ? _playNextEpisode : null,
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Né sọc',
                                  icon: Icon(Icons.crop_free_rounded, color: preset.accent, size: 18),
                                  onPressed: () {
                                    setState(() {
                                      _editingLines = true;
                                      _embedToolbarExpanded = false;
                                    });
                                  },
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Hẹn giờ tắt',
                                  icon: const Icon(Icons.bedtime_outlined, color: Colors.white, size: 18),
                                  onPressed: () => _openSleepSheet(preset),
                                ),
                              ],
                            ),
                          ),
                        _OverlayCircleBtn(
                          icon: _embedToolbarExpanded
                              ? Icons.close_rounded
                              : Icons.more_horiz_rounded,
                          onTap: () => setState(
                            () => _embedToolbarExpanded = !_embedToolbarExpanded,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      _OverlayCircleBtn(
                        icon: Icons.tune_rounded,
                        onTap: () => _openPlayerSettingsSheet(preset),
                      ),
                    ],
                  ),
                ),

              // Layer A: Visual gradient scrim ONLY (always IgnorePointer so taps pass through)
              if (hasNative && !_locked && !_editingLines)
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: _showControls ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.0, 0.28, 0.68, 1.0],
                            colors: [
                              Colors.black.withOpacity(0.72),
                              Colors.black.withOpacity(0.14),
                              Colors.black.withOpacity(0.14),
                              Colors.black.withOpacity(0.84),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // Layer B: Interactive controls ONLY (no full-screen DecoratedBox eating blank-space taps)
              if (hasNative && !_locked && !_editingLines)
                Positioned.fill(
                  child: IgnorePointer(
                    ignoring: !_showControls,
                    child: AnimatedOpacity(
                      opacity: _showControls ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      child: SafeArea(
                        top: _isFullscreen,
                        bottom: _isFullscreen,
                        left: _isFullscreen,
                        right: _isFullscreen,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Top bar inside player
                            Padding(
                              padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
                              child: Row(
                                children: [
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                                    onPressed: () {
                                      if (_isFullscreen) {
                                        _toggleFullscreen();
                                      } else {
                                        context.pop();
                                      }
                                    },
                                  ),
                                  if (_detail != null)
                                    Expanded(
                                      child: IgnorePointer(
                                        child: Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                '${_detail!.summary.name} • Tập ${_currentEp?.name ?? ''}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: preset.accent.withOpacity(0.22),
                                                borderRadius: BorderRadius.circular(5),
                                                border: Border.all(color: preset.accent.withOpacity(0.6)),
                                              ),
                                              child: Text(
                                                _hlsServerName,
                                                style: TextStyle(
                                                  color: preset.accent,
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    )
                                  else
                                    const Spacer(),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'Watch Together™',
                                    icon: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Icon(
                                          Icons.groups_rounded,
                                          color: _wtCtrl != null ? preset.accent : Colors.white,
                                          size: 20,
                                        ),
                                        if (_wtCtrl != null)
                                          Positioned(
                                            right: -3,
                                            top: -3,
                                            child: Container(
                                              width: 8,
                                              height: 8,
                                              decoration: const BoxDecoration(
                                                color: Color(0xFF22C55E),
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    onPressed: () => _openWatchTogetherDialog(preset),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'Khóa cảm ứng',
                                    icon: const Icon(Icons.lock_outline_rounded, color: Colors.white, size: 19),
                                    onPressed: () {
                                      AppHaptics.light(settings.hapticEnabled);
                                      setState(() => _locked = true);
                                      _hideControlsTimer?.cancel();
                                    },
                                  ),
                                  Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        tooltip: 'Né sọc màn hình',
                                        icon: Icon(
                                          Icons.view_column_outlined,
                                          color: avoidActive ? preset.accent : Colors.white,
                                          size: 19,
                                        ),
                                        onPressed: () {
                                          if (settings.screenLines.isEmpty) {
                                            _addDefectLine(true);
                                          } else {
                                            setState(() {
                                              _editingLines = true;
                                              _selectedLineId ??= settings.screenLines.first.id;
                                            });
                                          }
                                        },
                                      ),
                                      if (avoidActive)
                                        Positioned(
                                          right: 6,
                                          top: 6,
                                          child: Container(
                                            width: 8,
                                            height: 8,
                                            decoration: BoxDecoration(
                                              color: preset.accent,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'Cài đặt phát',
                                    icon: const Icon(Icons.tune_rounded, color: Colors.white, size: 20),
                                    onPressed: () => _openPlayerSettingsSheet(preset),
                                  ),
                                ],
                              ),
                            ),

                            // Center Play/Pause & Skip controls
                            Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                IconButton(
                                  icon: Icon(
                                    Icons.skip_previous_rounded,
                                    color: _epIdx > 0 ? Colors.white : Colors.white38,
                                    size: 28,
                                  ),
                                  onPressed: _epIdx > 0 ? _playPrevEpisode : null,
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  icon: const Icon(Icons.replay_10_rounded, color: Colors.white, size: 28),
                                  onPressed: () => _seekRelative(-10),
                                ),
                                const SizedBox(width: 14),
                                GestureDetector(
                                  onTap: _togglePlayPause,
                                  child: ClipOval(
                                    child: BackdropFilter(
                                      filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                                      child: Container(
                                        width: 56,
                                        height: 56,
                                        decoration: BoxDecoration(
                                          color: preset.accent.withOpacity(0.9),
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: preset.accent.withOpacity(0.35),
                                              blurRadius: 18,
                                            ),
                                          ],
                                        ),
                                        child: vc.value.isBuffering
                                            ? Padding(
                                                padding: const EdgeInsets.all(16),
                                                child: CircularProgressIndicator(
                                                  strokeWidth: 2.6,
                                                  color: preset.accentInk,
                                                ),
                                              )
                                            : AnimatedSwitcher(
                                                duration: const Duration(milliseconds: 160),
                                                transitionBuilder: (child, anim) =>
                                                    ScaleTransition(scale: anim, child: child),
                                                child: Icon(
                                                  vc.value.isPlaying
                                                      ? Icons.pause_rounded
                                                      : Icons.play_arrow_rounded,
                                                  key: ValueKey(vc.value.isPlaying),
                                                  color: preset.accentInk,
                                                  size: 32,
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                IconButton(
                                  icon: const Icon(Icons.forward_10_rounded, color: Colors.white, size: 28),
                                  onPressed: () => _seekRelative(10),
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  icon: Icon(
                                    Icons.skip_next_rounded,
                                    color: _hasNextEpisode ? Colors.white : Colors.white38,
                                    size: 28,
                                  ),
                                  onPressed: _hasNextEpisode ? _playNextEpisode : null,
                                ),
                              ],
                              ),
                            ),

                            // Bottom Scrubber & Netflix Action Strip
                            Padding(
                              padding: EdgeInsets.fromLTRB(12, 0, 10, _isFullscreen ? 10 : 4),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_isScrubbing)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 2),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withOpacity(0.84),
                                          borderRadius: BorderRadius.circular(99),
                                          border: Border.all(color: preset.accent),
                                        ),
                                        child: Text(
                                          formatDurationSeconds((_scrubMs / 1000).round()),
                                          style: TextStyle(
                                            color: preset.accent,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ),
                                  SizedBox(
                                    height: 22,
                                    child: SliderTheme(
                                      data: SliderTheme.of(context).copyWith(
                                        trackHeight: 3.2,
                                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
                                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                                        activeTrackColor: preset.accent,
                                        inactiveTrackColor: Colors.white24,
                                        secondaryActiveTrackColor: Colors.white54,
                                        thumbColor: preset.accent,
                                      ),
                                      child: Slider(
                                        value: currentMs,
                                        secondaryTrackValue: bufferedEndMs.clamp(0.0, totalMs),
                                        min: 0,
                                        max: totalMs,
                                        onChangeStart: (v) {
                                          _hideControlsTimer?.cancel();
                                          setState(() {
                                            _isScrubbing = true;
                                            _scrubMs = v;
                                          });
                                        },
                                        onChanged: (v) => setState(() => _scrubMs = v),
                                        onChangeEnd: (v) {
                                          final targetDur = Duration(milliseconds: v.round());
                                          vc.seekTo(targetDur);
                                          _broadcastLocalSync('seek', overridePos: targetDur);
                                          setState(() => _isScrubbing = false);
                                          _scheduleHideControls();
                                        },
                                      ),
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      GestureDetector(
                                        onTap: () => setState(() => _showRemainingTime = !_showRemainingTime),
                                        child: Text(
                                          _showRemainingTime
                                              ? '${formatDurationSeconds(position.inSeconds)} / -${formatDurationSeconds(max(0, remainingSec))}'
                                              : '${formatDurationSeconds(position.inSeconds)} / ${formatDurationSeconds(duration.inSeconds)}',
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                      const Spacer(),
                                      _BottomOverlayAction(
                                        icon: Icons.speed_rounded,
                                        label: '${_baseSpeed}x',
                                        onTap: () => _openPlayerSettingsSheet(preset),
                                      ),
                                      if (_isFullscreen)
                                        _BottomOverlayAction(
                                          icon: Icons.video_library_outlined,
                                          label: 'Tập',
                                          onTap: () => _openEpisodesDrawer(preset),
                                        ),
                                      _BottomOverlayAction(
                                        icon: Icons.subtitles_rounded,
                                        label: 'Phụ đề',
                                        highlight: _subtitleCues.isNotEmpty || _previewSubtitle,
                                        accent: preset.accent,
                                        onTap: () => _openSubtitleSheet(preset),
                                      ),
                                      _BottomOverlayAction(
                                        icon: Icons.aspect_ratio_rounded,
                                        label: _aspectLabel(_aspectMode),
                                        onTap: _cycleAspectMode,
                                      ),
                                      IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 30),
                                        icon: Icon(
                                          _isFullscreen
                                              ? Icons.fullscreen_exit_rounded
                                              : Icons.fullscreen_rounded,
                                          color: Colors.white,
                                          size: 21,
                                        ),
                                        onPressed: _toggleFullscreen,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              // Watch Together™ toast, countdown & embedded drawer
              if (_wtToastText != null)
                Positioned(
                  top: 48,
                  left: 24,
                  right: 24,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.84),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: Colors.white.withOpacity(0.2)),
                      ),
                      child: Text(
                        _wtToastText!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              if (_wtCountdown > 0)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Center(
                      child: Text(
                        '$_wtCountdown',
                        style: const TextStyle(
                          fontSize: 78,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          shadows: [Shadow(color: Colors.black87, blurRadius: 24)],
                        ),
                      ),
                    ),
                  ),
                ),
              if (_wtCtrl != null && _wtDrawerOpen)
                Positioned(
                  top: 44,
                  right: 10,
                  bottom: 52,
                  width: 260,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0B0E16).withOpacity(0.88),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white.withOpacity(0.18)),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Color(0xFF22C55E),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    '${_wtCtrl!.roomId} (${_wtMembers.length})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                                  icon: const Icon(Icons.share_rounded, size: 15, color: Colors.white),
                                  onPressed: () {
                                    final link = buildWatchTogetherShareUrl(
                                      movieSlug: widget.slug,
                                      serverIdx: _serverIdx,
                                      epSlug: _currentEp?.slug ?? widget.initialEpSlug,
                                      roomCode: _wtCtrl!.roomId,
                                    );
                                    Share.share('Vào phòng Watch Together™ ${_wtCtrl!.roomId}: $link');
                                  },
                                ),
                                if (_wtCtrl!.isHost)
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                                    icon: Icon(Icons.timer_rounded, size: 15, color: preset.accent),
                                    onPressed: () => _wtCtrl?.sendCountdown(3),
                                  ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                                  icon: const Icon(Icons.logout_rounded, size: 15, color: Color(0xFFFCA5A5)),
                                  onPressed: _leaveWatchTogether,
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                                  icon: const Icon(Icons.close_rounded, size: 16, color: Colors.white70),
                                  onPressed: () => setState(() => _wtDrawerOpen = false),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Expanded(
                              child: ListView.builder(
                                itemCount: _wtMessages.length,
                                itemBuilder: (_, i) {
                                  final m = _wtMessages[i];
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 2),
                                    child: Text(
                                      m.isSystem ? m.text : '${m.senderName}: ${m.text}',
                                      textAlign: m.isSystem ? TextAlign.center : TextAlign.left,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontStyle: m.isSystem ? FontStyle.italic : FontStyle.normal,
                                        color: m.isSystem ? Colors.white60 : Colors.white,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _wtChatInput,
                                    style: const TextStyle(fontSize: 11.5, color: Colors.white),
                                    decoration: InputDecoration(
                                      isDense: true,
                                      hintText: 'Nhắn tin...',
                                      hintStyle: const TextStyle(fontSize: 11, color: Colors.white54),
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    onSubmitted: (val) {
                                      if (val.trim().isEmpty) return;
                                      _wtCtrl?.sendChat(val);
                                      _wtChatInput.clear();
                                    },
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(Icons.send_rounded, size: 16, color: preset.accent),
                                  onPressed: () {
                                    final val = _wtChatInput.text.trim();
                                    if (val.isEmpty) return;
                                    _wtCtrl?.sendChat(val);
                                    _wtChatInput.clear();
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              // Netflix floating "Bỏ qua giới thiệu" pill
              if (showSkipIntro && !showNextCard)
                Positioned(
                  right: 12,
                  bottom: _showControls ? (_isFullscreen ? 94 : 86) : 14,
                  child: AnimatedOpacity(
                    opacity: 1.0,
                    duration: const Duration(milliseconds: 220),
                    child: Material(
                      color: Colors.black.withOpacity(0.76),
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => _seekRelative(settings.skipIntroSeconds),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.white.withOpacity(0.65)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.fast_forward_rounded, size: 15, color: Colors.white),
                              const SizedBox(width: 4),
                              Text(
                                'Bỏ qua (+${settings.skipIntroSeconds}s)',
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // Netflix floating "Tập tiếp theo" countdown card
              if (showNextCard)
                Positioned(
                  right: 12,
                  bottom: _showControls ? (_isFullscreen ? 94 : 86) : 14,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.82),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: preset.accent.withOpacity(0.65)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: Size.zero,
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              ),
                              onPressed: () => setState(() => _nextEpCancelled = true),
                              child: const Text('Hủy', style: TextStyle(color: Colors.white70, fontSize: 12)),
                            ),
                            const SizedBox(width: 4),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: preset.accent,
                                foregroundColor: preset.accentInk,
                                minimumSize: Size.zero,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              ),
                              icon: const Icon(Icons.skip_next_rounded, size: 16),
                              label: Text(
                                'Tập tiếp (${remainingSec}s)',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                              ),
                              onPressed: _playNextEpisode,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              // Floating Done bar while editing lines inside fullscreen
              if (_editingLines && _isFullscreen)
                Positioned(
                  bottom: 14,
                  left: 14,
                  right: 14,
                  child: _buildLineEditorBar(preset, settings, regions.length),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLineEditorBar(
    AppThemePreset preset,
    AppUserSettings settings,
    int regionCount,
  ) {
    final selected = settings.screenLines
        .where((l) => l.id == _selectedLineId)
        .firstOrNull;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: preset.surfaceElevated.withOpacity(0.96),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: preset.accent.withOpacity(0.55)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.view_column_rounded, color: preset.accent, size: 18),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Kéo vạch đỏ đè lên sọc màn hình — video tự né vùng sọc',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(
                onPressed: () {
                  setState(() => _editingLines = false);
                  _scheduleHideControls();
                },
                child: Text('Xong', style: TextStyle(color: preset.accent, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Builder(
            builder: (_) {
              final chips = <Widget>[
                _ToolChip(
                  icon: Icons.add_rounded,
                  label: 'Sọc dọc',
                  onTap: () => _addDefectLine(true),
                ),
                _ToolChip(
                  icon: Icons.add_rounded,
                  label: 'Sọc ngang',
                  onTap: () => _addDefectLine(false),
                ),
                if (settings.screenLines.isNotEmpty)
                  _ToolChip(
                    icon: Icons.rotate_90_degrees_cw_rounded,
                    label: 'Xoay trục',
                    onTap: () => ref.read(settingsControllerProvider.notifier).update(
                          settings.copyWith(screenLines: rotateLines90(settings.screenLines)),
                        ),
                  ),
                if (regionCount > 1)
                  _ToolChip(
                    icon: Icons.swap_horiz_rounded,
                    label: 'Đổi vùng (${(settings.preferredSafeRegion % regionCount) + 1}/$regionCount)',
                    highlight: true,
                    accent: preset.accent,
                    onTap: () => ref.read(settingsControllerProvider.notifier).update(
                          settings.copyWith(
                            preferredSafeRegion: (settings.preferredSafeRegion + 1) % regionCount,
                          ),
                        ),
                  ),
                if (selected != null)
                  _ToolChip(
                    icon: Icons.delete_outline_rounded,
                    label: 'Xóa vạch',
                    onTap: _deleteSelectedLine,
                  ),
              ];
              if (_isFullscreen) {
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var i = 0; i < chips.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        chips[i],
                      ],
                    ],
                  ),
                );
              }
              return Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: chips,
                ),
              );
            },
          ),
          if (selected != null)
            Row(
              children: [
                const Text('Độ dày:', style: TextStyle(fontSize: 11.5)),
                Expanded(
                  child: Slider(
                    value: selected.thickness,
                    min: 0.015,
                    max: 0.15,
                    onChanged: (v) => _updateDefectLine(selected.copyWith(thickness: v)),
                  ),
                ),
                Text(
                  '${(selected.thickness * 100).round()}%',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildLowerContent(
    AppThemePreset preset,
    AppUserSettings settings,
    LibraryState library,
    MovieDetail det,
    EpisodeItem? ep,
  ) {
    final isFav = library.isFavorite(det.summary.slug);
    final watchlistItem = library.findWatchlist(det.summary.slug);
    final hist = library.findHistory(det.summary.slug);
    final episodes = det.servers.isNotEmpty ? det.servers[_serverIdx].items : const <EpisodeItem>[];
    final totalChunks = (episodes.length / 40).ceil();
    final int safeChunk = _epChunkIdx.clamp(0, totalChunks > 0 ? totalChunks - 1 : 0);
    final int chunkStart = safeChunk * 40;
    final int chunkEnd = min(episodes.length, chunkStart + 40);

    return Expanded(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 30),
        children: [
          // Movie Header Block
          Text(
            det.summary.name,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, height: 1.22),
          ),
          if (det.summary.originalName.isNotEmpty &&
              det.summary.originalName.toLowerCase() != det.summary.name.toLowerCase()) ...[
            const SizedBox(height: 3),
            Text(
              det.summary.originalName,
              style: TextStyle(fontSize: 12.5, color: preset.textSecondary),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (det.summary.imdbScore != null && det.summary.imdbScore! > 0)
                ImdbBadge(score: det.summary.imdbScore!),
              if (det.summary.year.isNotEmpty) _MetaPill(text: det.summary.year, preset: preset),
              if (det.summary.quality.isNotEmpty) _MetaPill(text: det.summary.quality, preset: preset),
              if (det.summary.language.isNotEmpty) _MetaPill(text: det.summary.language, preset: preset),
              if (ep != null)
                _MetaPill(text: 'Tập ${ep.name}', preset: preset, highlight: true),
              if (hist != null && hist.progressSec > 0)
                _MetaPill(
                  text: 'Đã xem ${formatDurationSeconds(hist.progressSec)}',
                  preset: preset,
                ),
            ],
          ),
          const SizedBox(height: 14),
          // Tactile Action Buttons
          Row(
            children: [
              Expanded(
                child: _TactileActionTile(
                  icon: isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  label: isFav ? 'Đã thích' : 'Yêu thích',
                  active: isFav,
                  accent: const Color(0xFFFB7185),
                  surface: preset.surface,
                  border: preset.border,
                  onTap: () {
                    AppHaptics.light(settings.hapticEnabled);
                    _libraryNotifier.toggleFavorite(det.summary);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TactileActionTile(
                  icon: watchlistItem != null ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                  label: watchlistItem != null ? 'Đã lưu' : 'Watchlist',
                  active: watchlistItem != null,
                  accent: preset.accent,
                  surface: preset.surface,
                  border: preset.border,
                  onTap: () {
                    AppHaptics.light(settings.hapticEnabled);
                    if (watchlistItem != null) {
                      _libraryNotifier.removeWatchlist(det.summary.slug);
                    } else {
                      _libraryNotifier.setWatchlistStatus(det.summary, 'watching');
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TactileActionTile(
                  icon: Icons.share_outlined,
                  label: 'Chia sẻ',
                  active: false,
                  accent: preset.accent,
                  surface: preset.surface,
                  border: preset.border,
                  onTap: () {
                    Share.share(
                      'Xem phim ${det.summary.name} tại ${Env.siteUrl}/#/xem-phim/${det.summary.slug}',
                    );
                  },
                ),
              ),
            ],
          ),
          // Expandable Synopsis
          if (det.description.isNotEmpty) ...[
            const SizedBox(height: 14),
            GestureDetector(
              onTap: () => setState(() => _synopsisExpanded = !_synopsisExpanded),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: preset.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: preset.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      child: Text(
                        det.description,
                        maxLines: _synopsisExpanded ? 20 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: preset.textSecondary,
                          height: 1.45,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _synopsisExpanded ? 'Thu gọn' : 'Xem thêm',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: preset.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          // Server Switch (`KK [●───] NC`) + Separate Language Row matching Web
          const SizedBox(height: 18),
          _buildServerAndLanguagePanel(preset, settings, det),
          // Episode Selector with Chunking for long series
          if (episodes.isNotEmpty) ...[
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Danh sách tập (${episodes.length})',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                if (hist != null && hist.progressSec > 0)
                  Text(
                    'Đã lưu: ${formatDurationSeconds(hist.progressSec)}',
                    style: TextStyle(fontSize: 12, color: preset.accent, fontWeight: FontWeight.w600),
                  ),
              ],
            ),
            if (totalChunks > 1) ...[
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: List.generate(totalChunks, (c) {
                    final s = c * 40 + 1;
                    final e = min(episodes.length, (c + 1) * 40);
                    final active = c == safeChunk;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('$s-$e'),
                        selected: active,
                        selectedColor: preset.accent,
                        labelStyle: TextStyle(
                          color: active ? preset.accentInk : preset.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                        onSelected: (_) => setState(() => _epChunkIdx = c),
                      ),
                    );
                  }),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(chunkEnd - chunkStart, (offset) {
                final i = chunkStart + offset;
                final item = episodes[i];
                final isCurrent = i == _epIdx;
                final isWatched = library.isEpisodeWatched(det.summary.slug, item.slug);
                return GestureDetector(
                  onTap: () {
                    _saveCurrentProgress();
                    setState(() => _epIdx = i);
                    _loadCurrentEpisodeStream();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    constraints: const BoxConstraints(minWidth: 56),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: isCurrent
                          ? preset.accent
                          : isWatched
                              ? preset.accent.withOpacity(0.16)
                              : preset.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isCurrent || isWatched ? preset.accent : preset.border,
                      ),
                    ),
                    child: Text(
                      item.name,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        color: isCurrent
                            ? preset.accentInk
                            : isWatched
                                ? preset.accent
                                : preset.textPrimary,
                      ),
                    ),
                  ),
                );
              }),
            ),
          ],
          // 2-Column Related Movies Grid (eliminates empty bottom space)
          if (_relatedMovies.isNotEmpty) ...[
            const SizedBox(height: 24),
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, color: preset.accent, size: 18),
                const SizedBox(width: 6),
                const Text(
                  'Có thể bạn sẽ thích',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 12),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _relatedMovies.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 14,
                crossAxisSpacing: 12,
                childAspectRatio: 0.56,
              ),
              itemBuilder: (_, i) {
                final m = _relatedMovies[i];
                return MoviePosterCard(
                  width: double.infinity,
                  title: m.name,
                  subtitle: [m.year, m.categoryText].where((s) => s.isNotEmpty).join(' • '),
                  imageUrl: m.verticalPoster,
                  episodeBadge: m.currentEpisode,
                  imdbScore: m.imdbScore,
                  preset: preset,
                  onTap: () => context.push('/movie/${m.slug}'),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildServerAndLanguagePanel(
    AppThemePreset preset,
    AppUserSettings settings,
    MovieDetail det,
  ) {
    final sourceValue = _useEmbed ? 'nguonc' : settings.defaultSource;
    final statusLabel = _resolvingKk
        ? 'Đang tìm KK...'
        : (_useEmbed
            ? 'NguonC Embed'
            : (_activeDirectProvider == 'ophim' ? 'OPhim HLS' : 'KKPhim HLS'));
    final isHlsActive = !_useEmbed && !_resolvingKk;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: preset.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: preset.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.dns_rounded, size: 17, color: preset.accent),
              const SizedBox(width: 8),
              const Text(
                'Máy chủ',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isHlsActive
                        ? preset.accent.withOpacity(0.14)
                        : Colors.white.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: isHlsActive
                          ? preset.accent.withOpacity(0.45)
                          : Colors.white.withOpacity(0.16),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_resolvingKk) ...[
                        SizedBox(
                          width: 10,
                          height: 10,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.6,
                            color: preset.accent,
                          ),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Flexible(
                        child: Text(
                          statusLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: isHlsActive ? preset.accent : preset.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              ServerSourceSwitch(
                value: sourceValue,
                preset: preset,
                compact: true,
                onChanged: _switchDefaultServer,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            sourceValue == 'nguonc'
                ? 'Đang đặt NguonC làm mặc định. Gạt sang KK để phát HLS gốc ít quảng cáo.'
                : 'Đang đặt KKPhim làm mặc định (tự lọc QC .m3u8 & cắt 14:59–15:36).',
            style: TextStyle(fontSize: 11, color: preset.textSecondary),
          ),
          if (det.servers.isNotEmpty) ...[
            const SizedBox(height: 12),
            Divider(color: preset.border, height: 1),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.subtitles_outlined, size: 16, color: preset.textSecondary),
                const SizedBox(width: 6),
                Text(
                  'Ngôn ngữ',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    color: preset.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(det.servers.length, (i) {
                final active = i == _serverIdx;
                return ChoiceChip(
                  label: Text(det.servers[i].serverName),
                  selected: active,
                  selectedColor: preset.accent,
                  backgroundColor: preset.surfaceElevated,
                  side: BorderSide(
                    color: active ? preset.accent : preset.border,
                  ),
                  labelStyle: TextStyle(
                    color: active ? preset.accentInk : preset.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                  onSelected: (_) {
                    if (active) return;
                    AppHaptics.selection(settings.hapticEnabled);
                    setState(() {
                      _serverIdx = i;
                      _epIdx = _epIdx.clamp(0, max(0, det.servers[i].items.length - 1));
                      _epChunkIdx = _epIdx ~/ 40;
                    });
                    _loadCurrentEpisodeStream();
                  },
                );
              }),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmbedExternalToolbar(
    AppThemePreset preset,
    AppUserSettings settings,
    MovieDetail det,
    EpisodeItem? ep,
  ) {
    final embedUrl = _embedUrl ?? ep?.embed ?? '';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: preset.surfaceElevated,
        border: Border(
          bottom: BorderSide(color: preset.border),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _EmbedToolButton(
              icon: _isFullscreen
                  ? Icons.fullscreen_exit_rounded
                  : Icons.screen_rotation_rounded,
              label: _isFullscreen ? 'Thu nhỏ' : 'Xoay ngang',
              accent: preset.accent,
              highlight: true,
              onTap: _toggleFullscreen,
            ),
            const SizedBox(width: 6),
            _EmbedToolButton(
              icon: Icons.refresh_rounded,
              label: 'Tải lại',
              onTap: embedUrl.isEmpty
                  ? null
                  : () {
                      AppHaptics.light(settings.hapticEnabled);
                      _setupEmbedWebView(embedUrl);
                    },
            ),
            const SizedBox(width: 6),
            _EmbedToolButton(
              icon: Icons.skip_previous_rounded,
              label: 'Tập trước',
              onTap: _epIdx > 0 ? _playPrevEpisode : null,
            ),
            const SizedBox(width: 6),
            _EmbedToolButton(
              icon: Icons.skip_next_rounded,
              label: 'Tập tiếp',
              onTap: _hasNextEpisode ? _playNextEpisode : null,
            ),
            const SizedBox(width: 6),
            _EmbedToolButton(
              icon: Icons.crop_free_rounded,
              label: 'Né sọc',
              highlight: settings.avoidLinesEnabled,
              accent: preset.accent,
              onTap: () {
                AppHaptics.selection(settings.hapticEnabled);
                setState(() => _editingLines = !_editingLines);
              },
            ),
            const SizedBox(width: 6),
            _EmbedToolButton(
              icon: Icons.bedtime_outlined,
              label: _sleepRemaining != null ? 'Đang hẹn' : 'Hẹn giờ',
              highlight: _sleepRemaining != null,
              accent: preset.accent,
              onTap: () => _openSleepSheet(preset),
            ),
            const SizedBox(width: 6),
            _EmbedToolButton(
              icon: Icons.open_in_new_rounded,
              label: 'Trình duyệt',
              onTap: embedUrl.isEmpty
                  ? null
                  : () async {
                      final uri = Uri.tryParse(embedUrl);
                      if (uri != null) {
                        await launchUrl(uri, mode: LaunchMode.externalApplication);
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    final preset = findThemePreset(settings.themePreset);
    final library = ref.watch(libraryControllerProvider);
    final det = _detail;
    final ep = _currentEp;
    final avoidActive = settings.avoidLinesEnabled && settings.screenLines.isNotEmpty;
    final hasHorizLine = settings.screenLines.any((l) => !l.isVertical);

    return PopScope(
      canPop: !_isFullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isFullscreen) {
          _toggleFullscreen();
        }
      },
      child: Scaffold(
        backgroundColor: _isFullscreen ? Colors.black : preset.background,
        body: _loadingDetail
            ? Center(child: CircularProgressIndicator(color: preset.accent))
            : det == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Không tải được thông tin phát phim.'),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () => context.pop(),
                          child: const Text('Quay lại'),
                        ),
                      ],
                    ),
                  )
                : _isFullscreen
                    ? _buildVideoSurface(preset, settings)
                    : Column(
                        children: [
                          Container(
                            color: Colors.black,
                            child: SafeArea(
                              bottom: false,
                              child: AspectRatio(
                                aspectRatio: (avoidActive && hasHorizLine) ? (4 / 3) : (16 / 9),
                                child: _buildVideoSurface(preset, settings),
                              ),
                            ),
                          ),
                          if (_useEmbed && !_loadingStream)
                            _buildEmbedExternalToolbar(preset, settings, det, ep),
                          if (_editingLines)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                              child: _buildLineEditorBar(
                                preset,
                                settings,
                                computeSafeVideoRegions(
                                  const Size(360, 240),
                                  settings.screenLines,
                                ).length,
                              ),
                            ),
                          _buildLowerContent(preset, settings, library, det, ep),
                        ],
                      ),
      ),
    );
  }
}

class _EmbedToolButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool highlight;
  final Color? accent;
  final VoidCallback? onTap;

  const _EmbedToolButton({
    required this.icon,
    required this.label,
    this.highlight = false,
    this.accent,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final fg = !enabled
        ? Colors.white30
        : (highlight ? (accent ?? Colors.white) : Colors.white.withOpacity(0.9));
    return Material(
      color: highlight && enabled
          ? (accent ?? Colors.white).withOpacity(0.14)
          : Colors.white.withOpacity(0.06),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: highlight && enabled
                  ? (accent ?? Colors.white).withOpacity(0.45)
                  : Colors.white.withOpacity(0.12),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DoubleTapRipple extends StatelessWidget {
  final bool isLeft;
  final int seconds;

  const _DoubleTapRipple({
    super.key,
    required this.isLeft,
    required this.seconds,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 580),
      curve: Curves.easeOutCubic,
      builder: (_, t, __) {
        final fade = t < 0.7 ? 1.0 : (1.0 - (t - 0.7) / 0.3);
        return Opacity(
          opacity: fade.clamp(0.0, 1.0),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.18 * fade),
              borderRadius: BorderRadius.horizontal(
                left: isLeft ? Radius.zero : const Radius.circular(120),
                right: isLeft ? const Radius.circular(120) : Radius.zero,
              ),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isLeft ? Icons.fast_rewind_rounded : Icons.fast_forward_rounded,
                    color: Colors.white,
                    size: 32,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isLeft ? '-${seconds} giây' : '+${seconds} giây',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _OverlayCircleBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _OverlayCircleBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withOpacity(0.55),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

class _BottomOverlayAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool highlight;
  final Color? accent;
  final VoidCallback onTap;

  const _BottomOverlayAction({
    required this.icon,
    required this.label,
    this.highlight = false,
    this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = highlight ? (accent ?? Colors.white) : Colors.white;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(fontSize: 10.8, fontWeight: FontWeight.w700, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

class _LabeledSlider extends StatelessWidget {
  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final Color accent;
  final ValueChanged<double> onChanged;

  const _LabeledSlider({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.accent,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 118,
          child: Text(label, style: const TextStyle(fontSize: 12.2, fontWeight: FontWeight.w600)),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            activeColor: accent,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 48,
          child: Text(
            valueLabel,
            textAlign: TextAlign.right,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: accent),
          ),
        ),
      ],
    );
  }
}

class _MetaPill extends StatelessWidget {
  final String text;
  final AppThemePreset preset;
  final bool highlight;

  const _MetaPill({required this.text, required this.preset, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: highlight ? preset.accent.withOpacity(0.18) : preset.surface,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: highlight ? preset.accent.withOpacity(0.6) : preset.border,
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: highlight ? preset.accent : preset.textSecondary,
        ),
      ),
    );
  }
}

class _TactileActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final Color accent;
  final Color surface;
  final Color border;
  final VoidCallback onTap;

  const _TactileActionTile({
    required this.icon,
    required this.label,
    required this.active,
    required this.accent,
    required this.surface,
    required this.border,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? accent.withOpacity(0.16) : surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: active ? accent.withOpacity(0.65) : border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: active ? 1.12 : 1.0,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutBack,
                child: Icon(icon, size: 20, color: active ? accent : Colors.white),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: active ? accent : Colors.white70,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool highlight;
  final Color? accent;
  final VoidCallback onTap;

  const _ToolChip({
    required this.icon,
    required this.label,
    this.highlight = false,
    this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = highlight ? (accent ?? Theme.of(context).colorScheme.primary) : Colors.white;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: highlight ? color.withOpacity(0.16) : Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: highlight ? color.withOpacity(0.5) : Colors.white.withOpacity(0.12),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(fontSize: 11.8, fontWeight: FontWeight.w700, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
