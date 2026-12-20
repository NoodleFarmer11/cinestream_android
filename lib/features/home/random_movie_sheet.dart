import 'dart:async';
import 'dart:math';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/haptics.dart';
import '../../core/widgets/glass_widgets.dart';
import '../../data/models/movie_models.dart';

Future<void> showRandomMovieSheet(
  BuildContext context, {
  required List<MovieSummary> initialPool,
  required AppThemePreset preset,
  required bool hapticEnabled,
  required Future<List<MovieSummary>> Function() onReshuffle,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: preset.surfaceElevated,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _RandomMovieSheet(
      initialPool: initialPool,
      preset: preset,
      hapticEnabled: hapticEnabled,
      onReshuffle: onReshuffle,
    ),
  );
}

class _RandomMovieSheet extends StatefulWidget {
  final List<MovieSummary> initialPool;
  final AppThemePreset preset;
  final bool hapticEnabled;
  final Future<List<MovieSummary>> Function() onReshuffle;

  const _RandomMovieSheet({
    required this.initialPool,
    required this.preset,
    required this.hapticEnabled,
    required this.onReshuffle,
  });

  @override
  State<_RandomMovieSheet> createState() => _RandomMovieSheetState();
}

class _RandomMovieSheetState extends State<_RandomMovieSheet>
    with SingleTickerProviderStateMixin {
  final Random _rng = Random();
  late final AnimationController _spinIconCtrl;
  Timer? _stepTimer;

  List<MovieSummary> _items = [];
  bool _loadingPool = false;
  bool _spinning = false;
  int? _highlightIdx;
  int? _winnerIdx;

  @override
  void initState() {
    super.initState();
    _spinIconCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _seedItems(widget.initialPool);
    if (_items.length < 9) {
      unawaited(_reshuffle());
    }
  }

  @override
  void dispose() {
    _stepTimer?.cancel();
    _spinIconCtrl.dispose();
    super.dispose();
  }

  void _seedItems(List<MovieSummary> pool) {
    final seen = <String>{};
    final dedup = <MovieSummary>[];
    for (final m in pool) {
      if (m.slug.isNotEmpty && seen.add(m.slug)) {
        dedup.add(m);
      }
    }
    dedup.shuffle(_rng);
    _items = dedup.take(9).toList();
    _highlightIdx = null;
    _winnerIdx = null;
  }

  Future<void> _reshuffle() async {
    if (_spinning || _loadingPool) return;
    setState(() {
      _loadingPool = true;
      _winnerIdx = null;
      _highlightIdx = null;
    });
    try {
      final fresh = await widget.onReshuffle();
      if (!mounted) return;
      setState(() {
        _seedItems(fresh);
        _loadingPool = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingPool = false);
    }
  }

  void _startRoulette() {
    if (_spinning || _items.isEmpty) return;
    _stepTimer?.cancel();
    AppHaptics.light(widget.hapticEnabled);
    final count = _items.length;
    final winner = _rng.nextInt(count);
    final totalHops = 18 + _rng.nextInt(6); // smooth roulette feeling

    setState(() {
      _spinning = true;
      _winnerIdx = null;
      _highlightIdx = _rng.nextInt(count);
    });
    _spinIconCtrl.repeat();

    int step = 0;
    void tick() {
      if (!mounted) return;
      step++;
      final isFinal = step >= totalHops;
      setState(() {
        if (isFinal) {
          _highlightIdx = winner;
          _winnerIdx = winner;
          _spinning = false;
        } else {
          int next = _rng.nextInt(count);
          if (count > 1 && next == _highlightIdx) {
            next = (next + 1) % count;
          }
          _highlightIdx = next;
        }
      });

      if (isFinal) {
        _spinIconCtrl.stop();
        _spinIconCtrl.reset();
        AppHaptics.medium(widget.hapticEnabled);
        return;
      }

      AppHaptics.selection(widget.hapticEnabled);
      final progress = step / totalHops;
      final delayMs = progress < 0.45
          ? 65
          : progress < 0.65
              ? 90
              : progress < 0.80
                  ? 125
                  : progress < 0.90
                      ? 175
                      : progress < 0.96
                          ? 240
                          : 330;
      _stepTimer = Timer(Duration(milliseconds: delayMs), tick);
    }

    _stepTimer = Timer(const Duration(milliseconds: 65), tick);
  }

  @override
  Widget build(BuildContext context) {
    final preset = widget.preset;
    final winner = (_winnerIdx != null && _winnerIdx! < _items.length)
        ? _items[_winnerIdx!]
        : null;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: preset.accent.withOpacity(0.16),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(Icons.casino_rounded, color: preset.accent, size: 19),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Chọn phim ngẫu nhiên',
                    style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  tooltip: 'Đổi bộ 9 phim khác',
                  onPressed: (_spinning || _loadingPool) ? null : _reshuffle,
                  icon: _loadingPool
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: preset.accent,
                          ),
                        )
                      : Icon(Icons.refresh_rounded, color: preset.textSecondary),
                ),
                const SizedBox(width: 4),
                FilledButton.icon(
                  onPressed: (_spinning || _items.isEmpty) ? null : _startRoulette,
                  style: FilledButton.styleFrom(
                    backgroundColor: preset.accent,
                    foregroundColor: preset.accentInk,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  icon: RotationTransition(
                    turns: _spinIconCtrl,
                    child: const Icon(Icons.casino_rounded, size: 17),
                  ),
                  label: Text(
                    _spinning ? 'Đang chọn...' : 'Random',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_items.isEmpty)
              SizedBox(
                height: 220,
                child: Center(
                  child: CircularProgressIndicator(color: preset.accent),
                ),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.72,
                ),
                itemCount: _items.length,
                itemBuilder: (_, i) {
                  final m = _items[i];
                  final isHighlighted = _highlightIdx == i;
                  final isWinner = _winnerIdx == i;
                  final dim = _winnerIdx != null && !isWinner;
                  return GestureDetector(
                    onTap: _spinning
                        ? null
                        : () {
                            AppHaptics.selection(widget.hapticEnabled);
                            setState(() {
                              _winnerIdx = i;
                              _highlightIdx = i;
                            });
                          },
                    child: AnimatedScale(
                      scale: isWinner
                          ? 1.05
                          : (isHighlighted ? 1.03 : 0.98),
                      duration: const Duration(milliseconds: 110),
                      curve: Curves.easeOutCubic,
                      child: AnimatedOpacity(
                        opacity: dim ? 0.48 : 1.0,
                        duration: const Duration(milliseconds: 220),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: (isHighlighted || isWinner)
                                  ? preset.accent
                                  : Colors.white.withOpacity(0.1),
                              width: (isHighlighted || isWinner) ? 2.5 : 1,
                            ),
                            boxShadow: (isHighlighted || isWinner)
                                ? [
                                    BoxShadow(
                                      color: preset.accent.withOpacity(0.45),
                                      blurRadius: 16,
                                      spreadRadius: 1,
                                    ),
                                  ]
                                : null,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(13.5),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CachedNetworkImage(
                                  imageUrl: m.verticalPoster,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) =>
                                      Container(color: preset.surface),
                                ),
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.transparent,
                                        Colors.black.withOpacity(0.82),
                                      ],
                                      stops: const [0.55, 1.0],
                                    ),
                                  ),
                                ),
                                if (m.imdbScore != null && m.imdbScore! > 0)
                                  Positioned(
                                    top: 6,
                                    left: 6,
                                    child: ImdbBadge(score: m.imdbScore!, compact: true),
                                  ),
                                Positioned(
                                  left: 6,
                                  right: 6,
                                  bottom: 6,
                                  child: Text(
                                    m.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      height: 1.15,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              child: winner == null
                  ? const SizedBox(height: 8)
                  : Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: preset.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: preset.accent.withOpacity(0.55)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.auto_awesome_rounded,
                                    color: preset.accent, size: 17),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    winner.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                if (winner.year.isNotEmpty)
                                  Text(
                                    winner.year,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: preset.textSecondary,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: preset.accent,
                                      foregroundColor: preset.accentInk,
                                      padding: const EdgeInsets.symmetric(vertical: 11),
                                    ),
                                    icon: const Icon(Icons.play_arrow_rounded, size: 20),
                                    label: const Text(
                                      'Xem ngay',
                                      style: TextStyle(fontWeight: FontWeight.w800),
                                    ),
                                    onPressed: () {
                                      final slug = Uri.encodeComponent(winner.slug);
                                      Navigator.pop(context);
                                      context.push('/player/$slug');
                                    },
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.white,
                                      side: BorderSide(color: Colors.white.withOpacity(0.24)),
                                      padding: const EdgeInsets.symmetric(vertical: 11),
                                    ),
                                    onPressed: () {
                                      final slug = Uri.encodeComponent(winner.slug);
                                      Navigator.pop(context);
                                      context.push('/movie/$slug');
                                    },
                                    child: const Text(
                                      'Chi tiết',
                                      style: TextStyle(fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
