-- STAY ROOT 가입·로그인·내 추천 기록 표 (Supabase SQL Editor에 붙여 넣고 Run)
-- 여러 번 실행해도 괜찮아요 (이미 있으면 건너뛰어요).
--
-- 보안 원칙
-- - 비밀번호는 저장하지 않아요. Vercel 서버 함수가 PBKDF2-SHA256(12만 번, 사람마다 다른 소금)으로 만든 해시만 저장해요.
-- - 로그인 열쇠(token)도 그대로 저장하지 않고 SHA-256 해시만 저장해요.
-- - 세 표 모두 RLS(행 단위 보안)를 켜고 허용 규칙을 하나도 만들지 않아요.
--   그래서 브라우저에 노출될 수 있는 anon 키로는 아무것도 읽거나 쓸 수 없고,
--   Vercel 환경 변수에만 넣은 service_role 키를 쓰는 서버 함수만 읽고 쓸 수 있어요.

create table if not exists public.stay_users (
  id           text primary key check (id ~ '^[a-z0-9_]{4,20}$'),
  alg          text not null default 'PBKDF2-SHA256',
  iter         integer not null,
  salt         text not null,
  hash         text not null,
  created_at   timestamptz not null default now(),
  fail_count   integer not null default 0,
  locked_until timestamptz
);

create table if not exists public.stay_sessions (
  token_hash text primary key,
  user_id    text not null references public.stay_users(id) on delete cascade,
  expires_at timestamptz not null
);
create index if not exists stay_sessions_user_idx on public.stay_sessions (user_id);

create table if not exists public.stay_records (
  id            text primary key check (id ~ '^r-[0-9]{8}-[0-9a-f]{6}$'),
  user_id       text not null references public.stay_users(id) on delete cascade,
  created_at    timestamptz not null default now(),
  source        text not null check (source in ('concierge', 'planner')),
  category      text not null check (category in ('맛집', '가 볼 곳', '질문', '행사·맛집')),
  conditions    jsonb not null,
  question      text not null check (char_length(question) <= 300),
  answer        text not null default '' check (char_length(answer) <= 600),
  items         jsonb not null default '[]'::jsonb,
  answer_source text not null default ''
);
create index if not exists stay_records_user_time_idx on public.stay_records (user_id, created_at desc);

alter table public.stay_users    enable row level security;
alter table public.stay_sessions enable row level security;
alter table public.stay_records  enable row level security;

-- 표 권한: 서버 비밀 키(service_role)에게만 읽기·쓰기를 줘요. 브라우저용 키(anon, authenticated)에게는 주지 않아요.
-- (프로젝트를 만들 때 'Grant API access to new tables automatically'를 끈 경우에도 동작하게 하려는 줄이에요)
grant usage on schema public to service_role;
grant select, insert, update, delete on public.stay_users, public.stay_sessions, public.stay_records to service_role;
revoke all on public.stay_users, public.stay_sessions, public.stay_records from anon, authenticated;
