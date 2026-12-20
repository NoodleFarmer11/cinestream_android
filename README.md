# CineStream Android (Flutter)

Ứng dụng Android riêng biệt cho **CineStream**, tách khỏi bản web (`cinestreamvn`), sử dụng chung dự án Supabase (`profiles`, `user_watchlist`, `user_history`, `user_favorites`, `user_watched_episodes`, `movie_ratings`, `movie_comments`, `comment_likes`, `site_settings`) và NguonC API + luồng `.m3u8` trực tiếp từ KKPhim.

> **Bảo mật**: App **không** chứa `service_role` / secret key và không mang theo file web-only (`start.bat`, `netlify/edge-functions`).

## 1. Cấu hình trước khi chạy
1. **Cập nhật SQL (khuyên dùng)** — chạy `docs/supabase_migration.sql` (hoặc toàn bộ `cinestreamvn/supabase/schema.sql`) trong **Supabase Dashboard → SQL Editor** để thêm 2 cột `progress_sec`, `duration_sec` vào `public.user_history` (nếu chưa chạy, app vẫn tự lưu dự phòng trong `movie_data`).
2. **Deep link Auth** — vào **Supabase Dashboard → Authentication → URL Configuration → Redirect URLs**, thêm:
   ```text
   cinestream://login-callback
   ```

## 2. Build APK / AAB trên máy có Flutter
```bash
flutter create --platforms=android --org io.qzz.kawaihost --project-name cinestream_android .
# (Lưu ý: giữ nguyên AndroidManifest.xml & android/app/build.gradle của dự án nếu lệnh create ghi đè)
flutter pub get
flutter analyze

# Build APK release
flutter build apk --release \
  --dart-define=SUPABASE_URL=https://yikahanyqniligjlakpd.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_7ClEc8H7zMSMUt76tsP3Mw_cDFcz6g2

# Hoặc build AAB cho Play Store
flutter build appbundle --release \
  --dart-define=SUPABASE_URL=https://yikahanyqniligjlakpd.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_7ClEc8H7zMSMUt76tsP3Mw_cDFcz6g2
```

## 3. Build tự động bằng GitHub Actions (không cần cài Flutter/Android Studio)
Đã kèm sẵn workflow `.github/workflows/build-android.yml`. Khi push thư mục này lên GitHub repo, vào tab **Actions → Build CineStream Android APK → Run workflow** để tải file `app-release.apk`.

## 4. Tính năng đồng bộ đầy đủ với bản web
- **Home**: Header tab (`Phim Lẻ`, `Phim Bộ`, `Watchlist`), Random phim, Banner thông báo toàn trang, **Mới phát hành**, **Thể loại**, **Phim đang xem** (có thanh tiến độ đồng bộ), các kệ Phim Bộ / Phim Lẻ / Hoạt Hình / TV Shows.
- **Tìm kiếm & Danh mục**: Lọc đa điều kiện (Danh mục, Thể loại, Quốc gia, Năm, Ngôn ngữ), **Slider điểm IMDb (`0.0 → 9.5`)**, chip gỡ lọc `×`, sắp xếp, chọn **`12 / 24 / 36 / 48` phim/trang**.
- **Chi tiết phim**: Backdrop tràn viền, badge chất lượng/năm/thời lượng/IMDb, nút `Trailer`, `Watchlist` (5 trạng thái MAL), `Chia sẻ`, `Đạo diễn / Sản xuất / Kịch bản / Diễn viên` (bấm avatar xem tiểu sử & phim đã đóng), Bình luận & Đánh giá 1–5 sao, nút vàng **Xem ngay**.
- **Trình phát**: Native ExoPlayer HLS (`.m3u8` / `.mp4`) + fallback WebView an toàn cho `embed`, chọn server/tập, `-10s / +10s / +85s`, tốc độ phát, Auto-next, giữ sáng màn hình, lưu `progress_sec` định kỳ & offline-first.
- **Watchlist / Yêu thích / Lịch sử**: Đồng bộ 2 chiều với web, cache offline bằng Hive, tự đồng bộ lại khi có mạng.
- **Tài khoản & Cài đặt**: Đăng nhập/Đăng ký/Quên MK, đổi tên/email/mật khẩu, **11 theme preset** (mặc định **CineStream Gold** giống ảnh mẫu + Catppuccin, Rosé Pine, Dracula, Tokyo Night, Nord, Gruvbox, AMOLED, Monochrome), sao lưu/khôi phục JSON, **Admin Panel** (chỉ hiện khi server `/api/admin` xác thực đúng Admin).
