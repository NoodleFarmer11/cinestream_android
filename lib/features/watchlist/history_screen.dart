import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/config/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/app_providers.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final preset = findThemePreset(settings.themePreset);
    final history = ref.watch(libraryControllerProvider).history;

    return Scaffold(
      appBar: AppBar(title: Text('Lịch sử xem (${history.length})')),
      body: history.isEmpty
          ? Center(
              child: Text(
                'Chưa có lịch sử xem phim.',
                style: TextStyle(color: preset.textSecondary),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(18),
              itemCount: history.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final h = history[i];
                final frac = h.progressFraction;
                return Dismissible(
                  key: ValueKey(h.slug),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withOpacity(0.22),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFF87171)),
                  ),
                  onDismissed: (_) =>
                      ref.read(libraryControllerProvider.notifier).removeHistory(h.slug),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => context.push(
                      '/player/${Uri.encodeComponent(h.slug)}?server=${h.lastServer}&ep=${Uri.encodeQueryComponent(h.lastEpSlug)}',
                    ),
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
                              width: 60,
                              height: 84,
                              child: h.movie.verticalPoster.isNotEmpty
                                  ? CachedNetworkImage(
                                      imageUrl: h.movie.verticalPoster,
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
                                  h.movie.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  [
                                    if (h.lastEpName.isNotEmpty) 'Tập ${h.lastEpName}',
                                    if (h.progressSec > 0) formatDurationSeconds(h.progressSec),
                                    if (h.durationSec > 0) '/ ${formatDurationSeconds(h.durationSec)}',
                                  ].join(' '),
                                  style: TextStyle(fontSize: 12, color: preset.accent),
                                ),
                                if (frac != null) ...[
                                  const SizedBox(height: 8),
                                  LinearProgressIndicator(
                                    value: frac,
                                    minHeight: 4,
                                    backgroundColor: Colors.white12,
                                    valueColor: AlwaysStoppedAnimation<Color>(preset.accent),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Icon(Icons.play_circle_fill_rounded, color: preset.accent, size: 30),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
