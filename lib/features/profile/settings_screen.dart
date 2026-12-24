import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/config/app_constants.dart';
import '../../core/ota/ota_updater.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/material3_theme.dart';
import '../../core/utils/haptics.dart';
import '../../core/widgets/glass_widgets.dart';
import '../../data/repositories/app_providers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _pickAvatar(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final dataUrl = await MediaPickerBridge.pickAndCompressAvatar();
      if (dataUrl == null || dataUrl.isEmpty) return;
      await ref.read(authControllerProvider.notifier).updateAvatar(dataUrl);
      messenger.showSnackBar(
        const SnackBar(content: Text('Đã cập nhật ảnh đại diện (96×96, đồng bộ web).')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Không cập nhật được ảnh: $e')),
      );
    }
  }

  Future<void> _removeAvatar(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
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
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final preset = findThemePreset(settings.themePreset);
    final notifier = ref.read(settingsControllerProvider.notifier);
    final auth = ref.watch(authControllerProvider);
    final cache = ref.read(localCacheProvider);
    final ota = ref.watch(otaUpdateProvider);
    final otaNotifier = ref.read(otaUpdateProvider.notifier);
    final user = auth.user;

    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 40),
        children: [
          // 1. Tài khoản & Hồ sơ
          _SectionTitle(
            icon: Icons.person_outline_rounded,
            label: 'Tài khoản & Hồ sơ',
            accent: preset.accent,
          ),
          const SizedBox(height: 10),
          if (user == null)
            GlassPanel(
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: preset.accent.withOpacity(0.16),
                    child: Icon(Icons.person_outline_rounded, color: preset.accent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Chưa đăng nhập',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                        Text(
                          'Đăng nhập để đồng bộ avatar, watchlist và lịch sử xem.',
                          style: TextStyle(fontSize: 12, color: preset.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: preset.accent,
                      foregroundColor: preset.accentInk,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => context.push('/auth'),
                    child: const Text('Đăng nhập', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            )
          else
            GlassPanel(
              child: Column(
                children: [
                  Row(
                    children: [
                      UserAvatarBadge(
                        avatarUrl: user.avatarUrl,
                        fallbackName: user.fullName,
                        size: 54,
                        preset: preset,
                        showEditBadge: true,
                        onTap: () => _pickAvatar(context, ref),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user.fullName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                            ),
                            Text(
                              user.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: preset.textSecondary),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              children: [
                                InkWell(
                                  onTap: () => _pickAvatar(context, ref),
                                  borderRadius: BorderRadius.circular(8),
                                  child: Text(
                                    'Đổi ảnh đại diện',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: preset.accent,
                                    ),
                                  ),
                                ),
                                if (user.avatarUrl.isNotEmpty)
                                  InkWell(
                                    onTap: () => _removeAvatar(context, ref),
                                    borderRadius: BorderRadius.circular(8),
                                    child: const Text(
                                      'Xoá ảnh',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFFF87171),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 22),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: const Icon(Icons.badge_outlined),
                    title: const Text('Đổi tên hiển thị', style: TextStyle(fontWeight: FontWeight.w600)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _showInputDialog(
                      context,
                      preset,
                      title: 'Đổi tên hiển thị',
                      initial: user.fullName,
                      onSave: (val) => ref.read(authControllerProvider.notifier).updateDisplayName(val),
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: const Icon(Icons.email_outlined),
                    title: const Text('Đổi địa chỉ email', style: TextStyle(fontWeight: FontWeight.w600)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _showInputDialog(
                      context,
                      preset,
                      title: 'Email mới',
                      initial: user.email,
                      onSave: (val) => ref.read(authControllerProvider.notifier).updateEmail(val),
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: const Icon(Icons.lock_outline_rounded),
                    title: const Text('Đổi mật khẩu', style: TextStyle(fontWeight: FontWeight.w600)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _showInputDialog(
                      context,
                      preset,
                      title: 'Mật khẩu mới (≥ 6 ký tự)',
                      obscure: true,
                      onSave: (val) => ref.read(authControllerProvider.notifier).updatePassword(val),
                    ),
                  ),
                ],
              ),
            ),

          // 2. Trình phát & Máy chủ
          const SizedBox(height: 24),
          _SectionTitle(
            icon: Icons.play_circle_outline_rounded,
            label: 'Trình phát & Máy chủ',
            accent: preset.accent,
          ),
          const SizedBox(height: 10),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Máy chủ mặc định',
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            settings.defaultSource == 'nguonc'
                                ? 'NguonC (Embed) — đồng bộ với cần gạt trong player'
                                : 'KKPhim (HLS gốc) — mượt, ít quảng cáo',
                            style: TextStyle(fontSize: 12, color: preset.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    ServerSourceSwitch(
                      value: settings.defaultSource,
                      preset: preset,
                      onChanged: (next) {
                        AppHaptics.selection(settings.hapticEnabled);
                        notifier.update(settings.copyWith(defaultSource: next));
                      },
                    ),
                  ],
                ),
                const Divider(height: 20),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Chặn quảng cáo .m3u8 (KKPhim)'),
                  subtitle: const Text('Tự lọc quảng cáo chèn và cắt đoạn 14:59–15:36 trên tập ≥ 16 phút'),
                  activeThumbColor: preset.accent,
                  value: settings.hlsAdBlockEnabled,
                  onChanged: (v) => notifier.update(settings.copyWith(hlsAdBlockEnabled: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Tự động chuyển tập tiếp theo'),
                  activeThumbColor: preset.accent,
                  value: settings.autoNext,
                  onChanged: (v) => notifier.update(settings.copyWith(autoNext: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Hiển thị nút Bỏ qua Intro (+${settings.skipIntroSeconds}s)'),
                  subtitle: const Text('Bật/tắt nút tua nhanh intro nổi trên video'),
                  activeThumbColor: preset.accent,
                  value: settings.showSkipIntroButton,
                  onChanged: (v) =>
                      notifier.update(settings.copyWith(showSkipIntroButton: v)),
                ),
                const Divider(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Thời lượng Bỏ qua Intro'),
                    DropdownButton<int>(
                      value: settings.skipIntroSeconds,
                      dropdownColor: preset.surfaceElevated,
                      items: const [30, 60, 85, 90, 120]
                          .map((s) => DropdownMenuItem(value: s, child: Text('+${s}s')))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) notifier.update(settings.copyWith(skipIntroSeconds: v));
                      },
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Tốc độ phát mặc định'),
                    DropdownButton<double>(
                      value: settings.playbackRate,
                      dropdownColor: preset.surfaceElevated,
                      items: const [0.75, 1.0, 1.25, 1.5, 2.0]
                          .map((s) => DropdownMenuItem(value: s, child: Text('${s}x')))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) notifier.update(settings.copyWith(playbackRate: v));
                      },
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Tỷ lệ khung hình mặc định'),
                    DropdownButton<String>(
                      value: settings.defaultAspectMode,
                      dropdownColor: preset.surfaceElevated,
                      items: const [
                        DropdownMenuItem(value: 'contain', child: Text('16:9 chuẩn')),
                        DropdownMenuItem(value: 'wide21', child: Text('21:9 rạp')),
                        DropdownMenuItem(value: 'cover', child: Text('Tràn viền')),
                      ],
                      onChanged: (v) {
                        if (v != null) notifier.update(settings.copyWith(defaultAspectMode: v));
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 3. Hỗ trợ màn hình (Né sọc)
          const SizedBox(height: 24),
          _SectionTitle(
            icon: Icons.crop_free_rounded,
            label: 'Hỗ trợ màn hình (Né sọc)',
            accent: preset.accent,
          ),
          const SizedBox(height: 10),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Bật tự động né vùng sọc'),
                  subtitle: Text(
                    settings.screenLines.isEmpty
                        ? 'Chưa đặt vạch sọc (mở trình phát → bấm "Né sọc" để kéo trực tiếp)'
                        : 'Đang tránh ${settings.screenLines.length} vùng sọc màn hình',
                    style: TextStyle(fontSize: 12, color: preset.textSecondary),
                  ),
                  activeThumbColor: preset.accent,
                  value: settings.avoidLinesEnabled,
                  onChanged: (v) => notifier.update(settings.copyWith(avoidLinesEnabled: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Nền đen OLED vùng bị sọc'),
                  subtitle: const Text('Tối ưu pin & che bớt ánh sáng ở phần màn hình lỗi'),
                  activeThumbColor: preset.accent,
                  value: settings.oledBlackMask,
                  onChanged: (v) => notifier.update(settings.copyWith(oledBlackMask: v)),
                ),
                if (settings.screenLines.isNotEmpty)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => notifier.update(
                        settings.copyWith(
                          avoidLinesEnabled: false,
                          screenLines: const [],
                          preferredSafeRegion: 0,
                        ),
                      ),
                      icon: const Icon(Icons.clear_all_rounded, color: Color(0xFFF87171), size: 17),
                      label: const Text('Xóa tất cả vạch sọc', style: TextStyle(color: Color(0xFFF87171))),
                    ),
                  ),
              ],
            ),
          ),

          // 4. Giao diện & Trải nghiệm
          const SizedBox(height: 24),
          _SectionTitle(
            icon: Icons.palette_outlined,
            label: 'Giao diện & Trải nghiệm',
            accent: preset.accent,
          ),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 2.35,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: kThemePresets.where((p) => !p.isMaterial3).length,
            itemBuilder: (_, i) {
              final standardPresets = kThemePresets.where((p) => !p.isMaterial3).toList();
              final p = standardPresets[i];
              final active = p.id == settings.themePreset;
              return GestureDetector(
                onTap: () => notifier.update(settings.copyWith(themePreset: p.id)),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: active ? p.accent : Colors.white.withOpacity(0.12),
                      width: active ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: p.swatches
                            .map((c) => Container(
                                  width: 14,
                                  height: 14,
                                  margin: const EdgeInsets.only(right: 5),
                                  decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                                ))
                            .toList(),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          Builder(
            builder: (_) {
              final m3Preset = findThemePreset('material_3', seedHex: settings.m3SeedColor);
              final m3Tokens = m3Preset.m3Tokens!;
              final m3Active = settings.themePreset == 'material_3' || settings.themePreset == 'material-3';
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      AppHaptics.selection(settings.hapticEnabled);
                      notifier.update(settings.copyWith(themePreset: 'material_3'));
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                      decoration: BoxDecoration(
                        color: m3Active ? m3Tokens.secondaryContainer : m3Tokens.surfaceContainer,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: m3Active ? m3Tokens.primary : m3Tokens.outlineVariant,
                          width: m3Active ? 2 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Row(
                            children: m3Preset.swatches
                                .map((c) => Container(
                                      width: 14,
                                      height: 14,
                                      margin: const EdgeInsets.only(right: 5),
                                      decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                                    ))
                                .toList(),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Material Design 3',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: m3Active
                                        ? m3Tokens.onSecondaryContainer
                                        : m3Tokens.onSurface,
                                  ),
                                ),
                                Text(
                                  'Material You • Tonal',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: m3Active
                                        ? m3Tokens.onSecondaryContainer.withOpacity(0.85)
                                        : m3Tokens.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: m3Active ? m3Tokens.primary : m3Tokens.tertiaryContainer,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'M3',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                color: m3Active
                                    ? m3Tokens.onPrimary
                                    : m3Tokens.onTertiaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (m3Active) ...[
                    const SizedBox(height: 10),
                    GlassPanel(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Màu nhấn Material You',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: m3Tokens.onSurface,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: kMaterial3SeedSwatches.map((sw) {
                              final selected =
                                  settings.m3SeedColor.toUpperCase() == sw.hex.toUpperCase();
                              return GestureDetector(
                                onTap: () {
                                  AppHaptics.selection(settings.hapticEnabled);
                                  notifier.update(settings.copyWith(m3SeedColor: sw.hex));
                                },
                                child: Tooltip(
                                  message: sw.label,
                                  child: Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      color: sw.color,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: selected
                                            ? m3Tokens.onSurface
                                            : Colors.white.withOpacity(0.22),
                                        width: selected ? 2.5 : 1,
                                      ),
                                    ),
                                    child: selected
                                        ? Icon(
                                            Icons.check_rounded,
                                            size: 16,
                                            color: contrastRatio(sw.color, Colors.black) > 4.5
                                                ? Colors.black
                                                : Colors.white,
                                          )
                                        : null,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Số phim mỗi trang', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: kPageSizes.map((sz) {
                    final active = settings.itemsPerPage == sz;
                    return ChoiceChip(
                      label: Text('$sz phim'),
                      selected: active,
                      selectedColor: preset.accent,
                      labelStyle: TextStyle(
                        color: active ? preset.accentInk : preset.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                      onSelected: (_) => notifier.update(settings.copyWith(itemsPerPage: sz)),
                    );
                  }).toList(),
                ),
                const Divider(height: 22),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Hiệu ứng chuyển động'),
                  subtitle: const Text('Tắt để tiết kiệm pin hoặc giảm chuyển động'),
                  activeThumbColor: preset.accent,
                  value: settings.animationsEnabled,
                  onChanged: (v) =>
                      notifier.update(settings.copyWith(animationsEnabled: v)),
                ),
                const Divider(height: 14),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Phản hồi rung (Haptic Feedback)'),
                  subtitle: const Text('Rung nhẹ khi chuyển tab, gạt server và điều khiển'),
                  activeThumbColor: preset.accent,
                  value: settings.hapticEnabled,
                  onChanged: (v) {
                    notifier.update(settings.copyWith(hapticEnabled: v));
                    if (v) AppHaptics.light(true);
                  },
                ),
                const Divider(height: 14),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(
                    Icons.ac_unit_rounded,
                    color: settings.isChristmasActive
                        ? const Color(0xFFB8E4FF)
                        : preset.textSecondary,
                  ),
                  title: const Text('Chế độ Merry Christmas'),
                  subtitle: const Text(
                    'Tuyết rơi trang chủ & viền băng thanh điều hướng (tự bật 20/12–31/12 hằng năm)',
                  ),
                  activeThumbColor: const Color(0xFFB8E4FF),
                  value: settings.isChristmasActive,
                  onChanged: (v) {
                    notifier.update(settings.copyWith(
                      christmasMode: v,
                      christmasModeOverrideYear: DateTime.now().year,
                    ));
                    AppHaptics.light(settings.hapticEnabled);
                  },
                ),
              ],
            ),
          ),

          // 5. Dữ liệu & Ứng dụng
          const SizedBox(height: 24),
          _SectionTitle(
            icon: Icons.system_update_rounded,
            label: 'Dữ liệu & Ứng dụng',
            accent: preset.accent,
          ),
          const SizedBox(height: 10),
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Dung lượng cache cục bộ: ${cache.approximateSizeKb().toStringAsFixed(1)} KB',
                  style: TextStyle(color: preset.textSecondary, fontSize: 12.5),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: cache.exportFullJson()));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Đã sao chép bản sao lưu JSON.')),
                          );
                        }
                      },
                      icon: const Icon(Icons.download_rounded, size: 17),
                      label: const Text('Sao chép JSON'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final data = await Clipboard.getData('text/plain');
                        if (data?.text == null || data!.text!.trim().isEmpty) return;
                        try {
                          final n = await cache.importFullJson(data.text!);
                          await ref.read(libraryControllerProvider.notifier).syncFromCloud();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Đã khôi phục $n mục từ JSON.')),
                            );
                          }
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('JSON trong clipboard không hợp lệ.')),
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.upload_rounded, size: 17),
                      label: const Text('Khôi phục JSON'),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        await ref.read(libraryControllerProvider.notifier).clearAllLocal();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Đã xóa cache cục bộ.')),
                          );
                        }
                      },
                      icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFF87171), size: 17),
                      label: const Text('Xóa cache', style: TextStyle(color: Color(0xFFF87171))),
                    ),
                  ],
                ),
                const Divider(height: 24),
                Row(
                  children: [
                    Icon(
                      ota.status == OtaStatus.readyToInstall
                          ? Icons.install_mobile_rounded
                          : ota.status == OtaStatus.available
                              ? Icons.system_update_rounded
                              : Icons.verified_outlined,
                      color: (ota.status == OtaStatus.available ||
                              ota.status == OtaStatus.readyToInstall)
                          ? preset.accent
                          : preset.textSecondary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Phiên bản hiện tại: v${ota.currentVersion}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                    ),
                    if (ota.status == OtaStatus.checking)
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: preset.accent,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Tự động kiểm tra cập nhật mới mỗi khi mở ứng dụng.',
                  style: TextStyle(fontSize: 11.5, color: preset.textSecondary),
                ),
                if (ota.message != null && ota.message!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    ota.message!,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: ota.status == OtaStatus.error
                          ? const Color(0xFFF87171)
                          : ota.status == OtaStatus.upToDate
                              ? const Color(0xFF34D399)
                              : preset.textSecondary,
                    ),
                  ),
                ],
                if (ota.status == OtaStatus.downloading) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: ota.downloadProgress > 0 ? ota.downloadProgress : null,
                      minHeight: 5,
                      backgroundColor: Colors.white12,
                      valueColor: AlwaysStoppedAnimation<Color>(preset.accent),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Đang tải nền: ${(ota.downloadProgress * 100).round()}%',
                    style: TextStyle(fontSize: 11.5, color: preset.accent),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: ota.status == OtaStatus.checking ||
                              ota.status == OtaStatus.downloading
                          ? null
                          : () => otaNotifier.checkForUpdates(silent: false),
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: const Text('Kiểm tra cập nhật'),
                    ),
                    if (ota.status == OtaStatus.available && ota.release != null)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: preset.accent,
                          foregroundColor: preset.accentInk,
                        ),
                        onPressed: otaNotifier.startFlexibleDownload,
                        icon: const Icon(Icons.download_rounded, size: 17),
                        label: const Text('Tải bản cập nhật (nền)'),
                      ),
                    if (ota.status == OtaStatus.downloading)
                      TextButton.icon(
                        onPressed: otaNotifier.cancelDownload,
                        icon: const Icon(Icons.close_rounded, color: Color(0xFFF87171), size: 17),
                        label: const Text('Hủy tải', style: TextStyle(color: Color(0xFFF87171))),
                      ),
                    if (ota.status == OtaStatus.readyToInstall)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: preset.accent,
                          foregroundColor: preset.accentInk,
                        ),
                        onPressed: otaNotifier.installDownloadedApk,
                        icon: const Icon(Icons.install_mobile_rounded, size: 17),
                        label: const Text('Cài đặt ngay'),
                      ),
                    if (ota.release != null)
                      TextButton.icon(
                        onPressed: () => showOtaReleaseNotesDialog(context, ota.release!, preset),
                        icon: const Icon(Icons.notes_rounded, size: 17),
                        label: const Text('Xem thay đổi'),
                      ),
                    TextButton.icon(
                      onPressed: () => launchUrl(
                        Uri.parse(kGithubReleasesPageUrl),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.open_in_new_rounded, size: 16),
                      label: const Text('GitHub Releases'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showInputDialog(
    BuildContext context,
    AppThemePreset preset, {
    required String title,
    String initial = '',
    bool obscure = false,
    required Future<void> Function(String val) onSave,
  }) {
    final ctrl = TextEditingController(text: initial);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: preset.surface,
        title: Text(title),
        content: TextField(controller: ctrl, obscureText: obscure),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: preset.accent,
              foregroundColor: preset.accentInk,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await onSave(ctrl.text.trim());
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Đã cập nhật thành công.')),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
                  );
                }
              }
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accent;

  const _SectionTitle({
    required this.icon,
    required this.label,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: accent),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}
