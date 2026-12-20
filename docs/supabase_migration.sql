-- ============================================================================
-- CineStream Android — Idempotent Supabase Migration
-- Chay script nay trong: Supabase Dashboard -> SQL Editor -> New query
-- (Neu chua khoi tao schema lan dau, hay chay toan bo cinestreamvn/supabase/schema.sql)
-- ============================================================================

alter table public.user_history
  add column if not exists progress_sec integer not null default 0;

alter table public.user_history
  add column if not exists duration_sec integer not null default 0;

-- Kiem tra lai cau hinh Authentication -> URL Configuration -> Redirect URLs:
--   - https://kawaihost.qzz.io/**
--   - https://cinestreamvn-web.netlify.app/**
--   - cinestream://login-callback
