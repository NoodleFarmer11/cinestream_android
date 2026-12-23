import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/profile/profile_customization.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/app_providers.dart';

class ProfileCustomizeScreen extends ConsumerStatefulWidget {
  const ProfileCustomizeScreen({super.key});

  @override
  ConsumerState<ProfileCustomizeScreen> createState() => _ProfileCustomizeScreenState();
}

class _ProfileCustomizeScreenState extends ConsumerState<ProfileCustomizeScreen> {
  late ProfileCustomization _draft;
  late TextEditingController _titleCtrl;
  late TextEditingController _moodCtrl;
  late TextEditingController _bioCtrl;
  late TextEditingController _bannerUrlCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authControllerProvider).user;
    _draft = user?.profileCustom ?? const ProfileCustomization();
    _titleCtrl = TextEditingController(text: _draft.customTitle);
    _moodCtrl = TextEditingController(text: _draft.moodStatus);
    _bioCtrl = TextEditingController(text: _draft.bio);
    _bannerUrlCtrl = TextEditingController(text: _draft.bannerUrl);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _moodCtrl.dispose();
    _bioCtrl.dispose();
    _bannerUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final finalDraft = _draft.copyWith(
        customTitle: _titleCtrl.text.trim(),
        moodStatus: _moodCtrl.text.trim(),
        bio: _bioCtrl.text.trim(),
        bannerUrl: _bannerUrlCtrl.text.trim(),
      );
      await ref.read(authControllerProvider.notifier).updateProfileCustom(finalDraft);
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Đã lưu tùy chỉnh hồ sơ & đồng bộ với web!')),
      );
      context.pop();
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text('Không lưu được: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    final preset = findThemePreset(settings.themePreset);
    final user = ref.watch(authControllerProvider).user;
    final lib = ref.watch(libraryControllerProvider);
    final name = user?.fullName ?? 'CineStream';
    final avatar = user?.avatarUrl ?? '';

    final liveDraft = _draft.copyWith(
      customTitle: _titleCtrl.text.trim(),
      moodStatus: _moodCtrl.text.trim(),
      bio: _bioCtrl.text.trim(),
      bannerUrl: _bannerUrlCtrl.text.trim(),
    );

    final candidateMovies = [...lib.favorites, ...lib.history.map((h) => h.movie)];
    final seenSlugs = <String>{};
    final uniqueMovies = candidateMovies.where((m) => seenSlugs.add(m.slug)).take(12).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tùy chỉnh hồ sơ'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: preset.accent))
                : Text('Lưu', style: TextStyle(color: preset.accent, fontWeight: FontWeight.w800, fontSize: 15)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 48),
        children: [
          // Live Preview Card
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: preset.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: preset.border),
            ),
            child: SizedBox(
              height: 150,
              child: ProfileBannerBackground(
                custom: liveDraft,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      FramedUserAvatar(
                        avatarUrl: avatar,
                        fallbackName: name,
                        frame: liveDraft.avatarFrame,
                        size: 68,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            StyledUserName(
                              name: name,
                              effect: liveDraft.nameEffect,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                            ),
                            if (liveDraft.customTitle.isNotEmpty)
                              Text(liveDraft.customTitle, style: TextStyle(fontSize: 12, color: preset.accent, fontWeight: FontWeight.w700)),
                            if (liveDraft.moodStatus.isNotEmpty)
                              Text(liveDraft.moodStatus, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.white70)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 20),
          _SectionLabel('Hiệu ứng tên người dùng', preset),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: kNameEffects.map((fx) {
              final active = _draft.nameEffect == fx.id;
              return GestureDetector(
                onTap: () => setState(() => _draft = _draft.copyWith(nameEffect: fx.id)),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: active ? preset.accent.withOpacity(0.18) : preset.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: active ? preset.accent : preset.border),
                  ),
                  child: StyledUserName(
                    name: fx.label,
                    effect: fx.id,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 20),
          _SectionLabel('Khung ảnh đại diện', preset),
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: kAvatarFrames.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, idx) {
                final fr = kAvatarFrames[idx];
                final active = _draft.avatarFrame == fr.id;
                return GestureDetector(
                  onTap: () => setState(() => _draft = _draft.copyWith(avatarFrame: fr.id)),
                  child: Container(
                    width: 82,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: active ? preset.accent.withOpacity(0.18) : preset.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: active ? preset.accent : preset.border),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        FramedUserAvatar(avatarUrl: avatar, fallbackName: name, frame: fr.id, size: 44),
                        const SizedBox(height: 6),
                        Text(fr.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 20),
          _SectionLabel('Banner hồ sơ', preset),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 4,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 1.7,
            children: kBannerPresets.map((b) {
              final active = _draft.bannerPreset == b.id && _bannerUrlCtrl.text.trim().isEmpty;
              return GestureDetector(
                onTap: () => setState(() {
                  _draft = _draft.copyWith(bannerPreset: b.id, bannerUrl: '');
                  _bannerUrlCtrl.clear();
                }),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: b.colors),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: active ? Colors.white : Colors.transparent, width: 2),
                  ),
                  child: Text(b.label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _bannerUrlCtrl,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Hoặc URL ảnh banner (https://...)',
              prefixIcon: Icon(Icons.image_outlined),
            ),
          ),

          const SizedBox(height: 20),
          _SectionLabel('Danh hiệu tùy chỉnh', preset),
          TextField(
            controller: _titleCtrl,
            maxLength: 28,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'VD: Mọt phim chính hiệu',
              prefixIcon: Icon(Icons.badge_outlined),
            ),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: kTitlePresets.map((t) {
              return ActionChip(
                label: Text(t, style: const TextStyle(fontSize: 11.5)),
                onPressed: () => setState(() => _titleCtrl.text = t),
              );
            }).toList(),
          ),

          const SizedBox(height: 20),
          _SectionLabel('Trạng thái & Giới thiệu', preset),
          TextField(
            controller: _moodCtrl,
            maxLength: 60,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Trạng thái hiện tại',
              hintText: 'VD: Đang cày Attack on Titan',
              prefixIcon: Icon(Icons.bubble_chart_outlined),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _bioCtrl,
            maxLength: 160,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Giới thiệu bản thân (Bio)',
            ),
          ),

          const SizedBox(height: 20),
          _SectionLabel('Ghim huy hiệu (tối đa 3)', preset),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: kProfileBadges.map((b) {
              final active = _draft.pinnedBadges.contains(b.id);
              return FilterChip(
                selected: active,
                avatar: Icon(b.icon, size: 15, color: b.color),
                label: Text(b.label, style: const TextStyle(fontSize: 12)),
                onSelected: (sel) {
                  final next = [..._draft.pinnedBadges];
                  if (sel) {
                    if (next.length >= 3) return;
                    if (!next.contains(b.id)) next.add(b.id);
                  } else {
                    next.remove(b.id);
                  }
                  setState(() => _draft = _draft.copyWith(pinnedBadges: next));
                },
              );
            }).toList(),
          ),

          if (uniqueMovies.isNotEmpty) ...[
            const SizedBox(height: 20),
            _SectionLabel('Ghim Top 3 phim yêu thích (${_draft.featuredMovies.length}/3)', preset),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: uniqueMovies.map((m) {
                final pinned = _draft.featuredMovies.any((x) => x.slug == m.slug);
                return FilterChip(
                  selected: pinned,
                  label: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5)),
                  onSelected: (sel) {
                    final next = [..._draft.featuredMovies];
                    if (sel) {
                      if (next.length >= 3) return;
                      next.add(FeaturedMoviePin(slug: m.slug, name: m.name, poster: m.verticalPoster, year: m.year));
                    } else {
                      next.removeWhere((x) => x.slug == m.slug);
                    }
                    setState(() => _draft = _draft.copyWith(featuredMovies: next));
                  },
                );
              }).toList(),
            ),
          ],

          const SizedBox(height: 26),
          FilledButton(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(
              backgroundColor: preset.accent,
              foregroundColor: preset.accentInk,
              minimumSize: const Size.fromHeight(50),
              shape: const StadiumBorder(),
            ),
            child: const Text('Lưu tùy chỉnh hồ sơ', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  final AppThemePreset preset;
  const _SectionLabel(this.text, this.preset);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 0.7, color: preset.textSecondary),
      ),
    );
  }
}
