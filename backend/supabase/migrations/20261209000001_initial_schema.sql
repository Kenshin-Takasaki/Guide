-- Guide Cloud Schema (Supabase PostgreSQL + Row Level Security)
-- 設計書 §6, §7, §9 準拠

create extension if not exists pgcrypto;

-- ユーザープロフィール（auth.users と 1:1）
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text not null,
  created_at timestamptz not null default now()
);

-- 予定
create table if not exists public.events (
  id text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  description text not null default '',
  start_at timestamptz not null,
  end_at timestamptz not null,
  all_day boolean not null default false,
  location text not null default '',
  category text not null default 'privateEvent',
  memo text not null default '',
  notification_minutes_before integer,
  version bigint not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index if not exists idx_events_user_updated on public.events(user_id, updated_at);

-- 固定日程
create table if not exists public.recurrences (
  id text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  category text not null default 'recurring',
  recurrence_type text not null,
  weekdays_csv text not null default '',
  day_of_month integer,
  nth_week integer,
  nth_weekday integer,
  month_of_year integer,
  start_time_minutes integer not null default 540,
  end_time_minutes integer not null default 600,
  all_day boolean not null default false,
  location text not null default '',
  memo text not null default '',
  start_date date not null,
  end_date date,
  enabled boolean not null default true,
  version bigint not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index if not exists idx_recurrences_user_updated on public.recurrences(user_id, updated_at);

-- 固定日程の例外
create table if not exists public.recurrence_exceptions (
  id text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  recurrence_id text not null,
  original_date_key text not null,
  exception_type text not null,
  override_title text,
  override_start_time_minutes integer,
  override_end_time_minutes integer,
  override_location text,
  override_memo text,
  version bigint not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index if not exists idx_rec_ex_user_updated on public.recurrence_exceptions(user_id, updated_at);

-- アルバイトシフト
create table if not exists public.shifts (
  id text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  workplace text not null,
  work_date date not null,
  start_at timestamptz not null,
  end_at timestamptz not null,
  break_minutes integer not null default 0,
  hourly_wage integer not null default 1100,
  memo text not null default '',
  version bigint not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index if not exists idx_shifts_user_updated on public.shifts(user_id, updated_at);

-- タスク
create table if not exists public.tasks (
  id text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  description text not null default '',
  due_date timestamptz,
  priority text not null default 'medium',
  status text not null default 'todo',
  category text not null default 'task',
  memo text not null default '',
  source_type text not null default 'manual',
  template_id text,
  target_month text,
  classroom_item_id text,
  notification_minutes_before integer,
  completed_at timestamptz,
  version bigint not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index if not exists idx_tasks_user_updated on public.tasks(user_id, updated_at);
create unique index if not exists idx_tasks_monthly_unique
  on public.tasks(user_id, template_id, target_month)
  where template_id is not null and target_month is not null;

-- 月間タスクテンプレート
create table if not exists public.monthly_templates (
  id text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  description text not null default '',
  day_of_month integer not null default 25,
  priority text not null default 'medium',
  category text not null default 'task',
  enabled boolean not null default true,
  version bigint not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- Google Classroom 課題
create table if not exists public.classroom_items (
  id text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  classroom_course_id text not null,
  course_name text not null,
  classroom_work_id text not null,
  title text not null,
  description text not null default '',
  due_date timestamptz,
  url text not null default '',
  submission_status text not null default 'UNKNOWN',
  remote_state text not null default 'active',
  last_fetched_at timestamptz not null default now(),
  version bigint not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (user_id, classroom_work_id)
);

-- 設定
create table if not exists public.app_settings (
  id text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  theme_mode text not null default 'blue_black',
  notification_enabled boolean not null default true,
  animation_enabled boolean not null default true,
  other_settings jsonb not null default '{}'::jsonb,
  version bigint not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- 同期の冪等性キー（二重適用防止）
create table if not exists public.sync_idempotency (
  operation_id text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  applied_at timestamptz not null default now()
);

-- 操作履歴（アプリ・Muse AI 共用 — 設計書 §5.7, §9）
create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  actor text not null default 'app', -- 'app' | 'muse'
  action text not null,
  entity_type text not null,
  entity_id text not null,
  detail jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists idx_audit_logs_user_created on public.audit_logs(user_id, created_at desc);

-- ============================================================
-- Row Level Security（ユーザーごとにデータを完全分離）
-- ============================================================
alter table public.profiles enable row level security;
drop policy if exists "owner_profile" on public.profiles;
create policy "owner_profile" on public.profiles
  for all using (auth.uid() = id) with check (auth.uid() = id);

alter table public.events enable row level security;
drop policy if exists "owner_all" on public.events;
create policy "owner_all" on public.events
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

alter table public.recurrences enable row level security;
drop policy if exists "owner_all" on public.recurrences;
create policy "owner_all" on public.recurrences
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

alter table public.recurrence_exceptions enable row level security;
drop policy if exists "owner_all" on public.recurrence_exceptions;
create policy "owner_all" on public.recurrence_exceptions
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

alter table public.shifts enable row level security;
drop policy if exists "owner_all" on public.shifts;
create policy "owner_all" on public.shifts
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

alter table public.tasks enable row level security;
drop policy if exists "owner_all" on public.tasks;
create policy "owner_all" on public.tasks
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

alter table public.monthly_templates enable row level security;
drop policy if exists "owner_all" on public.monthly_templates;
create policy "owner_all" on public.monthly_templates
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

alter table public.classroom_items enable row level security;
drop policy if exists "owner_all" on public.classroom_items;
create policy "owner_all" on public.classroom_items
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

alter table public.app_settings enable row level security;
drop policy if exists "owner_all" on public.app_settings;
create policy "owner_all" on public.app_settings
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

alter table public.sync_idempotency enable row level security;
drop policy if exists "owner_all" on public.sync_idempotency;
create policy "owner_all" on public.sync_idempotency
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

alter table public.audit_logs enable row level security;
drop policy if exists "owner_all" on public.audit_logs;
create policy "owner_all" on public.audit_logs
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
