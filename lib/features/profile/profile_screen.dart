import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/ota/ota_updater.dart';
import '../../core/profile/profile_customization.dart';
import '../../core/theme/app_theme.dart';
import '../../core/watch_party/qr_parser.dart';
import '../../core/watch_party/watch_together_service.dart';
import '../../core/watch_party/watch_together_sheet.dart';
import '../../core/widgets/glass_widgets.dart';
import '../../data/repositories/app_providers.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _showAvatarSheet(
    BuildContext context,
    WidgetRef ref,
    AppThemePreset preset,
    String currentAvatarUrl,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: preset.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.24),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Ảnh đại diện',
                style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                'Ảnh được tự động cắt vuông 96×96 và đồng bộ với web.',
                style: TextStyle(fontSize: 12, color: preset.textSecondary),
              ),
              const SizedBox(height: 14),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                leading: Icon(Icons.photo_library_outlined, color: preset.accent),
                title: const Text('Chọn ảnh từ thư viện', style: TextStyle(fontWeight: FontWeight.w700)),
                onTap: () async {
                  Navigator.pop(ctx);
                  try {
                    final dataUrl = await MediaPickerBridge.pickAndCompressAvatar();
                    if (dataUrl == null || dataUrl.isEmpty) return;
                    await ref.read(authControllerProvider.notifier).updateAvatar(dataUrl);
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Đã cập nhật ảnh đại diện.')),
                    );
                  } catch (e) {
                    messenger.showSnackBar(
                      SnackBar(content: Text('Không cập nhật được ảnh: $e')),
                    );
                  }
                },
              ),
              if (currentAvatarUrl.isNotEmpty)
                ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  leading: const Icon(Icons.delete_outline_rounded, color: Color(0xFFF87171)),
                  title: const Text(
                    'Xoá ảnh đại diện',
                    style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFFF87171)),
                  ),
                  onTap: () async {
                    Navigator.pop(ctx);
                    try {
                      await ref.read(authControllerProvider.notifier).removeAvatar();
                      messenger.showSnackBar(
                        const SnackBar(content: Text('Đã xoá ảnh đại diện.')),
                      );
                    } catch (e) {
                      messenger.showSnackBar(
                        SnackBar(content: Text('Không xoá được ảnh: $e')),
                      );
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final preset = findThemePreset(settings.themePreset);
    final auth = ref.watch(authControllerProvider);
    final library = ref.watch(libraryControllerProvider);
    final ota = ref.watch(otaUpdateProvider);
    final user = auth.user;

    final syncLabel = auth.syncMode == 'tables'
        ? 'Đã đồng bộ đám mây'
        : auth.syncMode == 'profile'
            ? 'Đồng bộ tài khoản'
            : 'Lưu cục bộ (Offline)';

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 128),
        children: [
          const Text('Tài khoản', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),

          if (user == null)
            GlassPanel(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: preset.accent.withOpacity(0.18),
                    child: Icon(Icons.person_outline_rounded, color: preset.accent, size: 30),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Đăng nhập CineStream',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Đồng bộ MyWatchList, phim đang xem, yêu thích và bình luận giữa điện thoại và website.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: preset.textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => context.push('/auth'),
                    style: FilledButton.styleFrom(
                      backgroundColor: preset.accent,
                      foregroundColor: preset.accentInk,
                      minimumSize: const Size.fromHeight(46),
                      shape: const StadiumBorder(),
                    ),
                    child: const Text('Đăng nhập / Đăng ký', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            )
          else
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: preset.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: preset.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 112,
                    width: double.infinity,
                    child: ProfileBannerBackground(
                      custom: user.profileCustom,
                      child: user.profileCustom.moodStatus.isNotEmpty
                          ? Align(
                              alignment: Alignment.topRight,
                              child: Container(
                                margin: const EdgeInsets.all(10),
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.6),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: Colors.white24),
                                ),
                                child: Text(
                                  user.profileCustom.moodStatus,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                                ),
                              ),
                            )
                          : null,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        GestureDetector(
                          onTap: () => _showAvatarSheet(context, ref, preset, user.avatarUrl),
                          child: Stack(
                            children: [
                              FramedUserAvatar(
                                avatarUrl: user.avatarUrl,
                                fallbackName: user.fullName,
                                frame: user.profileCustom.avatarFrame,
                                size: 62,
                              ),
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  width: 22,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    color: preset.accent,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: preset.surface, width: 2),
                                  ),
                                  child: Icon(Icons.camera_alt_rounded, size: 12, color: preset.accentInk),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              StyledUserName(
                                name: user.fullName,
                                effect: user.profileCustom.nameEffect,
                                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                              ),
                              if (user.profileCustom.customTitle.isNotEmpty)
                                Text(
                                  user.profileCustom.customTitle,
                                  style: TextStyle(fontSize: 11.5, color: preset.accent, fontWeight: FontWeight.w700),
                                ),
                              Text(user.email, style: TextStyle(fontSize: 11.5, color: preset.textSecondary)),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: library.pendingSync ? const Color(0xFFFBBF24) : const Color(0xFF34D399),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    syncLabel,
                                    style: TextStyle(fontSize: 11, color: preset.textSecondary),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Đồng bộ ngay',
                          icon: library.syncing
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: preset.accent),
                                )
                              : const Icon(Icons.sync_rounded),
                          onPressed: () => ref.read(libraryControllerProvider.notifier).syncFromCloud(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 20),

          if (user != null)
            _MenuTile(
              icon: Icons.auto_awesome_outlined,
              title: 'Tùy chỉnh hồ sơ & Hiệu ứng tên',
              subtitle: 'Khung avatar, banner, hiệu ứng tên, ghim Top 3 phim',
              highlight: true,
              preset: preset,
              onTap: () => context.push('/profile/customize'),
            ),
          _MenuTile(
            icon: Icons.emoji_events_outlined,
            title: 'Bảng xếp hạng thành viên',
            subtitle: 'Top người dùng truy cập CineStream nhiều nhất',
            preset: preset,
            onTap: () => context.push('/leaderboard'),
          ),
          if (user != null)
            _MenuTile(
              icon: Icons.g_mobiledata_rounded,
              title: 'Liên kết tài khoản Google',
              subtitle: user.linkedProviders.contains('google')
                  ? 'Đã liên kết với Google • Nhấn để hủy liên kết'
                  : 'Liên kết để đăng nhập nhanh bằng Google',
              preset: preset,
              onTap: () async {
                final messenger = ScaffoldMessenger.of(context);
                try {
                  if (user.linkedProviders.contains('google')) {
                    await ref.read(authControllerProvider.notifier).unlinkGoogleAccount();
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Đã hủy liên kết tài khoản Google.')),
                    );
                  } else {
                    await ref.read(authControllerProvider.notifier).linkGoogleAccount();
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Đang mở trang liên kết Google...')),
                    );
                  }
                } catch (e) {
                  messenger.showSnackBar(
                    SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
                  );
                }
              },
            ),
          _MenuTile(
            icon: Icons.qr_code_scanner_rounded,
            title: 'Quét mã QR Watch Together™',
            subtitle: 'Quét mã QR từ website để vào phòng xem chung ngay',
            preset: preset,
            onTap: () async {
              final parsed = await QrScannerBridge.scanWatchTogetherQr(context, preset: preset);
              if (parsed == null || !context.mounted) return;
              final messenger = ScaffoldMessenger.of(context);
              final passHash = (parsed.password != null && parsed.password!.isNotEmpty)
                  ? hashWatchRoomPassword(parsed.roomCode, parsed.password!)
                  : '';
              if (parsed.movieSlug != null && parsed.movieSlug!.isNotEmpty && parsed.epSlug != null) {
                context.push(
                  '/player/${Uri.encodeComponent(parsed.movieSlug!)}?server=${parsed.serverIdx}&ep=${Uri.encodeComponent(parsed.epSlug!)}&party=${Uri.encodeComponent(parsed.roomCode)}',
                  extra: passHash,
                );
                return;
              }
              final found = await lookupWatchRoom(parsed.roomCode);
              if (!context.mounted) return;
              if (found == null || found.movieSlug.isEmpty) {
                messenger.showSnackBar(
                  SnackBar(content: Text('Chưa tìm thấy phòng ${parsed.roomCode} đang hoạt động.')),
                );
                return;
              }
              if (found.hasPassword && passHash.isEmpty) {
                final res = await showWatchTogetherSheet(
                  context,
                  preset: preset,
                  canCreate: false,
                  initialCode: parsed.roomCode,
                  movieTitle: found.movieTitle,
                );
                if (res == null || !context.mounted) return;
                context.push(
                  '/player/${Uri.encodeComponent(found.movieSlug)}?server=${found.serverIdx}&ep=${Uri.encodeComponent(found.epSlug)}&party=${Uri.encodeComponent(res.roomCode)}',
                  extra: res.passwordHash,
                );
                return;
              }
              context.push(
                '/player/${Uri.encodeComponent(found.movieSlug)}?server=${found.serverIdx}&ep=${Uri.encodeComponent(found.epSlug)}&party=${Uri.encodeComponent(parsed.roomCode)}',
                extra: passHash,
              );
            },
          ),

          _MenuTile(
            icon: Icons.bookmark_outline_rounded,
            title: 'MyWatchList',
            subtitle: '${library.watchlist.length} phim đã lưu',
            preset: preset,
            onTap: () => context.go('/watchlist'),
          ),
          _MenuTile(
            icon: Icons.favorite_border_rounded,
            title: 'Phim yêu thích',
            subtitle: '${library.favorites.length} phim',
            preset: preset,
            onTap: () => context.push('/favorites'),
          ),
          _MenuTile(
            icon: Icons.history_rounded,
            title: 'Lịch sử xem',
            subtitle: '${library.history.length} phim đang theo dõi',
            preset: preset,
            onTap: () => context.push('/history'),
          ),
          _MenuTile(
            icon: Icons.palette_outlined,
            title: 'Cài đặt giao diện & trình phát',
            subtitle: '11 theme preset, ${settings.itemsPerPage} phim/trang, sao lưu JSON',
            preset: preset,
            onTap: () => context.push('/settings'),
          ),
          _MenuTile(
            icon: ota.status == OtaStatus.readyToInstall
                ? Icons.install_mobile_rounded
                : Icons.system_update_rounded,
            title: 'Cập nhật ứng dụng',
            subtitle: (ota.status == OtaStatus.available ||
                        ota.status == OtaStatus.readyToInstall) &&
                    ota.release != null
                ? (ota.status == OtaStatus.readyToInstall
                    ? 'Đã tải xong ${ota.release!.tagName} • Nhấn để cài đặt'
                    : 'Có bản mới ${ota.release!.tagName}!')
                : 'Phiên bản v${ota.currentVersion} • Kiểm tra cập nhật OTA',
            highlight: ota.status == OtaStatus.available ||
                ota.status == OtaStatus.readyToInstall,
            preset: preset,
            onTap: () {
              if (ota.status == OtaStatus.readyToInstall) {
                ref.read(otaUpdateProvider.notifier).installDownloadedApk();
              } else {
                context.push('/settings');
              }
            },
          ),

          // Watch Together™ quick join tile
          _MenuTile(
            icon: Icons.groups_rounded,
            title: 'Watch Together™',
            subtitle: 'Nhập mã phòng để xem phim đồng bộ cùng bạn bè',
            preset: preset,
            onTap: () async {
              final res = await showWatchTogetherSheet(
                context,
                preset: preset,
                canCreate: false,
              );
              if (res == null || !context.mounted) return;
              final messenger = ScaffoldMessenger.of(context);
              final found = await lookupWatchRoom(res.roomCode);
              if (!context.mounted) return;
              if (found == null || found.movieSlug.isEmpty) {
                messenger.showSnackBar(
                  SnackBar(content: Text('Chưa tìm thấy phòng ${res.roomCode} đang hoạt động.')),
                );
                return;
              }
              context.push(
                '/player/${Uri.encodeComponent(found.movieSlug)}?server=${found.serverIdx}&ep=${Uri.encodeComponent(found.epSlug)}&party=${Uri.encodeComponent(res.roomCode)}',
                extra: res.passwordHash,
              );
            },
          ),

          // Admin Panel tile is ONLY shown when server /api/admin?action=session verifies Admin
          if (auth.user != null && auth.adminVerified && auth.isAdmin)
            _MenuTile(
              icon: Icons.shield_outlined,
              title: 'Admin Panel',
              subtitle: 'Quản lý tài khoản, thông báo & cấu hình web',
              highlight: true,
              preset: preset,
              onTap: () => context.push('/admin'),
            ),

          if (user != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                await ref.read(authControllerProvider.notifier).signOut();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Đã đăng xuất tài khoản.')),
                  );
                }
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFF87171),
                side: const BorderSide(color: Color(0x66F87171)),
                minimumSize: const Size.fromHeight(48),
                shape: const StadiumBorder(),
              ),
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Đăng xuất', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ],
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool highlight;
  final AppThemePreset preset;
  final VoidCallback onTap;

  const _MenuTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.highlight = false,
    required this.preset,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: highlight ? preset.accent.withOpacity(0.12) : preset.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: highlight ? preset.accent.withOpacity(0.45) : preset.border,
        ),
      ),
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        leading: Icon(icon, color: highlight ? preset.accent : preset.textPrimary),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: highlight ? preset.accent : preset.textPrimary,
          ),
        ),
        subtitle: Text(subtitle, style: TextStyle(fontSize: 12, color: preset.textSecondary)),
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}
