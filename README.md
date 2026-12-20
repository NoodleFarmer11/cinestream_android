# CineStream Android (Flutter)

Ứng dụng Android riêng biệt cho **CineStream**, tách khỏi bản web (`cinestreamvn`), sử dụng chung dự án Supabase (`profiles`, `user_watchlist`, `user_history`, `user_favorites`, `user_watched_episodes`, `movie_ratings`, `movie_comments`, `comment_likes`, `site_settings`) và NguonC API + luồng `.m3u8` trực tiếp từ KKPhim.

> **Bảo mật**: App **không** chứa `service_role` / secret key và không mang theo file web-only (`start.bat`, `netlify/edge-functions`).

