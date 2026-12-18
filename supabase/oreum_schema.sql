-- 오름 메이트 가입·로그인·내 추천 기록 (Supabase SQL Editor에 붙여 넣고 Run)
-- 여러 번 실행해도 괜찮아요. (프로젝트: jeju-oreum-mate)
--
-- 구조
-- - 가입자: Supabase Auth(auth.users). 아이디는 '<아이디>@oreum-mate.example.com' 내부 주소로 바꿔서 넣어요 (실제 메일은 받지 않아요).
--   Authentication > Sign In / Providers 에서 'Confirm email'을 꺼 두어야 메일 없이 바로 로그인돼요.
--   비밀번호는 Supabase가 bcrypt 해시로만 저장해요. 되돌릴 수 없어요.
-- - 내 추천 기록: public.oreum_records  (오름 도우미 코스 / 취향 추천 결과를 나올 때마다 한 줄씩)
-- - 내 설정: public.oreum_profiles  (같이 온 사람·일수·취향·오늘 일정·다녀온 곳. 사람마다 한 줄)
-- - 화면은 공개용(publishable) 키 + 로그인 열쇠로만 접근해요. 관리자용 키(service_role)는 어디에도 쓰지 않아요.
--
-- 접근 규칙 (RLS)
-- - 로그인한 사람: 자기 기록만 보기·저장·지우기 (설정은 보기·저장·고치기). 다른 사람 것은 보이지도 않아요.
-- - 로그인 안 한 사람(anon): 아무것도 못 해요.

create table if not exists public.oreum_records (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at  timestamptz not null default now(),
  source      text not null check (source in ('chat', 'recommend')),
  title       text not null check (char_length(title) between 1 and 80),
  conditions  jsonb not null default '{}'::jsonb check (
                jsonb_typeof(conditions) = 'object' and char_length(conditions::text) <= 600),
  stops       jsonb not null check (
                jsonb_typeof(stops) = 'array' and jsonb_array_length(stops) between 1 and 4 and char_length(stops::text) <= 3000)
);
create index if not exists oreum_records_user_time_idx on public.oreum_records (user_id, created_at desc);

create table if not exists public.oreum_profiles (
  user_id     uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  data        jsonb not null check (jsonb_typeof(data) = 'object' and char_length(data::text) <= 4000),
  updated_at  timestamptz not null default now()
);

-- 접근 규칙
alter table public.oreum_records  enable row level security;
alter table public.oreum_profiles enable row level security;
revoke all on public.oreum_records  from anon, authenticated;
revoke all on public.oreum_profiles from anon, authenticated;
grant select, insert, delete on public.oreum_records  to authenticated;
grant select, insert, update on public.oreum_profiles to authenticated;

drop policy if exists "내 기록 보기"   on public.oreum_records;
drop policy if exists "내 기록 저장"   on public.oreum_records;
drop policy if exists "내 기록 지우기" on public.oreum_records;
create policy "내 기록 보기"   on public.oreum_records for select to authenticated using ((select auth.uid()) = user_id);
create policy "내 기록 저장"   on public.oreum_records for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "내 기록 지우기" on public.oreum_records for delete to authenticated using ((select auth.uid()) = user_id);

drop policy if exists "내 설정 보기"   on public.oreum_profiles;
drop policy if exists "내 설정 저장"   on public.oreum_profiles;
drop policy if exists "내 설정 고치기" on public.oreum_profiles;
create policy "내 설정 보기"   on public.oreum_profiles for select to authenticated using ((select auth.uid()) = user_id);
create policy "내 설정 저장"   on public.oreum_profiles for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "내 설정 고치기" on public.oreum_profiles for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- 사람마다 최근 100개만 남겨요 (저장할 때마다 그 사람의 오래된 기록을 정리)
create or replace function public.oreum_records_keep_100() returns trigger
language plpgsql set search_path = '' as $$
begin
  delete from public.oreum_records
   where user_id = new.user_id
     and id in (select id from public.oreum_records where user_id = new.user_id
                 order by created_at desc offset 100);
  return null;
end $$;
drop trigger if exists oreum_records_keep_100 on public.oreum_records;
create trigger oreum_records_keep_100 after insert on public.oreum_records
  for each row execute function public.oreum_records_keep_100();
revoke execute on function public.oreum_records_keep_100() from public, anon, authenticated;
