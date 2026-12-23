import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/glass_widgets.dart';
import '../../data/repositories/app_providers.dart';

/// Server-verified Admin screen — strictly inaccessible to non-admin accounts.
/// Connects to `/api/admin` using the signed-in admin's JWT (zero secrets in app).
class AdminScreen extends ConsumerStatefulWidget {
  const AdminScreen({super.key});

  @override
  ConsumerState<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends ConsumerState<AdminScreen> {
  bool _loading = true;
  Map<String, dynamic>? _overview;
  List<Map<String, dynamic>> _users = [];

  @override
  void initState() {
    super.initState();
    _verifyAndLoad();
  }

  Future<void> _verifyAndLoad() async {
    final auth = ref.read(authControllerProvider);
    if (auth.user == null || !auth.isAdmin) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/home');
      });
      return;
    }
    setState(() => _loading = true);
    try {
      final sb = ref.read(supabaseSourceProvider);
      final ov = await sb.callAdminApi('?action=overview');
      final us = await sb.callAdminApi('?action=users&sort=newest');
      if (!mounted) return;
      if (ov['ok'] != true) {
        context.go('/home');
        return;
      }
      setState(() {
        _overview = ov;
        _users = (us['users'] is List)
            ? (us['users'] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
            : [];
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
    final kpis = _overview?['kpis'] is Map ? _overview!['kpis'] as Map : const {};
    final visitStats = _overview?['visitStats'] is Map ? _overview!['visitStats'] as Map : const {};
    final dailySeries = (visitStats['dailySeries'] is List)
        ? (visitStats['dailySeries'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];
    final topVisitors = (visitStats['topVisitors'] is List)
        ? (visitStats['topVisitors'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];
    final maxVisit = dailySeries.fold<int>(1, (acc, e) {
      final v = (e['total'] as num?)?.toInt() ?? 0;
      return v > acc ? v : acc;
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Panel'),
        actions: [
          IconButton(onPressed: _verifyAndLoad, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: preset.accent))
          : ListView(
              padding: const EdgeInsets.all(18),
              children: [
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 2,
                  childAspectRatio: 1.9,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  children: [
                    _KpiCard(label: 'Truy cập hôm nay', value: '${visitStats['today'] ?? 0}', preset: preset),
                    _KpiCard(label: 'Truy cập 7 ngày', value: '${visitStats['last7d'] ?? 0}', preset: preset),
                    _KpiCard(label: 'Tổng truy cập', value: '${visitStats['total'] ?? 0}', preset: preset),
                    _KpiCard(label: 'Web / Android', value: '${visitStats['webTotal'] ?? 0} / ${visitStats['androidTotal'] ?? 0}', preset: preset),
                    _KpiCard(label: 'Tổng tài khoản', value: '${kpis['totalUsers'] ?? 0}', preset: preset),
                    _KpiCard(label: 'Hoạt động 7 ngày', value: '${kpis['activeUsers7d'] ?? 0}', preset: preset),
                    _KpiCard(label: 'Đang bị khóa', value: '${kpis['bannedUsers'] ?? 0}', preset: preset),
                    _KpiCard(label: 'Bình luận', value: '${kpis['totalComments'] ?? 0}', preset: preset),
                  ],
                ),
                if (dailySeries.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const Text('Lượt truy cập 7 ngày qua', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  GlassPanel(
                    padding: const EdgeInsets.all(14),
                    child: SizedBox(
                      height: 120,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: dailySeries.map((item) {
                          final tot = (item['total'] as num?)?.toInt() ?? 0;
                          final ratio = tot == 0 ? 0.04 : (tot / maxVisit).clamp(0.08, 1.0);
                          return Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text('$tot', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: preset.textSecondary)),
                                const SizedBox(height: 4),
                                Container(
                                  height: 76 * ratio,
                                  margin: const EdgeInsets.symmetric(horizontal: 5),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(6),
                                    gradient: const LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [Color(0xFF38BDF8), Color(0xFF6366F1)],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text((item['label'] ?? '').toString(), style: TextStyle(fontSize: 9.5, color: preset.textSecondary)),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ],
                if (topVisitors.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Top thành viên truy cập', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      TextButton(
                        onPressed: () => context.push('/leaderboard'),
                        child: Text('Xem BXH', style: TextStyle(color: preset.accent)),
                      ),
                    ],
                  ),
                  ...topVisitors.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final u = entry.value;
                    final uid = (u['id'] ?? '').toString();
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: preset.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: preset.border),
                      ),
                      child: ListTile(
                        onTap: uid.isNotEmpty ? () => context.push('/profile/${Uri.encodeComponent(uid)}') : null,
                        dense: true,
                        leading: Text('#${idx + 1}', style: TextStyle(fontWeight: FontWeight.w900, color: preset.accent)),
                        title: Text((u['fullName'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text((u['email'] ?? '').toString(), style: TextStyle(fontSize: 11, color: preset.textSecondary)),
                        trailing: Text('${u['visitCount'] ?? 0} lượt', style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    );
                  }),
                ],
                const SizedBox(height: 20),
                const Text('Danh sách thành viên', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                ..._users.map(
                  (u) {
                    final banned = u['banned'] == true;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: preset.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: preset.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (u['fullName'] ?? '').toString(),
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  (u['email'] ?? '').toString(),
                                  style: TextStyle(fontSize: 12, color: preset.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              await ref.read(supabaseSourceProvider).callAdminApi(
                                '',
                                method: 'POST',
                                body: {
                                  'action': 'ban_user',
                                  'userId': u['id'],
                                  'duration': banned ? 'none' : '168h',
                                  'reason': banned ? '' : 'Khóa bởi quản trị viên',
                                },
                              );
                              _verifyAndLoad();
                            },
                            child: Text(
                              banned ? 'Mở khóa' : 'Khóa 7n',
                              style: TextStyle(
                                color: banned ? const Color(0xFF34D399) : const Color(0xFFF87171),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String label;
  final String value;
  final AppThemePreset preset;

  const _KpiCard({required this.label, required this.value, required this.preset});

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: preset.textSecondary)),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: preset.accent)),
        ],
      ),
    );
  }
}
