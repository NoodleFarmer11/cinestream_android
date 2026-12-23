import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/profile/profile_customization.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/glass_widgets.dart';
import '../../data/repositories/app_providers.dart';

class LeaderboardScreen extends ConsumerStatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  ConsumerState<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends ConsumerState<LeaderboardScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _rows = [];
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ref.read(supabaseSourceProvider).fetchVisitLeaderboard(limit: 50);
      if (!mounted) return;
      setState(() {
        _rows = list;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Bảng xếp hạng chưa sẵn sàng. Quản trị viên cần chạy bản cập nhật schema.sql trên máy chủ.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    final preset = findThemePreset(settings.themePreset);
    final meId = ref.watch(authControllerProvider).user?.id;

    final filtered = _query.trim().isEmpty
        ? _rows
        : _rows.where((r) {
            final name = (r['full_name'] ?? '').toString().toLowerCase();
            final pc = ProfileCustomization.fromJson(r['profile_custom']);
            return name.contains(_query.trim().toLowerCase()) ||
                pc.customTitle.toLowerCase().contains(_query.trim().toLowerCase());
          }).toList();

    final top3 = _query.trim().isEmpty && filtered.length >= 3 ? filtered.sublist(0, 3) : <Map<String, dynamic>>[];
    final rest = top3.isNotEmpty ? filtered.sublist(3) : filtered;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bảng xếp hạng'),
        actions: [
          IconButton(
            tooltip: 'Tùy chỉnh hồ sơ',
            icon: const Icon(Icons.auto_awesome_outlined),
            onPressed: () => context.push('/profile/customize'),
          ),
          IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _load),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: preset.accent))
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: GlassPanel(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.emoji_events_outlined, size: 40, color: preset.accent),
                          const SizedBox(height: 10),
                          Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: preset.textSecondary)),
                        ],
                      ),
                    ),
                  ),
                )
              : RefreshIndicator(
                  color: preset.accent,
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
                    children: [
                      TextField(
                        onChanged: (v) => setState(() => _query = v),
                        decoration: InputDecoration(
                          hintText: 'Tìm thành viên...',
                          prefixIcon: const Icon(Icons.search_rounded),
                          filled: true,
                          fillColor: preset.surface,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(999),
                            borderSide: BorderSide(color: preset.border),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (top3.isNotEmpty) ...[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(child: _PodiumCard(rank: 2, row: top3[1], preset: preset, isMe: top3[1]['id'] == meId)),
                            const SizedBox(width: 8),
                            Expanded(child: _PodiumCard(rank: 1, row: top3[0], preset: preset, isMe: top3[0]['id'] == meId)),
                            const SizedBox(width: 8),
                            Expanded(child: _PodiumCard(rank: 3, row: top3[2], preset: preset, isMe: top3[2]['id'] == meId)),
                          ],
                        ),
                        const SizedBox(height: 18),
                      ],
                      if (filtered.isEmpty)
                        GlassPanel(
                          padding: const EdgeInsets.all(24),
                          child: Center(
                            child: Text(
                              'Chưa có thành viên nào trên bảng xếp hạng.',
                              style: TextStyle(color: preset.textSecondary),
                            ),
                          ),
                        ),
                      ...rest.asMap().entries.map((entry) {
                        final r = entry.value;
                        final rank = top3.isNotEmpty ? entry.key + 4 : entry.key + 1;
                        final pc = ProfileCustomization.fromJson(r['profile_custom']);
                        final name = (r['full_name'] ?? 'Thành viên').toString();
                        final avatar = (r['avatar_url'] ?? '').toString();
                        final visits = (r['visit_count'] as num?)?.toInt() ?? 0;
                        final uid = (r['id'] ?? '').toString();
                        final lv = computeMemberLevel(visits: visits);
                        final isMe = uid == meId;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: isMe ? preset.accent.withOpacity(0.14) : preset.surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: isMe ? preset.accent : preset.border),
                          ),
                          child: ListTile(
                            onTap: uid.isNotEmpty ? () => context.push('/profile/${Uri.encodeComponent(uid)}') : null,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                            leading: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 28,
                                  child: Text(
                                    '#$rank',
                                    style: TextStyle(fontWeight: FontWeight.w800, color: preset.textSecondary),
                                  ),
                                ),
                                FramedUserAvatar(
                                  avatarUrl: avatar,
                                  fallbackName: name,
                                  frame: pc.avatarFrame,
                                  size: 42,
                                ),
                              ],
                            ),
                            title: StyledUserName(
                              name: name,
                              effect: pc.nameEffect,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                            ),
                            subtitle: Text(
                              pc.customTitle.isNotEmpty ? pc.customTitle : 'Lv.${lv.level} • ${lv.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11.5, color: preset.textSecondary),
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text('$visits', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: preset.accent)),
                                Text('lượt', style: TextStyle(fontSize: 10.5, color: preset.textSecondary)),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
    );
  }
}

class _PodiumCard extends StatelessWidget {
  final int rank;
  final Map<String, dynamic> row;
  final AppThemePreset preset;
  final bool isMe;

  const _PodiumCard({
    required this.rank,
    required this.row,
    required this.preset,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    final pc = ProfileCustomization.fromJson(row['profile_custom']);
    final name = (row['full_name'] ?? 'Thành viên').toString();
    final avatar = (row['avatar_url'] ?? '').toString();
    final visits = (row['visit_count'] as num?)?.toInt() ?? 0;
    final uid = (row['id'] ?? '').toString();
    final medalColor = rank == 1
        ? const Color(0xFFFACC15)
        : rank == 2
            ? const Color(0xFFE2E8F0)
            : const Color(0xFFD97706);

    return GestureDetector(
      onTap: uid.isNotEmpty ? () => context.push('/profile/${Uri.encodeComponent(uid)}') : null,
      child: Container(
        padding: EdgeInsets.fromLTRB(8, rank == 1 ? 18 : 12, 8, 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              medalColor.withOpacity(rank == 1 ? 0.22 : 0.12),
              preset.surface,
            ],
          ),
          border: Border.all(color: isMe ? preset.accent : medalColor.withOpacity(0.55), width: rank == 1 ? 1.5 : 1),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (rank == 1) const Icon(Icons.workspace_premium_rounded, size: 16, color: Color(0xFFFACC15)),
                Text('#$rank', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: medalColor)),
              ],
            ),
            const SizedBox(height: 6),
            FramedUserAvatar(
              avatarUrl: avatar,
              fallbackName: name,
              frame: pc.avatarFrame,
              size: rank == 1 ? 66 : 52,
            ),
            const SizedBox(height: 8),
            StyledUserName(
              name: name,
              effect: pc.nameEffect,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: rank == 1 ? 13 : 12),
            ),
            if (pc.customTitle.isNotEmpty)
              Text(
                pc.customTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10, color: preset.textSecondary),
              ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.1),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '$visits lượt',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: medalColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
