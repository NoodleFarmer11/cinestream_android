import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'qr_parser.dart';
import 'watch_together_service.dart';

class WatchTogetherFormResult {
  final bool isHost;
  final String roomCode;
  final String password;
  final String passwordHash;
  final bool isPublic;

  const WatchTogetherFormResult({
    required this.isHost,
    required this.roomCode,
    required this.password,
    required this.passwordHash,
    required this.isPublic,
  });
}

Future<WatchTogetherFormResult?> showWatchTogetherSheet(
  BuildContext context, {
  required AppThemePreset preset,
  bool canCreate = true,
  bool isLoggedIn = true,
  VoidCallback? onRequireAuth,
  String initialCode = '',
  String? movieTitle,
}) {
  return showModalBottomSheet<WatchTogetherFormResult>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: preset.surfaceElevated,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _WatchTogetherSheetBody(
      preset: preset,
      canCreate: canCreate,
      isLoggedIn: isLoggedIn,
      onRequireAuth: onRequireAuth,
      initialCode: initialCode,
      movieTitle: movieTitle,
    ),
  );
}

class _WatchTogetherSheetBody extends StatefulWidget {
  final AppThemePreset preset;
  final bool canCreate;
  final bool isLoggedIn;
  final VoidCallback? onRequireAuth;
  final String initialCode;
  final String? movieTitle;

  const _WatchTogetherSheetBody({
    required this.preset,
    required this.canCreate,
    this.isLoggedIn = true,
    this.onRequireAuth,
    required this.initialCode,
    this.movieTitle,
  });

  @override
  State<_WatchTogetherSheetBody> createState() => _WatchTogetherSheetBodyState();
}

class _WatchTogetherSheetBodyState extends State<_WatchTogetherSheetBody> {
  late bool _isCreateTab;
  late final TextEditingController _codeCtrl;
  final TextEditingController _passCtrl = TextEditingController();
  bool _obscurePass = true;
  bool _isPublic = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _isCreateTab = widget.canCreate && widget.initialCode.isEmpty;
    _codeCtrl = TextEditingController(
      text: widget.initialCode.isNotEmpty
          ? normalizeWatchRoomCode(widget.initialCode)
          : (widget.canCreate ? generateWatchRoomCode() : ''),
    );
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final code = normalizeWatchRoomCode(_codeCtrl.text);
    if (code.length < 3) {
      setState(() => _error = 'Mã phòng phải có ít nhất 3 ký tự (A–Z, 0–9, -).');
      return;
    }
    final pass = _passCtrl.text;
    Navigator.pop(
      context,
      WatchTogetherFormResult(
        isHost: _isCreateTab,
        roomCode: code,
        password: pass,
        passwordHash: pass.isNotEmpty ? hashWatchRoomPassword(code, pass) : '',
        isPublic: _isPublic,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.preset;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.24),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: p.accent.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.accent.withOpacity(0.45)),
                ),
                child: Icon(Icons.groups_rounded, color: p.accent, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Watch Together™',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      widget.movieTitle ?? 'Xem phim đồng bộ cùng bạn bè',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (widget.canCreate) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.06),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _tabBtn('Tạo phòng', _isCreateTab, () {
                      setState(() {
                        _isCreateTab = true;
                        if (_codeCtrl.text.isEmpty) _codeCtrl.text = generateWatchRoomCode();
                      });
                    }),
                  ),
                  Expanded(
                    child: _tabBtn('Vào bằng mã', !_isCreateTab, () {
                      setState(() => _isCreateTab = false);
                    }),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (_isCreateTab && !widget.isLoggedIn) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.06),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: p.border),
              ),
              child: Column(
                children: [
                  Icon(Icons.lock_outline_rounded, size: 32, color: p.accent),
                  const SizedBox(height: 8),
                  const Text(
                    'Cần tài khoản để tạo phòng Watch Together™',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Khách vẫn có thể vào phòng bằng mã hoặc quét mã QR, nhưng để tạo và quản lý phòng mới bạn cần đăng nhập.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: p.textSecondary),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onRequireAuth?.call();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: p.accent,
                      foregroundColor: p.accentInk,
                      minimumSize: const Size.fromHeight(44),
                      shape: const StadiumBorder(),
                    ),
                    child: const Text('Đăng nhập / Đăng ký', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
          ] else ...[
            TextField(
              controller: _codeCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: 'Mã phòng',
                hintText: 'VD: CS-AB12',
                suffixIcon: _isCreateTab
                    ? IconButton(
                        tooltip: 'Đổi mã ngẫu nhiên',
                        icon: const Icon(Icons.refresh_rounded),
                        onPressed: () => setState(() => _codeCtrl.text = generateWatchRoomCode()),
                      )
                    : IconButton(
                        tooltip: 'Quét mã QR',
                        icon: Icon(Icons.qr_code_scanner_rounded, color: p.accent),
                        onPressed: () async {
                          final parsed = await QrScannerBridge.scanWatchTogetherQr(context, preset: p);
                          if (parsed != null && mounted) {
                            setState(() {
                              _codeCtrl.text = parsed.roomCode;
                              if (parsed.password != null && parsed.password!.isNotEmpty) {
                                _passCtrl.text = parsed.password!;
                              }
                            });
                          }
                        },
                      ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _passCtrl,
              obscureText: _obscurePass,
              decoration: InputDecoration(
                labelText: _isCreateTab
                    ? 'Mật khẩu phòng (tùy chọn)'
                    : 'Mật khẩu (nếu phòng có khóa)',
                hintText: _isCreateTab ? 'Để trống để ai cũng vào được' : 'Để trống nếu phòng mở',
                suffixIcon: IconButton(
                  icon: Icon(_obscurePass ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _obscurePass = !_obscurePass),
                ),
              ),
            ),
            if (_isCreateTab) ...[
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeColor: p.accent,
                title: const Text('Hiện phòng công khai trên Trang chủ',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                value: _isPublic,
                onChanged: (v) => setState(() => _isPublic = v),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12)),
            ],
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _submit,
              style: FilledButton.styleFrom(
                backgroundColor: p.accent,
                foregroundColor: p.accentInk,
                minimumSize: const Size.fromHeight(48),
                shape: const StadiumBorder(),
              ),
              child: Text(
                _isCreateTab ? 'Tạo phòng Watch Together™' : 'Tham gia phòng',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tabBtn(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: active ? widget.preset.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: active ? widget.preset.accentInk : widget.preset.textSecondary,
          ),
        ),
      ),
    );
  }
}
