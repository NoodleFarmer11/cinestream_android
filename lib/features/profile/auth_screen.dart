import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/glass_widgets.dart';
import '../../data/repositories/app_providers.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  int _tab = 0; // 0 = login, 1 = register, 2 = forgot
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _notice;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _pwCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final auth = ref.read(authControllerProvider.notifier);
      final email = _emailCtrl.text.trim();
      if (_tab == 0) {
        await auth.signIn(email, _pwCtrl.text);
        await ref.read(libraryControllerProvider.notifier).syncFromCloud();
        if (mounted) context.pop();
      } else if (_tab == 1) {
        final site = ref.read(siteSettingsProvider).valueOrNull;
        if (site != null && !site.allowRegistration) {
          throw Exception('Hệ thống hiện đang tạm khóa đăng ký tài khoản mới.');
        }
        if (_nameCtrl.text.trim().length < 2) {
          throw Exception('Tên hiển thị phải có ít nhất 2 ký tự.');
        }
        if (_pwCtrl.text.length < 6) {
          throw Exception('Mật khẩu phải có ít nhất 6 ký tự.');
        }
        if (_pwCtrl.text != _confirmCtrl.text) {
          throw Exception('Mật khẩu xác nhận không khớp.');
        }
        final res = await auth.signUp(
          fullName: _nameCtrl.text.trim(),
          email: email,
          password: _pwCtrl.text,
        );
        if (res.needsEmailConfirm) {
          setState(() => _notice = 'Đã gửi email xác nhận. Vui lòng kiểm tra hộp thư của bạn.');
        } else {
          await ref.read(libraryControllerProvider.notifier).syncFromCloud();
          if (mounted) context.pop();
        }
      } else {
        await auth.resetPassword(email);
        setState(() => _notice = 'Đã gửi liên kết đặt lại mật khẩu qua email.');
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    final preset = findThemePreset(settings.themePreset);

    ref.listen<AuthStateModel>(authControllerProvider, (prev, next) {
      if (prev?.user == null && next.user != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đăng nhập thành công!')),
        );
        ref.read(libraryControllerProvider.notifier).syncFromCloud();
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/profile');
        }
      }
    });

    final title = _tab == 0
        ? 'Đăng nhập'
        : _tab == 1
            ? 'Tạo tài khoản'
            : 'Quên mật khẩu';

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(22),
        children: [
          const Center(
            child: Column(
              children: [
                CineStreamLogo(size: 56),
                SizedBox(height: 10),
                Text(
                  'CineStream',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              _TabPill(label: 'Đăng nhập', active: _tab == 0, preset: preset, onTap: () => setState(() { _tab = 0; _error = null; _notice = null; })),
              const SizedBox(width: 8),
              _TabPill(label: 'Đăng ký', active: _tab == 1, preset: preset, onTap: () => setState(() { _tab = 1; _error = null; _notice = null; })),
              const SizedBox(width: 8),
              _TabPill(label: 'Khôi phục', active: _tab == 2, preset: preset, onTap: () => setState(() { _tab = 2; _error = null; _notice = null; })),
            ],
          ),
          const SizedBox(height: 24),
          if (_tab == 1) ...[
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Tên hiển thị',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
            ),
            const SizedBox(height: 14),
          ],
          TextField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email',
              prefixIcon: Icon(Icons.email_outlined),
            ),
          ),
          if (_tab != 2) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _pwCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Mật khẩu',
                prefixIcon: Icon(Icons.lock_outline_rounded),
              ),
            ),
          ],
          if (_tab == 1) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _confirmCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Xác nhận mật khẩu',
                prefixIcon: Icon(Icons.lock_outline_rounded),
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withOpacity(0.15),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x66F87171)),
              ),
              child: Text(_error!, style: const TextStyle(color: Color(0xFFFECACA), fontSize: 13)),
            ),
          ],
          if (_notice != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF34D399).withOpacity(0.15),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x6634D399)),
              ),
              child: Text(_notice!, style: const TextStyle(color: Color(0xFF6EE7B7), fontSize: 13)),
            ),
          ],
          const SizedBox(height: 22),
          FilledButton(
            onPressed: _busy ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: preset.accent,
              foregroundColor: preset.accentInk,
              minimumSize: const Size.fromHeight(50),
              shape: const StadiumBorder(),
            ),
            child: _busy
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: preset.accentInk),
                  )
                : Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          ),
          if (_tab != 2) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: Divider(color: Colors.white.withOpacity(0.14))),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'HOẶC',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: preset.textSecondary),
                  ),
                ),
                Expanded(child: Divider(color: Colors.white.withOpacity(0.14))),
              ],
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () async {
                      setState(() {
                        _busy = true;
                        _error = null;
                      });
                      try {
                        await ref.read(authControllerProvider.notifier).signInWithGoogle();
                        if (mounted) {
                          setState(() => _notice = 'Đang mở trang đăng nhập Google...');
                        }
                      } catch (e) {
                        if (mounted) {
                          setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
                        }
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: BorderSide(color: Colors.white.withOpacity(0.24)),
                minimumSize: const Size.fromHeight(48),
                shape: const StadiumBorder(),
              ),
              icon: const Icon(Icons.g_mobiledata_rounded, size: 28, color: Color(0xFF60A5FA)),
              label: Text(
                _tab == 1 ? 'Đăng ký bằng Google' : 'Tiếp tục với Google',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  final String label;
  final bool active;
  final AppThemePreset preset;
  final VoidCallback onTap;

  const _TabPill({
    required this.label,
    required this.active,
    required this.preset,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? preset.accent : preset.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: active ? preset.accent : preset.border),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: active ? preset.accentInk : preset.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
