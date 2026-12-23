import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/config/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/glass_widgets.dart';
import '../../data/models/user_models.dart';
import '../../data/repositories/app_providers.dart';

class WatchlistScreen extends ConsumerStatefulWidget {
  const WatchlistScreen({super.key});

  @override
  ConsumerState<WatchlistScreen> createState() => _WatchlistScreenState();
}

class _WatchlistScreenState extends ConsumerState<WatchlistScreen> {
  String _statusFilter = 'all';
  String _query = '';
  String _sort = 'updated';

  void _openEditDialog(WatchlistItem item, AppThemePreset preset) {
    var status = item.status;
    var progress = item.progress;
    var score = item.score;
    final noteCtrl = TextEditingController(text: item.note);

    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: preset.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (_, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            18,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.movie.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: kWatchlistStatuses.map((s) {
                  final active = status == s.id;
                  return ChoiceChip(
                    label: Text(s.label),
                    selected: active,
                    selectedColor: s.color,
                    labelStyle: TextStyle(
                      color: active ? Colors.black : preset.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                    onSelected: (_) => setModal(() => status = s.id),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Tiến độ: $progress / ${item.totalEpisodes > 0 ? item.totalEpisodes : '?'} tập'),
                  Row(
                    children: [
                      IconButton(
                        onPressed: progress > 0 ? () => setModal(() => progress -= 1) : null,
                        icon: const Icon(Icons.remove_circle_outline_rounded),
                      ),
                      IconButton(
                        onPressed: () => setModal(() => progress += 1),
                        icon: Icon(Icons.add_circle_outline_rounded, color: preset.accent),
                      ),
                    ],
                  ),
                ],
              ),
              Row(
                children: [
                  const Text('Điểm: '),
                  Expanded(
                    child: Slider(
                      value: score.toDouble(),
                      min: 0,
                      max: 10,
                      divisions: 10,
                      label: score == 0 ? 'Chưa chấm' : '$score/10',
                      onChanged: (v) => setModal(() => score = v.round()),
                    ),
                  ),
                  Text(score == 0 ? '—' : '$score/10', style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(hintText: 'Ghi chú cá nhân...'),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  TextButton(
                    onPressed: () {
                      ref.read(libraryControllerProvider.notifier).removeWatchlist(item.slug);
                      Navigator.pop(ctx);
                    },
                    child: const Text('Xóa', style: TextStyle(color: Color(0xFFF87171))),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () {
                      ref.read(libraryControllerProvider.notifier).updateWatchlistItem(
                            item.copyWith(
                              status: status,
                              progress: progress,
                              score: score,
                              note: noteCtrl.text.trim(),
                            ),
                          );
                      Navigator.pop(ctx);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: preset.accent,
                      foregroundColor: preset.accentInk,
                    ),
                    child: const Text('Lưu'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    final preset = findThemePreset(settings.themePreset);
    final library = ref.watch(libraryControllerProvider);

    final totalEps = library.watchlist.fold<int>(0, (sum, w) => sum + w.progress);
    final scoredItems = library.watchlist.where((w) => w.score > 0).toList();
    final meanScore = scoredItems.isEmpty
        ? '—'
        : (scoredItems.fold<int>(0, (s, w) => s + w.score) / scoredItems.length)
            .toStringAsFixed(1);

    var filtered = library.watchlist.where((w) {
      if (_statusFilter != 'all' && w.status != _statusFilter) return false;
      if (_query.isNotEmpty && !w.movie.name.toLowerCase().contains(_query.toLowerCase())) {
        return false;
      }
      return true;
    }).toList();

    if (_sort == 'score') {
      filtered.sort((a, b) => b.score.compareTo(a.score));
    } else if (_sort == 'title') {
      filtered.sort((a, b) => a.movie.name.compareTo(b.movie.name));
    } else {
      filtered.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    }

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('MyWatchList', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Phim yêu thích',
                      onPressed: () => context.push('/favorites'),
                      icon: const Icon(Icons.favorite_outline_rounded),
                    ),
                    IconButton(
                      tooltip: 'Lịch sử xem',
                      onPressed: () => context.push('/history'),
                      icon: const Icon(Icons.history_rounded),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Stats strip
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: GlassPanel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _StatCol(label: 'Tổng phim', value: '${library.watchlist.length}'),
                  _StatCol(label: 'Tập đã xem', value: '$totalEps'),
                  _StatCol(label: 'Điểm TB', value: meanScore),
                  _StatCol(
                    label: 'Đồng bộ',
                    value: library.pendingSync ? 'Chờ' : 'OK',
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: (v) => setState(() => _query = v),
                    decoration: const InputDecoration(
                      hintText: 'Lọc phim trong danh sách...',
                      prefixIcon: Icon(Icons.search_rounded, size: 19),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.sort_rounded),
                  onSelected: (v) => setState(() => _sort = v),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'updated', child: Text('Mới cập nhật')),
                    PopupMenuItem(value: 'score', child: Text('Điểm cao nhất')),
                    PopupMenuItem(value: 'title', child: Text('Tên A–Z')),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          SizedBox(
            height: 36,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              scrollDirection: Axis.horizontal,
              children: [
                _StatusPill(
                  label: 'Tất cả (${library.watchlist.length})',
                  active: _statusFilter == 'all',
                  color: preset.accent,
                  onTap: () => setState(() => _statusFilter = 'all'),
                ),
                ...kWatchlistStatuses.map((s) {
                  final cnt = library.watchlist.where((w) => w.status == s.id).length;
                  return Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: _StatusPill(
                      label: '${s.label} ($cnt)',
                      active: _statusFilter == s.id,
                      color: s.color,
                      onTap: () => setState(() => _statusFilter = s.id),
                    ),
                  );
                }),
              ],
            ),
          ),

          const SizedBox(height: 10),

          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.bookmark_outline_rounded, size: 48, color: preset.textSecondary),
                        const SizedBox(height: 10),
                        Text('Chưa có phim trong mục này.', style: TextStyle(color: preset.textSecondary)),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 128),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final w = filtered[i];
                      final def = findWatchlistStatus(w.status);
                      return InkWell(
                        onTap: () => context.push('/movie/${Uri.encodeComponent(w.slug)}'),
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: preset.surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: preset.border),
                          ),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: SizedBox(
                                  width: 58,
                                  height: 82,
                                  child: w.movie.verticalPoster.isNotEmpty
                                      ? CachedNetworkImage(
                                          imageUrl: w.movie.verticalPoster,
                                          fit: BoxFit.cover,
                                        )
                                      : Container(color: preset.surfaceElevated),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      w.movie.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                    ),
                                    const SizedBox(height: 5),
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: def.color.withOpacity(0.18),
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            def.label,
                                            style: TextStyle(color: def.color, fontSize: 10.5, fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                        if (w.score > 0) ...[
                                          const SizedBox(width: 8),
                                          Text('${w.score}/10', style: TextStyle(color: preset.accent, fontSize: 12, fontWeight: FontWeight.w700)),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Tiến độ: ${w.progress}/${w.totalEpisodes > 0 ? w.totalEpisodes : '?'} tập',
                                      style: TextStyle(color: preset.textSecondary, fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                children: [
                                  IconButton(
                                    tooltip: '+1 tập',
                                    icon: Icon(Icons.add_circle_rounded, color: preset.accent, size: 22),
                                    onPressed: () => ref
                                        .read(libraryControllerProvider.notifier)
                                        .updateWatchlistItem(w.copyWith(progress: w.progress + 1)),
                                  ),
                                  IconButton(
                                    tooltip: 'Chỉnh sửa',
                                    icon: const Icon(Icons.edit_outlined, size: 18),
                                    onPressed: () => _openEditDialog(w, preset),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _StatCol extends StatelessWidget {
  final String label;
  final String value;
  const _StatCol({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 11, color: Colors.white.withOpacity(0.65))),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  const _StatusPill({
    required this.label,
    required this.active,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? color : Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: active ? color : Colors.white.withOpacity(0.14)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active ? Colors.black : Colors.white,
          ),
        ),
      ),
    );
  }
}
