-- STAY ROOT 예약하기·예약 확인 (Supabase SQL Editor에 붙여 넣고 Run)
-- 여러 번 실행해도 괜찮아요. schema.sql(가입·로그인)을 먼저 실행한 뒤에 실행해요.
--
-- 구조
-- - 예약: public.stay_reservations. 가상 예약이에요. 결제는 없고, 이름·전화번호·이메일은 받지 않아요.
--   예약한 사람은 로그인한 아이디(auth.users)로만 알아요.
-- - 요금·예약번호·상태는 데이터베이스가 정해요. 화면에서 보낸 값은 쓰지 않아요 (요금을 바꿔 보내도 소용없어요).
-- - 같은 객실에 날짜가 겹치는 '예약 확정'은 데이터베이스가 받지 않아요 (exclusion constraint).
--
-- 접근 규칙 (RLS)
-- - 로그인한 사람: 자기 예약만 보기·만들기. 고치기는 '예약 확정 → 취소'만 돼요. 지우기는 못 해요.
-- - 로그인 안 한 사람(anon): 예약 표는 못 봐요. 대신 stay_busy_dates()로 '이미 찬 날짜'만 볼 수 있어요 (누가 예약했는지는 안 보여요).
-- - 탈퇴하면(delete_my_account) 예약도 함께 지워져요.

create extension if not exists btree_gist with schema extensions;

create table if not exists public.stay_reservations (
  id          uuid primary key default gen_random_uuid(),
  code        text not null unique,
  user_id     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at  timestamptz not null default now(),
  room        text not null check (room in ('돌담채', '이끼채')),
  check_in    date not null,
  check_out   date not null,
  guests      int  not null check (guests between 1 and 4),
  sunset_tea  boolean not null default false,
  request     text not null default '' check (char_length(request) <= 200),
  total_price int  not null default 0,
  status      text not null default '예약 확정' check (status in ('예약 확정', '취소')),
  canceled_at timestamptz,
  constraint stay_res_dates  check (check_out > check_in and check_out - check_in <= 14),
  constraint stay_res_guests check (room = '이끼채' or guests <= 3),
  constraint stay_res_no_overlap exclude using gist (room with =, daterange(check_in, check_out) with &&)
    where (status = '예약 확정')
);
create index if not exists stay_reservations_user_idx on public.stay_reservations (user_id, check_in desc);

-- 요금 (가상): 1박 평일 26만 원, 금·토 32만 원. 2명 넘으면 1명당 1박 3만 원
create or replace function public.stay_price(p_in date, p_out date, p_guests int) returns int
language sql immutable set search_path = '' as $$
  select coalesce(sum(case when extract(isodow from d) in (5, 6) then 320000 else 260000 end
                      + greatest(p_guests - 2, 0) * 30000), 0)::int
    from generate_series(p_in, p_out - 1, interval '1 day') as g(d);
$$;

-- 새 예약: 주인·번호·요금·상태를 데이터베이스가 채우고, 날짜를 검사해요 (한국 시간 기준 오늘부터 1년 안)
create or replace function public.stay_reservations_before_insert() returns trigger
language plpgsql set search_path = '' as $$
declare today date := (now() at time zone 'Asia/Seoul')::date;
begin
  if new.check_in < today then raise exception '지난 날짜로는 예약할 수 없어요' using errcode = '22023'; end if;
  if new.check_in > today + 365 then raise exception '1년 안의 날짜만 예약할 수 있어요' using errcode = '22023'; end if;
  new.user_id     := auth.uid();
  new.code        := 'SR-' || to_char(new.check_in, 'YYMMDD') || '-' || upper(substr(md5(gen_random_uuid()::text), 1, 4));
  new.created_at  := now();
  new.status      := '예약 확정';
  new.canceled_at := null;
  new.request     := btrim(new.request);
  new.total_price := public.stay_price(new.check_in, new.check_out, new.guests);
  return new;
end $$;
drop trigger if exists stay_reservations_before_insert on public.stay_reservations;
create trigger stay_reservations_before_insert before insert on public.stay_reservations
  for each row execute function public.stay_reservations_before_insert();

-- 고치기: '예약 확정 → 취소'만, 체크인 전날까지만. 다른 칸은 바뀌지 않게 막아요
create or replace function public.stay_reservations_before_update() returns trigger
language plpgsql set search_path = '' as $$
begin
  if old.status <> '예약 확정' or new.status <> '취소' then raise exception '예약 취소만 할 수 있어요' using errcode = '22023'; end if;
  if old.check_in <= (now() at time zone 'Asia/Seoul')::date then raise exception '체크인 당일과 지난 예약은 취소할 수 없어요' using errcode = '22023'; end if;
  new := old;
  new.status := '취소';
  new.canceled_at := now();
  return new;
end $$;
drop trigger if exists stay_reservations_before_update on public.stay_reservations;
create trigger stay_reservations_before_update before update on public.stay_reservations
  for each row execute function public.stay_reservations_before_update();
revoke execute on function public.stay_reservations_before_insert() from public, anon, authenticated;
revoke execute on function public.stay_reservations_before_update() from public, anon, authenticated;

-- 접근 규칙
alter table public.stay_reservations enable row level security;
revoke all on public.stay_reservations from anon, authenticated;
grant select on public.stay_reservations to authenticated;
grant insert (room, check_in, check_out, guests, sunset_tea, request) on public.stay_reservations to authenticated;
grant update (status) on public.stay_reservations to authenticated;

drop policy if exists "내 예약 보기" on public.stay_reservations;
drop policy if exists "내 예약 만들기" on public.stay_reservations;
drop policy if exists "내 예약 취소" on public.stay_reservations;
create policy "내 예약 보기"   on public.stay_reservations for select to authenticated using ((select auth.uid()) = user_id);
create policy "내 예약 만들기" on public.stay_reservations for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "내 예약 취소"   on public.stay_reservations for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- 이미 찬 날짜 (누구나): 객실과 날짜만 알려 주고, 누가 예약했는지는 알려 주지 않아요
create or replace function public.stay_busy_dates(p_from date, p_to date)
returns table (room text, check_in date, check_out date)
language sql stable security definer set search_path = '' as $$
  select r.room, r.check_in, r.check_out
    from public.stay_reservations r
   where r.status = '예약 확정'
     and r.check_out > p_from and r.check_in < least(p_to, p_from + 400)
   order by r.check_in;
$$;
revoke execute on function public.stay_busy_dates(date, date) from public;
grant execute on function public.stay_busy_dates(date, date) to anon, authenticated;
