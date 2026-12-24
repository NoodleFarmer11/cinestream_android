import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/profile/profile_customization.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/glass_widgets.dart';
import '../../data/repositories/app_providers.dart';

class PublicProfileScreen extends ConsumerStatefulWidget {
  final String userId;
  const PublicProfileScreen({super.key, required this.userId});

  @override
  ConsumerState<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends ConsumerState<PublicProfileScreen> {
  bool _loading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(supabaseSourceProvider).fetchPublicProfile(widget.userId);
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    final preset = findThemePreset(settings.themePreset);
    final me = ref.watch(authControllerProvider).user;
    final isOwn = me?.id == widget.userId;

    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Hồ sơ thành viên')),
        body: Center(child: CircularProgressIndicator(color: preset.accent)),
      );
    }

    if (_data == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Hồ sơ thành viên')),
        body: Center(
          child: Text('Không tìm thấy hồ sơ thành viên.', style: TextStyle(color: preset.textSecondary)),
        ),
      );
    }

    final d = _data!;
    final name = (d['full_name'] ?? 'Thành viên').toString();
    final avatar = (d['avatar_url'] ?? '').toString();
    final role = (d['role'] ?? 'user').toString();
    final visits = (d['visit_count'] as num?)?.toInt() ?? 0;
    final stats = d['stats'] is Map ? d['stats'] as Map : const {};
    final wlCount = (stats['watchlist_count'] as num?)?.toInt() ?? 0;
    final favCount = (stats['favorites_count'] as num?)?.toInt() ?? 0;
    final epsCount = (stats['watched_episodes_count'] as num?)?.toInt() ?? 0;
    final pc = ProfileCustomization.fromJson(d['profile_custom']);
    final lv = computeMemberLevel(visits: visits, watchedEps: epsCount, watchlistCount: wlCount);
    final accent = pc.parsedAccent ?? preset.accent;

    return Scaffold(
      appBar: AppBar(
        title: Text(name),
        actions: [
          if (isOwn)
            IconButton(
              tooltip: 'Tùy chỉnh hồ sơ',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => context.push('/profile/customize'),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
        children: [
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: preset.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: preset.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: 140,
                          width: double.infinity,
                          child: ProfileBannerBackground(
                            custom: pc,
                            child: pc.moodStatus.isNotEmpty
                                ? Align(
                                    alignment: Alignment.topRight,
                                    child: Container(
                                      margin: const EdgeInsets.all(12),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withOpacity(0.6),
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(color: Colors.white24),
                                      ),
                                      child: Text(pc.moodStatus, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                                    ),
                                  )
                                : null,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 48, 16, 18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  StyledUserName(
                                    name: name,
                                    effect: pc.nameEffect,
                                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                                  ),
                                  if (role == 'admin')
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFACC15).withOpacity(0.2),
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: const Text('ADMIN', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFFFDE047))),
                                    ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: lv.color.withOpacity(0.16),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(color: lv.color.withOpacity(0.45)),
                                    ),
                                    child: Text('Lv.${lv.level} • ${lv.title}', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: lv.color)),
                                  ),
                                ],
                              ),
                              if (pc.customTitle.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(pc.customTitle, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: accent)),
                              ],
                              if (pc.bio.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(pc.bio, style: TextStyle(fontSize: 13.5, color: preset.textPrimary)),
                              ],
                              if (pc.pinnedBadges.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: pc.pinnedBadges.map((id) {
                                    final b = findProfileBadge(id);
                                    if (b == null) return const SizedBox.shrink();
                                    return Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: b.color.withOpacity(0.14),
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(color: b.color.withOpacity(0.45)),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(b.icon, size: 13, color: b.color),
                                          const SizedBox(width: 4),
                                          Text(b.label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: b.color)),
                                        ],
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                              const SizedBox(height: 12),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: LinearProgressIndicator(
                                  value: lv.progress,
                                  minHeight: 6,
                                  backgroundColor: Colors.white12,
                                  valueColor: AlwaysStoppedAnimation<Color>(lv.color),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text('${lv.xp} / ${lv.nextXp} XP', style: TextStyle(fontSize: 11, color: preset.textSecondary)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Positioned(
                      left: 16,
                      top: 102,
                      child: FramedUserAvatar(
                        avatarUrl: avatar,
                        fallbackName: name,
                        frame: pc.avatarFrame,
                        size: 78,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _MiniStat('Truy cập', '$visits', preset)),
              const SizedBox(width: 8),
              Expanded(child: _MiniStat('WatchList', '$wlCount', preset)),
              const SizedBox(width: 8),
              Expanded(child: _MiniStat('Tập xem', '$epsCount', preset)),
              const SizedBox(width: 8),
              Expanded(child: _MiniStat('Yêu thích', '$favCount', preset)),
            ],
          ),
          if (pc.featuredMovies.isNotEmpty) ...[
            const SizedBox(height: 18),
            const Text('Top phim yêu thích', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 3,
              crossAxisSpacing: 8,
              childAspectRatio: 0.68,
              children: pc.featuredMovies.map((m) {
                return GestureDetector(
                  onTap: () => context.push('/movie/${Uri.encodeComponent(m.slug)}'),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (m.poster.isNotEmpty)
                          CachedNetworkImage(imageUrl: m.poster, fit: BoxFit.cover)
                        else
                          Container(color: preset.surfaceElevated),
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.fromLTRB(6, 18, 6, 6),
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Color(0xE6050810)],
                              ),
                            ),
                            child: Text(
                              m.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String val;
  final AppThemePreset preset;
  const _MiniStat(this.label, this.val, this.preset);

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      child: Column(
        children: [
          Text(val, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: preset.accent)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 10.5, color: preset.textSecondary)),
        ],
      ),
    );
  }
}
