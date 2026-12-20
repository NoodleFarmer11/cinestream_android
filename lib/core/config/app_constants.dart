import 'package:flutter/material.dart';

class NamedSlug {
  final String slug;
  final String name;
  const NamedSlug(this.slug, this.name);
}

class WatchlistStatusDef {
  final String id;
  final String label;
  final Color color;
  final IconData icon;
  const WatchlistStatusDef({
    required this.id,
    required this.label,
    required this.color,
    required this.icon,
  });
}

const List<NamedSlug> kCategories = [
  NamedSlug('phim-moi-cap-nhat', 'Phim Mới Cập Nhật'),
  NamedSlug('phim-le', 'Phim Lẻ'),
  NamedSlug('phim-bo', 'Phim Bộ'),
  NamedSlug('hoat-hinh', 'Hoạt Hình'),
  NamedSlug('tv-shows', 'TV Shows'),
  NamedSlug('phim-dang-chieu', 'Phim Đang Chiếu'),
];

const List<NamedSlug> kGenres = [
  NamedSlug('hanh-dong', 'Hành Động'),
  NamedSlug('phieu-luu', 'Phiêu Lưu'),
  NamedSlug('hai-huoc', 'Hài Hước'),
  NamedSlug('tinh-cam', 'Tình Cảm'),
  NamedSlug('co-trang', 'Cổ Trang'),
  NamedSlug('tam-ly', 'Tâm Lý'),
  NamedSlug('hinh-su', 'Hình Sự'),
  NamedSlug('vien-tuong', 'Viễn Tưởng'),
  NamedSlug('khoa-hoc', 'Khoa Học'),
  NamedSlug('kinh-di', 'Kinh Dị'),
  NamedSlug('vo-thuat', 'Võ Thuật'),
  NamedSlug('chien-tranh', 'Chiến Tranh'),
  NamedSlug('bi-an', 'Bí Ẩn'),
  NamedSlug('than-thoai', 'Thần Thoại'),
  NamedSlug('gia-dinh', 'Gia Đình'),
  NamedSlug('chinh-kich', 'Chính Kịch'),
  NamedSlug('the-thao', 'Thể Thao'),
  NamedSlug('am-nhac', 'Âm Nhạc'),
  NamedSlug('tai-lieu', 'Tài Liệu'),
  NamedSlug('hoc-duong', 'Học Đường'),
  NamedSlug('lang-man', 'Lãng Mạn'),
];

const List<NamedSlug> kHomeQuickCategories = [
  NamedSlug('all', 'Tất cả'),
  NamedSlug('hanh-dong', 'Hành Động'),
  NamedSlug('phieu-luu', 'Phiêu Lưu'),
  NamedSlug('hai-huoc', 'Hài Hước'),
  NamedSlug('tinh-cam', 'Tình Cảm'),
  NamedSlug('vien-tuong', 'Viễn Tưởng'),
  NamedSlug('kinh-di', 'Kinh Dị'),
  NamedSlug('co-trang', 'Cổ Trang'),
];

const List<NamedSlug> kCountries = [
  NamedSlug('trung-quoc', 'Trung Quốc'),
  NamedSlug('han-quoc', 'Hàn Quốc'),
  NamedSlug('nhat-ban', 'Nhật Bản'),
  NamedSlug('au-my', 'Âu Mỹ'),
  NamedSlug('thai-lan', 'Thái Lan'),
  NamedSlug('viet-nam', 'Việt Nam'),
  NamedSlug('dai-loan', 'Đài Loan'),
  NamedSlug('hong-kong', 'Hồng Kông'),
  NamedSlug('an-do', 'Ấn Độ'),
  NamedSlug('anh', 'Anh'),
  NamedSlug('phap', 'Pháp'),
  NamedSlug('quoc-gia-khac', 'Quốc Gia Khác'),
];

const List<NamedSlug> kLanguages = [
  NamedSlug('vietsub', 'Vietsub'),
  NamedSlug('thuyet-minh', 'Thuyết Minh'),
  NamedSlug('long-tieng', 'Lồng Tiếng'),
];

List<String> get kYears {
  final current = DateTime.now().year < 2026 ? 2026 : DateTime.now().year;
  return List.generate(17, (i) => '${current - i}');
}

const List<int> kPageSizes = [12, 24, 36, 48];

const List<WatchlistStatusDef> kWatchlistStatuses = [
  WatchlistStatusDef(
    id: 'watching',
    label: 'Đang xem',
    color: Color(0xFF60A5FA),
    icon: Icons.play_circle_outline_rounded,
  ),
  WatchlistStatusDef(
    id: 'completed',
    label: 'Hoàn thành',
    color: Color(0xFF34D399),
    icon: Icons.check_circle_outline_rounded,
  ),
  WatchlistStatusDef(
    id: 'planning',
    label: 'Dự định xem',
    color: Color(0xFFA78BFA),
    icon: Icons.bookmark_outline_rounded,
  ),
  WatchlistStatusDef(
    id: 'on_hold',
    label: 'Tạm dừng',
    color: Color(0xFFFBBF24),
    icon: Icons.pause_circle_outline_rounded,
  ),
  WatchlistStatusDef(
    id: 'dropped',
    label: 'Đã bỏ',
    color: Color(0xFFF87171),
    icon: Icons.cancel_outlined,
  ),
];

WatchlistStatusDef findWatchlistStatus(String id) {
  return kWatchlistStatuses.firstWhere(
    (s) => s.id == id,
    orElse: () => kWatchlistStatuses.first,
  );
}

String slugifyVietnamese(String input) {
  const from = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđÀÁẠẢÃÂẦẤẬẨẪĂẰẮẶẲẴÈÉẸẺẼÊỀẾỆỂỄÌÍỊỈĨÒÓỌỎÕÔỒỐỘỔỖƠỜỚỢỞỠÙÚỤỦŨƯỪỨỰỬỮỲÝỴỶỸĐ';
  const to   = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyydAAAAAAAAAAAAAAAAAEEEEEEEEEEEIIIIIOOOOOOOOOOOOOOOOOUUUUUUUUUUUYYYYYD';
  final buffer = StringBuffer();
  for (final rune in input.trim().toLowerCase().runes) {
    final ch = String.fromCharCode(rune);
    final idx = from.indexOf(ch);
    buffer.write(idx >= 0 ? to[idx] : ch);
  }
  return buffer
      .toString()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
}

String formatDurationSeconds(int seconds) {
  if (seconds <= 0) return '00:00';
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  final mm = m.toString().padLeft(2, '0');
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}
