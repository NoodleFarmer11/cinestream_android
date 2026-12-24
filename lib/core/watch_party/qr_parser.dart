import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import 'watch_together_service.dart';

class ParsedQrPayload {
  final String roomCode;
  final String? movieSlug;
  final int serverIdx;
  final String? epSlug;
  final String? password;

  const ParsedQrPayload({
    required this.roomCode,
    this.movieSlug,
    this.serverIdx = 0,
    this.epSlug,
    this.password,
  });
}

/// Parses CineStream Watch Together™ QR payloads:
/// - `https://kawaihost.qzz.io/#/watch-together/CS-AB12`
/// - `https://kawaihost.qzz.io/#/xem/<slug>/<srv>/<ep>?party=CS-AB12`
/// - `cinestream://watch-together/CS-AB12`
/// - Raw code `CS-AB12`
ParsedQrPayload? parseWatchTogetherQr(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;

  // Try parsing as URI first
  final uri = Uri.tryParse(trimmed);
  if (uri != null && (uri.hasScheme || trimmed.contains('#/'))) {
    final fragment = uri.fragment;
    final fragPath = fragment.contains('?') ? fragment.split('?').first : fragment;
    final fragQuery = fragment.contains('?')
        ? Uri.splitQueryString(fragment.split('?').sublist(1).join('?'))
        : const <String, String>{};
    final allQuery = {...uri.queryParameters, ...fragQuery};
    final pw = allQuery['pw'];

    // 1. #/watch-together/CS-XXXX
    final wtMatch = RegExp(r'^/?watch-together/([A-Za-z0-9-]+)', caseSensitive: false).firstMatch(fragPath);
    if (wtMatch != null) {
      final code = normalizeWatchRoomCode(wtMatch.group(1) ?? '');
      if (code.length >= 3) {
        return ParsedQrPayload(roomCode: code, password: pw);
      }
    }

    // 2. cinestream://watch-together/CS-XXXX
    if (uri.scheme.toLowerCase() == 'cinestream' && uri.host.toLowerCase() == 'watch-together') {
      final seg = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : '';
      final code = normalizeWatchRoomCode(seg);
      if (code.length >= 3) {
        return ParsedQrPayload(roomCode: code, password: pw);
      }
    }

    // 3. #/xem/<slug>/<srv>/<ep>?party=CS-XXXX
    final xemMatch = RegExp(r'^/?xem/([^/]+)/(\d+)/([^/?#]+)', caseSensitive: false).firstMatch(fragPath);
    final partyParam = allQuery['party'] ?? '';
    if (partyParam.isNotEmpty) {
      final code = normalizeWatchRoomCode(partyParam);
      if (code.length >= 3) {
        return ParsedQrPayload(
          roomCode: code,
          movieSlug: xemMatch != null ? Uri.decodeComponent(xemMatch.group(1) ?? '') : null,
          serverIdx: xemMatch != null ? (int.tryParse(xemMatch.group(2) ?? '0') ?? 0) : 0,
          epSlug: xemMatch != null ? Uri.decodeComponent(xemMatch.group(3) ?? '') : null,
          password: pw,
        );
      }
    }
  }

  // 4. Raw room code (e.g. CS-AB12 or AB1234)
  if (RegExp(r'^[A-Za-z0-9-]{3,20}$').hasMatch(trimmed)) {
    final code = normalizeWatchRoomCode(trimmed);
    if (code.length >= 3) {
      return ParsedQrPayload(roomCode: code);
    }
  }

  return null;
}

class QrScannerBridge {
  static const _channel = MethodChannel('cinestream/qr');

  static Future<ParsedQrPayload?> scanWatchTogetherQr(
    BuildContext context, {
    required AppThemePreset preset,
  }) async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'scanQrCode',
        {'accentColor': preset.accent.toARGB32()},
      );
      final status = (res?['status'] ?? '').toString();
      if (status == 'cancelled') return null;
      if (status == 'manual') {
        if (!context.mounted) return null;
        return await _showManualPasteDialog(
          context,
          preset,
          message: 'Nhập mã hoặc dán link phòng Watch Together™:',
        );
      }
      if (status == 'ok') {
        final raw = (res?['value'] ?? '').toString();
        final parsed = parseWatchTogetherQr(raw);
        if (parsed == null && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Mã QR không phải phòng Watch Together™ hợp lệ.')),
          );
        }
        return parsed;
      }
    } on PlatformException {
      // Fall through to manual input dialog
    } catch (_) {
      // Fall through to manual input dialog
    }

    if (!context.mounted) return null;
    return _showManualPasteDialog(context, preset);
  }

  static Future<ParsedQrPayload?> _showManualPasteDialog(
    BuildContext context,
    AppThemePreset preset, {
    String message =
        'Trình quét QR tạm thời chưa khả dụng trên thiết bị này. Bạn có thể dán link hoặc mã phòng Watch Together™:',
  }) {
    final ctrl = TextEditingController();
    return showDialog<ParsedQrPayload>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: preset.surfaceElevated,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Nhập mã / link phòng QR'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message,
              style: TextStyle(fontSize: 12.5, color: preset.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                hintText: 'VD: CS-AB12 hoặc link phòng',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: preset.accent,
              foregroundColor: preset.accentInk,
            ),
            onPressed: () {
              final parsed = parseWatchTogetherQr(ctrl.text);
              Navigator.pop(ctx, parsed);
            },
            child: const Text('Mở phòng'),
          ),
        ],
      ),
    );
  }
}
