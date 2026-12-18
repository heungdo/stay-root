-- STAY ROOT 가입·로그인·내 추천 기록 (Supabase SQL Editor에 붙여 넣고 Run)
-- 여러 번 실행해도 괜찮아요.
--
-- 구조
-- - 가입자: Supabase Auth(auth.users). 아이디는 '<아이디>@stay-root.local' 내부 주소로 바꿔서 넣어요 (실제 메일은 받지 않아요).
--   비밀번호는 Supabase가 bcrypt 해시로만 저장해요. 되돌릴 수 없어요.
-- - 내 추천 기록: public.stay_records. 화면은 공개용(publishable) 키 + 로그인 열쇠로만 접근해요.
-- - 관리자용 키(service_role)는 어디에도 쓰지 않아요.
--
-- 접근 규칙 (RLS)
-- - 로그인한 사람: 자기 기록만 보기·저장·지우기. 고치기는 아무도 못 해요.
-- - 로그인 안 한 사람(anon): 아무것도 못 해요.

create table if not exists public.stay_records (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at    timestamptz not null default now(),
  source        text not null check (source in ('concierge', 'planner')),
  category      text not null check (category in ('맛집', '가 볼 곳', '질문', '행사·맛집')),
  conditions    jsonb not null check (
                  jsonb_typeof(conditions) = 'object'
                  and coalesce(conditions->>'transport', '선택 안 함') in ('자동차', '버스(대중교통)', '걸어서', '자전거', '선택 안 함')
                  and coalesce(conditions->>'time', '상관없음') in ('아침', '낮', '노을 무렵', '저녁', '상관없음')
                  and coalesce(conditions->>'companion', '선택 안 함') in ('혼자', '커플', '가족(아이와)', '부모님과', '친구와', '선택 안 함')
                  and char_length(conditions::text) <= 600),
  question      text not null check (char_length(question) between 1 and 300),
  answer        text not null default '' check (char_length(answer) <= 600),
  items         jsonb not null default '[]'::jsonb check (
                  jsonb_typeof(items) = 'array' and jsonb_array_length(items) <= 10 and char_length(items::text) <= 4000),
  answer_source text not null default '' check (char_length(answer_source) <= 20)
);
create index if not exists stay_records_user_time_idx on public.stay_records (user_id, created_at desc);

-- 여행 맞춤 정보 기록은 여행 날짜가 꼭 있어야 해요 (날짜 칸이 비어 있어도 거절되게 coalesce로 막아요)
alter table public.stay_records drop constraint if exists planner_dates;
alter table public.stay_records add constraint planner_dates check (source <> 'planner' or (
  coalesce(conditions->>'start', '') ~ '^\d{4}-\d{2}-\d{2}$' and coalesce(conditions->>'end', '') ~ '^\d{4}-\d{2}-\d{2}$'));

-- 접근 규칙
alter table public.stay_records enable row level security;
revoke all on public.stay_records from anon, authenticated;
grant select, insert, delete on public.stay_records to authenticated;

drop policy if exists "내 기록 보기" on public.stay_records;
drop policy if exists "내 기록 저장" on public.stay_records;
drop policy if exists "내 기록 지우기" on public.stay_records;
create policy "내 기록 보기"   on public.stay_records for select to authenticated using ((select auth.uid()) = user_id);
create policy "내 기록 저장"   on public.stay_records for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "내 기록 지우기" on public.stay_records for delete to authenticated using ((select auth.uid()) = user_id);

-- 사람마다 최근 100개만 남겨요 (저장할 때마다 그 사람의 오래된 기록을 정리)
create or replace function public.stay_records_keep_100() returns trigger
language plpgsql set search_path = '' as $$
begin
  delete from public.stay_records
   where user_id = new.user_id
     and id in (select id from public.stay_records where user_id = new.user_id
                 order by created_at desc offset 100);
  return null;
end $$;
drop trigger if exists stay_records_keep_100 on public.stay_records;
create trigger stay_records_keep_100 after insert on public.stay_records
  for each row execute function public.stay_records_keep_100();
revoke execute on function public.stay_records_keep_100() from public, anon, authenticated;

-- 탈퇴: 지금 로그인한 '나 자신'만 지워요. 기록도 함께 지워져요.
create or replace function public.delete_my_account() returns void
language sql security definer set search_path = '' as $$
  delete from auth.users where id = auth.uid();
$$;
revoke execute on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
