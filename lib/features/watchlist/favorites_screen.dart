import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/glass_widgets.dart';
import '../../data/repositories/app_providers.dart';

class FavoritesScreen extends ConsumerWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final preset = findThemePreset(settings.themePreset);
    final favs = ref.watch(libraryControllerProvider).favorites;

    return Scaffold(
      appBar: AppBar(title: Text('Phim yêu thích (${favs.length})')),
      body: favs.isEmpty
          ? Center(
              child: Text(
                'Bạn chưa lưu phim yêu thích nào.',
                style: TextStyle(color: preset.textSecondary),
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(18),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                childAspectRatio: 0.56,
                crossAxisSpacing: 10,
                mainAxisSpacing: 14,
              ),
              itemCount: favs.length,
              itemBuilder: (_, i) {
                final m = favs[i];
                return MoviePosterCard(
                  title: m.name,
                  subtitle: m.year.isNotEmpty ? m.year : m.quality,
                  imageUrl: m.verticalPoster,
                  width: double.infinity,
                  aspectRatio: 0.68,
                  borderRadius: 14,
                  imdbScore: m.imdbScore,
                  preset: preset,
                  onTap: () => context.push('/movie/${Uri.encodeComponent(m.slug)}'),
                );
              },
            ),
    );
  }
}
