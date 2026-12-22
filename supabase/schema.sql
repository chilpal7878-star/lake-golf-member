-- ============================================================================
--  ⛳ 레이크프리미엄골프아카데미 회원관리 — Supabase 스키마 / RPC (gm_*)
-- ----------------------------------------------------------------------------
--  · 이 앱은 레슨 예약 앱(lake-golf-lesson: pros / bookings / cancellations /
--    blocked_slots / holidays)과 100% 분리되어 있습니다.
--    모든 테이블·함수는 gm_ 접두사를 쓰고, 레슨 예약 테이블을 읽거나 쓰지 않습니다.
--    (외래키 없음, 트리거 없음)
--  · 테이블: gm_members · gm_memberships · gm_products · gm_prices · gm_lockers
--            gm_locker_assign · gm_pending_lockers · gm_attendance · gm_sales · gm_income_expense
--            gm_settings · gm_alerts · gm_extend_log · gm_history · gm_instructors
--  · 모든 접근은 security definer RPC 로만. 테이블은 RLS 켜고 정책 없음(직접 접근 차단).
--  · 기준: golf-gym-sample v10.19 (Code.gs · admin.html · checkin.html)
-- ============================================================================

-- ── 테이블 ──────────────────────────────────────────────────────────────────

-- 회원
create table if not exists public.gm_members (
  id text primary key,                         -- 회원ID (M001 …)
  no text not null default '',                 -- 회원번호 (연락처 뒤 4자리 등)
  name text not null default '',
  gender text not null default '남',
  birth text not null default '',
  phone text not null default '',
  teacher text not null default '',
  group_name text not null default '정기회원',
  join_date text not null default '',
  point numeric not null default 0,
  memo text not null default '',
  address text not null default ''
);

-- 수강권
create table if not exists public.gm_memberships (
  id text primary key,                         -- 수강권ID (S001 …)
  member_id text not null default '',
  price_id text not null default '',
  product_id text not null default '',
  name text not null default '',
  category text not null default '',
  start_date text not null default '',
  end_date text not null default '',
  months int not null default 1,
  total_count int not null default 0,
  remain_count int not null default 0,
  count_based text not null default 'N',       -- 횟수제 Y/N
  amount numeric not null default 0,           -- 금액(결제금액)
  unpaid numeric not null default 0,           -- 미납액
  reg_type text not null default '신규',
  reg_date text not null default '',
  status text not null default '정상',         -- 저장 상태(정상/환불/양도/양도완료 …)
  hold_start text not null default '',         -- 홀딩시작일
  hold_days int not null default 0,            -- 홀딩일수
  hold_count int not null default 0,           -- 홀딩횟수
  memo text not null default '',
  extend_end text not null default '',         -- 연기종료일
  extend_reason text not null default '',      -- 연기사유
  extend_history text not null default '',     -- 연기이력
  original_end text not null default ''        -- 원래종료일
);
create index if not exists gm_memberships_member_idx on public.gm_memberships (member_id);

-- 상품
create table if not exists public.gm_products (
  id text primary key,                         -- 상품ID (PRD01 …)
  cat_top text not null default 'LPGA',
  cat_sub text not null default 'GDR',
  name text not null default '',
  period_use text not null default 'Y',
  session_use text not null default 'N',
  weekday_limit text not null default '',
  attend_start text not null default '',
  attend_end text not null default '',
  daily_limit int not null default 1,
  booking_use text not null default '',
  active_yn text not null default '사용',      -- 사용/미사용
  descr text not null default ''
);

-- 가격행
create table if not exists public.gm_prices (
  id text primary key,                         -- 가격행ID (PR001 …)
  product_id text not null default '',
  name text not null default '',               -- 수강명
  months int not null default 1,
  total_count int not null default 0,          -- 총회수
  pay_point numeric not null default 0,
  attend_point numeric not null default 0,
  cash numeric not null default 0,
  card numeric not null default 0
);

-- 락커 228칸
create table if not exists public.gm_lockers (
  no int primary key,
  group_name text not null default '',
  zone text not null default '',
  floor text not null default '상단',
  type text not null default '락커 1',
  gubun text not null default '통합',
  location text not null default ''
);

-- 락커 배정
create table if not exists public.gm_locker_assign (
  id text primary key,                         -- 배정ID (LA001 …)
  locker_no int not null default 0,
  member_id text not null default '',
  slot int not null default 1,
  start_date text not null default '',
  end_date text not null default '',
  memo text not null default '',
  pin text not null default '',                -- 비번
  status text not null default '사용',         -- 사용/반납
  return_date text not null default ''         -- 반납일
);
create index if not exists gm_locker_assign_locker_idx on public.gm_locker_assign (locker_no);
create index if not exists gm_locker_assign_member_idx on public.gm_locker_assign (member_id);

-- 락커 후지정 결제 (번호 미지정 결제 → 추후 빈 락커 번호를 0원으로 배정)
create table if not exists public.gm_pending_lockers (
  id text primary key,                          -- 후지정ID (PL001 …)
  member_id text not null default '',
  sale_id bigint not null default 0,            -- 연결된 매출(gm_sales.id)
  floor text not null default '상단',           -- 결제 기준 층 (상단/하단)
  months int not null default 1,
  amount numeric not null default 0,            -- 결제된 금액
  status text not null default '배정대기',      -- 배정대기 / 배정완료 / 취소
  assigned_locker_no int not null default 0,    -- 배정된 실제 락커 번호
  assigned_at text not null default '',
  memo text not null default '',
  created_at text not null default '',
  start_date text not null default '',          -- 후지정 시작일 (결제일 기준 · 종료일 = 시작일 + 개월×30−1일)
  end_date text not null default ''             -- 후지정 종료일
);
create index if not exists gm_pending_lockers_member_idx on public.gm_pending_lockers (member_id);
create index if not exists gm_pending_lockers_sale_idx on public.gm_pending_lockers (sale_id);
alter table public.gm_pending_lockers add column if not exists start_date text not null default '';
alter table public.gm_pending_lockers add column if not exists end_date text not null default '';

-- 출석기록 (id = 기존 시트의 행 번호 역할)
create table if not exists public.gm_attendance (
  id bigint generated by default as identity primary key,
  at text not null default '',                 -- 일시
  date text not null default '',               -- 날짜
  member_id text not null default '',
  member_name text not null default '',
  membership_id text not null default '',
  membership_name text not null default '',
  result text not null default '',             -- 처리결과
  remain int not null default 0,               -- 잔여회수
  locker text not null default '',
  exit_at text not null default '',            -- 퇴실시각
  teacher text not null default '',
  reserved_time text not null default '',      -- 예약시간
  memo text not null default ''
);
create index if not exists gm_attendance_member_idx on public.gm_attendance (member_id);
create index if not exists gm_attendance_ms_idx on public.gm_attendance (membership_id);
create index if not exists gm_attendance_date_idx on public.gm_attendance (date);

-- 매출내역 (id = 기존 시트의 행 번호 역할)
create table if not exists public.gm_sales (
  id bigint generated by default as identity primary key,
  at text not null default '',
  date text not null default '',
  member_id text not null default '',
  member_name text not null default '',
  membership_name text not null default '',
  kind text not null default '',               -- 구분(신규/재등록/락커/레슨/환불/수납/양도/연장…)
  method text not null default '',             -- 결제수단(카드/현금/미납/카드+현금)
  amount numeric not null default 0,
  discount numeric not null default 0,
  unpaid numeric not null default 0,           -- 미수
  memo text not null default '',
  teacher text not null default '',
  cancel_at text not null default '',
  cancel_reason text not null default '',
  card_amount numeric not null default 0,
  cash_amount numeric not null default 0,
  period text not null default ''                  -- 표시용 기간 (예: 2026.12.21~2027.04.19 · 락커 후지정 결제 기간)
);
create index if not exists gm_sales_member_idx on public.gm_sales (member_id);
create index if not exists gm_sales_date_idx on public.gm_sales (date);
alter table public.gm_sales add column if not exists period text not null default '';

-- 수입지출
create table if not exists public.gm_income_expense (
  id bigint generated by default as identity primary key,
  at text not null default '',
  date text not null default '',
  kind text not null default '지출',           -- 수입/지출
  item text not null default '',
  amount numeric not null default 0,
  method text not null default '현금',
  memo text not null default ''
);

-- 설정 (키·값)
create table if not exists public.gm_settings (
  key text primary key,
  value text not null default '',
  descr text not null default ''
);

-- 알림
create table if not exists public.gm_alerts (
  id text primary key,                         -- 알림ID (AL0001 …)
  at text not null default '',
  date text not null default '',
  kind text not null default '',
  level text not null default '',
  member_id text not null default '',
  member_name text not null default '',
  membership_id text not null default '',
  text text not null default '',
  read_yn text not null default '',            -- 확인 / ''
  read_at text not null default ''
);

-- 기간연장이력
create table if not exists public.gm_extend_log (
  id text primary key,                         -- 연장ID (EX001 …)
  at text not null default '',
  date text not null default '',
  target text not null default '',
  target_desc text not null default '',
  days int not null default 0,
  ms_count int not null default 0,
  locker_count int not null default 0,
  actor text not null default '',
  reason text not null default '',
  detail text not null default ''
);

-- 수강권이력
create table if not exists public.gm_history (
  id text primary key,                         -- 이력ID (H0001 …)
  at text not null default '',
  date text not null default '',
  member_id text not null default '',
  membership_id text not null default '',
  membership_name text not null default '',
  teacher text not null default '',            -- 처리강사
  kind text not null default '',               -- 구분
  period text not null default '',             -- 해당기간
  after_period text not null default '',       -- 변경후기간
  amount numeric not null default 0,
  memo text not null default '',
  detail text not null default ''
);
create index if not exists gm_history_ms_idx on public.gm_history (membership_id);

-- 담당강사
create table if not exists public.gm_instructors (
  name text primary key,
  sort_order int not null default 0
);

-- ── RLS: 모든 gm_* 테이블은 직접 접근 차단 (RPC 로만) ─────────────────────────
alter table public.gm_members        enable row level security;
alter table public.gm_memberships    enable row level security;
alter table public.gm_products       enable row level security;
alter table public.gm_prices         enable row level security;
alter table public.gm_lockers        enable row level security;
alter table public.gm_locker_assign  enable row level security;
alter table public.gm_pending_lockers enable row level security;
alter table public.gm_attendance     enable row level security;
alter table public.gm_sales          enable row level security;
alter table public.gm_income_expense enable row level security;
alter table public.gm_settings       enable row level security;
alter table public.gm_alerts         enable row level security;
alter table public.gm_extend_log     enable row level security;
alter table public.gm_history        enable row level security;
alter table public.gm_instructors    enable row level security;

-- (정책을 만들지 않음 → anon/authenticated 직접 읽기·쓰기 불가. RPC 로만 접근)
-- gm_* 테이블에만 권한을 회수합니다 (레슨 예약 테이블은 건드리지 않음).
revoke all on table public.gm_members        from anon, authenticated;
revoke all on table public.gm_memberships    from anon, authenticated;
revoke all on table public.gm_products       from anon, authenticated;
revoke all on table public.gm_prices         from anon, authenticated;
revoke all on table public.gm_lockers        from anon, authenticated;
revoke all on table public.gm_locker_assign  from anon, authenticated;
revoke all on table public.gm_pending_lockers from anon, authenticated;
revoke all on table public.gm_attendance     from anon, authenticated;
revoke all on table public.gm_sales          from anon, authenticated;
revoke all on table public.gm_income_expense from anon, authenticated;
revoke all on table public.gm_settings       from anon, authenticated;
revoke all on table public.gm_alerts         from anon, authenticated;
revoke all on table public.gm_extend_log     from anon, authenticated;
revoke all on table public.gm_history        from anon, authenticated;
revoke all on table public.gm_instructors    from anon, authenticated;
-- ── 공통 도우미 ──────────────────────────────────────────────────────────────

create or replace function public.gm_pad_num(x bigint, w int) returns text
language sql immutable as $$
  select case when length(x::text) >= w then x::text else lpad(x::text, w, '0') end
$$;

create or replace function public.gm_pad2(n int) returns text
language sql immutable as $$ select lpad(greatest(0,n)::text, 2, '0') $$;

create or replace function public.gm_today() returns date
language sql stable as $$ select (now() at time zone 'Asia/Seoul')::date $$;

create or replace function public.gm_today_s() returns text
language sql stable as $$ select to_char(now() at time zone 'Asia/Seoul', 'YYYY-MM-DD') $$;

create or replace function public.gm_time_s() returns text
language sql stable as $$ select to_char(now() at time zone 'Asia/Seoul', 'HH24:MI') $$;

create or replace function public.gm_now_s() returns text
language sql stable as $$ select to_char(now() at time zone 'Asia/Seoul', 'YYYY-MM-DD HH24:MI') $$;

create or replace function public.gm_month_s() returns text
language sql stable as $$ select to_char(now() at time zone 'Asia/Seoul', 'YYYY-MM') $$;

-- 문자열→숫자 (Code.gs num_)
create or replace function public.gm_num(v text) returns numeric
language plpgsql immutable as $$
declare s text;
begin
  if v is null or v = '' then return 0; end if;
  s := regexp_replace(v, '[^0-9.-]', '', 'g');
  if s = '' or s !~ '^-?[0-9]+(\.[0-9]+)?$' then return 0; end if;
  begin
    return s::numeric;
  exception when others then
    return 0;
  end;
end $$;

create or replace function public.gm_digits(v text) returns text
language sql immutable as $$ select regexp_replace(coalesce(v,''), '[^0-9]', '', 'g') $$;

create or replace function public.gm_trim(v text) returns text
language sql immutable as $$ select regexp_replace(coalesce(v,''), '^\s+|\s+$', '', 'g') $$;

-- 'YYYY-MM-DD' 등에서 날짜로 (Code.gs toDate_)
create or replace function public.gm_to_date(s text) returns date
language plpgsql immutable as $$
declare t text;
begin
  t := regexp_replace(coalesce(s,''), '[^0-9]', '', 'g');
  if length(t) < 8 then return null; end if;
  begin
    return make_date(substr(t,1,4)::int, substr(t,5,2)::int, substr(t,7,2)::int);
  exception when others then
    return null;
  end;
end $$;

create or replace function public.gm_add_days(s text, n int) returns text
language plpgsql immutable as $$
declare d date;
begin
  d := public.gm_to_date(s);
  if d is null then return ''; end if;
  return to_char(d + n, 'YYYY-MM-DD');
end $$;

create or replace function public.gm_diff_days(a text, b text) returns int
language sql immutable as $$
  select case when public.gm_to_date(a) is null or public.gm_to_date(b) is null then null
              else (public.gm_to_date(b) - public.gm_to_date(a))::int end
$$;

-- 실제 달력 날짜인 'YYYY-MM-DD' 만 돌려줍니다. 아니면 '' (Code.gs validYmd_)
create or replace function public.gm_valid_ymd(s text) returns text
language plpgsql immutable as $$
declare t text; d date;
begin
  t := regexp_replace(coalesce(s,''), '[^0-9]', '', 'g');
  if length(t) <> 8 then return ''; end if;
  d := public.gm_to_date(t);
  if d is null then return ''; end if;
  if to_char(d, 'YYYYMMDD') <> t then return ''; end if;
  return to_char(d, 'YYYY-MM-DD');
end $$;

create or replace function public.gm_minutes_of(hhmm text) returns int
language plpgsql immutable as $$
declare t text;
begin
  t := public.gm_digits(hhmm);
  if length(t) < 3 then return null; end if;
  if length(t) = 3 then t := '0' || t; end if;
  return substr(t,1,2)::int * 60 + substr(t,3,2)::int;
end $$;

create or replace function public.gm_hhmm(v text) returns text
language plpgsql immutable as $$
declare t text; hh int; mi int;
begin
  t := public.gm_digits(v);
  if t = '' then return ''; end if;
  if length(t) = 3 then t := '0' || t; end if;
  if length(t) < 4 then return ''; end if;
  hh := substr(t,1,2)::int; mi := substr(t,3,2)::int;
  if hh < 0 or hh > 23 or mi < 0 or mi > 59 then return ''; end if;
  return public.gm_pad2(hh) || ':' || public.gm_pad2(mi);
end $$;

create or replace function public.gm_append_line(prev text, line text) returns text
language plpgsql immutable as $$
declare a text; b text;
begin
  a := regexp_replace(coalesce(prev,''), '\s+$', '');
  b := regexp_replace(coalesce(line,''), '\s+$', '');
  if b = '' then return a; end if;
  if a = '' then return b; end if;
  return a || E'\n' || b;
end $$;

create or replace function public.gm_dot1(a text) returns text
language sql immutable as $$
  select case when length(regexp_replace(coalesce(a,''),'[^0-9]','','g')) >= 8
    then substr(regexp_replace(coalesce(a,''),'[^0-9]','','g'),1,4) || '.' ||
         substr(regexp_replace(coalesce(a,''),'[^0-9]','','g'),5,2) || '.' ||
         substr(regexp_replace(coalesce(a,''),'[^0-9]','','g'),7,2)
    else coalesce(a,'') end
$$;

create or replace function public.gm_dot_range(a text, b text) returns text
language sql immutable as $$ select public.gm_dot1(a) || '~' || public.gm_dot1(b) $$;

-- 접근 시간대(오전권/종일권) — Code.gs ACCESS_WINDOWS_
create or replace function public.gm_access_kind(s text, e text) returns text
language sql immutable as $$
  select case when coalesce(s,'')='' or coalesce(e,'')='' then ''
    when s='07:00' and e='15:00' then '오전권'
    when s='07:00' and e='23:00' then '종일권'
    else '' end
$$;

-- 락커 번호 → 층(상단/하단) — Code.gs lockerFloorByNo_
create or replace function public.gm_locker_floor(p_no int) returns text
language sql immutable as $$
  select case
    when p_no < 1 or p_no > 228 then ''
    when p_no <= 106 then case when p_no % 2 = 1 then '상단' else '하단' end
    when p_no <= 117 then '하단'
    when p_no <= 153 then case when p_no % 2 = 0 then '상단' else '하단' end
    when p_no <= 160 then '하단'
    when p_no <= 224 then case when p_no % 2 = 1 then '상단' else '하단' end
    else '하단' end
$$;

create or replace function public.gm_locker_rate(p_floor text, p_settings jsonb) returns numeric
language sql stable as $$
  select case when p_floor = '하단'
    then coalesce(nullif(public.gm_num(p_settings->>'하단락커요금'),0), 15000)
    else coalesce(nullif(public.gm_num(p_settings->>'상단락커요금'),0), 10000) end
$$;

-- 설정
create or replace function public.gm_settings_json() returns jsonb
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) from public.gm_settings where key <> '관리자비밀번호'
$$;

create or replace function public.gm_pin_value() returns text
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce((select value from public.gm_settings where key = '관리자비밀번호'), '1004')
$$;

create or replace function public.gm_pin_ok(p_pin text) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select public.gm_digits(p_pin) = public.gm_digits(public.gm_pin_value())
     and public.gm_digits(p_pin) <> ''
$$;

create or replace function public.gm_set_setting(p_key text, p_value text, p_descr text default '')
returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  insert into public.gm_settings(key, value, descr)
  values (p_key, coalesce(p_value,''), coalesce(p_descr,''))
  on conflict (key) do update set value = excluded.value;
end $$;

-- 담당강사 목록 (gm_instructors)
create or replace function public.gm_teachers() returns jsonb
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(name order by sort_order, name), '[]'::jsonb) from public.gm_instructors
$$;

create or replace function public.gm_default_teacher() returns text
language sql stable security definer set search_path = public, pg_temp as $$
  select name from public.gm_instructors order by sort_order, name limit 1
$$;

create or replace function public.gm_save_teacher_list(p_list jsonb) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_name text; v_i int := 0;
begin
  delete from public.gm_instructors where name is not null;
  for v_name in select jsonb_array_elements_text(coalesce(p_list, '[]'::jsonb)) loop
    v_name := left(public.gm_trim(v_name), 20);
    if v_name = '' then continue; end if;
    insert into public.gm_instructors(name, sort_order) values (v_name, v_i)
    on conflict (name) do nothing;
    v_i := v_i + 1;
  end loop;
  update public.gm_settings set value = p_list::text where key = '강사목록';
  return public.gm_teachers();
end $$;

-- 다음 ID
create or replace function public.gm_next_member_id() returns text
language sql security definer set search_path = public, pg_temp as $$
  select 'M' || public.gm_pad_num(coalesce(max(case when id ~ '^M[0-9]+$' then substring(id from 2)::bigint end),0) + 1, 3) from public.gm_members
$$;
create or replace function public.gm_next_ms_id() returns text
language sql security definer set search_path = public, pg_temp as $$
  select 'S' || public.gm_pad_num(coalesce(max(case when id ~ '^S[0-9]+$' then substring(id from 2)::bigint end),0) + 1, 3) from public.gm_memberships
$$;
create or replace function public.gm_next_la_id() returns text
language sql security definer set search_path = public, pg_temp as $$
  select 'LA' || public.gm_pad_num(coalesce(max(case when id ~ '^LA[0-9]+$' then substring(id from 3)::bigint end),0) + 1, 3) from public.gm_locker_assign
$$;
create or replace function public.gm_next_pl_id() returns text
language sql security definer set search_path = public, pg_temp as $$
  select 'PL' || public.gm_pad_num(coalesce(max(case when id ~ '^PL[0-9]+$' then substring(id from 3)::bigint end),0) + 1, 3) from public.gm_pending_lockers
$$;
create or replace function public.gm_next_alert_id() returns text
language sql security definer set search_path = public, pg_temp as $$
  select 'AL' || public.gm_pad_num(coalesce(max(case when id ~ '^AL[0-9]+$' then substring(id from 3)::bigint end),0) + 1, 4) from public.gm_alerts
$$;
create or replace function public.gm_next_extend_id() returns text
language sql security definer set search_path = public, pg_temp as $$
  select 'EX' || public.gm_pad_num(coalesce(max(case when id ~ '^EX[0-9]+$' then substring(id from 3)::bigint end),0) + 1, 3) from public.gm_extend_log
$$;
create or replace function public.gm_next_history_id() returns text
language sql security definer set search_path = public, pg_temp as $$
  select 'H' || public.gm_pad_num(coalesce(max(case when id ~ '^H[0-9]+$' then substring(id from 2)::bigint end),0) + 1, 4) from public.gm_history
$$;
create or replace function public.gm_next_product_id() returns text
language sql security definer set search_path = public, pg_temp as $$
  select 'PRD' || public.gm_pad_num(coalesce(max(case when id ~ '^PRD[0-9]+$' then substring(id from 4)::bigint end),0) + 1, 2) from public.gm_products
$$;
create or replace function public.gm_next_price_id() returns text
language sql security definer set search_path = public, pg_temp as $$
  select 'PR' || public.gm_pad_num(coalesce(max(case when id ~ '^PR[0-9]+$' then substring(id from 3)::bigint end),0) + 1, 3) from public.gm_prices
$$;

-- 수강권 뷰 (Code.gs membershipView_)
create or replace function public.gm_membership_view_json(p_row public.gm_memberships, p_prod jsonb, p_today date)
returns jsonb
language plpgsql stable set search_path = public, pg_temp as $$
declare
  v_today_s text := coalesce(to_char(p_today, 'YYYY-MM-DD'), public.gm_today_s());
  v_session boolean := (coalesce(p_row.count_based,'') = 'Y');
  v_left int;
  v_start text := coalesce(p_row.start_date, '');
  v_end text := coalesce(p_row.end_date, '');
  v_total numeric := coalesce(p_row.total_count, 0);
  v_remain numeric := coalesce(p_row.remain_count, 0);
  v_unpaid numeric := coalesce(p_row.unpaid, 0);
  v_hold_start text := coalesce(p_row.hold_start, '');
  v_hold_end text := coalesce(p_row.extend_end, '');
  v_hold_active boolean := (v_hold_start <> '' and v_hold_start <= v_today_s);
  v_hold_planned int := 0;
  v_gap int;
  v_stored text := coalesce(p_row.status, '');
  v_status text;
  v_win_start text := coalesce(p_prod->>'attend_start', '');
  v_win_end text := coalesce(p_prod->>'attend_end', '');
  v_daily int := 1;
  v_hold_days int := coalesce(p_row.hold_days, 0);
  v_hold_cnt_raw int := coalesce(p_row.hold_count, 0);
  v_hold_used int;
  v_prod_win_kind text := '';
begin
  v_left := public.gm_diff_days(v_today_s, v_end);
  if v_hold_start <> '' and v_hold_end <> '' then
    v_gap := public.gm_diff_days(v_hold_start, v_hold_end);
    if v_gap is not null and v_gap >= 0 then v_hold_planned := v_gap + 1; end if;
  end if;
  if v_stored = '환불' then v_status := '환불';
  elsif v_stored in ('양도','양도완료') then v_status := '양도';
  elsif v_hold_active then v_status := '연기';
  elsif v_unpaid > 0 then v_status := '미납';
  elsif v_left is not null and v_left < 0 then v_status := '만료';
  elsif v_session and v_remain <= 0 then v_status := '만료';
  elsif v_session and v_remain <= 2 then v_status := '만기예정';
  elsif v_left is not null and v_left <= 7 then v_status := '만기예정';
  else v_status := '유효';
  end if;
  if v_hold_days <= 0 and v_hold_start = '' then v_hold_used := 0;
  else v_hold_used := case when v_hold_cnt_raw > 0 then v_hold_cnt_raw else 1 end;
  end if;
  if p_prod is not null then
    v_daily := coalesce(nullif((p_prod->>'daily_limit')::int, 0), 1);
    v_prod_win_kind := public.gm_access_kind(v_win_start, v_win_end);
  end if;
  return jsonb_build_object(
    'id', p_row.id, 'memberId', p_row.member_id, 'productId', p_row.product_id, 'priceId', p_row.price_id,
    'name', coalesce(p_row.name,''), 'category', coalesce(p_row.category,''),
    'start', v_start, 'end', v_end, 'months', coalesce(p_row.months,1),
    'total', v_total, 'remain', v_remain, 'sessionBased', v_session,
    'paid', coalesce(p_row.amount,0), 'unpaid', v_unpaid,
    'regType', coalesce(nullif(p_row.reg_type,''), '신규'),
    'regDate', coalesce(nullif(p_row.reg_date,''), v_start),
    'status', v_status,
    'holdStart', v_hold_start, 'holdEnd', v_hold_end, 'holdMemo', coalesce(p_row.extend_reason,''),
    'holdPlanned', v_hold_planned, 'holdActive', v_hold_active,
    'holdStatus', case when v_hold_start = '' then '' when v_hold_active then '연기' else '예정' end,
    'holdHistory', coalesce(p_row.extend_history,''), 'holdDays', v_hold_days, 'holdCount', v_hold_used,
    'holdCountRaw', v_hold_cnt_raw, 'origEnd', coalesce(p_row.original_end,''),
    'daysLeft', v_left, 'memo', coalesce(p_row.memo,''),
    'windowStart', case when p_prod is null then '' else v_win_start end,
    'windowEnd', case when p_prod is null then '' else v_win_end end,
    'windowKind', v_prod_win_kind,
    'dailyLimit', case when p_prod is null then 1 else v_daily end,
    'window', case when p_prod is not null and v_win_start <> '' then v_win_start || '~' || v_win_end else '종일' end
  );
end $$;

-- 수강권 뷰 (행 id 로 조회)
create or replace function public.gm_ms_view_by_id(p_id text, p_today date default null) returns jsonb
language sql stable security definer set search_path = public, pg_temp as $$
  select public.gm_membership_view_json(m, to_jsonb(p), coalesce(p_today, public.gm_today()))
  from public.gm_memberships m
  left join public.gm_products p on p.id = m.product_id
  where m.id = p_id
  limit 1
$$;

-- 입장 시간 제한 안내 문구 (Code.gs entryBlockedMessage_)
create or replace function public.gm_entry_blocked_message(p_ms jsonb, p_time text default null) returns text
language plpgsql immutable as $$
declare v_kind text := coalesce(p_ms->>'windowKind',''); v_txt text;
begin
  v_txt := '입장가능한 시간이 아닙니다. ' || case when v_kind <> '' then v_kind || '은 ' else '이용권은 ' end ||
           coalesce(p_ms->>'windowStart','') || '~' || coalesce(p_ms->>'windowEnd','') || '에 입장할 수 있습니다.';
  if coalesce(p_time,'') <> '' then v_txt := v_txt || ' (지금 ' || substr(p_time, 1, 5) || ')'; end if;
  return v_txt;
end $$;

-- 매출 분할 (Code.gs saleSplit_ — 행 기준)
create or replace function public.gm_sale_split(p_method text, p_amount numeric, p_card numeric, p_cash numeric, p_unpaid numeric)
returns jsonb
language plpgsql immutable as $$
declare v_card numeric := coalesce(p_card, 0); v_cash numeric := coalesce(p_cash, 0);
        v_unpaid numeric := coalesce(p_unpaid, 0); v_method text := coalesce(p_method, '');
begin
  if v_card = 0 and v_cash = 0 then
    if v_method = '카드' then v_card := coalesce(p_amount, 0);
    elsif v_method = '현금' then v_cash := coalesce(p_amount, 0);
    end if;
  end if;
  if v_unpaid = 0 and v_method = '미납' then v_unpaid := coalesce(p_amount, 0); end if;
  return jsonb_build_object('card', v_card, 'cash', v_cash, 'unpaid', v_unpaid);
end $$;

-- 매출 뷰 (Code.gs saleView_)
create or replace function public.gm_sale_view_json(r public.gm_sales) returns jsonb
language plpgsql stable set search_path = public, pg_temp as $$
declare sp jsonb;
begin
  sp := public.gm_sale_split(r.method, r.amount, r.card_amount, r.cash_amount, r.unpaid);
  return jsonb_build_object(
    'at', coalesce(r.at,''), 'date', coalesce(r.date,''), 'memberId', coalesce(r.member_id,''),
    'name', coalesce(r.member_name,''), 'product', coalesce(r.membership_name,''),
    'label', coalesce(r.membership_name,''), 'kind', coalesce(r.kind,''),
    'method', coalesce(r.method,''), 'amount', coalesce(r.amount,0),
    'discount', coalesce(r.discount,0), 'unpaid', coalesce(r.unpaid,0),
    'memo', coalesce(r.memo,''), 'teacher', coalesce(r.teacher,''),
    'period', coalesce(r.period,''),
    'canceled', (coalesce(r.cancel_at,'') <> ''), 'cancelAt', coalesce(r.cancel_at,''),
    'cancelMemo', coalesce(r.cancel_reason,''),
    '__row', r.id,
    'cardAmount', sp->'card', 'cashAmount', sp->'cash', 'unpaidAmount', sp->'unpaid',
    'complex', (coalesce(r.method,'') = '카드+현금'
                or (coalesce((sp->>'card')::numeric,0) > 0 and coalesce((sp->>'cash')::numeric,0) > 0))
  );
end $$;

-- 출석 뷰 (Code.gs attendanceView_)
create or replace function public.gm_attendance_view_json(r public.gm_attendance) returns jsonb
language sql stable set search_path = public, pg_temp as $$
  select jsonb_build_object(
    'at', coalesce(r.at,''), 'date', coalesce(r.date,''), 'memberId', coalesce(r.member_id,''),
    'name', coalesce(r.member_name,''), 'membershipId', coalesce(r.membership_id,''),
    'product', coalesce(r.membership_name,''), 'result', coalesce(r.result,''),
    'remain', coalesce(r.remain,0), 'locker', coalesce(r.locker,''), 'exitAt', coalesce(r.exit_at,''),
    'teacher', coalesce(r.teacher,''), 'plan', coalesce(r.reserved_time,''), 'memo', coalesce(r.memo,''),
    'row', r.id, 'key', coalesce(r.at,'') || '|' || coalesce(r.member_id,'')
  )
$$;

-- 회차 차감 수 (Code.gs syncDeductCount_ — 옛 [SYNC:…] 행 복구용)
create or replace function public.gm_sync_deduct_count(p_memo text) returns int
language plpgsql immutable as $$
declare s text := coalesce(p_memo,''); m text;
begin
  if position('[SYNC:' in s) = 0 then return 1; end if;
  m := (regexp_match(s, '([0-9]+)\s*타임'))[1];
  if m is not null and m::int > 0 then return m::int; end if;
  return 1;
end $$;

-- 회차 뷰 (Code.gs sessionView_)
create or replace function public.gm_session_view_json(r public.gm_attendance) returns jsonb
language plpgsql stable set search_path = public, pg_temp as $$
declare v_at text := coalesce(r.at,''); v_out text := coalesce(r.exit_at,'');
        v_res text := coalesce(r.result,''); v_counts boolean;
begin
  if length(v_out) > 8 then v_out := substr(v_out, 12, 5); end if;
  v_counts := v_res in ('정상','관리자출석','레슨예약','레슨','레슨출석','노쇼차감','당일취소차감');
  return jsonb_build_object(
    'row', r.id, 'no', 0, 'date', coalesce(r.date,''), 'at', v_at,
    'inTime', case when length(v_at) >= 16 then substr(v_at, 12, 5) else '' end,
    'outTime', v_out, 'result', v_res, 'remain', coalesce(r.remain,0),
    'product', coalesce(r.membership_name,''), 'teacher', coalesce(r.teacher,''),
    'plan', coalesce(r.reserved_time,''), 'memo', coalesce(r.memo,''),
    'counts', v_counts, 'slots', case when v_counts then public.gm_sync_deduct_count(r.memo) else 0 end
  );
end $$;

-- 수강권 이력 한 줄 (Code.gs logMsHistory_)
create or replace function public.gm_log_history(
  p_row public.gm_memberships, p_kind text, p_teacher text, p_period text,
  p_after text, p_amount numeric, p_memo text, p_detail text, p_date text default null
) returns boolean
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_today text := public.gm_today_s(); v_date text; v_after text;
begin
  if p_row.id is null then return false; end if;
  v_date := regexp_replace(coalesce(p_date, v_today), '[^0-9-]', '', 'g');
  if public.gm_to_date(v_date) is null then v_date := v_today; end if;
  v_after := case when coalesce(p_after,'') <> '' then p_after
                  when coalesce(p_row.start_date,'') <> '' then public.gm_dot_range(p_row.start_date, p_row.end_date)
                  else '' end;
  insert into public.gm_history(id, at, date, member_id, membership_id, membership_name, teacher, kind,
                                period, after_period, amount, memo, detail)
  values (public.gm_next_history_id(), v_date || ' ' || public.gm_time_s(), v_date,
          coalesce(p_row.member_id,''), p_row.id, coalesce(p_row.name,''),
          left(public.gm_trim(p_teacher), 40), coalesce(p_kind,''),
          coalesce(p_period,''), v_after, coalesce(p_amount,0),
          left(public.gm_trim(p_memo), 200), left(public.gm_trim(p_detail), 200));
  return true;
end $$;

create or replace function public.gm_append_member_memo(p_member_id text, p_text text) returns boolean
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_line text := regexp_replace(coalesce(p_text,''), '\s+$', '');
begin
  if v_line = '' then return false; end if;
  update public.gm_members set memo = public.gm_append_line(memo, v_line) where id = p_member_id;
  return found;
end $$;

-- 알림 기록 (Code.gs logAlert_) — 같은 날 같은 종류·수강권이면 한 번만
create or replace function public.gm_alert_log(p_kind text, p_member_id text, p_name text, p_membership_id text, p_text text)
returns boolean
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_today text := public.gm_today_s();
begin
  if exists (select 1 from public.gm_alerts
             where kind = p_kind and membership_id = coalesce(p_membership_id,'') and date = v_today) then
    return false;
  end if;
  insert into public.gm_alerts(id, at, date, kind, level, member_id, member_name, membership_id, text, read_yn, read_at)
  values (public.gm_next_alert_id(), public.gm_now_s(), v_today, p_kind, p_kind,
          coalesce(p_member_id,''), coalesce(p_name,''), coalesce(p_membership_id,''), p_text, '', '');
  return true;
end $$;

-- 만기·미납 알림 갱신 (Code.gs refreshAlerts_)
create or replace function public.gm_refresh_alerts() returns int
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_today date := public.gm_today();
  r record; v jsonb; v_status text; v_left int; v_made int := 0;
  v_nm text; v_sess boolean; v_remain numeric; v_total numeric; v_unpaid numeric;
  v_ms public.gm_memberships%rowtype; v_prod jsonb;
begin
  for r in select id from public.gm_memberships order by id loop
    select * into v_ms from public.gm_memberships where id = r.id;
    select to_jsonb(p) into v_prod from public.gm_products p where p.id = v_ms.product_id;
    select coalesce(name,'') into v_nm from public.gm_members where id = v_ms.member_id;
    v := public.gm_membership_view_json(v_ms, v_prod, v_today);
    v_status := v->>'status';
    if v_status in ('환불','연기') then continue; end if;
    v_left := (v->>'daysLeft')::int;
    v_sess := (v->>'sessionBased')::boolean;
    v_remain := coalesce((v->>'remain')::numeric, 0);
    v_total := coalesce((v->>'total')::numeric, 0);
    v_unpaid := coalesce((v->>'unpaid')::numeric, 0);
    if v_left is not null and v_left = 0 then
      if public.gm_alert_log('만기', v_ms.member_id, v_nm, v_ms.id, coalesce(v_ms.name,'') || ' 유효기간 마지막 날입니다. (' || v_ms.end_date || ')') then v_made := v_made + 1; end if;
    elsif v_left is not null and v_left > 0 and v_left <= 3 then
      if public.gm_alert_log('만기임박', v_ms.member_id, v_nm, v_ms.id, coalesce(v_ms.name,'') || ' 만기 D-' || v_left || ' (' || v_ms.end_date || ')') then v_made := v_made + 1; end if;
    elsif v_sess and v_remain > 0 and v_remain <= 2 then
      if public.gm_alert_log('만기임박', v_ms.member_id, v_nm, v_ms.id, coalesce(v_ms.name,'') || ' 잔여 ' || trim(to_char(v_remain, 'FM999999')) || '회 (총 ' || trim(to_char(v_total, 'FM999999')) || '회)') then v_made := v_made + 1; end if;
    end if;
    if v_unpaid > 0 then
      if public.gm_alert_log('미납', v_ms.member_id, v_nm, v_ms.id, coalesce(v_ms.name,'') || ' 미납 ' || trim(to_char(v_unpaid, 'FM999999')) || '원') then v_made := v_made + 1; end if;
    end if;
  end loop;
  return v_made;
end $$;

-- 회원의 사용 중 락커 번호 (Code.gs memberLockerNos_)
create or replace function public.gm_member_locker_nos(p_member_id text) returns int[]
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(array_agg(locker_no order by locker_no), '{}'::int[])
  from public.gm_locker_assign where member_id = p_member_id and status = '사용'
$$;

-- 홀딩 정책 (Code.gs holdPolicy_)
create or replace function public.gm_hold_policy(p_months int) returns jsonb
language sql immutable as $$
  select case when p_months >= 6 then jsonb_build_object('times',2,'days',15)
              when p_months >= 3 then jsonb_build_object('times',1,'days',15)
              else jsonb_build_object('times',1,'days',7) end
$$;

-- 사용한 홀딩 횟수 (Code.gs holdUsed_)
create or replace function public.gm_hold_used(p_row public.gm_memberships) returns int
language sql immutable as $$
  select case when coalesce(p_row.hold_days,0) <= 0 and coalesce(p_row.hold_start,'') = '' then 0
              when coalesce(p_row.hold_count,0) > 0 then p_row.hold_count else 1 end
$$;
-- ── 기본 데이터 (시트 초기값과 동일) ─────────────────────────────────────────

insert into public.gm_settings(key, value, descr) values
  ('아카데미명', '레이크프리미엄골프아카데미', '상단에 표시되는 이름'),
  ('연락처', '031-815-3788', '대표 전화'),
  ('상단락커요금', '10000', '상단 락커 월 요금'),
  ('하단락커요금', '15000', '하단 락커 월 요금'),
  ('환불위약금율', '10', '환불 시 위약금 %'),
  ('환불수수료율', '0', '환불 시 결제수수료 %'),
  ('일일기준가', '16500', '환불 계산 이용일수 단가'),
  ('재입실대기분', '10', '출석 후 재입실까지 대기(분)'),
  ('운영시간', '일~금 07:00~23:55 / 토 09:00~23:00', '회원 모바일 안내'),
  ('정기휴무', '매월 마지막 주', '휴무 안내'),
  ('관리자비밀번호', '1004', '관리자 비밀번호 4자리 (화면에 표시하지 않음)'),
  ('강사목록', '["최서인프로","이원프로","이운희프로","전설의인물"]', '담당강사 목록 (JSON 배열 · v10.3)')
on conflict (key) do nothing;

insert into public.gm_instructors(name, sort_order) values
  ('최서인프로', 0), ('이원프로', 1), ('이운희프로', 2), ('전설의인물', 3)
on conflict (name) do nothing;

insert into public.gm_products(id, cat_top, cat_sub, name, period_use, session_use, weekday_limit,
                              attend_start, attend_end, daily_limit, booking_use, active_yn, descr) values
  ('PRD01', 'LPGA', 'GDR', '레슨권',     'Y', 'Y', '', '',       '',       1, 'OT', '사용', '개인레슨 20분 단위'),
  ('PRD02', 'LPGA', 'GDR', '종일 이용권', 'Y', 'N', '', '07:00',  '23:00',  1, '',   '사용', '운영시간 종일 이용'),
  ('PRD03', 'LPGA', 'GDR', '주간 이용권', 'Y', 'N', '', '07:00',  '15:00',  1, '',   '사용', '출석 06:30~15:00 제한'),
  ('PRD04', 'LPGA', 'GDR', '쿠폰',       'Y', 'Y', '', '',       '',       1, 'OT', '사용', '1회·10회 이용 쿠폰')
on conflict (id) do nothing;

insert into public.gm_prices(id, product_id, name, months, total_count, pay_point, attend_point, cash, card) values
  ('PR001', 'PRD01', '레슨권 1개월 5회', 1, 5, 0, 0, 150000, 150000),
  ('PR002', 'PRD01', '레슨권 2개월 10회', 2, 10, 0, 0, 300000, 300000),
  ('PR003', 'PRD01', '레슨권 3개월 20회', 3, 20, 0, 0, 580000, 580000),
  ('PR004', 'PRD01', '레슨권 4개월 30회', 4, 30, 0, 0, 810000, 810000),
  ('PR005', 'PRD02', '종일 이용권 1개월', 1, 0, 0, 0, 220000, 220000),
  ('PR006', 'PRD02', '종일 이용권 3개월', 3, 0, 0, 0, 450000, 450000),
  ('PR007', 'PRD02', '종일 이용권 6개월', 6, 0, 0, 0, 690000, 690000),
  ('PR008', 'PRD02', '종일 이용권 12개월', 12, 0, 0, 0, 1150000, 1150000),
  ('PR009', 'PRD02', '종일 이용권 2개월+레슨15회', 2, 15, 0, 0, 550000, 550000),
  ('PR010', 'PRD02', '종일 이용권 4개월+레슨22회', 4, 22, 0, 0, 790000, 790000),
  ('PR011', 'PRD02', '종일 이용권 6개월+레슨10회', 6, 10, 0, 0, 790000, 790000),
  ('PR012', 'PRD02', '종일 이용권 8개월+락커무료', 8, 0, 0, 0, 790000, 790000),
  ('PR013', 'PRD02', '키즈 2개월+40분10회', 2, 10, 0, 0, 550000, 550000),
  ('PR014', 'PRD03', '주간 이용권 1개월', 1, 0, 0, 0, 200000, 200000),
  ('PR015', 'PRD03', '주간 이용권 3개월', 3, 0, 0, 0, 390000, 390000),
  ('PR016', 'PRD03', '주간 이용권 6개월', 6, 0, 0, 0, 550000, 550000),
  ('PR017', 'PRD03', '주간 이용권 12개월', 12, 0, 0, 0, 1000000, 1000000),
  ('PR018', 'PRD04', '쿠폰 1회 20분', 1, 1, 0, 0, 30000, 30000),
  ('PR019', 'PRD04', '쿠폰 1회 40분', 1, 1, 0, 0, 55000, 55000),
  ('PR020', 'PRD04', '쿠폰 스크린 9홀', 1, 1, 0, 0, 60000, 60000),
  ('PR021', 'PRD04', '쿠폰 이용권 10회', 1, 10, 0, 0, 180000, 180000),
  ('PR022', 'PRD04', '쿠폰 일일 이용권', 1, 1, 0, 0, 20000, 20000)
on conflict (id) do nothing;

-- 락커 228칸 (그룹·구역·층 확정 규칙: 상단 103 / 하단 125)
insert into public.gm_lockers(no, group_name, zone, floor, type, gubun, location)
select g.no,
  case when g.no <= 106 then '골프' when g.no <= 117 then '골프2' when g.no <= 123 then '골프3'
       when g.no <= 153 then '골프4' when g.no <= 160 then '골프5' when g.no <= 198 then '골프6'
       when g.no <= 224 then '골프7' else '골프8' end,
  case when g.no <= 106 then 'A' when g.no <= 117 then 'B' when g.no <= 123 then 'B-1'
       when g.no <= 153 then 'C' when g.no <= 160 then 'C-1' when g.no <= 198 then 'C'
       when g.no <= 224 then 'D' else 'E' end,
  public.gm_locker_floor(g.no), '락커 1', '통합',
  (case when g.no <= 106 then 'A' when g.no <= 117 then 'B' when g.no <= 123 then 'B-1'
        when g.no <= 153 then 'C' when g.no <= 160 then 'C-1' when g.no <= 198 then 'C'
        when g.no <= 224 then 'D' else 'E' end) || '구역'
from generate_series(1, 228) as g(no)
on conflict (no) do nothing;
-- ── 숫자 표기 도우미 (메시지용) ──────────────────────────────────────────────
create or replace function public.gm_fmt_num(n numeric) returns text
language sql immutable as $$
  select case when n is null then '0'
              when n = trunc(n) then trunc(n)::bigint::text
              else trim(to_char(n, 'FM999999999999.99')) end
$$;

create or replace function public.gm_fail(p_message text) returns jsonb
language sql immutable as $$ select jsonb_build_object('ok', false, 'message', coalesce(p_message,'')) $$;

create or replace function public.gm_lock() returns void
language sql security definer set search_path = public, pg_temp as $$
  select pg_advisory_xact_lock(910041)
$$;

-- ── 관리자: PIN 확인 ────────────────────────────────────────────────────────
create or replace function public.gm_check_pin(p_pin text) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select public.gm_pin_ok(p_pin)
$$;

-- ── 관리자: 화면용 원본 데이터 (getAdminData 의 원본 행 묶음) ─────────────────
--  · 만기·미납 알림을 먼저 갱신합니다(refreshAlerts_).
--  · 뷰(회원카드·수강권 상태 등)는 브라우저(app-core.js)에서 기존 규칙 그대로 계산합니다.
create or replace function public.gm_get_admin_data(p_pin text, p_month text default '')
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_today date := public.gm_today();
  v_today_s text := to_char(v_today, 'YYYY-MM-DD');
  v_mon text := coalesce(nullif(public.gm_trim(p_month), ''), to_char(v_today, 'YYYY-MM'));
begin
  if not public.gm_pin_ok(p_pin) then
    return jsonb_build_object('ok', false, 'message', '관리자 비밀번호가 올바르지 않습니다.');
  end if;
  perform public.gm_refresh_alerts();
  return jsonb_build_object(
    'ok', true,
    'today', v_today_s,
    'month', v_mon,
    'members', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from public.gm_members t), '[]'::jsonb),
    'memberships', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from public.gm_memberships t), '[]'::jsonb),
    'products', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from public.gm_products t), '[]'::jsonb),
    'prices', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from public.gm_prices t), '[]'::jsonb),
    'lockers', coalesce((select jsonb_agg(to_jsonb(t) order by t.no) from public.gm_lockers t), '[]'::jsonb),
    'locker_assign', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from public.gm_locker_assign t), '[]'::jsonb),
    'pending_lockers', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from public.gm_pending_lockers t), '[]'::jsonb),
    'attendance_top', coalesce((select jsonb_agg(to_jsonb(x)) from (
        select * from public.gm_attendance order by at desc, id asc limit 200) x), '[]'::jsonb),
    'lesson_rows', coalesce((select jsonb_agg(to_jsonb(x)) from (
        select * from public.gm_attendance
        where result in ('레슨예약','레슨') and left(date, 7) = v_mon
        order by date, id) x), '[]'::jsonb),
    'sales_month', coalesce((select jsonb_agg(to_jsonb(t)) from public.gm_sales t where left(date, 7) = v_mon), '[]'::jsonb),
    'sales_all_top', coalesce((select jsonb_agg(to_jsonb(x)) from (
        select * from public.gm_sales order by at desc, id asc limit 400) x), '[]'::jsonb),
    'cash_month', coalesce((select jsonb_agg(to_jsonb(t)) from public.gm_income_expense t where left(date, 7) = v_mon), '[]'::jsonb),
    'alerts_top', coalesce((select jsonb_agg(to_jsonb(x)) from (
        select * from public.gm_alerts order by at desc, id desc limit 200) x), '[]'::jsonb),
    'alert_unread', (select count(*) from public.gm_alerts where coalesce(read_yn,'') <> '확인'),
    'alert_total', (select count(*) from public.gm_alerts),
    'extend_top', coalesce((select jsonb_agg(to_jsonb(x)) from (
        select * from public.gm_extend_log order by at desc limit 20) x), '[]'::jsonb),
    'settings', public.gm_settings_json(),
    'teachers', public.gm_teachers()
  );
end $$;

-- ── 관리자: 엑셀(CSV) 백업용 전체 원본 ───────────────────────────────────────
create or replace function public.gm_export_all(p_pin text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.gm_pin_ok(p_pin) then
    return jsonb_build_object('ok', false, 'message', '관리자 비밀번호가 올바르지 않습니다.');
  end if;
  return jsonb_build_object(
    'ok', true,
    'today', public.gm_today_s(),
    'members', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from public.gm_members t), '[]'::jsonb),
    'memberships', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from public.gm_memberships t), '[]'::jsonb),
    'lockers', coalesce((select jsonb_agg(to_jsonb(t) order by t.no) from public.gm_lockers t), '[]'::jsonb),
    'locker_assign', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from public.gm_locker_assign t), '[]'::jsonb),
    'pending_lockers', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from public.gm_pending_lockers t), '[]'::jsonb),
    'attendance', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from public.gm_attendance t), '[]'::jsonb),
    'sales', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from public.gm_sales t), '[]'::jsonb),
    'cashbook', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from public.gm_income_expense t), '[]'::jsonb),
    'history', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from public.gm_history t), '[]'::jsonb),
    'alerts', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from public.gm_alerts t), '[]'::jsonb),
    'extend_log', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from public.gm_extend_log t), '[]'::jsonb),
    'products', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from public.gm_products t), '[]'::jsonb),
    'prices', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from public.gm_prices t), '[]'::jsonb),
    'settings', public.gm_settings_json(),
    'teachers', public.gm_teachers()
  );
end $$;

-- ── 관리자: 설정 저장 ────────────────────────────────────────────────────────
create or replace function public.gm_save_settings(p_pin text, p_patch jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare k text; n int := 0;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  for k in select jsonb_object_keys(coalesce(p_patch, '{}'::jsonb)) loop
    insert into public.gm_settings(key, value, descr)
    values (k, coalesce(p_patch->>k, ''), '')
    on conflict (key) do update set value = excluded.value;
    n := n + 1;
  end loop;
  return jsonb_build_object('ok', true, 'message', '설정 ' || n || '건을 저장했습니다.', 'settings', public.gm_settings_json());
end $$;

-- ── 관리자: 담당강사 ─────────────────────────────────────────────────────────
create or replace function public.gm_clean_teacher(p_v text) returns text
language sql immutable as $$
  select left(regexp_replace(public.gm_trim(public.gm_trim(p_v)), '\s+', ' ', 'g'), 20)
$$;

create or replace function public.gm_add_teacher(p_pin text, p_name text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare n text := regexp_replace(public.gm_clean_teacher(p_name), '\s+$', ''); list jsonb;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  if n = '' then return public.gm_fail('추가할 강사 이름을 입력해 주세요.'); end if;
  list := public.gm_teachers();
  if list ? n then return public.gm_fail('이미 등록된 강사입니다: ' || n); end if;
  list := list || jsonb_build_array(n);
  list := public.gm_save_teacher_list(list);
  return jsonb_build_object('ok', true, 'message', '강사 "' || n || '"님을 추가했습니다.', 'teachers', list, 'teacher', n);
end $$;

create or replace function public.gm_rename_teacher(p_pin text, p_old text, p_new text, p_sync boolean default true)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
#variable_conflict use_variable
declare v_from text := regexp_replace(public.gm_clean_teacher(p_old), '\s+$', '');
        v_to text := regexp_replace(public.gm_clean_teacher(p_new), '\s+$', '');
        list jsonb; v_idx int; v_do boolean := coalesce(p_sync, true);
        mc int := 0; sc int := 0; v_arr text[]; i int; found boolean := false;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  list := public.gm_teachers();
  for i in 0 .. jsonb_array_length(list) - 1 loop
    if list->>i = v_from then found := true; v_idx := i; end if;
  end loop;
  if not found then return public.gm_fail('강사 목록에 없는 이름입니다: ' || v_from); end if;
  if v_to = '' then return public.gm_fail('새 강사 이름을 입력해 주세요.'); end if;
  if v_to = v_from then return public.gm_fail('지금 이름과 같습니다.'); end if;
  if list ? v_to then return public.gm_fail('이미 같은 이름의 강사가 있습니다: ' || v_to); end if;
  select array_agg(case when gs.n = v_idx then v_to else list->>gs.n end order by gs.n) into v_arr
  from generate_series(0, jsonb_array_length(list) - 1) as gs(n);
  list := public.gm_save_teacher_list(to_jsonb(v_arr));
  if v_do then
    update public.gm_members set teacher = v_to where teacher = v_from;
    get diagnostics mc = row_count;
    update public.gm_sales set teacher = v_to where teacher = v_from;
    get diagnostics sc = row_count;
  end if;
  return jsonb_build_object(
    'ok', true,
    'message', '강사 이름을 "' || v_from || '" → "' || v_to || '"로 바꿨습니다.' ||
      case when v_do then ' (회원 ' || mc || '명 · 매출 ' || sc || '건도 함께 변경)' else ' (기존 기록의 이름은 그대로 두었습니다)' end,
    'teachers', list, 'memberCount', mc, 'salesCount', sc, 'synced', v_do);
end $$;

create or replace function public.gm_delete_teacher(p_pin text, p_name text, p_replace text default '')
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare n text := regexp_replace(public.gm_clean_teacher(p_name), '\s+$', '');
        repl text := regexp_replace(public.gm_clean_teacher(p_replace), '\s+$', '');
        list jsonb; v_arr text[]; i int; found boolean := false; mine int; moved int := 0; sales_n int := 0;
        v_line text;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  list := public.gm_teachers();
  for i in 0 .. jsonb_array_length(list) - 1 loop if list->>i = n then found := true; end if; end loop;
  if not found then return public.gm_fail('강사 목록에 없는 이름입니다: ' || n); end if;
  if jsonb_array_length(list) <= 1 then return public.gm_fail('강사는 최소 1명이 남아야 합니다.'); end if;
  select count(*) into mine from public.gm_members where teacher = n;
  if mine > 0 and repl = '' then
    return jsonb_build_object('ok', false, 'message', '담당 회원 ' || mine || '명이 있습니다. 대체 강사를 골라 주세요.',
                              'needReplace', true, 'memberCount', mine);
  end if;
  if repl <> '' and (repl = n or not (list ? repl)) then
    return jsonb_build_object('ok', false, 'message', '대체 강사를 목록에서 골라 주세요: ' || repl,
                              'needReplace', true, 'memberCount', mine);
  end if;
  select array_agg(val order by ord) into v_arr
  from jsonb_array_elements_text(list) with ordinality as t(val, ord) where val <> n;
  list := public.gm_save_teacher_list(to_jsonb(v_arr));
  v_line := '[일반] ' || public.gm_today_s() || ' 담당강사 ' || n || ' → ' || coalesce(nullif(repl,''), '없음') || ' (강사 삭제)';
  if mine > 0 then
    update public.gm_members set teacher = repl, memo = public.gm_append_line(memo, v_line) where teacher = n;
    get diagnostics moved = row_count;
  end if;
  select count(*) into sales_n from public.gm_sales where teacher = n;
  return jsonb_build_object('ok', true,
    'message', '강사 "' || n || '"님을 목록에서 삭제했습니다.' ||
      case when moved > 0 then ' 담당 회원 ' || moved || '명은 "' || repl || '"님으로 옮겼습니다.' else '' end ||
      case when sales_n > 0 then ' 지난 매출 기록 ' || sales_n || '건은 그대로 남아 있습니다.' else '' end,
    'teachers', list, 'memberCount', moved, 'salesCount', sales_n);
end $$;

create or replace function public.gm_set_member_teacher(p_pin text, p_id text, p_teacher text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare t text := regexp_replace(public.gm_clean_teacher(p_teacher), '\s+$', '');
        list jsonb;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  list := public.gm_teachers();
  if t = '' then return public.gm_fail('담당강사를 골라 주세요.'); end if;
  if not (list ? t) then return public.gm_fail('강사 목록에 없는 이름입니다: ' || t); end if;
  update public.gm_members set teacher = t where id = p_id;
  if not found then return public.gm_fail('회원을 찾을 수 없습니다.'); end if;
  return jsonb_build_object('ok', true, 'message', '담당강사를 "' || t || '"님으로 바꿨습니다.', 'teacher', t, 'teachers', list);
end $$;

create or replace function public.gm_assign_teacher(p_pin text, p_teacher text, p_ids jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare t text := regexp_replace(public.gm_clean_teacher(p_teacher), '\s+$', '');
        list jsonb; ids text[]; n int := 0;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  list := public.gm_teachers();
  if t = '' then return public.gm_fail('바꿀 담당강사를 골라 주세요.'); end if;
  if not (list ? t) then return public.gm_fail('강사 목록에 없는 이름입니다: ' || t); end if;
  select coalesce(array_agg(v), '{}') into ids from jsonb_array_elements_text(coalesce(p_ids, '[]'::jsonb)) as v;
  if array_length(ids, 1) is null then return public.gm_fail('담당강사를 바꿀 회원을 골라 주세요.'); end if;
  update public.gm_members set teacher = t where id = any(ids) and teacher <> t;
  get diagnostics n = row_count;
  return jsonb_build_object('ok', true,
    'message', case when n > 0 then '회원 ' || n || '명의 담당강사를 "' || t || '"님으로 바꿨습니다.' else '이미 "' || t || '"님 담당인 회원입니다.' end,
    'count', n, 'teachers', list);
end $$;

-- ── 관리자: 상품·가격행 ──────────────────────────────────────────────────────
create or replace function public.gm_save_product(p_pin text, p_payload jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_name text := public.gm_trim(p_payload->>'name');
        cur public.gm_products%rowtype; v_is_new boolean := true; v_id text;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  if v_name = '' then return public.gm_fail('상품명을 입력해 주세요.'); end if;
  if coalesce(p_payload->>'id','') <> '' then
    select * into cur from public.gm_products where id = p_payload->>'id';
    if not found then return public.gm_fail('수정할 상품을 찾을 수 없습니다.'); end if;
    v_is_new := false;
  end if;
  if v_is_new then
    v_id := public.gm_next_product_id();
    insert into public.gm_products(id, cat_top, cat_sub, name, period_use, session_use, weekday_limit,
      attend_start, attend_end, daily_limit, booking_use, active_yn, descr)
    values (v_id, 'LPGA', 'GDR', v_name, 'Y', 'N', '', '', '', 1, '', '사용', '');
  end if;
  update public.gm_products set
    cat_top = coalesce(nullif(p_payload->>'top',''), nullif(cat_top,''), 'LPGA'),
    cat_sub = coalesce(nullif(p_payload->>'sub',''), nullif(cat_sub,''), 'GDR'),
    name = v_name,
    period_use = case when (p_payload->'periodUse') = 'false'::jsonb then 'N' else 'Y' end,
    session_use = case when coalesce((p_payload->>'sessionUse')::boolean, false) then 'Y' else 'N' end,
    weekday_limit = case when p_payload ? 'weekdayLimit' then coalesce(p_payload->>'weekdayLimit','') else weekday_limit end,
    attend_start = case when p_payload ? 'windowStart' then coalesce(p_payload->>'windowStart','') else attend_start end,
    attend_end = case when p_payload ? 'windowEnd' then coalesce(p_payload->>'windowEnd','') else attend_end end,
    daily_limit = case when p_payload ? 'dailyLimit' then coalesce(nullif(round(public.gm_num(p_payload->>'dailyLimit'))::int,0),1)
                       else coalesce(nullif(daily_limit,0),1) end,
    booking_use = case when p_payload ? 'reserveUse' then coalesce(p_payload->>'reserveUse','') else booking_use end,
    descr = case when p_payload ? 'desc' then coalesce(p_payload->>'desc','') else descr end,
    active_yn = case when p_payload ? 'active' then (case when coalesce((p_payload->>'active')::boolean,false) then '사용' else '미사용' end) else active_yn end
  where id = case when v_is_new then v_id else cur.id end;
  return jsonb_build_object('ok', true,
    'message', case when v_is_new then '상품을 추가했습니다.' else '상품을 수정했습니다.' end,
    'productId', case when v_is_new then v_id else cur.id end);
end $$;

create or replace function public.gm_save_price_row(p_pin text, p_payload jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare cur public.gm_prices%rowtype; v_is_new boolean := true; v_id text; v_prod public.gm_products%rowtype;
        v_product_id text; v_price numeric; v_months int; v_name text;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  if coalesce(p_payload->>'id','') <> '' then
    select * into cur from public.gm_prices where id = p_payload->>'id';
    if found then v_is_new := false; end if;
  end if;
  v_product_id := coalesce(nullif(p_payload->>'productId',''), case when not v_is_new then cur.product_id else '' end);
  select * into v_prod from public.gm_products where id = v_product_id;
  if not found then return public.gm_fail('상품을 먼저 선택해 주세요.'); end if;
  v_price := public.gm_num(p_payload->>'cash');
  if v_price <= 0 then return public.gm_fail('금액을 입력해 주세요.'); end if;
  v_months := coalesce(nullif(round(public.gm_num(p_payload->>'months'))::int, 0), 1);
  v_name := coalesce(nullif(p_payload->>'name',''), case when not v_is_new then nullif(cur.name,'') else null end,
                    coalesce(v_prod.name,'') || ' ' || v_months || '개월');
  if v_is_new then
    v_id := public.gm_next_price_id();
    insert into public.gm_prices(id, product_id, name, months, total_count, pay_point, attend_point, cash, card)
    values (v_id, v_product_id, v_name, v_months, round(public.gm_num(p_payload->>'sessions'))::int,
            public.gm_num(p_payload->>'point'), public.gm_num(p_payload->>'attPoint'), v_price,
            coalesce(nullif(public.gm_num(p_payload->>'card'),0), v_price));
  else
    v_id := cur.id;
    update public.gm_prices set
      product_id = v_product_id, name = v_name, months = v_months,
      total_count = round(public.gm_num(p_payload->>'sessions'))::int,
      pay_point = public.gm_num(p_payload->>'point'),
      attend_point = public.gm_num(p_payload->>'attPoint'),
      cash = v_price,
      card = coalesce(nullif(public.gm_num(p_payload->>'card'),0), v_price)
    where id = v_id;
  end if;
  return jsonb_build_object('ok', true,
    'message', case when v_is_new then '가격행을 추가했습니다.' else '가격행을 수정했습니다.' end,
    'priceId', v_id);
end $$;

create or replace function public.gm_set_product_active(p_pin text, p_id text, p_active boolean)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare p public.gm_products%rowtype;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  select * into p from public.gm_products where id = p_id;
  if not found then return public.gm_fail('상품을 찾을 수 없습니다.'); end if;
  update public.gm_products set active_yn = case when coalesce(p_active,false) then '사용' else '미사용' end where id = p_id;
  return jsonb_build_object('ok', true,
    'message', coalesce(p.name,'') || ' 상품을 ' || case when coalesce(p_active,false) then '판매' else '판매 중지' end || '로 바꿨습니다.');
end $$;

-- v10.24 상품·가격행 삭제 (관리자 비밀번호 확인) — gm_* 테이블에는 외래키가 없고 수강권·매출은
-- 이름·금액·기간을 자기 행에 보관하므로, 참조 중인 가격행/상품을 지워도 이미 등록된 수강권·매출 기록은 그대로 남습니다.
create or replace function public.gm_delete_price_row(p_pin text, p_id text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare cur public.gm_prices%rowtype; v_ms int := 0; v_sales int := 0;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  select * into cur from public.gm_prices where id = coalesce(p_id, '');
  if not found then return public.gm_fail('삭제할 가격행을 찾을 수 없습니다.'); end if;
  select count(*) into v_ms from public.gm_memberships where price_id = cur.id;
  select count(*) into v_sales from public.gm_sales where membership_name = cur.name and date >= '1900-01-01';
  delete from public.gm_prices where id = cur.id;
  return jsonb_build_object('ok', true,
    'message', '가격행 「' || coalesce(cur.name,'') || '」을(를) 삭제했습니다.',
    'deletedId', cur.id, 'usedMemberships', v_ms);
end $$;

create or replace function public.gm_delete_product(p_pin text, p_id text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare cur public.gm_products%rowtype; v_prices int := 0; v_ms int := 0;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  select * into cur from public.gm_products where id = coalesce(p_id, '');
  if not found then return public.gm_fail('삭제할 상품을 찾을 수 없습니다.'); end if;
  select count(*) into v_ms from public.gm_memberships where product_id = cur.id;
  delete from public.gm_prices where product_id = cur.id;
  get diagnostics v_prices = row_count;
  delete from public.gm_products where id = cur.id;
  return jsonb_build_object('ok', true,
    'message', '상품 「' || coalesce(cur.name,'') || '」과(와) 가격행 ' || v_prices || '개를 삭제했습니다.',
    'deletedId', cur.id, 'deletedPrices', v_prices, 'usedMemberships', v_ms);
end $$;

-- ── 관리자: 수입지출 ─────────────────────────────────────────────────────────
create or replace function public.gm_add_cash_entry(p_pin text, p_payload jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_item text := public.gm_trim(p_payload->>'item'); v_amount numeric := public.gm_num(p_payload->>'amount');
        v_date text; v_kind text; v_method text;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  if v_item = '' then return public.gm_fail('항목을 입력해 주세요.'); end if;
  if v_amount <= 0 then return public.gm_fail('금액을 입력해 주세요.'); end if;
  v_date := coalesce(nullif(p_payload->>'date',''), public.gm_today_s());
  if public.gm_to_date(v_date) is null then v_date := public.gm_today_s(); end if;
  v_kind := case when p_payload->>'kind' = '수입' then '수입' else '지출' end;
  v_method := coalesce(nullif(p_payload->>'method',''), '현금');
  insert into public.gm_income_expense(at, date, kind, item, amount, method, memo)
  values (v_date || ' ' || public.gm_time_s(), v_date, v_kind, v_item, v_amount, v_method, coalesce(p_payload->>'memo',''));
  return jsonb_build_object('ok', true, 'message', v_item || ' ' || public.gm_fmt_num(v_amount) || '원을 기록했습니다.');
end $$;
-- ── 결제 계획 (Code.gs payPlan_ · applyDiscount_ · allocatePay_ · payPlanFor_) ──
create or replace function public.gm_pay_plan(p_method text, p_amount numeric, p_card numeric, p_cash numeric)
returns jsonb
language plpgsql immutable as $$
declare total numeric := coalesce(p_amount, 0);
        m text := public.gm_trim(p_method);
        card numeric; cash numeric; rest numeric;
begin
  if m not in ('현금','카드','미납','카드+현금') then m := '카드'; end if;
  if m = '카드+현금' then
    card := coalesce(p_card, 0); cash := coalesce(p_cash, 0);
    if card < 0 or cash < 0 then return public.gm_fail('카드·현금 금액은 0원보다 작을 수 없습니다.'); end if;
    if card = 0 and cash = 0 then return public.gm_fail('카드 금액과 현금 금액을 입력해 주세요.'); end if;
    if card + cash > total then
      return public.gm_fail('카드+현금 합계 ' || public.gm_fmt_num(card + cash) || '원이 결제 금액 ' || public.gm_fmt_num(total) || '원보다 큽니다.');
    end if;
    rest := total - card - cash;
    return jsonb_build_object('ok', true,
      'method', case when card > 0 and cash > 0 then '카드+현금' when card > 0 then '카드' else '현금' end,
      'card', card, 'cash', cash, 'unpaid', rest, 'total', total);
  end if;
  if m = '미납' then return jsonb_build_object('ok', true, 'method','미납','card',0,'cash',0,'unpaid',total,'total',total); end if;
  if m = '현금' then return jsonb_build_object('ok', true, 'method','현금','card',0,'cash',total,'unpaid',0,'total',total); end if;
  return jsonb_build_object('ok', true, 'method','카드','card',total,'cash',0,'unpaid',0,'total',total);
end $$;

create or replace function public.gm_pay_plan_for(p_amounts numeric[], p_payload jsonb)
returns jsonb
language plpgsql immutable as $$
declare sum_ numeric := 0; i int; disc numeric; plan jsonb;
        left_disc numeric; left_card numeric; left_cash numeric;
        items jsonb := '[]'::jsonb; splits jsonb := '[]'::jsonb;
        a numeric; dc numeric; card numeric; cash numeric;
begin
  if p_amounts is null then p_amounts := '{}'::numeric[]; end if;
  for i in 1 .. coalesce(array_length(p_amounts, 1), 0) loop sum_ := sum_ + coalesce(p_amounts[i], 0); end loop;
  disc := greatest(0, public.gm_num(coalesce(p_payload->>'discount', '0')));
  if disc > sum_ then return public.gm_fail('할인액이 결제 금액보다 큽니다.'); end if;
  plan := public.gm_pay_plan(coalesce(p_payload->>'paymentMethod', ''), sum_ - disc,
                             public.gm_num(coalesce(p_payload->>'cardAmount', '0')),
                             public.gm_num(coalesce(p_payload->>'cashAmount', '0')));
  if not coalesce((plan->>'ok')::boolean, false) then return plan; end if;
  left_disc := disc;
  for i in 1 .. coalesce(array_length(p_amounts, 1), 0) loop
    a := coalesce(p_amounts[i], 0);
    dc := least(a, left_disc);
    left_disc := left_disc - dc;
    items := items || jsonb_build_array(jsonb_build_object('amount', a - dc, 'discount', dc));
  end loop;
  left_card := coalesce((plan->>'card')::numeric, 0);
  left_cash := coalesce((plan->>'cash')::numeric, 0);
  for i in 1 .. jsonb_array_length(items) loop
    a := (items->(i-1)->>'amount')::numeric;
    card := least(a, left_card); left_card := left_card - card;
    cash := least(a - card, left_cash); left_cash := left_cash - cash;
    splits := splits || jsonb_build_array(jsonb_build_object('card', card, 'cash', cash, 'unpaid', a - card - cash));
  end loop;
  return plan || jsonb_build_object('items', items, 'splits', splits, 'discount', disc, 'sum', sum_);
end $$;

-- 매출 한 줄 추가 (Code.gs addSale_)
create or replace function public.gm_add_sale(
  p_member_id text, p_name text, p_ms_name text, p_kind text, p_method text,
  p_amount numeric, p_discount numeric, p_unpaid numeric, p_memo text,
  p_pay_date text, p_teacher text, p_card numeric, p_cash numeric
) returns bigint
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_today text := public.gm_today_s();
        v_day text := regexp_replace(coalesce(p_pay_date,''), '[^0-9-]', '', 'g');
        v_id bigint;
begin
  if public.gm_to_date(v_day) is null then v_day := v_today; end if;
  if v_day > v_today then v_day := v_today; end if;
  insert into public.gm_sales(at, date, member_id, member_name, membership_name, kind, method,
                              amount, discount, unpaid, memo, teacher, cancel_at, cancel_reason, card_amount, cash_amount)
  values (v_day || ' ' || public.gm_time_s(), v_day, coalesce(p_member_id,''), coalesce(p_name,''),
          coalesce(p_ms_name,''), coalesce(p_kind,''), coalesce(p_method,''), coalesce(p_amount,0),
          coalesce(p_discount,0), coalesce(p_unpaid,0), coalesce(p_memo,''), coalesce(p_teacher,''),
          '', '', coalesce(p_card,0), coalesce(p_cash,0))
  returning id into v_id;
  return v_id;
end $$;

-- ── 락커 배정 한 줄 (Code.gs assignLockerRow_) ───────────────────────────────
drop function if exists public.gm_assign_locker_row(text, text, text, text, text);
drop function if exists public.gm_assign_locker_row(text, text, text, text, text, text);
create or replace function public.gm_assign_locker_row(p_locker_no text, p_member_id text, p_months text, p_memo text, p_pin text, p_start_date text default null, p_end_date text default null)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_today text := public.gm_today_s();
  v_no int := round(public.gm_num(p_locker_no))::int;
  m public.gm_members%rowtype;
  v_settings jsonb; l public.gm_lockers%rowtype;
  cur public.gm_locker_assign%rowtype; v_cur_found boolean := false;
  v_name text; v_floor text; v_rate numeric; v_mine int[]; v_mine_n int;
  v_month_count int; v_end text; v_amount numeric; v_slot int; v_start text; v_row_id text;
  v_memo text; v_pin text; v_ms_name text; v_start_req text; v_end_req text;
  v_is_extend boolean := false; v_renew_start text; v_period_start text;
begin
  if v_no = 0 then return public.gm_fail('락커 번호를 선택해 주세요.'); end if;
  select * into m from public.gm_members where id = p_member_id;
  if not found then return public.gm_fail('배정할 회원을 찾을 수 없습니다.'); end if;
  v_settings := public.gm_settings_json();
  select * into l from public.gm_lockers where no = v_no;
  if not found then return public.gm_fail('없는 락커 번호입니다.'); end if;
  v_floor := coalesce(nullif(public.gm_locker_floor(v_no), ''), coalesce(nullif(l.floor, ''), '상단'));
  v_rate := public.gm_locker_rate(v_floor, v_settings);
  select * into cur from public.gm_locker_assign where locker_no = v_no and status = '사용' order by id limit 1;
  v_cur_found := found;
  if v_cur_found and coalesce(cur.member_id, '') <> '' and cur.member_id <> p_member_id then
    select name into v_name from public.gm_members where id = cur.member_id;
    return public.gm_fail(v_no || '번 락커는 ' || coalesce(v_name, '') || ' 회원이 사용 중입니다.');
  end if;
  v_mine := public.gm_member_locker_nos(p_member_id);
  v_mine_n := coalesce(array_length(v_mine, 1), 0);
  if (not v_cur_found or coalesce(cur.member_id, '') = '') and v_mine_n >= 3 then
    return public.gm_fail('락커는 한 회원당 3칸까지입니다.');
  end if;
  v_month_count := coalesce(nullif(round(public.gm_num(p_months))::int, 0), 1);
  v_start_req := public.gm_valid_ymd(coalesce(p_start_date, ''));
  v_end_req := '';
  if coalesce(public.gm_trim(p_end_date), '') <> '' then
    v_end_req := public.gm_valid_ymd(p_end_date);
    if v_end_req = '' then return public.gm_fail('종료일을 정확히 입력해 주세요.'); end if;
  end if;
  v_is_extend := v_cur_found and coalesce(cur.member_id, '') <> '' and cur.member_id = p_member_id;
  if v_is_extend then
    -- v10.32 락커 연장(같은 회원·같은 락커): 최초 시작일(start_date)은 유지하고 end_date만 새 종료일로 바꿉니다.
    --   · 이번 연장 시작일 = p_start_date(지정) 또는 기존 종료일 다음 날(이미 만료됐어도 오늘로 점프하지 않음)
    --   · 새 종료일 = p_end_date(수동 지정) 또는 연장 시작일 + 개월×30 − 1일
    v_start := coalesce(nullif(cur.start_date, ''), v_today);
    v_renew_start := case when v_start_req <> '' then v_start_req
                          else public.gm_add_days(coalesce(nullif(cur.end_date, ''), v_today), 1) end;
    v_end := case when v_end_req <> '' then v_end_req
                  else public.gm_add_days(v_renew_start, v_month_count * 30 - 1) end;
    if v_end < v_renew_start then
      return public.gm_fail('새 종료일(' || v_end || ')은 연장 시작일(' || v_renew_start || ')보다 먼저일 수 없습니다.');
    end if;
    v_period_start := v_renew_start;
  elsif v_start_req <> '' then
    -- 빈 락커/새 배정에 시작일을 명시한 경우(락커 후지정 결제 기간 등): 그 날부터 기간을 잡습니다.
    v_start := v_start_req;
    v_end := case when v_end_req <> '' then v_end_req
                  else public.gm_add_days(v_start, v_month_count * 30 - 1) end;
    if v_end < v_start then
      return public.gm_fail('종료일(' || v_end || ')은 시작일(' || v_start || ')보다 먼저일 수 없습니다.');
    end if;
    v_period_start := v_start;
  else
    v_start := v_today;
    v_end := case when v_end_req <> '' then v_end_req
                  else public.gm_add_days(v_today, v_month_count * 30 - 1) end;
    if v_end < v_start then
      return public.gm_fail('종료일(' || v_end || ')은 시작일(' || v_start || ')보다 먼저일 수 없습니다.');
    end if;
    v_period_start := v_start;
  end if;
  v_amount := v_rate * v_month_count;
  v_slot := case when v_cur_found then cur.slot else v_mine_n + 1 end;
  v_memo := case when p_memo is null then coalesce(case when v_cur_found then cur.memo else '' end, '') else p_memo end;
  v_pin := case when p_pin is null then coalesce(case when v_cur_found then cur.pin else '' end, '') else p_pin end;
  if v_cur_found then
    update public.gm_locker_assign
       set locker_no = v_no, member_id = p_member_id, slot = v_slot, start_date = v_start,
           end_date = v_end, memo = v_memo, pin = v_pin, status = '사용'
     where id = cur.id;
    v_row_id := cur.id;
  else
    v_row_id := public.gm_next_la_id();
    insert into public.gm_locker_assign(id, locker_no, member_id, slot, start_date, end_date, memo, pin, status, return_date)
    values (v_row_id, v_no, p_member_id, v_slot, v_start, v_end, v_memo, v_pin, '사용', '');
  end if;
  v_ms_name := '락커 ' || coalesce(l.group_name, '') || ' ' || v_floor || ' ' || v_month_count || '개월';
  return jsonb_build_object('ok', true, 'no', v_no, 'memberId', p_member_id, 'name', coalesce(m.name, ''),
    'group', coalesce(l.group_name, ''), 'floor', v_floor, 'months', v_month_count, 'rate', v_rate,
    'amount', v_amount, 'end', v_end, 'start', v_start, 'periodStart', v_period_start,
    'renewStart', v_renew_start, 'isExtend', v_is_extend, 'msName', v_ms_name, 'assignId', v_row_id);
end $$;

-- ── 관리자: 락커 배정(+결제) (Code.gs assignLocker) ──────────────────────────
--  · p_pending_id 를 주면 락커 후지정 결제 건을 사용해 추가결제 0원으로 번호만 배정합니다.
drop function if exists public.gm_assign_locker(text, text, text, text, text, text, jsonb, text);
drop function if exists public.gm_assign_locker(text, text, text, text, text, text, jsonb, text, text);
create or replace function public.gm_assign_locker(
  p_pin text, p_locker_no text, p_member_id text, p_months text, p_memo text default null, p_locker_pin text default null, p_pay jsonb default '{}'::jsonb, p_pending_id text default null, p_start_date text default null, p_end_date text default null
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare info jsonb; plan jsonb; pay jsonb := coalesce(p_pay, '{}'::jsonb);
        amt numeric; disc numeric; unpaid numeric; card numeric; cash numeric; method text;
        pend public.gm_pending_lockers%rowtype; v_use_pend boolean := false;
        v_eff_start text; v_eff_end text; v_sale_id bigint;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  if coalesce(public.gm_trim(p_pending_id), '') <> '' then
    select * into pend from public.gm_pending_lockers where id = public.gm_trim(p_pending_id);
    if not found then return public.gm_fail('후지정 결제 건을 찾을 수 없습니다.'); end if;
    if coalesce(pend.member_id, '') <> coalesce(p_member_id, '') then
      return public.gm_fail('이 후지정 결제 건은 다른 회원의 것입니다.');
    end if;
    if coalesce(pend.status, '') <> '배정대기' then
      return public.gm_fail(case when pend.status = '배정완료' then '이미 번호가 배정된 후지정 결제 건입니다.'
                                 when pend.status = '취소' then '취소된 후지정 결제 건입니다.'
                                 else '후지정 결제 건이 배정대기 상태가 아닙니다.' end);
    end if;
    p_months := coalesce(nullif(pend.months, 0), 1)::text;
    -- v10.28 락커 후지정 기간: 결제 때 저장한 시작일·종료일을 그대로 사용 (p_start_date 를 주면 그 시작일로 다시 계산)
    v_eff_start := public.gm_valid_ymd(coalesce(nullif(p_start_date, ''), nullif(pend.start_date, ''), ''));
    v_eff_end := public.gm_valid_ymd(coalesce(pend.end_date, ''));
    if v_eff_start = '' then v_eff_end := '';
    elsif coalesce(p_start_date, '') <> '' or v_eff_end = '' then
      v_eff_end := public.gm_add_days(v_eff_start, coalesce(nullif(pend.months, 0), 1) * 30 - 1);
    end if;
    v_use_pend := true;
  end if;
  if not v_use_pend then
    -- v10.32 일반 배정·연장에도 p_start_date(이번 연장 시작일)를 그대로 넘깁니다.
    v_eff_start := public.gm_valid_ymd(coalesce(p_start_date, ''));
  end if;
  info := public.gm_assign_locker_row(p_locker_no, p_member_id, p_months, p_memo, p_locker_pin, nullif(v_eff_start, ''),
                                      case when v_use_pend then null else nullif(public.gm_trim(coalesce(p_end_date, '')), '') end);
  if not coalesce((info->>'ok')::boolean, false) then return info; end if;
  if v_use_pend then
    if v_eff_start = '' then v_eff_start := coalesce(nullif(info->>'periodStart', ''), info->>'start', ''); end if;
    if v_eff_end = '' then v_eff_end := coalesce(info->>'end', ''); end if;
    if v_eff_end <> '' and coalesce(info->>'end', '') <> v_eff_end then
      update public.gm_locker_assign set end_date = v_eff_end where id = info->>'assignId';
      info := jsonb_set(info, '{end}', to_jsonb(v_eff_end));
    end if;
    update public.gm_pending_lockers
       set status = '배정완료', assigned_locker_no = (info->>'no')::int, assigned_at = public.gm_now_s(),
           start_date = case when v_eff_start <> '' then v_eff_start else start_date end,
           end_date = case when v_eff_end <> '' then v_eff_end else end_date end,
           memo = public.gm_append_line(pend.memo, '[번호배정] ' || public.gm_today_s() || ' ' || (info->>'no') || '번 락커')
     where id = pend.id;
    update public.gm_sales
       set memo = case when coalesce(memo, '') = '' then '락커 후지정 → ' || (info->>'no') || '번 배정'
                       else memo || ' → ' || (info->>'no') || '번 배정' end,
           period = public.gm_dot_range(v_eff_start, v_eff_end),
           membership_name = coalesce(nullif(info->>'msName', ''), membership_name)
     where id = pend.sale_id;
    perform public.gm_append_member_memo(p_member_id,
      '[일반] ' || public.gm_today_s() || ' 락커 후지정 → ' || (info->>'no') || '번 락커 배정 (추가결제 0원, ' || (info->>'end') || '까지)');
    return jsonb_build_object('ok', true,
      'message', (info->>'no') || '번 락커를 ' || (info->>'name') || ' 회원에게 배정했습니다. (~' || (info->>'end') || ') · 후지정 결제 사용 (추가결제 0원)',
      'lockerNo', (info->>'no')::int, 'end', info->>'end', 'amount', 0, 'method', '후지정',
      'cardAmount', 0, 'cashAmount', 0, 'unpaid', 0, 'pendingId', pend.id, 'usedPending', true);
  end if;
  plan := public.gm_pay_plan_for(array[(info->>'amount')::numeric], pay);
  if not coalesce((plan->>'ok')::boolean, false) then
    raise exception using errcode = 'P0001', message = '__ROLLBACK__';
  end if;
  amt := (plan->'items'->0->>'amount')::numeric;
  disc := (plan->'items'->0->>'discount')::numeric;
  unpaid := (plan->'splits'->0->>'unpaid')::numeric;
  card := (plan->'splits'->0->>'card')::numeric;
  cash := (plan->'splits'->0->>'cash')::numeric;
  method := plan->>'method';
  v_sale_id := public.gm_add_sale(p_member_id, info->>'name', info->>'msName', '락커', method,
    amt, disc, unpaid, (info->>'no') || '번 락커', pay->>'payDate', coalesce(pay->>'teacher', ''), card, cash);
  update public.gm_sales set period = public.gm_dot_range(coalesce(nullif(info->>'periodStart', ''), info->>'start'), info->>'end') where id = v_sale_id;
  return jsonb_build_object('ok', true,
    'message', (info->>'no') || '번 락커를 ' || (info->>'name') || ' 회원에게 배정했습니다. (~' || (info->>'end') || ')',
    'lockerNo', (info->>'no')::int, 'end', info->>'end', 'start', coalesce(nullif(info->>'periodStart', ''), info->>'start'),
    'periodStart', coalesce(nullif(info->>'periodStart', ''), info->>'start'), 'isExtend', coalesce((info->>'isExtend')::boolean, false),
    'amount', amt, 'method', method,
    'cardAmount', card, 'cashAmount', cash, 'unpaid', unpaid);
exception when sqlstate 'P0001' then
  return plan;
end $$;

-- ── 관리자: 락커 변경 (Code.gs changeLocker) ─────────────────────────────────
create or replace function public.gm_change_locker(p_pin text, p_from text, p_to text, p_memo text, p_locker_pin text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_from int := round(public.gm_num(p_from))::int; v_to int := round(public.gm_num(p_to))::int;
        v_today text := public.gm_today_s();
        cur public.gm_locker_assign%rowtype;
        tgt public.gm_lockers%rowtype; tgt_assign public.gm_locker_assign%rowtype; tgt_found boolean;
        m public.gm_members%rowtype; v_name text; v_keep_memo text; v_keep_pin text; v_new_id text;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  if v_from = 0 or v_to = 0 then return public.gm_fail('바꿀 락커 번호를 선택해 주세요.'); end if;
  if v_from = v_to then return public.gm_fail('지금 쓰는 락커와 같은 번호입니다.'); end if;
  select * into cur from public.gm_locker_assign where locker_no = v_from and status = '사용' order by id desc limit 1;
  if not found then return public.gm_fail(v_from || '번은 사용 중인 락커가 아닙니다.'); end if;
  if coalesce(cur.member_id, '') = '' then return public.gm_fail(v_from || '번 락커에 회원이 없습니다.'); end if;
  select * into tgt from public.gm_lockers where no = v_to;
  if not found then return public.gm_fail('없는 락커 번호입니다.'); end if;
  select * into tgt_assign from public.gm_locker_assign where locker_no = v_to and status = '사용' order by id limit 1;
  tgt_found := found;
  if tgt_found and coalesce(tgt_assign.member_id, '') <> '' and tgt_assign.member_id <> cur.member_id then
    select name into v_name from public.gm_members where id = tgt_assign.member_id;
    return public.gm_fail(v_to || '번 락커는 ' || coalesce(v_name, '') || ' 회원이 사용 중입니다. 빈 락커를 골라 주세요.');
  end if;
  if tgt_found and tgt_assign.member_id = cur.member_id then
    return public.gm_fail('이미 ' || v_to || '번 락커를 함께 쓰고 있습니다.');
  end if;
  select * into m from public.gm_members where id = cur.member_id;
  v_name := case when found then coalesce(m.name, '') else '' end;
  v_keep_memo := case when p_memo is null or public.gm_trim(p_memo) = '' then coalesce(cur.memo, '') else p_memo end;
  v_keep_pin := case when p_locker_pin is null or p_locker_pin = '' then coalesce(cur.pin, '') else p_locker_pin end;
  if tgt_found then
    -- 상대 락커에 같은 회원의 기존 배정이 있으면 그 줄을 갱신합니다 (JS 는 항상 새 줄을 넣지만,
    -- 한 회원이 같은 락커를 중복 배정받지 않도록 기존 줄을 이어서 씁니다).
    update public.gm_locker_assign
       set locker_no = v_to, slot = coalesce(nullif(cur.slot,0),1), start_date = cur.start_date, end_date = cur.end_date,
           memo = v_keep_memo, pin = v_keep_pin, status = '사용', return_date = ''
     where id = tgt_assign.id;
  else
    v_new_id := public.gm_next_la_id();
    insert into public.gm_locker_assign(id, locker_no, member_id, slot, start_date, end_date, memo, pin, status, return_date)
    values (v_new_id, v_to, cur.member_id, coalesce(nullif(cur.slot,0),1), cur.start_date, cur.end_date,
            v_keep_memo, v_keep_pin, '사용', '');
  end if;
  update public.gm_locker_assign
     set status = '반납', return_date = v_today,
         memo = public.gm_append_line(memo, '[락커변경] ' || v_today || ' ' || v_from || '→' || v_to || '번 이동')
   where id = cur.id;
  perform public.gm_append_member_memo(cur.member_id,
    '[일반] ' || v_today || ' 락커 ' || v_from || '→' || v_to || '번 변경 (기간 그대로 ' || coalesce(cur.end_date,'') || '까지)');
  return jsonb_build_object('ok', true,
    'message', v_name || ' 회원 락커를 ' || v_from || '번 → ' || v_to || '번으로 변경했습니다. (~' || coalesce(cur.end_date,'') || ' 그대로)',
    'from', v_from, 'to', v_to, 'memberId', cur.member_id, 'name', v_name,
    'start', coalesce(cur.start_date,''), 'end', coalesce(cur.end_date,''), 'memo', v_keep_memo, 'pin', v_keep_pin);
end $$;

-- ── 관리자: 락커 반납 (Code.gs releaseLocker) ─────────────────────────────────
create or replace function public.gm_release_locker(p_pin text, p_no text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_no int := round(public.gm_num(p_no))::int; cur public.gm_locker_assign%rowtype;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  select * into cur from public.gm_locker_assign where locker_no = v_no and status = '사용' order by id desc limit 1;
  if not found then return public.gm_fail('사용 중인 락커가 아닙니다.'); end if;
  update public.gm_locker_assign set status = '반납', return_date = public.gm_today_s() where id = cur.id;
  return jsonb_build_object('ok', true, 'message', v_no || '번 락커를 반납 처리했습니다.');
end $$;
-- ── 락커 배정 상태 조회 (lockerViews_ 의 한 칸) ───────────────────────────────
create or replace function public.gm_locker_target(p_no int, p_settings jsonb default null)
returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare l public.gm_lockers%rowtype; a public.gm_locker_assign%rowtype;
        v_has boolean := false; v_floor text; v_name text := '';
        s jsonb := coalesce(p_settings, public.gm_settings_json());
begin
  select * into l from public.gm_lockers where no = p_no;
  if not found then return jsonb_build_object('exists', false); end if;
  v_floor := coalesce(nullif(public.gm_locker_floor(p_no), ''), coalesce(nullif(l.floor, ''), '상단'));
  select * into a from public.gm_locker_assign where locker_no = p_no and status = '사용' order by id limit 1;
  v_has := found;
  if v_has then
    select coalesce(name, '') into v_name from public.gm_members where id = a.member_id;
  end if;
  return jsonb_build_object('exists', true, 'no', p_no, 'group', coalesce(l.group_name, ''), 'floor', v_floor,
    'rate', public.gm_locker_rate(v_floor, s),
    'memberId', case when v_has then coalesce(a.member_id, '') else '' end,
    'name', coalesce(v_name, ''),
    'assignId', case when v_has then a.id else '' end);
end $$;

-- 회원번호 자동 생성 (Code.gs uniqueMemberNo_)
create or replace function public.gm_unique_member_no(p_phone text) returns text
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare d text := public.gm_digits(p_phone); cand text; base text; n int := 2;
begin
  if length(d) < 4 then return d; end if;
  for i in 4 .. length(d) loop
    cand := substr(d, length(d) - i + 1, i);
    if not exists (select 1 from public.gm_members where no = cand) then return cand; end if;
  end loop;
  base := substr(d, length(d) - 3, 4);
  while exists (select 1 from public.gm_members where no = (base || '-' || n)) loop n := n + 1; end loop;
  return base || '-' || n;
end $$;

-- 회원 뷰 (Code.gs memberView_)
create or replace function public.gm_member_view_json(p_m public.gm_members, p_today date default null)
returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_today date := coalesce(p_today, public.gm_today());
        v_list jsonb := '[]'::jsonb; v_ms jsonb; r record;
        v_unpaid numeric := 0; v_active int := 0; v_days int := null;
        v_has_unpaid boolean := false; v_has_valid boolean := false; v_has_soon boolean := false;
        v_has_hold boolean := false; v_has_refund boolean := false; v_has_transfer boolean := false;
        v_count int := 0; v_status text; v_lockers int[];
begin
  for r in
    select m, to_jsonb(p) as prod from public.gm_memberships m
    left join public.gm_products p on p.id = m.product_id
    where m.member_id = p_m.id order by m.id
  loop
    v_ms := public.gm_membership_view_json(r.m, r.prod, v_today);
    v_list := v_list || jsonb_build_array(v_ms);
    v_count := v_count + 1;
    v_unpaid := v_unpaid + coalesce((v_ms->>'unpaid')::numeric, 0);
    if v_ms->>'status' = '미납' then v_has_unpaid := true; end if;
    if v_ms->>'status' = '유효' then v_has_valid := true; end if;
    if v_ms->>'status' = '만기예정' then v_has_soon := true; end if;
    if v_ms->>'status' = '연기' then v_has_hold := true; end if;
    if v_ms->>'status' = '환불' then v_has_refund := true; end if;
    if v_ms->>'status' = '양도' then v_has_transfer := true; end if;
    if v_ms->>'status' in ('유효','만기예정') then
      v_active := v_active + 1;
      if v_ms->>'daysLeft' is not null then
        if v_days is null or (v_ms->>'daysLeft')::int > v_days then v_days := (v_ms->>'daysLeft')::int; end if;
      end if;
    end if;
  end loop;
  if v_count = 0 then v_status := '수강권없음';
  elsif v_has_unpaid then v_status := '미납';
  elsif v_has_valid then v_status := '유효';
  elsif v_has_soon then v_status := '만기예정';
  elsif v_has_hold then v_status := '연기';
  elsif v_has_refund then v_status := '환불';
  elsif v_has_transfer then v_status := '양도';
  else v_status := '만료';
  end if;
  v_lockers := public.gm_member_locker_nos(p_m.id);
  return jsonb_build_object(
    'id', p_m.id, 'no', coalesce(p_m.no,''), 'name', coalesce(p_m.name,''),
    'gender', coalesce(p_m.gender,''), 'birth', coalesce(p_m.birth,''), 'phone', coalesce(p_m.phone,''),
    'teacher', coalesce(p_m.teacher,''), 'group', coalesce(nullif(p_m.group_name,''), '정기회원'),
    'joinDate', coalesce(p_m.join_date,''), 'point', coalesce(p_m.point,0),
    'memo', coalesce(p_m.memo,''), 'address', coalesce(p_m.address,''),
    'memberships', v_list, 'lockers', to_jsonb(v_lockers), 'status', v_status,
    'pendingLockers', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'floor', p.floor, 'months', p.months,
        'amount', p.amount, 'saleId', p.sale_id, 'created', p.created_at,
        'start', coalesce(p.start_date,''), 'end', coalesce(p.end_date,'')) order by p.id)
      from public.gm_pending_lockers p where p.member_id = p_m.id and p.status = '배정대기'), '[]'::jsonb),
    'unpaid', v_unpaid, 'activeCount', v_active, 'daysLeft', v_days);
end $$;

-- 상품 view (Code.gs productView_ + priceView_) — DB 시드 확인용
create or replace function public.gm_combo_sessions(p_price public.gm_prices, p_prod public.gm_products) returns int
language plpgsql immutable as $$
declare nm text; n int;
begin
  if p_price.id is null or p_prod.id is null then return 0; end if;
  nm := coalesce(p_price.name, '') || ' ' || coalesce(p_prod.name, '');
  n := coalesce(p_price.total_count, 0);
  if n <= 0 then return 0; end if;
  if position('+' in nm) = 0 and position('＋' in nm) = 0 then return 0; end if;
  if coalesce(p_prod.period_use, '') = 'N' then return 0; end if;
  return n;
end $$;

create or replace function public.gm_lesson_split_name(p_prod public.gm_products, p_sessions int, p_price_name text) returns text
language sql immutable as $$
  select (case when position('키즈' in (coalesce(p_price_name,'') || ' ' || coalesce(p_prod.name,''))) > 0
               then '키즈 레슨권 ' else '레슨권 ' end) || p_sessions || '회'
$$;

create or replace function public.gm_price_label(p_prod public.gm_products, p_price public.gm_prices) returns text
language sql immutable as $$
  select case when coalesce(p_price.name,'') <> '' then p_price.name
              else coalesce(p_prod.name,'') || ' ' || coalesce(p_price.months,1) || '개월' end
$$;

-- 수강권 행 만들기 (Code.gs buildMembershipRow_) — jsonb
create or replace function public.gm_build_membership_row(
  p_member_id text, p_price_id text, p_start text, p_reg_type text, p_memo text
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare pr public.gm_prices%rowtype; pd public.gm_products%rowtype;
        v_months int; v_sessions int; v_sess boolean; v_start text; v_end text; v_amt numeric;
begin
  select * into pr from public.gm_prices where id = p_price_id;
  if not found then return null; end if;
  select * into pd from public.gm_products where id = pr.product_id;
  if not found then return null; end if;
  v_months := coalesce(nullif(pr.months, 0), 1);
  v_sessions := coalesce(pr.total_count, 0);
  v_sess := (coalesce(pd.session_use, '') = 'Y');
  v_start := coalesce(nullif(p_start, ''), public.gm_today_s());
  v_end := public.gm_add_days(v_start, v_months * 30 - 1);
  v_amt := coalesce(nullif(pr.cash, 0), pr.card, 0);
  return jsonb_build_object(
    'id', public.gm_next_ms_id(), 'member_id', p_member_id, 'price_id', pr.id, 'product_id', pd.id,
    'name', public.gm_price_label(pd, pr),
    'category', coalesce(nullif(pd.cat_sub, ''), pd.name, ''),
    'start_date', v_start, 'end_date', v_end, 'months', v_months,
    'total_count', v_sessions, 'remain_count', case when v_sess then v_sessions else 0 end,
    'count_based', case when v_sess then 'Y' else 'N' end,
    'amount', v_amt, 'unpaid', 0, 'reg_type', coalesce(nullif(p_reg_type, ''), '신규'),
    'reg_date', v_start, 'status', '정상', 'hold_start', '', 'hold_days', 0, 'hold_count', 0,
    'memo', coalesce(p_memo, ''), 'extend_end', '', 'extend_reason', '', 'extend_history', '', 'original_end', '');
end $$;

-- 결합상품 '레슨권' 분리 행 (Code.gs buildLessonSplitRow_)
create or replace function public.gm_build_lesson_split_row(
  p_main jsonb, p_prod public.gm_products, p_sessions int, p_reg_type text, p_memo text
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_start text := coalesce(p_main->>'start_date', ''); v_months int := coalesce(nullif((p_main->>'months')::int, 0), 1);
begin
  return jsonb_build_object(
    'id', public.gm_next_ms_id(), 'member_id', p_main->>'member_id', 'price_id', '', 'product_id', p_prod.id,
    'name', public.gm_lesson_split_name(p_prod, p_sessions, p_main->>'name'),
    'category', coalesce(p_main->>'category', ''),
    'start_date', v_start, 'end_date', public.gm_add_days(v_start, v_months * 30 - 1),
    'months', v_months, 'total_count', p_sessions, 'remain_count', p_sessions, 'count_based', 'Y',
    'amount', 0, 'unpaid', 0, 'reg_type', coalesce(nullif(p_reg_type, ''), '신규'),
    'reg_date', coalesce(nullif(p_main->>'reg_date', ''), v_start), 'status', '정상',
    'hold_start', '', 'hold_days', 0, 'hold_count', 0,
    'memo', public.gm_append_line(coalesce(p_memo, ''), '결합상품 분리 · ' || coalesce(p_main->>'name', '') || ' 포함'),
    'extend_end', '', 'extend_reason', '', 'extend_history', '', 'original_end', '');
end $$;

-- 결제 항목 검증·구성 (Code.gs payItemsFrom_)
create or replace function public.gm_pay_items_from(p_raw jsonb, p_member_id text, p_today text, p_payload jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  it jsonb; v_type text; pr public.gm_prices%rowtype; pd public.gm_products%rowtype;
  v_start text; v_no int; v_seen int[] := '{}'; v_mine_n int; v_locker jsonb;
  v_months int; v_payload jsonb := coalesce(p_payload, '{}'::jsonb);
  v_items jsonb := '[]'::jsonb; v_amt numeric; v_name text; v_combo int; v_i int;
  v_no_s text; v_deferred boolean; v_floor text; v_rate numeric; v_end text;
begin
  v_mine_n := coalesce(array_length(public.gm_member_locker_nos(p_member_id), 1), 0)
              + (select count(*) from public.gm_pending_lockers where member_id = p_member_id and status = '배정대기');
  for v_i in 0 .. coalesce(jsonb_array_length(p_raw), 0) - 1 loop
    it := p_raw->v_i;
    v_type := case when it->>'type' = 'locker' then 'locker'
                   when it->>'type' = 'ms' then 'ms'
                   when coalesce(it->>'priceId', '') <> '' then 'ms' else 'locker' end;
    if v_type = 'ms' then
      if coalesce(it->>'priceId', '') = '' then return public.gm_fail('등록할 상품을 선택해 주세요.'); end if;
      select * into pr from public.gm_prices where id = it->>'priceId';
      if not found then return public.gm_fail('선택한 상품을 찾을 수 없습니다.'); end if;
      select * into pd from public.gm_products where id = pr.product_id;
      if not found then return public.gm_fail('선택한 상품 정보가 없습니다.'); end if;
      if coalesce(pd.active_yn, '') = '미사용' then return public.gm_fail('판매 중지된 상품입니다.'); end if;
      v_start := regexp_replace(coalesce(nullif(it->>'startDate', ''), nullif(v_payload->>'startDate', ''), p_today, ''),
                                '[^0-9-]', '', 'g');
      if public.gm_to_date(v_start) is null then v_start := p_today; end if;
      v_amt := coalesce(nullif(pr.cash, 0), pr.card, 0);
      v_combo := case when (v_payload->'splitCombo') = 'false'::jsonb then 0
                      else public.gm_combo_sessions(pr, pd) end;
      v_items := v_items || jsonb_build_array(jsonb_build_object(
        'type', 'ms', 'priceId', pr.id, 'startDate', v_start, 'amount', v_amt,
        'name', public.gm_price_label(pd, pr), 'months', coalesce(nullif(pr.months, 0), 1),
        'prodId', pd.id, 'combo', v_combo));
    else
      v_no_s := upper(public.gm_trim(coalesce(it->>'lockerNo', '')));
      v_deferred := (it->>'deferred') in ('true','1','Y','y')
                    or v_no_s in ('DEFERRED', '후지정', '0');
      if v_deferred then
        v_months := coalesce(nullif(round(public.gm_num(coalesce(it->>'months', '')))::int, 0), 1);
        if v_months > 12 then v_months := 12; end if;
        if v_mine_n >= 3 then return public.gm_fail('락커는 한 회원당 3칸까지입니다. (후지정 대기 포함)'); end if;
        v_mine_n := v_mine_n + 1;
        v_floor := case when it->>'floor' = '하단' then '하단' else '상단' end;
        v_rate := public.gm_locker_rate(v_floor, public.gm_settings_json());
        -- v10.28 락커 후지정 기간: 시작일(비면 결제일 → 신청 시작일 → 오늘) ~ 시작일 + 개월×30−1일
        v_start := public.gm_valid_ymd(coalesce(nullif(it->>'startDate', ''), nullif(v_payload->>'lockerStartDate', ''),
                                               nullif(v_payload->>'payDate', ''), nullif(v_payload->>'startDate', ''), ''));
        if v_start = '' then v_start := p_today; end if;
        v_end := public.gm_add_days(v_start, v_months * 30 - 1);
        v_items := v_items || jsonb_build_array(jsonb_build_object(
          'type', 'locker', 'lockerNo', 0, 'deferred', true, 'months', v_months,
          'startDate', v_start, 'endDate', v_end,
          'pin', '', 'memo', coalesce(it->>'memo', ''),
          'amount', v_rate * v_months, 'rate', v_rate,
          'floor', v_floor, 'group', '골프',
          'name', '락커 골프 ' || v_floor || ' ' || v_months || '개월'));
      else
      v_no := round(public.gm_num(coalesce(it->>'lockerNo', '')))::int;
      if v_no = 0 then return public.gm_fail('락커 번호를 선택해 주세요.'); end if;
      if v_no = any(v_seen) then return public.gm_fail(v_no || '번 락커를 두 번 담았습니다.'); end if;
      v_seen := v_seen || v_no;
      v_locker := public.gm_locker_target(v_no);
      if not coalesce((v_locker->>'exists')::boolean, false) then return public.gm_fail(v_no || '번은 없는 락커 번호입니다.'); end if;
      if coalesce(v_locker->>'memberId', '') <> '' and (v_locker->>'memberId') <> p_member_id then
        return public.gm_fail(v_no || '번 락커는 ' || coalesce(v_locker->>'name', '') || ' 회원이 사용 중입니다.');
      end if;
      if coalesce(v_locker->>'memberId', '') = '' then v_mine_n := v_mine_n + 1; end if;
      if v_mine_n > 3 then return public.gm_fail('락커는 한 회원당 3칸까지입니다. (' || v_no || '번째 칸)'); end if;
      v_months := coalesce(nullif(round(public.gm_num(coalesce(it->>'months', '')))::int, 0), 1);
      v_items := v_items || jsonb_build_array(jsonb_build_object(
        'type', 'locker', 'lockerNo', v_no, 'months', v_months,
        'pin', coalesce(it->>'pin', ''), 'memo', coalesce(it->>'memo', ''),
        'amount', (v_locker->>'rate')::numeric * v_months, 'rate', (v_locker->>'rate')::numeric,
        'floor', v_locker->>'floor', 'group', v_locker->>'group',
        'name', '락커 ' || coalesce(v_locker->>'group', '') || ' ' || coalesce(v_locker->>'floor', '') || ' ' || v_months || '개월'));
      end if;
    end if;
  end loop;
  return jsonb_build_object('ok', true, 'items', v_items);
end $$;

-- 결제 항목 쓰기 (Code.gs writePayItems_)
create or replace function public.gm_write_pay_items(p_items jsonb, p_plan jsonb, p_ctx jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_member_id text := p_ctx->>'memberId';
  v_member_name text := coalesce(p_ctx->>'memberName', '');
  v_reg_type text := coalesce(nullif(p_ctx->>'regType', ''), '신규');
  v_payload jsonb := coalesce(p_ctx->'payload', '{}'::jsonb);
  v_today text := coalesce(p_ctx->>'today', public.gm_today_s());
  v_pay_date text := v_payload->>'payDate';
  v_pay_teacher text := coalesce(v_payload->>'payTeacher', '');
  v_out jsonb := jsonb_build_object('ok', true, 'created', '[]'::jsonb, 'memberships', '[]'::jsonb,
                                    'lessonMemberships', '[]'::jsonb, 'lockers', '[]'::jsonb, 'pendingLockers', '[]'::jsonb, 'firstMsView', null);
  v_i int; item jsonb; part jsonb; split jsonb; row jsonb; lrow jsonb; lprod public.gm_products%rowtype;
  v_split_n int; v_info jsonb; v_view jsonb; v_amt numeric; v_unpaid numeric; v_card numeric; v_cash numeric;
  v_created jsonb; v_members jsonb; v_lesson jsonb; v_lockers jsonb; v_first jsonb;
  v_pending jsonb; v_pl_id text; v_sale_id bigint; v_pend_start text; v_pend_end text; v_lk_name text;
begin
  v_created := '[]'::jsonb; v_members := '[]'::jsonb; v_lesson := '[]'::jsonb; v_lockers := '[]'::jsonb; v_first := null; v_pending := '[]'::jsonb;
  for v_i in 0 .. jsonb_array_length(p_items) - 1 loop
    item := p_items->v_i;
    part := p_plan->'items'->v_i;
    split := p_plan->'splits'->v_i;
    v_amt := (part->>'amount')::numeric;
    v_unpaid := (split->>'unpaid')::numeric;
    v_card := (split->>'card')::numeric;
    v_cash := (split->>'cash')::numeric;
    if item->>'type' = 'ms' then
      row := public.gm_build_membership_row(v_member_id, item->>'priceId', item->>'startDate', v_reg_type, coalesce(v_payload->>'memo', ''));
      if row is null then raise exception '수강권을 만들지 못했습니다.'; end if;
      v_split_n := coalesce((item->>'combo')::int, 0);
      if v_split_n > 0 then
        row := jsonb_set(row, '{total_count}', '0'::jsonb);
        row := jsonb_set(row, '{remain_count}', '0'::jsonb);
        row := jsonb_set(row, '{count_based}', '"N"'::jsonb);
      end if;
      row := jsonb_set(row, '{unpaid}', to_jsonb(v_unpaid));
      insert into public.gm_memberships(id, member_id, price_id, product_id, name, category, start_date, end_date, months,
        total_count, remain_count, count_based, amount, unpaid, reg_type, reg_date, status, hold_start, hold_days, hold_count,
        memo, extend_end, extend_reason, extend_history, original_end)
      values (row->>'id', row->>'member_id', row->>'price_id', row->>'product_id', row->>'name', row->>'category',
        row->>'start_date', row->>'end_date', (row->>'months')::int, (row->>'total_count')::int, (row->>'remain_count')::int,
        row->>'count_based', (row->>'amount')::numeric, (row->>'unpaid')::numeric, row->>'reg_type', row->>'reg_date',
        row->>'status', row->>'hold_start', (row->>'hold_days')::int, (row->>'hold_count')::int, row->>'memo',
        row->>'extend_end', row->>'extend_reason', row->>'extend_history', row->>'original_end');
      perform public.gm_add_sale(v_member_id, v_member_name, row->>'name', v_reg_type, p_plan->>'method',
        v_amt, (part->>'discount')::numeric, v_unpaid, coalesce(v_payload->>'memo', ''), v_pay_date, v_pay_teacher, v_card, v_cash);
      v_view := public.gm_ms_view_by_id(row->>'id', v_today::date);
      if v_first is null then v_first := v_view; end if;
      v_members := v_members || jsonb_build_array(v_view);
      v_created := v_created || jsonb_build_array(jsonb_build_object('type','ms','id',row->>'id','name',row->>'name','amount',v_amt));
      if v_split_n > 0 then
        select * into lprod from public.gm_products where id = item->>'prodId';
        lrow := public.gm_build_lesson_split_row(row, lprod, v_split_n, v_reg_type, coalesce(v_payload->>'memo', ''));
        insert into public.gm_memberships(id, member_id, price_id, product_id, name, category, start_date, end_date, months,
          total_count, remain_count, count_based, amount, unpaid, reg_type, reg_date, status, hold_start, hold_days, hold_count,
          memo, extend_end, extend_reason, extend_history, original_end)
        values (lrow->>'id', lrow->>'member_id', lrow->>'price_id', lrow->>'product_id', lrow->>'name', lrow->>'category',
          lrow->>'start_date', lrow->>'end_date', (lrow->>'months')::int, (lrow->>'total_count')::int, (lrow->>'remain_count')::int,
          lrow->>'count_based', (lrow->>'amount')::numeric, (lrow->>'unpaid')::numeric, lrow->>'reg_type', lrow->>'reg_date',
          lrow->>'status', lrow->>'hold_start', (lrow->>'hold_days')::int, (lrow->>'hold_count')::int, lrow->>'memo',
          lrow->>'extend_end', lrow->>'extend_reason', lrow->>'extend_history', lrow->>'original_end');
        perform public.gm_add_sale(v_member_id, v_member_name, lrow->>'name', '레슨', p_plan->>'method',
          0, 0, 0, '결합상품 분리 (0원)', v_pay_date, v_pay_teacher, 0, 0);
        v_lesson := v_lesson || jsonb_build_array(public.gm_ms_view_by_id(lrow->>'id', v_today::date));
        v_created := v_created || jsonb_build_array(jsonb_build_object('type','ms','id',lrow->>'id','name',lrow->>'name','amount',0,'lesson',true));
      end if;
    else
      if coalesce((item->>'deferred')::boolean, false) then
        -- v10.28 락커 후지정 기간: 시작일·종료일을 후지정 행과 매출 period 에 저장
        v_pend_start := public.gm_valid_ymd(coalesce(item->>'startDate', ''));
        if v_pend_start = '' then v_pend_start := v_today; end if;
        v_pend_end := public.gm_valid_ymd(coalesce(item->>'endDate', ''));
        if v_pend_end = '' or v_pend_end < v_pend_start then
          v_pend_end := public.gm_add_days(v_pend_start, coalesce(nullif((item->>'months')::int, 0), 1) * 30 - 1);
        end if;
        -- v10.30 수강종목은 일반 락커 결제와 같은 형식: '락커 골프 <상단|하단> <N>개월'
        v_lk_name := '락커 골프 ' || case when item->>'floor' = '하단' then '하단' else '상단' end || ' ' ||
                     coalesce(nullif((item->>'months')::int, 0), 1) || '개월';
        v_sale_id := public.gm_add_sale(v_member_id, v_member_name, v_lk_name, '락커', p_plan->>'method',
          v_amt, (part->>'discount')::numeric, v_unpaid, '락커 후지정 · ' || coalesce(item->>'floor','상단') || ' 기준',
          v_pay_date, v_pay_teacher, v_card, v_cash);
        update public.gm_sales set period = public.gm_dot_range(v_pend_start, v_pend_end) where id = v_sale_id;
        v_pl_id := public.gm_next_pl_id();
        insert into public.gm_pending_lockers(id, member_id, sale_id, floor, months, amount, status, assigned_locker_no, assigned_at, memo, created_at, start_date, end_date)
        values (v_pl_id, v_member_id, v_sale_id, coalesce(item->>'floor','상단'), coalesce(nullif((item->>'months')::int,0),1),
          v_amt, '배정대기', 0, '', coalesce(item->>'memo',''), public.gm_now_s(), v_pend_start, v_pend_end);
        v_pending := v_pending || jsonb_build_array(jsonb_build_object('id', v_pl_id, 'floor', coalesce(item->>'floor','상단'),
          'months', coalesce(nullif((item->>'months')::int,0),1), 'amount', v_amt, 'saleId', v_sale_id,
          'start', v_pend_start, 'end', v_pend_end));
        v_created := v_created || jsonb_build_array(jsonb_build_object('type','locker','deferred',true,'pendingId',v_pl_id,
          'name',v_lk_name,'amount',v_amt));
      else
      v_info := public.gm_assign_locker_row((item->>'lockerNo'), v_member_id, (item->>'months')::text, item->>'memo', item->>'pin');
      if not coalesce((v_info->>'ok')::boolean, false) then raise exception '%', coalesce(v_info->>'message', '락커를 배정하지 못했습니다.'); end if;
      v_sale_id := public.gm_add_sale(v_member_id, v_member_name, v_info->>'msName', '락커', p_plan->>'method',
        v_amt, (part->>'discount')::numeric, v_unpaid, (v_info->>'no') || '번 락커', v_pay_date, v_pay_teacher, v_card, v_cash);
      update public.gm_sales set period = public.gm_dot_range(coalesce(nullif(v_info->>'periodStart', ''), v_info->>'start'), v_info->>'end') where id = v_sale_id;
      v_lockers := v_lockers || jsonb_build_array(jsonb_build_object('no', (v_info->>'no')::int, 'floor', v_info->>'floor',
        'end', v_info->>'end', 'amount', v_amt));
      v_created := v_created || jsonb_build_array(jsonb_build_object('type','locker','no',(v_info->>'no')::int,'name',v_info->>'msName','amount',v_amt));
      end if;
    end if;
  end loop;
  return jsonb_build_object('ok', true, 'created', v_created, 'memberships', v_members, 'lessonMemberships', v_lesson,
                            'lockers', v_lockers, 'pendingLockers', v_pending, 'firstMsView', v_first);
end $$;

-- ── 관리자: 신규 회원 등록 (Code.gs registerMember) ──────────────────────────
create or replace function public.gm_register_member(p_pin text, p_payload jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_payload jsonb := coalesce(p_payload, '{}'::jsonb);
  v_name text := public.gm_trim(v_payload->>'name');
  v_phone text := public.gm_trim(v_payload->>'phone');
  v_today text := public.gm_today_s();
  v_raw jsonb := '[]'::jsonb; v_i int; one jsonb; v_start text; v_id text; v_no text;
  v_built jsonb; v_items jsonb; v_amounts numeric[] := '{}'; v_plan jsonb; v_written jsonb;
  v_member_row public.gm_members%rowtype; v_ms_names text[] := '{}'; v_first_end text := '';
  v_lesson_id text := ''; v_member jsonb; v_total numeric;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  if v_name = '' then return public.gm_fail('회원 이름을 입력해 주세요.'); end if;
  if length(public.gm_digits(v_phone)) < 4 then return public.gm_fail('연락처를 정확히 입력해 주세요.'); end if;
  if coalesce(jsonb_array_length(v_payload->'items'), 0) > 0 then
    for v_i in 0 .. jsonb_array_length(v_payload->'items') - 1 loop
      one := v_payload->'items'->v_i;
      v_raw := v_raw || jsonb_build_array(jsonb_build_object('type','ms', 'priceId', one->>'priceId',
        'startDate', coalesce(nullif(one->>'startDate',''), v_payload->>'startDate')));
    end loop;
  else
    if coalesce(v_payload->>'priceId', '') = '' then return public.gm_fail('등록할 상품을 선택해 주세요.'); end if;
    v_raw := v_raw || jsonb_build_array(jsonb_build_object('type','ms', 'priceId', v_payload->>'priceId', 'startDate', v_payload->>'startDate'));
  end if;
  if upper(public.gm_trim(coalesce(v_payload->>'lockerNo',''))) in ('DEFERRED','후지정')
     or coalesce(v_payload->>'lockerDeferred','') in ('true','1','Y','y') then
    v_raw := v_raw || jsonb_build_array(jsonb_build_object('type','locker', 'deferred', true, 'lockerNo', 0,
      'months', v_payload->>'lockerMonths', 'floor', coalesce(nullif(v_payload->>'lockerFloor',''),'상단'),
      'startDate', coalesce(nullif(v_payload->>'lockerStartDate',''), nullif(v_payload->>'payDate',''), v_payload->>'startDate'),
      'pin', v_payload->>'lockerPin', 'memo', v_payload->>'lockerMemo'));
  elsif round(public.gm_num(coalesce(v_payload->>'lockerNo',''))) > 0 then
    v_raw := v_raw || jsonb_build_array(jsonb_build_object('type','locker', 'lockerNo', v_payload->>'lockerNo',
      'months', v_payload->>'lockerMonths', 'pin', v_payload->>'lockerPin', 'memo', v_payload->>'lockerMemo'));
  end if;
  v_start := regexp_replace(coalesce(nullif(v_payload->>'startDate',''), v_today), '[^0-9-]', '', 'g');
  if public.gm_to_date(v_start) is null then v_start := v_today; end if;
  v_id := public.gm_next_member_id();
  -- v10.26 회원번호 직접 입력: 입력값이 있으면 그대로 쓰고(공백 정리) 다른 회원과 겹치면 거부, 비었으면 기존 자동 생성
  v_no := public.gm_trim(coalesce(v_payload->>'memberNo', ''));
  if v_no = '' then
    v_no := public.gm_unique_member_no(v_phone);
  elsif exists (select 1 from public.gm_members where no = v_no) then
    return public.gm_fail('이미 사용 중인 회원번호(' || v_no || ')입니다. 기존 회원의 회원번호를 변경하거나 다른 번호를 입력해 주세요.');
  end if;
  v_built := public.gm_pay_items_from(v_raw, v_id, v_today, v_payload);
  if not coalesce((v_built->>'ok')::boolean, false) then return v_built; end if;
  v_items := v_built->'items';
  for v_i in 0 .. jsonb_array_length(v_items) - 1 loop
    if v_items->v_i->>'type' = 'ms' and coalesce(v_items->v_i->>'startDate','') <> '' and public.gm_to_date(v_items->v_i->>'startDate') is null then
      v_items := jsonb_set(v_items, array[v_i::text, 'startDate'], to_jsonb(v_start));
    end if;
    if v_items->v_i->>'type' = 'ms' and coalesce(v_items->v_i->>'startDate','') = '' then
      v_items := jsonb_set(v_items, array[v_i::text, 'startDate'], to_jsonb(v_start));
    end if;
    v_amounts := v_amounts || (v_items->v_i->>'amount')::numeric;
  end loop;
  v_plan := public.gm_pay_plan_for(v_amounts, v_payload);
  if not coalesce((v_plan->>'ok')::boolean, false) then return v_plan; end if;
  insert into public.gm_members(id, no, name, gender, birth, phone, teacher, group_name, join_date, point, memo, address)
  values (v_id, v_no, v_name, case when v_payload->>'gender' = '여' then '여' else '남' end,
          coalesce(v_payload->>'birth',''), v_phone,
          coalesce(nullif(v_payload->>'teacher',''), public.gm_default_teacher(), ''),
          coalesce(nullif(v_payload->>'group',''), '정기회원'), v_today, 0,
          coalesce(v_payload->>'memo',''), coalesce(v_payload->>'address',''))
  returning * into v_member_row;
  v_written := public.gm_write_pay_items(v_items, v_plan, jsonb_build_object(
    'memberId', v_id, 'memberName', v_name, 'regType', '신규', 'payload', v_payload, 'today', v_today));
  for v_i in 0 .. jsonb_array_length(v_written->'memberships') - 1 loop
    v_ms_names := v_ms_names || (v_written->'memberships'->v_i->>'name');
  end loop;
  for v_i in 0 .. jsonb_array_length(v_written->'lessonMemberships') - 1 loop
    v_ms_names := v_ms_names || (v_written->'lessonMemberships'->v_i->>'name');
  end loop;
  if v_written->'firstMsView' is not null and v_written->'firstMsView' <> 'null'::jsonb then
    v_first_end := coalesce(v_written->'firstMsView'->>'end', '');
  end if;
  if jsonb_array_length(v_written->'lessonMemberships') > 0 then
    v_lesson_id := coalesce(v_written->'lessonMemberships'->0->>'id', '');
  end if;
  v_member := public.gm_member_view_json(v_member_row, v_today::date);
  v_total := (v_plan->>'sum')::numeric - (v_plan->>'discount')::numeric;
  return jsonb_build_object('ok', true,
    'message', v_name || ' 회원을 등록했습니다. (' || array_to_string(v_ms_names, ' + ') || ' · ' || v_first_end || '까지)',
    'memberId', v_id,
    'membershipId', coalesce(v_written->'firstMsView'->>'id', ''),
    'lessonMembershipId', v_lesson_id,
    'memberNo', v_no, 'items', v_written->'created', 'lockers', v_written->'lockers',
    'pendingLockers', v_written->'pendingLockers',
    'total', v_total, 'member', v_member);
end $$;

-- ── 관리자: 회원 통합결제 (Code.gs addMembership) ────────────────────────────
create or replace function public.gm_add_membership(p_pin text, p_member_id text, p_payload jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_payload jsonb := coalesce(p_payload, '{}'::jsonb);
  v_today text := public.gm_today_s();
  m public.gm_members%rowtype;
  v_raw jsonb := '[]'::jsonb; v_i int; v_existing int; v_reg_type text;
  v_built jsonb; v_items jsonb; v_amounts numeric[] := '{}'; v_plan jsonb; v_written jsonb;
  v_created jsonb; v_labels text[] := '{}'; v_only_ms boolean; v_msg text; v_total numeric;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  select * into m from public.gm_members where id = p_member_id;
  if not found then return public.gm_fail('회원을 찾을 수 없습니다.'); end if;
  if coalesce(jsonb_array_length(v_payload->'items'), 0) > 0 then
    v_raw := v_payload->'items';
  elsif coalesce(v_payload->>'priceId','') <> '' or round(public.gm_num(coalesce(v_payload->>'lockerNo',''))) > 0
        or upper(public.gm_trim(coalesce(v_payload->>'lockerNo',''))) in ('DEFERRED','후지정') then
    v_raw := jsonb_build_array(jsonb_build_object(
      'type', case when coalesce(v_payload->>'priceId','') <> '' then 'ms' else 'locker' end,
      'priceId', v_payload->>'priceId',
      'startDate', case when coalesce(v_payload->>'priceId','') = ''
                        then coalesce(nullif(v_payload->>'lockerStartDate',''), nullif(v_payload->>'payDate',''), v_payload->>'startDate')
                        else v_payload->>'startDate' end,
      'lockerNo', v_payload->>'lockerNo', 'deferred', case when upper(public.gm_trim(coalesce(v_payload->>'lockerNo',''))) in ('DEFERRED','후지정') then 'true' else 'false' end,
      'floor', v_payload->>'lockerFloor',
      'months', v_payload->>'lockerMonths',
      'pin', v_payload->>'lockerPin', 'memo', v_payload->>'lockerMemo'));
  end if;
  if jsonb_array_length(v_raw) = 0 then return public.gm_fail('결제할 상품이나 락커를 골라 주세요.'); end if;
  select count(*) into v_existing from public.gm_memberships where member_id = p_member_id;
  v_reg_type := case when v_payload->>'regType' = '신규' then '신규'
                     when v_payload->>'regType' = '재등록' then '재등록'
                     when v_existing > 0 then '재등록' else '신규' end;
  v_built := public.gm_pay_items_from(v_raw, p_member_id, v_today, v_payload);
  if not coalesce((v_built->>'ok')::boolean, false) then return v_built; end if;
  v_items := v_built->'items';
  for v_i in 0 .. jsonb_array_length(v_items) - 1 loop
    v_amounts := v_amounts || (v_items->v_i->>'amount')::numeric;
  end loop;
  v_plan := public.gm_pay_plan_for(v_amounts, v_payload);
  if not coalesce((v_plan->>'ok')::boolean, false) then return v_plan; end if;
  v_written := public.gm_write_pay_items(v_items, v_plan, jsonb_build_object(
    'memberId', p_member_id, 'memberName', coalesce(m.name,''), 'regType', v_reg_type, 'payload', v_payload, 'today', v_today));
  v_created := v_written->'created';
  for v_i in 0 .. jsonb_array_length(v_created) - 1 loop
    v_labels := v_labels || (v_created->v_i->>'name');
  end loop;
  v_only_ms := (jsonb_array_length(v_created) = 1 and v_created->0->>'type' = 'ms');
  v_total := (v_plan->>'sum')::numeric - (v_plan->>'discount')::numeric;
  if v_only_ms then
    v_msg := coalesce(m.name,'') || ' 회원에게 ' || (v_created->0->>'name') || ' 수강권을 등록했습니다.';
  else
    v_msg := coalesce(m.name,'') || ' 회원 결제 완료 — ' || array_to_string(v_labels, ' + ') || ' · ' ||
             (v_plan->>'method') || ' ' || public.gm_fmt_num(v_total) || '원';
  end if;
  return jsonb_build_object('ok', true, 'message', v_msg,
    'membership', v_written->'firstMsView',
    'membershipId', coalesce(v_written->'firstMsView'->>'id', ''),
    'memberships', case when v_written->'firstMsView' is null or v_written->'firstMsView' = 'null'::jsonb
                        then '[]'::jsonb else jsonb_build_array(v_written->'firstMsView') end,
    'msList', v_written->'memberships', 'lessonMemberships', v_written->'lessonMemberships',
    'lockers', v_written->'lockers', 'pendingLockers', v_written->'pendingLockers', 'items', v_created, 'total', v_total,
    'discount', v_plan->'discount', 'method', v_plan->>'method',
    'cardAmount', v_plan->'card', 'cashAmount', v_plan->'cash', 'unpaid', v_plan->'unpaid');
end $$;
-- ── 관리자: 수강권 연장(상품 재등록) (Code.gs extendMembership) ──────────────
create or replace function public.gm_extend_membership(p_pin text, p_id text, p_payload jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_payload jsonb := coalesce(p_payload, '{}'::jsonb);
  v_today text := public.gm_today_s();
  row public.gm_memberships%rowtype;
  pr public.gm_prices%rowtype; pd public.gm_products%rowtype; v_has_prod boolean := false;
  v_price_id text; v_months int; v_sess boolean; v_cur_end text; v_start text; v_end text;
  v_price numeric; v_plan jsonb; v_discount numeric; v_unpaid numeric; v_card numeric; v_cash numeric;
  v_amt numeric; v_name text; m public.gm_members%rowtype; v_added int; v_detail text;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  select * into row from public.gm_memberships where id = p_id;
  if not found then return public.gm_fail('수강권을 찾을 수 없습니다.'); end if;
  if coalesce(row.status,'') = '환불' then return public.gm_fail('환불된 수강권은 연장할 수 없습니다.'); end if;
  v_price_id := coalesce(nullif(v_payload->>'priceId',''), row.price_id);
  select * into pr from public.gm_prices where id = v_price_id;
  if not found then return public.gm_fail('연장할 상품을 선택해 주세요.'); end if;
  select * into pd from public.gm_products where id = pr.product_id;
  v_has_prod := found;
  v_months := coalesce(nullif(pr.months, 0), 1);
  v_sess := case when v_has_prod then coalesce(pd.session_use,'') = 'Y' else coalesce(row.count_based,'') = 'Y' end;
  v_cur_end := coalesce(row.end_date, '');
  v_start := regexp_replace(coalesce(v_payload->>'startDate',''), '[^0-9-]', '', 'g');
  if public.gm_to_date(v_start) is null then
    v_start := case when v_cur_end <> '' and v_cur_end >= v_today then public.gm_add_days(v_cur_end, 1) else v_today end;
  end if;
  v_end := public.gm_add_days(v_start, v_months * 30 - 1);
  v_price := coalesce(nullif(pr.cash, 0), pr.card, 0);
  v_plan := public.gm_pay_plan_for(array[v_price], v_payload);
  if not coalesce((v_plan->>'ok')::boolean, false) then return v_plan; end if;
  v_discount := (v_plan->>'discount')::numeric;
  v_unpaid := (v_plan->'splits'->0->>'unpaid')::numeric;
  v_card := (v_plan->'splits'->0->>'card')::numeric;
  v_cash := (v_plan->'splits'->0->>'cash')::numeric;
  v_name := case when v_has_prod then public.gm_price_label(pd, pr) else coalesce(pr.name,'') end;
  update public.gm_memberships set
    price_id = pr.id, product_id = pr.product_id, name = v_name,
    start_date = v_start, end_date = v_end, months = v_months,
    total_count = coalesce(pr.total_count, 0),
    remain_count = case when v_sess then coalesce(remain_count,0) + coalesce(pr.total_count,0) else remain_count end,
    count_based = case when v_sess then 'Y' else 'N' end,
    amount = coalesce(amount,0) + v_price,
    unpaid = coalesce(unpaid,0) + v_unpaid,
    reg_type = '재등록', reg_date = v_today, status = '정상', hold_start = ''
  where id = row.id
  returning * into row;
  select * into m from public.gm_members where id = row.member_id;
  perform public.gm_add_sale(row.member_id, case when m.id is not null then coalesce(m.name,'') else '' end,
    row.name, '재등록', v_plan->>'method', (v_plan->'items'->0->>'amount')::numeric,
    (v_plan->'items'->0->>'discount')::numeric, v_unpaid, '', v_payload->>'payDate',
    coalesce(v_payload->>'payTeacher',''), v_card, v_cash);
  v_added := case when v_sess then coalesce(pr.total_count, 0) else 0 end;
  v_detail := '상품 재등록' || case when v_added > 0 then ' · 횟수 +' || v_added || '회' else '' end ||
              ' · ' || v_months || '개월' ||
              case when v_discount > 0 then ' · 금액할인 -' || public.gm_fmt_num(v_discount) || '원' else '' end;
  perform public.gm_log_history(row, '연장', v_payload->>'payTeacher', public.gm_dot_range(v_start, v_end),
    public.gm_dot_range(v_start, v_end), v_price - v_discount, '', v_detail);
  return jsonb_build_object('ok', true,
    'message', case when m.id is not null then coalesce(m.name,'') || ' 회원 ' else '' end ||
               row.name || '을 ' || v_end || '까지 연장했습니다.',
    'membership', public.gm_membership_view_json(row, case when v_has_prod then to_jsonb(pd) else null end, v_today::date));
end $$;

-- ── 관리자: 수강권 양도 (Code.gs transferMembership) ──────────────────────────
create or replace function public.gm_transfer_membership(p_pin text, p_id text, p_payload jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
#variable_conflict use_variable
declare
  v_payload jsonb := coalesce(p_payload, '{}'::jsonb);
  v_today text := public.gm_today_s();
  src public.gm_memberships%rowtype; v_stored text; fromRow public.gm_members%rowtype; fromName text;
  toId text; newM jsonb; createdNew boolean := false; toRow public.gm_members%rowtype; toName text := '';
  nm text; nph text; toMemberNo text;
  origStart text; origEnd text; transDate text; endDate text; startDate text; toEndDate text;
  memo text; teacher text; sessionBased boolean; remainSessions numeric;
  newMs public.gm_memberships%rowtype; newMsId text;
  feeCash numeric; feeCard numeric; feeTotal numeric; feePayer text; payerId text; payerName text; method text;
  v_prod jsonb; v_detail text; v_tmp public.gm_memberships%rowtype;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  select * into src from public.gm_memberships where id = p_id;
  if not found then return public.gm_fail('양도할 수강권을 찾을 수 없습니다.'); end if;
  v_stored := coalesce(src.status, '');
  if v_stored = '환불' then return public.gm_fail('환불된 수강권은 양도할 수 없습니다.'); end if;
  if v_stored in ('양도','양도완료') then return public.gm_fail('이미 양도된 수강권입니다.'); end if;
  select * into fromRow from public.gm_members where id = src.member_id;
  fromName := case when found then coalesce(fromRow.name, '') else '' end;
  toId := public.gm_trim(coalesce(v_payload->>'toMemberId',''));
  newM := v_payload->'newMember';
  if toId <> '' then
    select * into toRow from public.gm_members where id = toId;
    if not found then return public.gm_fail('양수인 회원을 찾을 수 없습니다.'); end if;
    if toId = src.member_id then return public.gm_fail('본인에게는 양도할 수 없습니다.'); end if;
    toName := coalesce(toRow.name, '');
  elsif newM is not null and jsonb_typeof(newM) = 'object' and public.gm_trim(coalesce(newM->>'name','')) <> '' then
    nm := public.gm_trim(newM->>'name');
    nph := public.gm_trim(coalesce(newM->>'phone',''));
    if length(public.gm_digits(nph)) < 4 then return public.gm_fail('신규 양수인의 연락처를 정확히 입력해 주세요.'); end if;
    toId := public.gm_next_member_id();
    toMemberNo := public.gm_unique_member_no(nph);
    insert into public.gm_members(id, no, name, gender, birth, phone, teacher, group_name, join_date, point, memo, address)
    values (toId, toMemberNo, nm, case when newM->>'gender' = '여' then '여' else '남' end,
            coalesce(newM->>'birth',''), nph,
            coalesce(nullif(newM->>'teacher',''), public.gm_default_teacher(), ''),
            coalesce(nullif(newM->>'group',''), '정기회원'), v_today, 0,
            coalesce(newM->>'memo',''), coalesce(newM->>'address',''))
    returning * into toRow;
    toName := nm; createdNew := true;
  else
    return public.gm_fail('양수인을 선택하거나 신규회원으로 등록해 주세요.');
  end if;
  origStart := coalesce(src.start_date,''); origEnd := coalesce(src.end_date,'');
  transDate := regexp_replace(coalesce(v_payload->>'transferDate',''), '[^0-9-]', '', 'g');
  if public.gm_to_date(transDate) is null then transDate := v_today; end if;
  endDate := regexp_replace(coalesce(v_payload->>'endDate',''), '[^0-9-]', '', 'g');
  if public.gm_to_date(endDate) is null then endDate := v_today; end if;
  if origStart <> '' and endDate < origStart then endDate := origStart; end if;
  startDate := regexp_replace(coalesce(v_payload->>'startDate',''), '[^0-9-]', '', 'g');
  if public.gm_to_date(startDate) is null then startDate := v_today; end if;
  toEndDate := regexp_replace(coalesce(v_payload->>'toEndDate',''), '[^0-9-]', '', 'g');
  if public.gm_to_date(toEndDate) is null then toEndDate := case when origEnd <> '' then origEnd else startDate end; end if;
  if toEndDate < startDate then toEndDate := startDate; end if;
  memo := left(public.gm_trim(coalesce(v_payload->>'memo','')), 200);
  teacher := left(public.gm_trim(coalesce(v_payload->>'teacher','')), 40);
  if teacher = '' then teacher := case when fromRow.id is not null then coalesce(fromRow.teacher,'') else '' end; end if;
  sessionBased := coalesce(src.count_based,'') = 'Y';
  remainSessions := coalesce(src.remain_count, 0);
  update public.gm_memberships set
    original_end = coalesce(nullif(original_end,''), origEnd), end_date = endDate, status = '양도',
    memo = public.gm_append_line(memo, '[양도] ' || transDate || ' → ' || toName ||
           case when sessionBased then ' · 남은 ' || public.gm_fmt_num(remainSessions) || '회' else '' end ||
           case when memo <> '' then ' · ' || memo else '' end)
  where id = src.id returning * into src;
  perform public.gm_log_history(src, '양도', teacher, public.gm_dot_range(origStart, origEnd),
    public.gm_dot_range(origStart, endDate), 0, memo,
    '양도 → ' || toName || case when sessionBased then ' · 남은 ' || public.gm_fmt_num(remainSessions) || '회' else '' end ||
    ' · 양수인 기간 ' || startDate || '~' || toEndDate);
  newMsId := public.gm_next_ms_id();
  insert into public.gm_memberships(id, member_id, price_id, product_id, name, category, start_date, end_date, months,
    total_count, remain_count, count_based, amount, unpaid, reg_type, reg_date, status, hold_start, hold_days, hold_count,
    memo, extend_end, extend_reason, extend_history, original_end)
  values (newMsId, toId, src.price_id, src.product_id, src.name, src.category, startDate, toEndDate, src.months,
    src.total_count, case when sessionBased then remainSessions else src.remain_count end,
    case when sessionBased then 'Y' else 'N' end, 0, 0, '양도', transDate, '정상', '', 0, 0,
    '[양도] ' || transDate || ' ← ' || fromName || case when memo <> '' then ' · ' || memo else '' end,
    '', '', '', '')
  returning * into newMs;
  perform public.gm_log_history(newMs, '양도', teacher, public.gm_dot_range(startDate, toEndDate),
    public.gm_dot_range(startDate, toEndDate), 0, memo,
    '양도 받음 ← ' || fromName || case when sessionBased then ' · 남은 ' || public.gm_fmt_num(remainSessions) || '회' else '' end);
  feeCash := greatest(0, public.gm_num(coalesce(v_payload->>'feeCash','0')));
  feeCard := greatest(0, public.gm_num(coalesce(v_payload->>'feeCard','0')));
  feeTotal := feeCash + feeCard;
  feePayer := case when v_payload->>'feePayer' = '양수인' then '양수인' else '양도인' end;
  payerId := case when feePayer = '양수인' then toId else src.member_id end;
  payerName := case when feePayer = '양수인' then toName else fromName end;
  if feeTotal > 0 then
    method := case when feeCash > 0 and feeCard > 0 then '카드+현금' when feeCard > 0 then '카드' else '현금' end;
    perform public.gm_add_sale(payerId, payerName, '양도 수수료', '양도', method, feeTotal, 0, 0,
      fromName || ' → ' || toName || ' · ' || coalesce(src.name,'') || ' (' || feePayer || ' 부담)' ||
      case when memo <> '' then ' · ' || memo else '' end,
      transDate, teacher, feeCard, feeCash);
  end if;
  perform public.gm_append_member_memo(src.member_id,
    '[일반] ' || transDate || ' 수강권 양도 → ' || toName || ' (' || coalesce(src.name,'') || ' · 양도인 종료일 ' || endDate || ')' ||
    case when feeTotal > 0 and feePayer = '양도인' then ' · 수수료 ' || public.gm_fmt_num(feeTotal) || '원' else '' end);
  perform public.gm_append_member_memo(toId,
    '[일반] ' || transDate || ' 수강권 양도 받음 ← ' || fromName || ' (' || coalesce(src.name,'') || ' · ' || startDate || '~' || toEndDate ||
    case when sessionBased then ' · 남은 ' || public.gm_fmt_num(remainSessions) || '회' else '' end || ')' ||
    case when feeTotal > 0 and feePayer = '양수인' then ' · 수수료 ' || public.gm_fmt_num(feeTotal) || '원' else '' end);
  select to_jsonb(p) into v_prod from public.gm_products p where p.id = src.product_id;
  return jsonb_build_object('ok', true,
    'message', coalesce(src.name,'') || '을(를) ' || toName || ' 회원에게 양도했습니다. (양도인 종료일 ' || endDate ||
               ' · 양수인 ' || startDate || '~' || toEndDate || ')' ||
               case when feeTotal > 0 then ' · 수수료 ' || public.gm_fmt_num(feeTotal) || '원(' || feePayer || ' 부담) 매출 기록' else '' end,
    'toMemberId', toId, 'toName', toName, 'newMember', createdNew,
    'fromMembership', public.gm_membership_view_json(src, v_prod, v_today::date),
    'toMembership', public.gm_membership_view_json(newMs, v_prod, v_today::date));
end $$;

-- ── 관리자: 기간 일수 연장 (Code.gs extendDays) ──────────────────────────────
create or replace function public.gm_extend_days(p_pin text, p_id text, p_payload jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_payload jsonb := coalesce(p_payload, '{}'::jsonb);
  v_today text := public.gm_today_s();
  row public.gm_memberships%rowtype; v_days int; v_memo text; v_teacher text; v_amount numeric;
  prevEnd text; newEnd text; v_plan jsonb; m public.gm_members%rowtype; v_prod jsonb;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  select * into row from public.gm_memberships where id = p_id;
  if not found then return public.gm_fail('수강권을 찾을 수 없습니다.'); end if;
  if coalesce(row.status,'') = '환불' then return public.gm_fail('환불된 수강권은 연장할 수 없습니다.'); end if;
  v_days := round(public.gm_num(coalesce(v_payload->>'days','')))::int;
  if not (v_days > 0) then return public.gm_fail('연장할 일수를 입력해 주세요.'); end if;
  if v_days > 365 then return public.gm_fail('연장은 한 번에 365일까지 가능합니다.'); end if;
  v_memo := left(public.gm_trim(coalesce(v_payload->>'memo','')), 200);
  v_teacher := left(public.gm_trim(coalesce(v_payload->>'teacher','')), 40);
  v_amount := greatest(0, public.gm_num(coalesce(v_payload->>'amount','0')));
  prevEnd := coalesce(row.end_date, '');
  if public.gm_to_date(prevEnd) is null then return public.gm_fail('수강권 종료일이 없어 연장할 수 없습니다.'); end if;
  if v_amount > 0 then
    v_plan := public.gm_pay_plan_for(array[v_amount], v_payload);
    if not coalesce((v_plan->>'ok')::boolean, false) then return v_plan; end if;
  end if;
  newEnd := public.gm_add_days(prevEnd, v_days);
  update public.gm_memberships set
    original_end = coalesce(nullif(original_end,''), prevEnd),
    end_date = newEnd,
    extend_history = public.gm_append_line(extend_history,
      '[' || v_today || '] 연장 ' || v_days || '일 → 종료일 ' || newEnd || case when v_memo <> '' then ' · ' || v_memo else '' end)
  where id = row.id returning * into row;
  if v_amount > 0 then
    select * into m from public.gm_members where id = row.member_id;
    perform public.gm_add_sale(row.member_id, case when m.id is not null then coalesce(m.name,'') else '' end,
      row.name, '연장', v_plan->>'method', (v_plan->'items'->0->>'amount')::numeric,
      (v_plan->'items'->0->>'discount')::numeric, (v_plan->'splits'->0->>'unpaid')::numeric,
      '연장 ' || v_days || '일' || case when v_memo <> '' then ' · ' || v_memo else '' end,
      v_payload->>'payDate', v_teacher, (v_plan->'splits'->0->>'card')::numeric, (v_plan->'splits'->0->>'cash')::numeric);
  end if;
  perform public.gm_log_history(row, '연장', v_teacher, public.gm_dot1(prevEnd) || ' +' || v_days || '일',
    public.gm_dot_range(row.start_date, newEnd), v_amount, v_memo, '종료일 ' || prevEnd || ' → ' || newEnd);
  perform public.gm_append_member_memo(row.member_id,
    '[일반] ' || v_today || ' 연장 ' || v_days || '일 (' || public.gm_dot_range(row.start_date, newEnd) || ')' ||
    case when v_amount > 0 then ' · ' || public.gm_fmt_num(v_amount) || '원' else '' end ||
    case when v_memo <> '' then ': ' || v_memo else '' end);
  select to_jsonb(p) into v_prod from public.gm_products p where p.id = row.product_id;
  return jsonb_build_object('ok', true,
    'message', coalesce(row.name,'') || '을 ' || v_days || '일 연장했습니다. 종료일이 ' || prevEnd || ' → ' || newEnd || '입니다.' ||
      case when v_amount > 0 then ' 연장비용 ' || public.gm_fmt_num(v_amount) || '원을 매출에 함께 기록했습니다.' else '' end,
    'prevEnd', prevEnd, 'newEnd', newEnd, 'days', v_days, 'amount', v_amount,
    'membership', public.gm_membership_view_json(row, v_prod, v_today::date));
end $$;

-- ── 홀딩 정산 정보 (Code.gs holdSettleInfo_) ────────────────────────────────
create or replace function public.gm_hold_settle_info(p_row public.gm_memberships, p_today text)
returns jsonb
language plpgsql immutable as $$
declare v_start text := coalesce(p_row.hold_start,''); v_end text := coalesce(p_row.extend_end,'');
        v_planned int := 0; v_gap int; v_elapsed int; v_canceled boolean; v_kept int;
begin
  if v_start <> '' and v_end <> '' then
    v_gap := public.gm_diff_days(v_start, v_end);
    if v_gap is not null and v_gap >= 0 then v_planned := v_gap + 1; end if;
  end if;
  v_elapsed := public.gm_diff_days(v_start, p_today);
  if v_elapsed is null or v_elapsed < 0 then v_elapsed := 0; end if;
  v_canceled := (v_start <> '' and v_start > p_today);
  if v_canceled then v_kept := 0;
  elsif v_planned = 0 then v_kept := v_elapsed;
  elsif p_today >= v_end then v_kept := v_planned;
  else v_kept := least(v_elapsed, v_planned);
  end if;
  if v_planned > 0 and v_kept > v_planned then v_kept := v_planned; end if;
  if v_kept < 0 then v_kept := 0; end if;
  return jsonb_build_object('start', v_start, 'end', v_end, 'planned', v_planned, 'elapsed', v_elapsed,
    'kept', v_kept, 'removed', case when v_planned > 0 then v_planned - v_kept else 0 end,
    'canceled', v_canceled, 'legacy', coalesce(p_row.original_end,'') = '');
end $$;

-- ── 홀딩 해제 적용 (Code.gs applyHoldRelease_) ───────────────────────────────
create or replace function public.gm_apply_hold_release(
  p_id text, p_today text, p_note boolean default true, p_teacher text default '', p_reason text default null
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  row public.gm_memberships%rowtype; info jsonb; before_end text; newEnd text; usedBefore int; paused int;
  range_text text; history_line text; detail_text text; memo_line text;
  v_kept int; v_removed int; v_planned int; v_canceled boolean; v_legacy boolean; v_start text; v_end text;
begin
  select * into row from public.gm_memberships where id = p_id;
  if not found then return public.gm_fail('수강권을 찾을 수 없습니다.'); end if;
  info := public.gm_hold_settle_info(row, p_today);
  v_start := info->>'start'; v_end := info->>'end'; v_planned := (info->>'planned')::int;
  v_kept := (info->>'kept')::int; v_removed := (info->>'removed')::int; v_canceled := (info->>'canceled')::boolean;
  v_legacy := (info->>'legacy')::boolean;
  before_end := coalesce(row.end_date, '');
  newEnd := before_end;
  usedBefore := public.gm_hold_used(row);
  if v_end = '' and v_start <> '' then
    paused := public.gm_diff_days(v_start, p_today);
    if paused is null or paused < 0 then paused := 0; end if;
    newEnd := case when paused > 0 then public.gm_add_days(before_end, paused) else before_end end;
    row.original_end := coalesce(nullif(row.original_end,''), before_end);
    row.hold_days := coalesce(row.hold_days,0) + paused;
    row.hold_count := case when paused > 0 then (case when usedBefore > 0 then usedBefore else 1 end)
                           else greatest(0, usedBefore - 1) end;
    v_kept := paused; v_removed := 0;
    info := jsonb_set(info, '{kept}', to_jsonb(v_kept));
    info := jsonb_set(info, '{added}', to_jsonb(paused));
    info := jsonb_set(info, '{removed}', '0'::jsonb);
    info := jsonb_set(info, '{indefinite}', 'true'::jsonb);
  elsif v_legacy then
    newEnd := case when v_kept > 0 then public.gm_add_days(before_end, v_kept) else before_end end;
    row.original_end := before_end;
    v_removed := 0;
    row.hold_days := coalesce(row.hold_days,0) + v_kept;
    if not v_canceled and v_kept > 0 then row.hold_count := coalesce(row.hold_count,0) + 1; end if;
    info := jsonb_set(info, '{removed}', '0'::jsonb);
    info := jsonb_set(info, '{added}', to_jsonb(v_kept));
  else
    newEnd := case when v_removed > 0 then public.gm_add_days(before_end, -v_removed) else before_end end;
    info := jsonb_set(info, '{added}', '0'::jsonb);
    row.hold_days := greatest(0, coalesce(row.hold_days,0) - v_removed);
    if v_kept <= 0 then row.hold_count := greatest(0, coalesce(row.hold_count,0) - 1); end if;
  end if;
  range_text := case when v_start <> '' then
                  case when v_end <> '' then public.gm_dot_range(v_start, v_end) else public.gm_dot1(v_start) || '부터' end
                else '' end;
  row.end_date := newEnd; row.hold_start := ''; row.extend_end := ''; row.extend_reason := '';
  history_line := '[' || p_today || '] ' || case when v_canceled then '연기 취소' else '연기 해제' end || ' ' || range_text ||
                  case when v_kept > 0 then ' → ' || v_kept || '일 반영, 종료일 ' || newEnd else ' (반영 0일)' end ||
                  case when v_removed > 0 then ' · ' || v_removed || '일 되돌림' else '' end;
  row.extend_history := public.gm_append_line(row.extend_history, history_line);
  update public.gm_memberships set
    end_date = row.end_date, hold_start = row.hold_start, extend_end = row.extend_end, extend_reason = row.extend_reason,
    extend_history = row.extend_history, hold_days = row.hold_days, hold_count = row.hold_count, original_end = row.original_end
  where id = p_id
  returning * into row;
  detail_text := case when v_kept > 0 then v_kept || '일 반영' else '반영 0일' end ||
                 case when v_removed > 0 then ' · ' || v_removed || '일 되돌림' else '' end ||
                 case when coalesce(p_reason,'') <> '' then ' · ' || p_reason else '' end;
  perform public.gm_log_history(row, case when v_canceled then '연기취소' else '홀딩해제' end, coalesce(p_teacher,''),
    range_text, public.gm_dot_range(row.start_date, newEnd), 0, '', detail_text);
  if coalesce(p_note, true) then
    memo_line := '[일반] ' || p_today || ' ' || case when v_canceled then '연기 취소' else '연기 해제' end || ' (' || range_text || ')' ||
                 case when v_kept > 0 then ' → ' || v_kept || '일 반영, 종료일 ' || newEnd else ' (반영 0일, 종료일 그대로)' end ||
                 case when v_removed > 0 then ' · ' || v_removed || '일 되돌림' else '' end;
    perform public.gm_append_member_memo(row.member_id, memo_line);
  end if;
  info := jsonb_set(info, '{newEnd}', to_jsonb(newEnd));
  info := jsonb_set(info, '{range}', to_jsonb(range_text));
  info := jsonb_set(info, '{days}', to_jsonb(v_kept));
  return info;
end $$;

-- ── 관리자: 홀딩/연기 설정·해제 (Code.gs setHold) ─────────────────────────────
create or replace function public.gm_set_hold(p_pin text, p_id text, p_hold boolean, p_payload jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_payload jsonb := coalesce(p_payload, '{}'::jsonb);
  v_today text := public.gm_today_s();
  row public.gm_memberships%rowtype; pol jsonb; used int; v_start text; v_indef boolean;
  v_end text; v_want int; v_days int := 0; v_gap int; v_memo text; holdTeacher text;
  prevEnd text; origEnd text; usedHolds int; newEnd text; holdRange text; over boolean := false;
  info jsonb; relTeacher text; rmsg text; v_prod jsonb;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  select * into row from public.gm_memberships where id = p_id;
  if not found then return public.gm_fail('수강권을 찾을 수 없습니다.'); end if;
  if coalesce(row.status,'') = '환불' then return public.gm_fail('환불된 수강권은 연기할 수 없습니다.'); end if;
  select to_jsonb(p) into v_prod from public.gm_products p where p.id = row.product_id;
  if coalesce(p_hold, false) then
    if coalesce(row.hold_start,'') <> '' then
      return public.gm_fail(case when row.hold_start > v_today
        then '이미 연기 예정이 잡혀 있습니다. (연기 취소 후 다시 설정해 주세요.)'
        else '이미 연기 중입니다.' end);
    end if;
    pol := public.gm_hold_policy(coalesce(row.months,1));
    used := public.gm_hold_used(row);
    if used >= (pol->>'times')::int then
      return public.gm_fail('이 수강권은 연기를 ' || (pol->>'times') || '회까지 쓸 수 있습니다. (최대 ' || (pol->>'days') || '일)');
    end if;
    v_start := regexp_replace(coalesce(v_payload->>'startDate',''), '[^0-9-]', '', 'g');
    if public.gm_to_date(v_start) is null then v_start := v_today; end if;
    v_indef := coalesce((v_payload->>'indefinite')::boolean, false);
    v_end := regexp_replace(coalesce(v_payload->>'endDate',''), '[^0-9-]', '', 'g');
    v_want := round(public.gm_num(coalesce(v_payload->>'days','')))::int;
    if v_indef then
      v_end := ''; v_days := 0;
    else
      if public.gm_to_date(v_end) is null then
        v_end := public.gm_add_days(v_start, (case when v_want > 0 then v_want else (pol->>'days')::int end) - 1);
      end if;
      v_gap := public.gm_diff_days(v_start, v_end);
      if v_gap is null then return public.gm_fail('연기 기간을 확인해 주세요.'); end if;
      if v_gap < 0 then return public.gm_fail('연기 종료일이 시작일보다 빠릅니다.'); end if;
      v_days := v_gap + 1;
    end if;
    v_memo := left(public.gm_trim(coalesce(v_payload->>'memo','')), 200);
    holdTeacher := left(public.gm_trim(coalesce(v_payload->>'teacher','')), 40);
    prevEnd := coalesce(row.end_date,'');
    origEnd := coalesce(nullif(row.original_end,''), prevEnd);
    usedHolds := public.gm_hold_used(row);
    newEnd := case when v_indef then prevEnd
                   when public.gm_to_date(prevEnd) is not null then public.gm_add_days(prevEnd, v_days)
                   else prevEnd end;
    holdRange := case when v_indef then public.gm_dot1(v_start) || '부터' else public.gm_dot_range(v_start, v_end) end;
    update public.gm_memberships set
      original_end = origEnd, end_date = newEnd, hold_start = v_start, extend_end = v_end, extend_reason = v_memo,
      hold_days = case when not v_indef then coalesce(hold_days,0) + v_days else coalesce(hold_days,0) end,
      hold_count = usedHolds + 1,
      extend_history = public.gm_append_line(extend_history,
        '[' || v_today || '] ' || case when v_indef then '홀딩 시작 ' else '연기 시작 ' end || holdRange ||
        case when v_indef then ' (기한 없음)' else ' (' || v_days || '일) → 종료일 ' || newEnd || ' (+' || v_days || '일)' end ||
        case when v_memo <> '' then ' · ' || v_memo else '' end)
    where id = row.id returning * into row;
    perform public.gm_log_history(row, '연기', holdTeacher,
      case when v_indef then public.gm_dot1(v_start) || '부터 (기한 없음)' else public.gm_dot_range(v_start, v_end) end,
      public.gm_dot_range(row.start_date, newEnd), 0, v_memo,
      case when v_indef then '무기한 홀딩 · 해제 시 멈춘 날수만큼 종료일 이동' else v_days || '일 · 종료일 +' || v_days || '일' end);
    perform public.gm_append_member_memo(row.member_id,
      '[일반] ' || v_today || ' ' || case when v_indef then '홀딩' else '연기' end || ' (' ||
      case when v_indef then holdRange else public.gm_dot_range(v_start, v_end) || ', ' || v_days || '일' end || ')' ||
      case when v_memo <> '' then ': ' || v_memo else '' end ||
      case when v_indef then ' → 종료일 ' || newEnd || ' 유지' else ' → 종료일 ' || newEnd || ' (+' || v_days || '일)' end);
    over := (not v_indef) and v_days > (pol->>'days')::int;
    return jsonb_build_object('ok', true,
      'message', case when v_indef
        then coalesce(row.name,'') || '을 ' || holdRange || ' 무기한 홀딩했습니다. 해제하면 그때까지 멈춘 날수만큼 종료일이 뒤로 밀립니다.'
        else (case when v_start > v_today then '연기 예정으로 잡았습니다. ' else '' end) || coalesce(row.name,'') || '을 ' ||
             public.gm_dot_range(v_start, v_end) || ' (' || v_days || '일) 연기했습니다. 종료일이 ' || prevEnd || ' → ' || newEnd ||
             '로 ' || v_days || '일 늘어났습니다.' ||
             case when over then ' 기본 한도(' || (pol->>'days') || '일)를 초과한 기간입니다.' else '' end end,
      'holdStart', v_start, 'holdEnd', v_end, 'holdIndefinite', v_indef, 'holdPlanned', v_days,
      'overPolicy', over, 'policyDays', (pol->>'days')::int, 'prevEnd', prevEnd, 'newEnd', newEnd,
      'membership', public.gm_membership_view_json(row, v_prod, v_today::date));
  end if;
  -- 해제
  if coalesce(row.hold_start,'') = '' then return public.gm_fail('연기 중인 수강권이 아닙니다.'); end if;
  relTeacher := left(public.gm_trim(coalesce(v_payload->>'teacher','')), 40);
  info := public.gm_apply_hold_release(row.id, v_today, true, relTeacher, null);
  if not coalesce((info->>'ok')::boolean, true) then return info; end if;
  if (info->>'canceled')::boolean then
    rmsg := '연기 예정을 취소했습니다. (' || (info->>'range') || ' → 종료일 ' || (info->>'newEnd') || ')';
  elsif (info->>'kept')::int > 0 then
    rmsg := '연기를 풀었습니다. ' || (info->>'range') || ' 중 ' || (info->>'kept') || '일이 반영되어 종료일이 ' || (info->>'newEnd') || '까지입니다.';
  else
    rmsg := '연기를 풀었습니다. 반영된 기간이 없어 종료일은 ' || (info->>'newEnd') || ' 그대로입니다.';
  end if;
  if (info->>'removed')::int > 0 then rmsg := rmsg || ' 반영하지 않은 ' || (info->>'removed') || '일은 되돌렸습니다.'; end if;
  select * into row from public.gm_memberships where id = p_id;
  return jsonb_build_object('ok', true, 'message', rmsg,
    'extendedDays', (info->>'kept')::int, 'revertedDays', (info->>'removed')::int,
    'membership', public.gm_membership_view_json(row, v_prod, v_today::date));
end $$;

-- ── 환불 미리보기 코어 (Code.gs refundPreview) ───────────────────────────────
create or replace function public.gm_refund_preview_core(p_id text) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_today text := public.gm_today_s(); row public.gm_memberships%rowtype; s jsonb;
        paid numeric; penalty numeric; fee numeric; usedDays int; used numeric; refund numeric; daily numeric;
begin
  select * into row from public.gm_memberships where id = p_id;
  if not found then return public.gm_fail('수강권을 찾을 수 없습니다.'); end if;
  s := public.gm_settings_json();
  paid := coalesce(row.amount, 0);
  penalty := round(paid * public.gm_num(s->>'환불위약금율') / 100);
  fee := round(paid * public.gm_num(s->>'환불수수료율') / 100);
  usedDays := public.gm_diff_days(row.start_date, v_today);
  if usedDays is null or usedDays < 0 then usedDays := 0; end if;
  daily := public.gm_num(s->>'일일기준가');
  used := usedDays * daily;
  refund := paid - penalty - fee - used;
  if refund < 0 then refund := 0; end if;
  return jsonb_build_object('ok', true, 'paid', paid, 'penalty', penalty, 'fee', fee,
    'usedDays', usedDays, 'usedAmount', used, 'refund', refund,
    'formula', '결제액 ' || public.gm_fmt_num(paid) || ' − 위약금 ' || public.gm_fmt_num(penalty) ||
               ' − 수수료 ' || public.gm_fmt_num(fee) || ' − 이용일수 ' || usedDays || '일×' || public.gm_fmt_num(daily) || '원');
end $$;

create or replace function public.gm_refund_preview(p_pin text, p_id text) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  return public.gm_refund_preview_core(p_id);
end $$;

-- ── 관리자: 환불 (Code.gs refundMembership) ──────────────────────────────────
create or replace function public.gm_refund_membership(p_pin text, p_id text, p_method text, p_custom text default null)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_today text := public.gm_today_s(); row public.gm_memberships%rowtype;
        v_method text; prev jsonb; v_has_custom boolean; v_refund numeric; formula text;
        m public.gm_members%rowtype; v_lockers int[]; i int;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  v_method := case when p_method in ('현금','카드') then p_method else '카드' end;
  select * into row from public.gm_memberships where id = p_id;
  if not found then return public.gm_fail('수강권을 찾을 수 없습니다.'); end if;
  if coalesce(row.status,'') = '환불' then return public.gm_fail('이미 환불된 수강권입니다.'); end if;
  prev := public.gm_refund_preview_core(p_id);
  if not coalesce((prev->>'ok')::boolean, false) then return prev; end if;
  v_has_custom := p_custom is not null
    and regexp_replace(regexp_replace(p_custom, ',', '', 'g'), '[^0-9.-]', '', 'g') <> '';
  v_refund := case when v_has_custom then greatest(0, round(public.gm_num(p_custom))) else (prev->>'refund')::numeric end;
  formula := (prev->>'formula') || case when v_has_custom then ' · 환불금 직접 입력' else '' end;
  update public.gm_memberships set status = '환불', end_date = v_today where id = row.id returning * into row;
  select * into m from public.gm_members where id = row.member_id;
  perform public.gm_add_sale(row.member_id, case when m.id is not null then coalesce(m.name,'') else '' end,
    row.name, '환불', v_method, v_refund, 0, 0, formula, null, null, 0, 0);
  v_lockers := public.gm_member_locker_nos(row.member_id);
  if coalesce(array_length(v_lockers, 1), 0) > 0 then
    for i in 1 .. array_length(v_lockers, 1) loop
      update public.gm_locker_assign set status = '반납', return_date = v_today
       where locker_no = v_lockers[i] and status = '사용';
    end loop;
  end if;
  return jsonb_build_object('ok', true, 'message', '환불 처리했습니다. 환불금 ' || public.gm_fmt_num(v_refund) || '원', 'refund', v_refund);
end $$;

-- ── 관리자: 미납 수납 (Code.gs settleUnpaid) ─────────────────────────────────
create or replace function public.gm_settle_unpaid(p_pin text, p_id text, p_method text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_method text; row public.gm_memberships%rowtype; v_amt numeric; m public.gm_members%rowtype; v_prod jsonb;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  v_method := case when p_method in ('현금','카드') then p_method else '카드' end;
  select * into row from public.gm_memberships where id = p_id;
  if not found then return public.gm_fail('수강권을 찾을 수 없습니다.'); end if;
  v_amt := coalesce(row.unpaid, 0);
  if v_amt <= 0 then return public.gm_fail('미납 금액이 없습니다.'); end if;
  update public.gm_memberships set unpaid = 0 where id = row.id returning * into row;
  select * into m from public.gm_members where id = row.member_id;
  perform public.gm_add_sale(row.member_id, case when m.id is not null then coalesce(m.name,'') else '' end,
    row.name, '수납', v_method, v_amt, 0, 0, '미납 수납', null, null, 0, 0);
  select to_jsonb(p) into v_prod from public.gm_products p where p.id = row.product_id;
  return jsonb_build_object('ok', true,
    'message', '미납 ' || public.gm_fmt_num(v_amt) || '원을 수납 처리했습니다.',
    'membership', public.gm_membership_view_json(row, v_prod, public.gm_today()));
end $$;

-- ── 관리자: 회원 정보 수정 (Code.gs updateMember) ────────────────────────────
create or replace function public.gm_update_member(p_pin text, p_id text, p_patch jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare m public.gm_members%rowtype; v_patch jsonb := coalesce(p_patch, '{}'::jsonb); nm text; v_no text;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  select * into m from public.gm_members where id = p_id;
  if not found then return public.gm_fail('회원을 찾을 수 없습니다.'); end if;
  if jsonb_exists(v_patch, 'name') then
    nm := public.gm_trim(v_patch->>'name');
    if nm = '' then return public.gm_fail('이름을 입력해 주세요.'); end if;
    m.name := nm;
  end if;
  if jsonb_exists(v_patch, 'phone') then m.phone := coalesce(v_patch->>'phone',''); end if;
  if jsonb_exists(v_patch, 'gender') then m.gender := case when v_patch->>'gender' = '여' then '여' else '남' end; end if;
  if jsonb_exists(v_patch, 'birth') then m.birth := coalesce(v_patch->>'birth',''); end if;
  if jsonb_exists(v_patch, 'teacher') then m.teacher := coalesce(v_patch->>'teacher',''); end if;
  if jsonb_exists(v_patch, 'group') then m.group_name := coalesce(v_patch->>'group',''); end if;
  if jsonb_exists(v_patch, 'memo') then m.memo := coalesce(v_patch->>'memo',''); end if;
  if jsonb_exists(v_patch, 'address') then m.address := coalesce(v_patch->>'address',''); end if;
  if jsonb_exists(v_patch, 'point') then m.point := public.gm_num(coalesce(v_patch->>'point','0')); end if;
  if jsonb_exists(v_patch, 'memberNo') then
    -- v10.26 회원번호 수정: 공백 정리 후 '다른' 회원이 쓰는 번호면 거부(만료회원 번호를 휴대폰 전체번호로 바꾸는 것은 허용)
    v_no := public.gm_trim(coalesce(v_patch->>'memberNo', ''));
    if v_no <> '' and exists (select 1 from public.gm_members where no = v_no and id <> m.id) then
      return public.gm_fail('이미 사용 중인 회원번호(' || v_no || ')입니다. 다른 회원이 쓰고 있는 회원번호입니다.');
    end if;
    m.no := v_no;
  end if;
  update public.gm_members set name = m.name, phone = m.phone, gender = m.gender, birth = m.birth,
    teacher = m.teacher, group_name = m.group_name, memo = m.memo, address = m.address, point = m.point, no = m.no
  where id = m.id;
  return jsonb_build_object('ok', true, 'message', '회원 정보를 저장했습니다.', 'member', public.gm_member_view_json(m, public.gm_today()));
end $$;

-- ── 관리자: 회원 삭제 (PIN 확인, Code.gs deleteMember) ───────────────────────
create or replace function public.gm_delete_member(p_pin text, p_id text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare m public.gm_members%rowtype; v_today text := public.gm_today_s();
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  select * into m from public.gm_members where id = p_id;
  if not found then return public.gm_fail('회원을 찾을 수 없습니다.'); end if;
  update public.gm_locker_assign set status = '반납', return_date = v_today where member_id = p_id and status = '사용';
  delete from public.gm_pending_lockers where member_id = p_id;
  delete from public.gm_memberships where member_id = p_id;
  delete from public.gm_sales where member_id = p_id;
  delete from public.gm_attendance where member_id = p_id;
  delete from public.gm_history where member_id = p_id;
  delete from public.gm_members where id = p_id;
  return jsonb_build_object('ok', true, 'message', coalesce(m.name,'') || ' 회원을 삭제했습니다.');
end $$;
-- ── 관리자: 결제 취소 (PIN 확인, Code.gs cancelSale) ─────────────────────────
create or replace function public.gm_cancel_sale(p_pin text, p_row text, p_reason text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare n bigint := round(public.gm_num(p_row))::bigint; t public.gm_sales%rowtype; why text;
        v_pend_cancel int := 0;
begin
  if not public.gm_pin_ok(p_pin) then
    return public.gm_fail('비밀번호가 맞지 않습니다. 결제취소는 관리자 비밀번호(4자리)가 필요합니다.');
  end if;
  perform public.gm_lock();
  if n is null or n < 1 then return public.gm_fail('취소할 결제를 찾을 수 없습니다.'); end if;
  select * into t from public.gm_sales where id = n;
  if not found then return public.gm_fail('취소할 결제를 찾을 수 없습니다.'); end if;
  if coalesce(t.cancel_at,'') <> '' then return public.gm_fail('이미 취소된 결제입니다.'); end if;
  if coalesce(t.kind,'') = '환불' then return public.gm_fail('환불 건은 취소할 수 없습니다. (수강권은 환불 화면에서 다룹니다.)'); end if;
  why := public.gm_trim(p_reason);
  if why = '' then why := '관리자 취소'; end if;
  update public.gm_sales set cancel_at = public.gm_now_s(), cancel_reason = why where id = n;
  update public.gm_pending_lockers
     set status = '취소', memo = public.gm_append_line(memo, '[결제취소] ' || public.gm_now_s() || ' ' || why)
   where sale_id = n and status = '배정대기';
  get diagnostics v_pend_cancel = row_count;
  return jsonb_build_object('ok', true,
    'message', coalesce(t.member_name,'') || ' ' || coalesce(t.membership_name,'') || ' ' ||
               public.gm_fmt_num(coalesce(t.amount,0)) || '원 결제를 취소했습니다. (매출 합계에서 뺐습니다)' ||
               case when v_pend_cancel > 0 then ' · 락커 후지정 대기도 취소했습니다.' else '' end,
    'row', n, 'pendingCanceled', v_pend_cancel);
end $$;

-- ── v10.19 결제 상세 수정 보조 ────────────────────────────────────────────────
create or replace function public.gm_norm_pay_method(m text) returns text
language sql immutable as $$
  select case when public.gm_trim(m) in ('현금','카드','미납','카드+현금') then public.gm_trim(m) else '카드' end
$$;

create or replace function public.gm_split_parent_name(p_memo text) returns text
language sql immutable as $$
  select coalesce((regexp_match(coalesce(p_memo,''), '결합상품 분리\s*·\s*(.+?)\s*포함'))[1], '')
$$;

create or replace function public.gm_is_split_child_memo(p_memo text) returns boolean
language sql immutable as $$
  select position('결합상품 분리' in coalesce(p_memo,'')) > 0
$$;

create or replace function public.gm_linked_membership_row(p_member_id text, p_product text, p_date text)
returns public.gm_memberships
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare r public.gm_memberships%rowtype; best public.gm_memberships%rowtype; v_found boolean := false;
        v_best int; d int; base text;
begin
  if coalesce(p_member_id,'') = '' or coalesce(p_product,'') = '' then return null; end if;
  for r in select * from public.gm_memberships where member_id = p_member_id and name = p_product order by id loop
    base := coalesce(nullif(r.reg_date,''), r.start_date, '');
    d := public.gm_diff_days(base, p_date);
    if d is null then d := 9999; else d := abs(d); end if;
    if not v_found or d < v_best then best := r; v_best := d; v_found := true; end if;
  end loop;
  if not v_found then return null; end if;
  return best;
end $$;

create or replace function public.gm_combo_sibling_row(p_ms public.gm_memberships)
returns public.gm_memberships
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare r public.gm_memberships%rowtype; best public.gm_memberships%rowtype; v_found boolean := false;
        v_best int; d int; base text; v_child boolean; parent_name text; pn text;
begin
  if p_ms.id is null then return null; end if;
  base := coalesce(nullif(p_ms.reg_date,''), p_ms.start_date, '');
  v_child := public.gm_is_split_child_memo(p_ms.memo);
  parent_name := case when v_child then public.gm_split_parent_name(p_ms.memo) else p_ms.name end;
  for r in select * from public.gm_memberships where id <> p_ms.id and member_id = p_ms.member_id order by id loop
    if public.gm_is_split_child_memo(r.memo) = v_child then continue; end if;
    if v_child then
      if parent_name <> '' and r.name <> parent_name then continue; end if;
      if r.product_id <> p_ms.product_id then continue; end if;
    else
      pn := public.gm_split_parent_name(r.memo);
      if (pn <> '' and pn <> p_ms.name) or (pn = '' and r.product_id <> p_ms.product_id) then continue; end if;
    end if;
    d := public.gm_diff_days(coalesce(nullif(r.reg_date,''), r.start_date, ''), base);
    if d is null then d := 9999; else d := abs(d); end if;
    if not v_found or d < v_best then best := r; v_best := d; v_found := true; end if;
  end loop;
  if not v_found then return null; end if;
  return best;
end $$;

-- ── 관리자: 결제 상세 수정 (Code.gs updatePaymentDetail · v10.19 · v10.20 상품 변경) ──
create or replace function public.gm_update_payment_detail(p_pin text, p_row text, p_patch jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
#variable_conflict use_variable
declare
  t public.gm_sales%rowtype; v_patch jsonb := coalesce(p_patch, '{}'::jsonb);
  n bigint := round(public.gm_num(p_row))::bigint;
  v_today text := public.gm_today_s();
  oldDate text; curAmount numeric; curDiscount numeric; curMethodRaw text; curSplit jsonb;
  day text; amount numeric; discount numeric; methodReq text; anySplit boolean;
  card numeric; cash numeric; unpaid numeric; haveMoney boolean; method text;
  teacher text; memo text; memberId text; product text;
  ms public.gm_memberships%rowtype; v_has_ms boolean := false;
  wantDates boolean; wantCounts boolean; msLocked boolean := false;
  newStart text; newEnd text; newTotal numeric; newRemain numeric; msSession boolean;
  sdv text; edv text; tv numeric; rv numeric;
  oldAt text; hm text; msName text := '';
  prevStart text; prevEnd text; prevTotal numeric; prevRemain numeric; prevAmount numeric; prevUnpaid numeric;
  msChanged boolean := false; msWrite boolean := false; sib public.gm_memberships%rowtype; sibChanged boolean := false;
  details text[] := '{}'; detail_text text; fresh_ms public.gm_memberships%rowtype; v_prod jsonb;
  sib_gid text; v_flag boolean;
  -- v10.20 상품 변경
  v_price_req text; v_change_prod boolean := false;
  pr public.gm_prices%rowtype; pd public.gm_products%rowtype; op public.gm_products%rowtype;
  newPriceId text; newProductId text; newName text; newCategory text; newMonths int;
  newCountBased text; newIsSession boolean; sibIsChild boolean := false;
  oldName text; oldPriceId text; oldProdWin text := '종일'; newProdWin text := '종일';
  -- v10.28 락커(후지정) 기간 수정
  v_locker_sale boolean := false;
  v_pend public.gm_pending_lockers%rowtype; v_has_pend boolean := false;
  v_lka public.gm_locker_assign%rowtype; v_has_lka boolean := false;
  v_lk_no int := 0; curLkStart text; curLkEnd text; newLkStart text; newLkEnd text; v_lk_dates_changed boolean := false;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  if n is null or n < 1 then return public.gm_fail('수정할 결제를 찾을 수 없습니다.'); end if;
  select * into t from public.gm_sales where id = n;
  if not found then return public.gm_fail('수정할 결제를 찾을 수 없습니다.'); end if;
  if coalesce(t.cancel_at,'') <> '' then return public.gm_fail('취소된 결제는 수정할 수 없습니다.'); end if;
  if coalesce(t.kind,'') = '환불' then return public.gm_fail('환불 건은 결제 상세에서 수정할 수 없습니다.'); end if;

  oldDate := coalesce(t.date, '');
  curAmount := round(coalesce(t.amount, 0));
  curDiscount := round(coalesce(t.discount, 0));
  curMethodRaw := case when coalesce(t.method,'') <> '' then t.method else '카드' end;
  curSplit := public.gm_sale_split(t.method, t.amount, t.card_amount, t.cash_amount, t.unpaid);

  day := public.gm_valid_ymd(case when jsonb_exists(v_patch, 'date') then v_patch->>'date' else oldDate end);
  if day = '' then return public.gm_fail('결제일을 정확히 입력해 주세요.'); end if;
  if day > v_today then day := v_today; end if;

  amount := case when jsonb_exists(v_patch, 'amount') then round(public.gm_num(v_patch->>'amount')) else curAmount end;
  discount := case when jsonb_exists(v_patch, 'discount') then round(public.gm_num(v_patch->>'discount')) else curDiscount end;
  if amount < 0 or discount < 0 then return public.gm_fail('금액은 0원보다 작을 수 없습니다.'); end if;

  methodReq := case when jsonb_exists(v_patch, 'method') then public.gm_norm_pay_method(v_patch->>'method')
                    else public.gm_norm_pay_method(curMethodRaw) end;
  anySplit := jsonb_exists(v_patch, 'cardAmount') or jsonb_exists(v_patch, 'cashAmount') or jsonb_exists(v_patch, 'unpaid');
  if anySplit then
    card := case when jsonb_exists(v_patch, 'cardAmount') then round(public.gm_num(v_patch->>'cardAmount')) else (curSplit->>'card')::numeric end;
    cash := case when jsonb_exists(v_patch, 'cashAmount') then round(public.gm_num(v_patch->>'cashAmount')) else (curSplit->>'cash')::numeric end;
    unpaid := case when jsonb_exists(v_patch, 'unpaid') then round(public.gm_num(v_patch->>'unpaid')) else (curSplit->>'unpaid')::numeric end;
  elsif jsonb_exists(v_patch, 'method') or jsonb_exists(v_patch, 'amount') then
    if methodReq = '현금' then card := 0; cash := amount; unpaid := 0;
    elsif methodReq = '미납' then card := 0; cash := 0; unpaid := amount;
    elsif methodReq = '카드+현금' then
      card := (curSplit->>'card')::numeric; cash := (curSplit->>'cash')::numeric;
      if card = 0 and cash = 0 then card := amount; cash := 0; end if;
      if card + cash > amount then
        return public.gm_fail('카드+현금 합계 ' || public.gm_fmt_num(card + cash) || '원이 결제금액 ' || public.gm_fmt_num(amount) || '원보다 큽니다.');
      end if;
      unpaid := amount - card - cash;
    else card := amount; cash := 0; unpaid := 0;
    end if;
  else
    card := (curSplit->>'card')::numeric; cash := (curSplit->>'cash')::numeric; unpaid := (curSplit->>'unpaid')::numeric;
  end if;
  if card < 0 or cash < 0 or unpaid < 0 then return public.gm_fail('금액은 0원보다 작을 수 없습니다.'); end if;
  if card + cash + unpaid <> amount then
    return public.gm_fail('카드 ' || public.gm_fmt_num(card) || '원 + 현금 ' || public.gm_fmt_num(cash) ||
      '원 + 미수 ' || public.gm_fmt_num(unpaid) || '원 = ' || public.gm_fmt_num(card + cash + unpaid) ||
      '원이 결제금액 ' || public.gm_fmt_num(amount) || '원과 다릅니다.');
  end if;
  haveMoney := jsonb_exists(v_patch, 'method') or jsonb_exists(v_patch, 'amount')
               or jsonb_exists(v_patch, 'discount') or anySplit;
  if card > 0 and cash > 0 then method := '카드+현금';
  elsif card > 0 then method := '카드';
  elsif cash > 0 then method := '현금';
  elsif unpaid > 0 then method := '미납';
  else method := public.gm_norm_pay_method(methodReq);
  end if;

  teacher := case when jsonb_exists(v_patch, 'teacher')
                  then left(public.gm_trim(coalesce(v_patch->>'teacher','')), 40)
                  else coalesce(t.teacher,'') end;
  memo := case when jsonb_exists(v_patch, 'memo')
               then left(public.gm_trim(coalesce(v_patch->>'memo','')), 500)
               else coalesce(t.memo,'') end;

  memberId := coalesce(t.member_id, '');
  product := coalesce(t.membership_name, '');
  ms := public.gm_linked_membership_row(memberId, product, oldDate);
  v_has_ms := ms.id is not null;

  -- v10.28 락커 결제(후지정·배정 락커): 연결된 후지정 행/락커 배정 행을 찾아 기간을 수정할 수 있게 합니다.
  v_locker_sale := (coalesce(t.kind, '') = '락커') and not v_has_ms;
  if v_locker_sale then
    select * into v_pend from public.gm_pending_lockers where sale_id = n
      order by case when status = '배정대기' then 0 when status = '배정완료' then 1 else 2 end, id limit 1;
    v_has_pend := v_pend.id is not null;
    if v_has_pend and coalesce(v_pend.assigned_locker_no, 0) > 0 then v_lk_no := v_pend.assigned_locker_no; end if;
    if v_lk_no = 0 then v_lk_no := round(public.gm_num(public.gm_digits(coalesce(t.memo, ''))))::int; end if;
    if v_lk_no > 0 then
      select * into v_lka from public.gm_locker_assign
       where locker_no = v_lk_no and member_id = memberId and status = '사용' order by id desc limit 1;
      v_has_lka := v_lka.id is not null;
    end if;
  end if;

  -- v10.20 상품 변경(p_patch.priceId 또는 p_patch.p_price_id) — 연결된 수강권의 상품·가격행을 새 상품으로 바꿉니다.
  v_price_req := coalesce(nullif(public.gm_trim(coalesce(v_patch->>'priceId', '')), ''),
                          nullif(public.gm_trim(coalesce(v_patch->>'p_price_id', '')), ''), '');
  if v_price_req <> '' then
    if not v_has_ms then return public.gm_fail('이 결제에 연결된 수강권이 없어 상품은 바꿀 수 없습니다.'); end if;
    if coalesce(ms.status, '') in ('환불','양도','양도완료') then
      return public.gm_fail('환불·양도된 수강권은 상품을 바꿀 수 없습니다.');
    end if;
    if public.gm_is_split_child_memo(ms.memo) then
      return public.gm_fail('결합상품 분리 레슨권은 상품을 바꿀 수 없습니다.');
    end if;
    if v_price_req <> coalesce(ms.price_id, '') then
      select * into pr from public.gm_prices where id = v_price_req;
      if not found then return public.gm_fail('선택한 상품(가격행)을 찾을 수 없습니다.'); end if;
      select * into pd from public.gm_products where id = pr.product_id;
      if not found then return public.gm_fail('선택한 상품 정보를 찾을 수 없습니다.'); end if;
      if coalesce(pd.active_yn, '') = '미사용' then return public.gm_fail('판매 중지된 상품으로는 바꿀 수 없습니다.'); end if;
      v_change_prod := true;
    end if;
  end if;

  wantDates := jsonb_exists(v_patch, 'startDate') or jsonb_exists(v_patch, 'endDate');
  wantCounts := jsonb_exists(v_patch, 'total') or jsonb_exists(v_patch, 'remain');
  if not v_has_ms and (wantDates or wantCounts) then
    if not v_locker_sale then
      return public.gm_fail('이 결제에 연결된 수강권이 없어 기간·횟수는 수정할 수 없습니다.');
    end if;
    if wantCounts then return public.gm_fail('락커 결제는 시작일·종료일만 수정할 수 있습니다.'); end if;
  end if;
  if v_has_ms then
    msLocked := coalesce(ms.status,'') in ('환불','양도','양도완료');
    if msLocked and (wantDates or wantCounts) then
      return public.gm_fail('환불·양도된 수강권은 기간·횟수를 수정할 수 없습니다.');
    end if;
  end if;
  newStart := case when v_has_ms then coalesce(ms.start_date,'') else '' end;
  newEnd := case when v_has_ms then coalesce(ms.end_date,'') else '' end;
  newTotal := case when v_has_ms then round(coalesce(ms.total_count,0)) else 0 end;
  newRemain := case when v_has_ms then round(coalesce(ms.remain_count,0)) else 0 end;
  msSession := v_has_ms and coalesce(ms.count_based,'') = 'Y';
  oldName := coalesce(ms.name, '');
  oldPriceId := coalesce(ms.price_id, '');
  if v_change_prod then
    newPriceId := pr.id;
    newProductId := pr.product_id;
    newName := public.gm_price_label(pd, pr);
    newCategory := coalesce(nullif(pd.cat_sub, ''), pd.name, '');
    newMonths := coalesce(nullif(pr.months, 0), 1);
    newIsSession := coalesce(pd.session_use, '') = 'Y';
    newCountBased := case when newIsSession then 'Y' else 'N' end;
    msSession := newIsSession;
    newTotal := case when newIsSession then round(coalesce(pr.total_count, 0)) else 0 end;
    newRemain := newTotal;
  end if;

  if v_has_ms and not msLocked then
    if jsonb_exists(v_patch, 'startDate') then
      sdv := public.gm_valid_ymd(v_patch->>'startDate');
      if sdv = '' then return public.gm_fail('시작일을 정확히 입력해 주세요.'); end if;
      newStart := sdv;
    end if;
    if jsonb_exists(v_patch, 'endDate') then
      edv := public.gm_valid_ymd(v_patch->>'endDate');
      if edv = '' then return public.gm_fail('종료일을 정확히 입력해 주세요.'); end if;
      newEnd := edv;
    end if;
    if v_change_prod and not jsonb_exists(v_patch, 'endDate') and newMonths <> coalesce(ms.months, 1) then
      newEnd := public.gm_add_days(newStart, newMonths * 30 - 1);
      wantDates := true;
    end if;
    if newStart <> '' and newEnd <> '' and newEnd < newStart then
      return public.gm_fail('종료일이 시작일보다 빠릅니다.');
    end if;
    if wantCounts then
      if not msSession then return public.gm_fail('기간제 수강권은 총 횟수·잔여 횟수를 바꿀 수 없습니다.'); end if;
      if jsonb_exists(v_patch, 'total') then
        tv := round(public.gm_num(v_patch->>'total'));
        if tv < 0 then return public.gm_fail('총 횟수는 0회보다 작을 수 없습니다.'); end if;
        newTotal := tv;
      end if;
      if jsonb_exists(v_patch, 'remain') then
        rv := round(public.gm_num(v_patch->>'remain'));
        if rv < 0 then return public.gm_fail('잔여 횟수는 0회보다 작을 수 없습니다.'); end if;
        newRemain := rv;
      end if;
      if newRemain > newTotal then
        return public.gm_fail('잔여 횟수(' || public.gm_fmt_num(newRemain) || '회)는 총 횟수(' || public.gm_fmt_num(newTotal) || '회)보다 클 수 없습니다.');
      end if;
    end if;
  end if;

  -- v10.28 락커 결제 기간 수정: 후지정 행(start_date/end_date)·매출 period·배정된 락커 기간을 함께 맞춥니다.
  if v_locker_sale and wantDates then
    curLkStart := ''; curLkEnd := '';
    if v_has_pend then curLkStart := coalesce(v_pend.start_date, ''); curLkEnd := coalesce(v_pend.end_date, ''); end if;
    if v_has_lka then
      if curLkStart = '' then curLkStart := coalesce(v_lka.start_date, ''); end if;
      if curLkEnd = '' then curLkEnd := coalesce(v_lka.end_date, ''); end if;
    end if;
    if curLkStart = '' then curLkStart := oldDate; end if;
    if curLkEnd = '' and curLkStart <> '' then
      curLkEnd := public.gm_add_days(curLkStart, (case when v_has_pend then coalesce(nullif(v_pend.months, 0), 1) else 1 end) * 30 - 1);
    end if;
    newLkStart := public.gm_valid_ymd(curLkStart);
    newLkEnd := public.gm_valid_ymd(curLkEnd);
    if jsonb_exists(v_patch, 'startDate') then
      newLkStart := public.gm_valid_ymd(v_patch->>'startDate');
      if newLkStart = '' then return public.gm_fail('시작일을 정확히 입력해 주세요.'); end if;
      if not jsonb_exists(v_patch, 'endDate') then
        if public.gm_diff_days(curLkStart, curLkEnd) is not null then
          newLkEnd := public.gm_add_days(newLkStart, public.gm_diff_days(curLkStart, curLkEnd));
        end if;
      end if;
    end if;
    if jsonb_exists(v_patch, 'endDate') then
      newLkEnd := public.gm_valid_ymd(v_patch->>'endDate');
      if newLkEnd = '' then return public.gm_fail('종료일을 정확히 입력해 주세요.'); end if;
    end if;
    if newLkStart = '' or newLkEnd = '' then return public.gm_fail('시작일·종료일을 정확히 입력해 주세요.'); end if;
    if newLkEnd < newLkStart then return public.gm_fail('종료일이 시작일보다 빠릅니다.'); end if;
    v_lk_dates_changed := true;
  end if;

  -- 1. 매출내역 수정
  oldAt := coalesce(t.at, '');
  hm := case when length(oldAt) >= 16 then substr(oldAt, 12, 5) else public.gm_time_s() end;
  update public.gm_sales set
    at = day || ' ' || hm,
    date = day,
    membership_name = case when v_change_prod then newName else t.membership_name end,
    method = case when haveMoney then method else t.method end,
    amount = case when haveMoney then amount else t.amount end,
    discount = case when haveMoney then discount else t.discount end,
    unpaid = case when haveMoney then unpaid else t.unpaid end,
    card_amount = case when haveMoney then card else t.card_amount end,
    cash_amount = case when haveMoney then cash else t.cash_amount end,
    teacher = case when jsonb_exists(v_patch, 'teacher') then teacher else t.teacher end,
    memo = case when jsonb_exists(v_patch, 'memo') then memo else t.memo end,
    period = case when v_lk_dates_changed then public.gm_dot_range(newLkStart, newLkEnd) else t.period end
  where id = n returning * into t;
  if haveMoney then
    update public.gm_pending_lockers set amount = t.amount where sale_id = n and status = '배정대기';
  end if;
  if v_lk_dates_changed then
    if v_has_pend then
      update public.gm_pending_lockers set start_date = newLkStart, end_date = newLkEnd where id = v_pend.id;
    end if;
    if v_has_lka then
      update public.gm_locker_assign set start_date = newLkStart, end_date = newLkEnd where id = v_lka.id;
    end if;
  end if;

  -- 2. 연결된 수강권과 결합상품 짝
  if v_has_ms and not msLocked then
    prevStart := coalesce(ms.start_date,''); prevEnd := coalesce(ms.end_date,'');
    prevTotal := round(coalesce(ms.total_count,0)); prevRemain := round(coalesce(ms.remain_count,0));
    prevAmount := round(coalesce(ms.amount,0)); prevUnpaid := round(coalesce(ms.unpaid,0));
    select * into op from public.gm_products where id = coalesce(ms.product_id, '');
    if found and coalesce(op.attend_start, '') <> '' then oldProdWin := op.attend_start || '~' || op.attend_end; end if;
    if v_change_prod and coalesce(pd.attend_start, '') <> '' then newProdWin := pd.attend_start || '~' || pd.attend_end; end if;
    sib := public.gm_combo_sibling_row(ms);
    msChanged := false;
    if newStart <> prevStart then ms.start_date := newStart; msChanged := true; end if;
    if newEnd <> prevEnd then ms.end_date := newEnd; msChanged := true; end if;
    if wantCounts or v_change_prod then
      if newTotal <> prevTotal then ms.total_count := newTotal::int; msChanged := true; end if;
      if newRemain <> prevRemain then ms.remain_count := newRemain::int; msChanged := true; end if;
    end if;
    if haveMoney then
      if amount <> prevAmount then ms.amount := amount; msChanged := true; end if;
      if unpaid <> prevUnpaid then ms.unpaid := unpaid; msChanged := true; end if;
    end if;
    if v_change_prod then
      if ms.price_id <> newPriceId then ms.price_id := newPriceId; msChanged := true; end if;
      if ms.product_id <> newProductId then ms.product_id := newProductId; msChanged := true; end if;
      if ms.name <> newName then ms.name := newName; msChanged := true; end if;
      if ms.category <> newCategory then ms.category := newCategory; msChanged := true; end if;
      if coalesce(ms.months, 1) <> newMonths then ms.months := newMonths; msChanged := true; end if;
      if coalesce(ms.count_based, '') <> newCountBased then ms.count_based := newCountBased; msChanged := true; end if;
      ms.memo := public.gm_append_line(ms.memo, '[상품변경] ' || v_today || ' ' || oldName || ' → ' || newName);
      msChanged := true;
    end if;
    if msChanged then
      update public.gm_memberships set price_id = ms.price_id, product_id = ms.product_id, name = ms.name,
        category = ms.category, months = ms.months, count_based = ms.count_based,
        start_date = ms.start_date, end_date = ms.end_date,
        total_count = ms.total_count, remain_count = ms.remain_count, amount = ms.amount, unpaid = ms.unpaid,
        memo = ms.memo
      where id = ms.id returning * into ms;
    end if;
    if sib.id is not null then
      sibChanged := false;
      if wantDates then
        if newStart <> '' and coalesce(sib.start_date,'') <> newStart then sib.start_date := newStart; sibChanged := true; end if;
        if newEnd <> '' and coalesce(sib.end_date,'') <> newEnd then sib.end_date := newEnd; sibChanged := true; end if;
      end if;
      if wantCounts and coalesce(sib.count_based,'') = 'Y' then
        if round(coalesce(sib.total_count,0)) <> newTotal then sib.total_count := newTotal::int; sibChanged := true; end if;
        if round(coalesce(sib.remain_count,0)) <> newRemain then sib.remain_count := newRemain::int; sibChanged := true; end if;
      end if;
      sibIsChild := public.gm_is_split_child_memo(sib.memo);
      if v_change_prod and sibIsChild then
        if coalesce(sib.product_id,'') <> newProductId then sib.product_id := newProductId; sibChanged := true; end if;
        if coalesce(sib.category,'') <> newCategory then sib.category := newCategory; sibChanged := true; end if;
        if position('결합상품 분리 · ' || oldName || ' 포함' in coalesce(sib.memo,'')) > 0 then
          sib.memo := replace(sib.memo, '결합상품 분리 · ' || oldName || ' 포함', '결합상품 분리 · ' || newName || ' 포함');
          sibChanged := true;
        end if;
      end if;
      if sibChanged then
        update public.gm_memberships set start_date = sib.start_date, end_date = sib.end_date,
          total_count = sib.total_count, remain_count = sib.remain_count,
          product_id = sib.product_id, category = sib.category, memo = sib.memo where id = sib.id;
      end if;
    end if;
    if msChanged then
      detail_text := '';
      if wantDates and (newStart <> prevStart or newEnd <> prevEnd) then
        details := details || ('기간 ' || public.gm_dot_range(prevStart, prevEnd) || ' → ' || public.gm_dot_range(newStart, newEnd));
      end if;
      if (wantCounts or v_change_prod) and (newTotal <> prevTotal or newRemain <> prevRemain) then
        details := details || ('총 ' || public.gm_fmt_num(prevTotal) || '회/잔여 ' || public.gm_fmt_num(prevRemain) ||
          '회 → 총 ' || public.gm_fmt_num(newTotal) || '회/잔여 ' || public.gm_fmt_num(newRemain) || '회');
      end if;
      if haveMoney and amount <> prevAmount then
        details := details || ('금액 ' || public.gm_fmt_num(prevAmount) || '원 → ' || public.gm_fmt_num(amount) || '원');
      end if;
      if haveMoney and unpaid <> prevUnpaid then
        details := details || ('미납 ' || public.gm_fmt_num(prevUnpaid) || '원 → ' || public.gm_fmt_num(unpaid) || '원');
      end if;
      if v_change_prod then
        details := details || ('상품 ' || oldName || ' → ' || newName);
        if coalesce(oldPriceId,'') <> newPriceId then
          details := details || ('가격행 ' || oldPriceId || ' → ' || newPriceId);
        end if;
        if oldProdWin <> newProdWin then
          details := details || ('입장시간 ' || oldProdWin || ' → ' || newProdWin);
        end if;
      end if;
      if coalesce(array_length(details, 1), 0) > 0 then
        detail_text := left(array_to_string(details, ' · '), 200);
        perform public.gm_log_history(ms, case when v_change_prod then '상품변경' else '수정' end,
          teacher, public.gm_dot_range(prevStart, prevEnd),
          public.gm_dot_range(ms.start_date, ms.end_date), amount, memo, detail_text);
      end if;
    end if;
    msName := coalesce(ms.name, '');
  end if;
  select * into fresh_ms from public.gm_memberships where id = ms.id;
  select to_jsonb(p) into v_prod from public.gm_products p where p.id = fresh_ms.product_id;
  return jsonb_build_object('ok', true,
    'message', coalesce(t.member_name,'') || ' ' || coalesce(t.membership_name,'') || ' 결제 상세를 수정했습니다.' ||
               case when msName <> '' then ' (' || msName || ' 수강권에 바로 반영)' else '' end,
    'row', n,
    'sale', public.gm_sale_view_json(t),
    'membership', case when fresh_ms.id is not null then public.gm_membership_view_json(fresh_ms, v_prod, v_today::date) else null end);
end $$;
-- ── 관리자: 횟수권(회차) 내역 (Code.gs numHistory) ───────────────────────────
create or replace function public.gm_num_history(p_pin text, p_id text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_today text := public.gm_today_s();
  ms public.gm_memberships%rowtype; v_view jsonb; v_prod jsonb;
  r public.gm_attendance%rowtype; v_ms jsonb; v_no int := 0; v_counted int := 0;
  v_sessions jsonb := '[]'::jsonb; v_rev jsonb := '[]'::jsonb; i int;
  v_total numeric; v_remain numeric; v_mismatch boolean;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  select * into ms from public.gm_memberships where id = p_id;
  if not found then return public.gm_fail('수강권을 찾을 수 없습니다.'); end if;
  select to_jsonb(p) into v_prod from public.gm_products p where p.id = ms.product_id;
  v_view := public.gm_membership_view_json(ms, v_prod, v_today::date);
  for r in select * from public.gm_attendance where membership_id = p_id order by at asc, id asc loop
    v_ms := public.gm_session_view_json(r);
    if (v_ms->>'counts')::boolean then
      v_no := v_no + 1;
      v_ms := jsonb_set(v_ms, '{no}', to_jsonb(v_no));
      v_counted := v_counted + greatest(1, coalesce((v_ms->>'slots')::int, 1));
    end if;
    v_sessions := v_sessions || jsonb_build_array(v_ms);
  end loop;
  select coalesce(jsonb_agg(x order by ord desc), '[]'::jsonb) into v_rev
    from jsonb_array_elements(v_sessions) with ordinality as t(x, ord);
  v_total := coalesce((v_view->>'total')::numeric, 0);
  v_remain := coalesce((v_view->>'remain')::numeric, 0);
  v_mismatch := coalesce((v_view->>'sessionBased')::boolean, false) and v_total > 0 and (v_counted + v_remain <> v_total);
  return jsonb_build_object('ok', true, 'membership', v_view, 'memberId', v_view->>'memberId',
    'total', v_total, 'remain', v_remain, 'attended', v_counted,
    'sessionBased', coalesce((v_view->>'sessionBased')::boolean, false), 'mismatch', v_mismatch,
    'expectedRemain', greatest(0, v_total - v_counted), 'dailyLimit', v_view->'dailyLimit',
    'window', v_view->>'window', 'sessions', v_rev);
end $$;

-- ── 관리자: 날짜별 출석 (Code.gs dayAttendance) ──────────────────────────────
create or replace function public.gm_day_attendance(p_pin text, p_member_id text, p_date text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_today text := public.gm_today_s(); d text; rows jsonb := '[]'::jsonb; r public.gm_attendance%rowtype;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  d := regexp_replace(coalesce(nullif(p_date,''), v_today), '[^0-9-]', '', 'g');
  if public.gm_to_date(d) is null then return public.gm_fail('날짜를 확인해 주세요.'); end if;
  for r in select * from public.gm_attendance where member_id = p_member_id and date = d order by at asc, id asc loop
    rows := rows || jsonb_build_array(public.gm_attendance_view_json(r));
  end loop;
  return jsonb_build_object('ok', true, 'date', d, 'today', v_today, 'memberId', coalesce(p_member_id,''), 'rows', rows);
end $$;

-- ── 관리자: 수강권 변경 이력 (Code.gs membershipHistory) ─────────────────────
create or replace function public.gm_membership_history(p_pin text, p_id text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare ms public.gm_memberships%rowtype; m public.gm_members%rowtype; rows jsonb := '[]'::jsonb;
        r public.gm_history%rowtype; v_no int := 0; v_prod jsonb; v_tmp jsonb;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  select * into ms from public.gm_memberships where id = p_id;
  if not found then return public.gm_fail('수강권을 찾을 수 없습니다.'); end if;
  for r in select * from public.gm_history where membership_id = p_id order by date asc, id asc loop
    v_no := v_no + 1;
    rows := rows || jsonb_build_array(jsonb_build_object('no', v_no, 'row', r.id, 'date', coalesce(r.date,''),
      'at', coalesce(r.at,''), 'teacher', coalesce(r.teacher,''), 'kind', coalesce(r.kind,''),
      'period', coalesce(r.period,''), 'after', coalesce(r.after_period,''), 'amount', coalesce(r.amount,0),
      'memo', coalesce(r.memo,''), 'detail', coalesce(r.detail,'')));
  end loop;
  select * into m from public.gm_members where id = ms.member_id;
  select to_jsonb(p) into v_prod from public.gm_products p where p.id = ms.product_id;
  return jsonb_build_object('ok', true, 'membershipId', p_id, 'name', coalesce(ms.name,''), 'memberId', ms.member_id,
    'memberName', case when m.id is not null then coalesce(m.name,'') else '' end,
    'teacher', case when m.id is not null then coalesce(m.teacher,'') else '' end,
    'rows', rows, 'count', v_no,
    'membership', public.gm_membership_view_json(ms, v_prod, public.gm_today()));
end $$;

-- ── 관리자: 출석 삭제 (PIN 확인, Code.gs deleteAttendance) ───────────────────
create or replace function public.gm_delete_attendance(p_pin text, p_row text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare n bigint := round(public.gm_num(p_row))::bigint; t public.gm_attendance%rowtype;
        ms public.gm_memberships%rowtype; restored boolean := false; back int; v_res text;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  if n is null or n < 1 then return public.gm_fail('삭제할 출석 기록을 찾을 수 없습니다.'); end if;
  select * into t from public.gm_attendance where id = n;
  if not found then return public.gm_fail('삭제할 출석 기록을 찾을 수 없습니다.'); end if;
  v_res := coalesce(t.result,'');
  back := public.gm_sync_deduct_count(t.memo);
  if coalesce(t.membership_id,'') <> ''
     and v_res in ('정상','관리자출석','레슨예약','레슨','레슨출석','노쇼차감','당일취소차감')
     and position('[미차감]' in coalesce(t.memo,'')) = 0 then
    select * into ms from public.gm_memberships where id = t.membership_id;
    if found and coalesce(ms.count_based,'') = 'Y' then
      update public.gm_memberships set
        remain_count = coalesce(remain_count,0) + back,
        memo = public.gm_append_line(memo, '[출석삭제] ' || public.gm_today_s() || ' ' || coalesce(t.at,'') ||
               ' 회차 삭제 → 잔여 ' || (coalesce(remain_count,0) + back) || '회')
      where id = ms.id;
      restored := true;
    end if;
  end if;
  delete from public.gm_attendance where id = n;
  return jsonb_build_object('ok', true,
    'message', coalesce(t.member_name,'') || ' ' || coalesce(t.at,'') || ' 출석을 삭제했습니다.' ||
      case when restored then ' 잔여 횟수를 ' || back || '회 돌려놓았습니다.' else '' end,
    'restored', restored, 'membershipId', coalesce(t.membership_id,''));
end $$;

-- ── 자동 연동(v10.21): 오늘 수강권 출석 시 오늘의 레슨예약 행에도 실제 방문시간 기록 ──────────
--  · gm_kiosk_checkin(기간제 수강권 출석) · gm_add_admin_attendance 에서 호출합니다.
--  · 회원의 오늘(date) '레슨예약' 행 중 방문시간이 아직 비어 있는(at 길이 < 16) 행을
--    실제 출석 시각으로 채우고 처리결과를 '레슨'(출석완료)으로 바꿉니다.
create or replace function public.gm_stamp_today_lessons(p_member_id text, p_date text, p_hhmm text)
returns int
language plpgsql security definer set search_path = public, pg_temp as $$
declare hh text; n int := 0;
begin
  if coalesce(p_member_id,'') = '' or coalesce(p_date,'') = '' then return 0; end if;
  hh := public.gm_hhmm(p_hhmm);
  if hh = '' then return 0; end if;
  update public.gm_attendance
     set at = p_date || ' ' || hh,
         result = '레슨'
   where member_id = p_member_id
     and date = p_date
     and result = '레슨예약'
     and length(coalesce(at,'')) < 16;
  get diagnostics n = row_count;
  return n;
end $$;

-- ── 관리자: 관리자 출석 추가 (Code.gs addAdminAttendance) ────────────────────
create or replace function public.gm_add_admin_attendance(p_pin text, p_member_id text, p_membership_id text, p_date text, p_time text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_today text := public.gm_today_s(); d text; m public.gm_members%rowtype; ms public.gm_memberships%rowtype;
        t text; hh int; mi int; hhmm text := '10:00'; remain int; note text := ''; memo_text text := '';
        locker_text text; v_lockers int[]; v_stamped int := 0;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  d := regexp_replace(coalesce(nullif(p_date,''), v_today), '[^0-9-]', '', 'g');
  if public.gm_to_date(d) is null then return public.gm_fail('날짜를 확인해 주세요.'); end if;
  if d > v_today then return public.gm_fail('오늘 이후 날짜에는 출석을 넣을 수 없습니다.'); end if;
  select * into m from public.gm_members where id = p_member_id;
  if not found then return public.gm_fail('회원을 찾을 수 없습니다.'); end if;
  select * into ms from public.gm_memberships where id = p_membership_id;
  if not found or ms.member_id <> p_member_id then return public.gm_fail('이 회원의 수강권을 선택해 주세요.'); end if;
  if coalesce(ms.status,'') = '환불' then return public.gm_fail('환불된 수강권에는 출석을 넣을 수 없습니다.'); end if;
  t := public.gm_digits(coalesce(p_time,''));
  if length(t) = 3 then t := '0' || t; end if;
  if length(t) >= 4 then
    hh := substr(t,1,2)::int; mi := substr(t,3,2)::int;
    if hh >= 0 and hh <= 23 and mi >= 0 and mi <= 59 then hhmm := public.gm_pad2(hh) || ':' || public.gm_pad2(mi); end if;
  end if;
  remain := coalesce(ms.remain_count, 0);
  if coalesce(ms.count_based,'') = 'Y' then
    note := ' 레슨권·횟수권은 관리자 출석으로 횟수를 차감하지 않습니다. 횟수는 [개인예약] 회차 창에서 입력해 차감합니다.';
    memo_text := '[미차감]';
  end if;
  v_lockers := public.gm_member_locker_nos(p_member_id);
  locker_text := coalesce(array_to_string(v_lockers, ', '), '');
  insert into public.gm_attendance(at, date, member_id, member_name, membership_id, membership_name, result, remain, locker, exit_at, memo)
  values (d || ' ' || hhmm, d, m.id, coalesce(m.name,''), ms.id, coalesce(ms.name,''), '관리자출석', remain,
          locker_text, '', memo_text);
  -- v10.21: 오늘 출석을 넣으면 오늘의 레슨예약 행에도 실제 출석 시각을 자동 기록(출석 처리)
  if d = v_today then
    v_stamped := public.gm_stamp_today_lessons(m.id, d, hhmm);
  end if;
  return jsonb_build_object('ok', true,
    'message', coalesce(m.name,'') || ' ' || d || ' ' || hhmm || ' 출석을 추가했습니다.' || note ||
      case when v_stamped > 0 then ' 오늘 레슨 예약 ' || v_stamped || '건도 출석 처리했습니다.' else '' end,
    'date', d, 'remain', remain, 'lessonStamped', v_stamped);
end $$;

-- ── 관리자: 레슨 회차 원장 저장 (Code.gs saveLessonRows) ─────────────────────
create or replace function public.gm_save_lesson_rows(p_pin text, p_id text, p_rows jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
#variable_conflict use_variable
declare
  v_today text := public.gm_today_s();
  ms public.gm_memberships%rowtype; m public.gm_members%rowtype; v_has_m boolean;
  rows jsonb := coalesce(p_rows, '[]'::jsonb); v_i int; it jsonb;
  session_based boolean; v_lockers int[]; locker_text text; remain int;
  added int := 0; updated int := 0; removed int := 0; skipped int := 0; over int := 0;
  ms_changed boolean := false;
  v_date text; plan text; visit text; teacher text; memo text; row_no bigint; prev public.gm_attendance%rowtype;
  v_has_prev boolean; at text; at_time text; v_res text;
  to_delete_ids bigint[] := '{}'; del public.gm_attendance%rowtype; v_prod jsonb; v_parts text[] := '{}'; msg text;
  v_remain_out int;
  v_expired boolean; v_add_try int := 0;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  select * into ms from public.gm_memberships where id = p_id;
  if not found then return public.gm_fail('수강권을 찾을 수 없습니다.'); end if;
  if coalesce(ms.status,'') = '환불' then return public.gm_fail('환불된 수강권은 고칠 수 없습니다.'); end if;
  if jsonb_array_length(rows) = 0 then return public.gm_fail('저장할 회차가 없습니다.'); end if;
  -- v10.27: 기간이 끝난(종료일 < 오늘) 수강권에는 새 레슨 예약(새 회차)을 넣을 수 없습니다.
  --   기존 회차 수정·삭제는 그대로 허용합니다.
  v_expired := (coalesce(ms.end_date,'') <> '' and public.gm_to_date(ms.end_date) is not null
                and coalesce(public.gm_diff_days(v_today, ms.end_date), 0) < 0);
  if v_expired then
    for v_i in 0 .. jsonb_array_length(rows) - 1 loop
      it := rows->v_i;
      v_date := regexp_replace(coalesce(it->>'date',''), '[^0-9-]', '', 'g');
      if v_date <> '' then
        row_no := round(public.gm_num(coalesce(it->>'row','')))::bigint;
        v_has_prev := false;
        if row_no > 0 then
          select * into prev from public.gm_attendance where id = row_no;
          v_has_prev := found;
        end if;
        if not v_has_prev then v_add_try := v_add_try + 1; end if;
      end if;
    end loop;
    if v_add_try > 0 then return public.gm_fail('종료된 수강권은 예약할 수 없습니다.'); end if;
  end if;
  select * into m from public.gm_members where id = ms.member_id;
  v_has_m := found;
  session_based := coalesce(ms.count_based,'') = 'Y';
  v_lockers := public.gm_member_locker_nos(ms.member_id);
  locker_text := coalesce(array_to_string(v_lockers, ', '), '');
  remain := coalesce(ms.remain_count, 0);
  for v_i in 0 .. jsonb_array_length(rows) - 1 loop
    it := rows->v_i;
    v_date := regexp_replace(coalesce(it->>'date',''), '[^0-9-]', '', 'g');
    if v_date <> '' and public.gm_to_date(v_date) is null then
      return public.gm_fail('레슨일 날짜를 확인해 주세요. (' || coalesce(it->>'date','') || ')');
    end if;
    plan := public.gm_hhmm(it->>'plan');
    visit := public.gm_hhmm(it->>'visit');
    if public.gm_trim(coalesce(it->>'plan','')) <> '' and plan = '' then
      return public.gm_fail('예약시간을 24시간 형식(HH:MM)으로 정확히 입력해 주세요. (' || coalesce(it->>'plan','') || ')');
    end if;
    if public.gm_trim(coalesce(it->>'visit','')) <> '' and visit = '' then
      return public.gm_fail('방문시간을 24시간 형식(HH:MM)으로 정확히 입력해 주세요. (' || coalesce(it->>'visit','') || ')');
    end if;
    teacher := left(public.gm_trim(coalesce(it->>'teacher','')), 40);
    if teacher = '' and v_has_m then teacher := coalesce(m.teacher,''); end if;
    memo := left(public.gm_trim(coalesce(it->>'memo','')), 200);
    row_no := round(public.gm_num(coalesce(it->>'row','')))::bigint;
    v_has_prev := false;
    if row_no > 0 then
      select * into prev from public.gm_attendance where id = row_no;
      v_has_prev := found;
    end if;
    if v_has_prev and prev.membership_id <> p_id then
      return public.gm_fail('다른 수강권의 기록은 이 화면에서 고칠 수 없습니다.');
    end if;
    if v_date = '' then
      if v_has_prev then to_delete_ids := to_delete_ids || prev.id; continue; end if;
      skipped := skipped + 1; continue;
    end if;
    -- v10.21: 방문시간(visit)이 비어 있으면 예약시간(plan)·10:00 으로 채우지 않고 날짜만 저장합니다.
    --   방문시간은 관리자가 직접 넣거나 회원이 실제 출석(키오스크·관리자 출석)했을 때 자동으로 채워집니다.
    at := coalesce(nullif(visit,''), '');
    at_time := case when at <> '' then v_date || ' ' || at else v_date end;
    if v_has_prev then
      if coalesce(prev.date,'') = v_date and coalesce(prev.at,'') = at_time and coalesce(prev.teacher,'') = teacher
         and coalesce(prev.reserved_time,'') = plan and coalesce(prev.memo,'') = memo then
        skipped := skipped + 1; continue;
      end if;
      update public.gm_attendance set date = v_date, at = at_time, teacher = teacher, reserved_time = plan, memo = memo
       where id = prev.id;
      updated := updated + 1; continue;
    end if;
    if session_based then
      if remain > 0 then remain := remain - 1; ms_changed := true; else over := over + 1; end if;
    end if;
    insert into public.gm_attendance(at, date, member_id, member_name, membership_id, membership_name, result, remain, locker, exit_at, teacher, reserved_time, memo)
    values (at_time, v_date, ms.member_id,
            case when v_has_m then coalesce(m.name,'') else coalesce(ms.member_id,'') end,
            p_id, coalesce(ms.name,''), '레슨예약', case when session_based then remain else 0 end,
            locker_text, '', teacher, plan, memo);
    added := added + 1;
  end loop;
  if coalesce(array_length(to_delete_ids, 1), 0) > 0 then
    for v_i in 1 .. array_length(to_delete_ids, 1) loop
      select * into del from public.gm_attendance where id = to_delete_ids[v_i];
      if found then
        v_res := coalesce(del.result,'');
        if session_based and v_res in ('정상','관리자출석','레슨예약','레슨','레슨출석','노쇼차감','당일취소차감') then
          remain := remain + public.gm_sync_deduct_count(del.memo);
          ms_changed := true;
        end if;
        delete from public.gm_attendance where id = del.id;
        removed := removed + 1;
      end if;
    end loop;
  end if;
  if session_based and ms_changed then
    update public.gm_memberships set remain_count = remain where id = ms.id returning * into ms;
  end if;
  if added > 0 then v_parts := v_parts || ('새 회차 ' || added || '건 등록'); end if;
  if updated > 0 then v_parts := v_parts || (updated || '건 수정'); end if;
  if removed > 0 then v_parts := v_parts || (removed || '건 삭제'); end if;
  if coalesce(array_length(v_parts, 1), 0) = 0 then v_parts := array['바뀐 내용 없음']; end if;
  msg := coalesce(ms.name,'') || ' 회차 원장 — ' || array_to_string(v_parts, ' · ') || '.';
  if session_based then msg := msg || ' 잔여 ' || remain || '회.'; end if;
  if over > 0 then msg := msg || ' 잔여 횟수가 없어 ' || over || '건은 차감하지 않았습니다(횟수정리로 맞춰 주세요).'; end if;
  select to_jsonb(p) into v_prod from public.gm_products p where p.id = ms.product_id;
  v_remain_out := case when session_based then remain else null end;
  return jsonb_build_object('ok', true, 'message', msg, 'added', added, 'updated', updated, 'removed', removed,
    'skipped', skipped, 'over', over, 'remain', v_remain_out,
    'membership', public.gm_membership_view_json(ms, v_prod, v_today::date));
end $$;

-- ── 관리자: 잔여 횟수 정리 (Code.gs adjustRemain) ─────────────────────────────
create or replace function public.gm_adjust_remain(p_pin text, p_id text, p_remain text, p_reason text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_today text := public.gm_today_s(); row public.gm_memberships%rowtype; why text;
        total numeric; want numeric; before numeric; v_diff numeric; v_prod jsonb;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  select * into row from public.gm_memberships where id = p_id;
  if not found then return public.gm_fail('수강권을 찾을 수 없습니다.'); end if;
  if coalesce(row.count_based,'') <> 'Y' then return public.gm_fail('횟수제 수강권만 정리할 수 있습니다.'); end if;
  why := public.gm_trim(p_reason);
  if why = '' then return public.gm_fail('정리 사유를 입력해 주세요.'); end if;
  if length(why) > 200 then why := left(why, 200); end if;
  total := coalesce(row.total_count, 0);
  want := round(public.gm_num(p_remain));
  if want < 0 then want := 0; end if;
  if total > 0 and want > total then
    return public.gm_fail('잔여 횟수는 총 ' || public.gm_fmt_num(total) || '회를 넘을 수 없습니다.');
  end if;
  before := coalesce(row.remain_count, 0);
  if before = want then return public.gm_fail('잔여 횟수가 그대로입니다. (' || public.gm_fmt_num(before) || '회)'); end if;
  v_diff := want - before;
  update public.gm_memberships set
    remain_count = want::int,
    memo = public.gm_append_line(memo, '[횟수정리] ' || v_today || ' ' || public.gm_fmt_num(before) || '회 → ' ||
           public.gm_fmt_num(want) || '회 (' || case when v_diff > 0 then '+' else '' end || public.gm_fmt_num(v_diff) || ') · ' || why)
  where id = row.id returning * into row;
  if want > before then
    perform public.gm_log_history(row, '추가', '', '', public.gm_dot_range(row.start_date, row.end_date), 0, why,
      '횟수 +' || public.gm_fmt_num(v_diff) || '회 (' || public.gm_fmt_num(before) || ' → ' || public.gm_fmt_num(want) || '회)');
  end if;
  select to_jsonb(p) into v_prod from public.gm_products p where p.id = row.product_id;
  return jsonb_build_object('ok', true,
    'message', '잔여 횟수를 ' || public.gm_fmt_num(before) || '회에서 ' || public.gm_fmt_num(want) || '회로 정리했습니다.',
    'membership', public.gm_membership_view_json(row, v_prod, v_today::date));
end $$;
-- ── 관리자: 알림 읽음 (Code.gs markAlertsRead) ───────────────────────────────
create or replace function public.gm_mark_alerts_read(p_pin text, p_ids jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_all boolean := false; ids text[] := '{}'; n int := 0; v_unread int;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  if p_ids is null or p_ids = 'null'::jsonb or (jsonb_typeof(p_ids) = 'array' and jsonb_array_length(p_ids) = 0) then
    v_all := true;
  elsif jsonb_typeof(p_ids) = 'string' then
    if coalesce(p_ids #>> '{}', '') = '' then v_all := true; else ids := array[p_ids #>> '{}']; end if;
  elsif jsonb_typeof(p_ids) = 'array' then
    select coalesce(array_agg(x), '{}') into ids from jsonb_array_elements_text(p_ids) as x;
    if coalesce(array_length(ids, 1), 0) = 0 then v_all := true; end if;
  else
    v_all := true;
  end if;
  if v_all then
    update public.gm_alerts set read_yn = '확인', read_at = public.gm_now_s() where coalesce(read_yn,'') <> '확인';
    get diagnostics n = row_count;
  else
    update public.gm_alerts set read_yn = '확인', read_at = public.gm_now_s()
     where coalesce(read_yn,'') <> '확인' and id = any(ids);
    get diagnostics n = row_count;
  end if;
  select count(*) into v_unread from public.gm_alerts where coalesce(read_yn,'') <> '확인';
  return jsonb_build_object('ok', true,
    'message', case when n > 0 then '알림 ' || n || '건을 읽음 처리했습니다.' else '읽지 않은 알림이 없습니다.' end,
    'read', n, 'unread', v_unread);
end $$;

-- ── 관리자: 기간 자동연장 (Code.gs autoExtendPreview · batchExtend) ──────────
create or replace function public.gm_auto_extend_preview(p_payload jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_payload jsonb := coalesce(p_payload, '{}'::jsonb);
        v_target text := coalesce(nullif(v_payload->>'target',''), '전체');
        v_group text := coalesce(v_payload->>'group','');
        v_today text := public.gm_today_s();
        v_ids text[] := '{}'; v_affected text[] := '{}';
        r record; v jsonb; v_has_prod boolean; v_prod jsonb;
        v_ms_count int := 0; v_locker_count int := 0; v_member_count int;
begin
  select coalesce(array_agg(id), '{}') into v_ids
  from public.gm_members
  where case when v_target = '그룹' and v_group <> '' then coalesce(nullif(group_name,''), '정기회원') = v_group else true end;
  for r in select m, p from public.gm_memberships m left join public.gm_products p on p.id = m.product_id
           where m.member_id = any(v_ids) loop
    v := public.gm_membership_view_json(r.m, to_jsonb(r.p), v_today::date);
    if v->>'status' not in ('유효','만기예정') then continue; end if;
    v_ms_count := v_ms_count + 1;
    if not ((v->>'memberId') = any(v_affected)) then v_affected := v_affected || (v->>'memberId'); end if;
  end loop;
  for r in select locker_no, member_id from public.gm_locker_assign where status = '사용' and member_id = any(v_ids) loop
    v_locker_count := v_locker_count + 1;
    if not (r.member_id = any(v_affected)) then v_affected := v_affected || r.member_id; end if;
  end loop;
  v_member_count := coalesce(array_length(v_affected, 1), 0);
  return jsonb_build_object('ok', true, 'target', v_target, 'group', v_group,
    'days', round(public.gm_num(coalesce(v_payload->>'days','0'))),
    'memberCount', v_member_count, 'msCount', v_ms_count, 'lockerCount', v_locker_count,
    'label', case when v_target = '그룹' then '회원그룹 ' || v_group else '전체 유효회원' end);
end $$;

create or replace function public.gm_batch_extend(p_pin text, p_payload jsonb)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
#variable_conflict use_variable
declare v_payload jsonb := coalesce(p_payload, '{}'::jsonb);
        v_today text := public.gm_today_s();
        due int; do_ms boolean; do_locker boolean; why text; v_target text; v_group text; worker text;
        v_ids text[] := '{}'; v_affected text[] := '{}';
        r record; v jsonb; v_ms_count int := 0; v_locker_count int := 0; v_member_count int;
        samples text[] := '{}'; before text; after text; was text; detail text; v_prov text;
        v_ms_row public.gm_memberships%rowtype; v_prod_row public.gm_products%rowtype;
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  due := round(public.gm_num(coalesce(v_payload->>'days','0')))::int;
  if due = 0 then return public.gm_fail('연장 일수를 입력해 주세요.'); end if;
  if due < -365 or due > 365 then return public.gm_fail('연장 일수는 -365 ~ 365일 사이로 입력해 주세요.'); end if;
  do_ms := (v_payload->'membership') <> 'false'::jsonb;
  do_locker := coalesce((v_payload->>'locker')::boolean, false);
  if not do_ms and not do_locker then return public.gm_fail('연장할 대상을 골라 주세요. (수강권 / 락커)'); end if;
  why := public.gm_trim(coalesce(v_payload->>'memo',''));
  if why = '' then return public.gm_fail('연장 사유를 입력해 주세요. (예: 휴관, 명절)'); end if;
  if length(why) > 200 then why := left(why, 200); end if;
  v_target := coalesce(nullif(v_payload->>'target',''), '전체');
  v_group := coalesce(v_payload->>'group','');
  worker := coalesce(nullif(v_payload->>'worker',''), '관리자');
  select coalesce(array_agg(id), '{}') into v_ids
  from public.gm_members
  where case when v_target = '그룹' and v_group <> '' then coalesce(nullif(group_name,''), '정기회원') = v_group else true end;
  -- 대상 수강권(유효·만기예정)
  for r in select id from public.gm_memberships where member_id = any(v_ids) order by id loop
    select * into v_ms_row from public.gm_memberships where id = r.id;
    select * into v_prod_row from public.gm_products where id = v_ms_row.product_id;
    v := public.gm_membership_view_json(v_ms_row, to_jsonb(v_prod_row), v_today::date);
    if v->>'status' not in ('유효','만기예정') then continue; end if;
    if not (v_ms_row.member_id = any(v_affected)) then v_affected := v_affected || v_ms_row.member_id; end if;
    if do_ms then
      before := coalesce(v_ms_row.end_date, '');
      after := public.gm_add_days(before, due);
      update public.gm_memberships set end_date = after,
        memo = public.gm_append_line(memo, '[기간연장] ' || v_today || ' ' || case when due > 0 then '+' else '' end || due ||
               '일 (' || before || '→' || after || ') · ' || why)
      where id = v_ms_row.id;
      v_ms_count := v_ms_count + 1;
      if array_length(samples, 1) is null or array_length(samples, 1) < 5 then
        samples := samples || (coalesce(v_ms_row.name,'') || ' ' || before || '→' || after);
      end if;
    end if;
  end loop;
  if do_locker then
    for r in select id, member_id, end_date, memo from public.gm_locker_assign
             where status = '사용' and member_id = any(v_ids) loop
      if not (r.member_id = any(v_affected)) then v_affected := v_affected || r.member_id; end if;
      was := coalesce(r.end_date, '');
      update public.gm_locker_assign set end_date = public.gm_add_days(was, due),
        memo = public.gm_append_line(memo, '[기간연장] ' || v_today || ' ' || case when due > 0 then '+' else '' end || due ||
               '일 (' || was || '→' || public.gm_add_days(was, due) || ') · ' || why)
      where id = r.id;
      v_locker_count := v_locker_count + 1;
    end loop;
  end if;
  if v_ms_count = 0 and v_locker_count = 0 then return public.gm_fail('연장할 대상이 없습니다.'); end if;
  v_member_count := coalesce(array_length(v_affected, 1), 0);
  detail := case when do_ms then '수강권 ' || v_ms_count || '건' else '' end ||
            case when do_locker then (case when do_ms then ' / ' else '' end) || '락커 ' || v_locker_count || '건' else '' end ||
            case when coalesce(array_length(samples, 1), 0) > 0 then ' · ' || array_to_string(samples, ', ') else '' end;
  insert into public.gm_extend_log(id, at, date, target, target_desc, days, ms_count, locker_count, actor, reason, detail)
  values (public.gm_next_extend_id(), public.gm_now_s(), v_today,
          case when v_target = '그룹' then '그룹:' || v_group else '전체' end, '회원 ' || v_member_count || '명',
          due, v_ms_count, v_locker_count, worker, why, detail);
  return jsonb_build_object('ok', true,
    'message', case when due > 0 then '+' else '' end || due || '일 일괄 연장했습니다. (수강권 ' || v_ms_count || '건 · 락커 ' || v_locker_count || '건) · ' || why,
    'msCount', v_ms_count, 'lockerCount', v_locker_count, 'memberCount', v_member_count);
end $$;
-- ── 키오스크: 레슨 남은횟수·오늘 레슨 예약 (Code.gs kioskLessonInfo_ · v10.19) ──
--  · 회원관리 DB(gm_memberships · gm_attendance)만 읽습니다.
create or replace function public.gm_kiosk_lesson_info(p_member_id text, p_today text)
returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  passes jsonb := '[]'::jsonb; v_sum_remain numeric := 0; v_sum_total numeric := 0;
  r record; v jsonb; v_ok boolean;
  remain_text text; bk_text text; bk_rows jsonb := '[]'::jsonb;
  b record; plan text; tchr text; label text; atx text; v_teacher text := '';
  v_ms_row public.gm_memberships%rowtype; v_prod_row public.gm_products%rowtype;
begin
  if coalesce(p_member_id, '') <> '' then
    for r in select id from public.gm_memberships where member_id = p_member_id order by id loop
      select * into v_ms_row from public.gm_memberships where id = r.id;
      if coalesce(v_ms_row.count_based, '') <> 'Y' then continue; end if;
      v_ok := public.gm_is_split_child_memo(v_ms_row.memo)
              or position('레슨' in coalesce(v_ms_row.name, '')) > 0
              or position('쿠폰' in coalesce(v_ms_row.name, '')) > 0;
      if not v_ok then continue; end if;
      select * into v_prod_row from public.gm_products where id = v_ms_row.product_id;
      v := public.gm_membership_view_json(v_ms_row, to_jsonb(v_prod_row), p_today::date);
      if v->>'status' in ('환불','양도','만료') then continue; end if;
      passes := passes || jsonb_build_array(jsonb_build_object('id', v->>'id', 'name', coalesce(v->>'name',''),
        'total', coalesce((v->>'total')::numeric,0), 'remain', coalesce((v->>'remain')::numeric,0),
        'status', v->>'status'));
      v_sum_remain := v_sum_remain + coalesce((v->>'remain')::numeric, 0);
      v_sum_total := v_sum_total + coalesce((v->>'total')::numeric, 0);
    end loop;
    select coalesce(jsonb_agg(x order by (x->>'name') collate "C"), '[]'::jsonb) into passes
    from jsonb_array_elements(passes) x;
  end if;
  if jsonb_array_length(passes) = 0 then
    remain_text := '없음';
  elsif jsonb_array_length(passes) = 1 then
    remain_text := public.gm_fmt_num((passes->0->>'remain')::numeric) || ' / ' ||
                   public.gm_fmt_num((passes->0->>'total')::numeric) || '회';
  else
    select string_agg((x->>'name') || ' ' || public.gm_fmt_num((x->>'remain')::numeric) || '/' ||
                      public.gm_fmt_num((x->>'total')::numeric) || '회', ' · ')
      into remain_text from jsonb_array_elements(passes) x;
  end if;
  if coalesce(p_member_id, '') <> '' then
    select coalesce(teacher, '') into v_teacher from public.gm_members where id = p_member_id;
    for b in select * from public.gm_attendance
             where member_id = p_member_id and date = p_today and result in ('레슨예약','레슨') order by id loop
      plan := coalesce(b.reserved_time, '');
      if plan = '' then
        atx := coalesce(b.at, '');
        if length(atx) >= 16 then plan := substr(atx, 12, 5); end if;
      end if;
      tchr := coalesce(b.teacher, '');
      if tchr = '' then tchr := coalesce(v_teacher, ''); end if;
      label := case when plan <> '' then plan || case when tchr <> '' then ' (' || tchr || ')' else '' end
                    else case when tchr <> '' then tchr else '예약' end end;
      if b.result = '레슨' then label := label || ' · 출석완료'; end if;
      bk_rows := bk_rows || jsonb_build_array(jsonb_build_object('time', plan, 'teacher', tchr,
        'result', b.result, 'label', label));
    end loop;
    select coalesce(jsonb_agg(x order by coalesce(x->>'time','') collate "C"), '[]'::jsonb) into bk_rows
    from jsonb_array_elements(bk_rows) x;
  end if;
  if jsonb_array_length(bk_rows) = 0 then bk_text := '오늘 예약 없음';
  else select string_agg(x->>'label', ' / ') into bk_text from jsonb_array_elements(bk_rows) x;
  end if;
  return jsonb_build_object('passes', passes,
    'lessonRemaining', case when jsonb_array_length(passes) > 0 then v_sum_remain else null end,
    'lessonTotal', case when jsonb_array_length(passes) > 0 then v_sum_total else 0 end,
    'lessonRemainText', remain_text, 'lessonBookings', bk_rows, 'lessonBookingText', bk_text);
end $$;

create or replace function public.gm_kiosk_payload(
  p_ms jsonb, p_m public.gm_members, p_locker_text text, p_lockers int[],
  p_ok boolean, p_result text, p_message text, p_lesson jsonb
) returns jsonb
language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object(
    'ok', p_ok, 'result', p_result, 'message', p_message, 'checkedAt', public.gm_now_s(),
    'member', jsonb_build_object('id', p_m.id, 'name', coalesce(p_m.name,''), 'no', coalesce(p_m.no,'')),
    'membership', jsonb_build_object('id', p_ms->>'id', 'name', p_ms->>'name', 'status', p_ms->>'status',
      'remain', p_ms->'remain', 'total', p_ms->'total', 'daysLeft', p_ms->'daysLeft', 'end', p_ms->>'end',
      'sessionBased', p_ms->'sessionBased', 'window', p_ms->>'window'),
    'locker', coalesce(p_locker_text,''), 'lockers', to_jsonb(coalesce(p_lockers, '{}'::int[])),
    'remaining', p_ms->'remain', 'daysLeft', p_ms->'daysLeft',
    'lessonRemaining', coalesce(p_lesson->'lessonRemaining', 'null'::jsonb),
    'lessonTotal', coalesce(p_lesson->'lessonTotal', '0'::jsonb),
    'lessonRemainText', coalesce(p_lesson->>'lessonRemainText', '없음'),
    'lessonPasses', coalesce(p_lesson->'passes', '[]'::jsonb),
    'lessonBookings', coalesce(p_lesson->'lessonBookings', '[]'::jsonb),
    'lessonBookingText', coalesce(p_lesson->>'lessonBookingText', '오늘 예약 없음')
  )
$$;

create or replace function public.gm_kiosk_write_attendance(
  p_member_id text, p_name text, p_ms_id text, p_ms_name text, p_result text, p_remain numeric, p_locker_text text
) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  insert into public.gm_attendance(at, date, member_id, member_name, membership_id, membership_name, result, remain, locker, exit_at)
  values (public.gm_now_s(), public.gm_today_s(), coalesce(p_member_id,''), coalesce(p_name,''), coalesce(p_ms_id,''),
          coalesce(p_ms_name,''), coalesce(p_result,''), coalesce(p_remain,0)::int, coalesce(p_locker_text,''), '');
end $$;

-- ── 키오스크: 상단 안내 (Code.gs checkinInfo) ─────────────────────────────────
create or replace function public.gm_kiosk_info()
returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare s jsonb := public.gm_settings_json(); v_today text := public.gm_today_s();
        visiting int; checkins int; cooldown numeric;
begin
  select count(distinct member_id) into visiting from public.gm_attendance
   where date = v_today and coalesce(exit_at,'') = '' and result in ('정상','재입실','관리자출석','레슨');
  -- v10.25: 오늘 출석은 기록 줄 수가 아니라 출석한 고유 회원 수 (이용권+레슨 2줄도 1명=1 · 회원ID 빈 줄은 각각 1)
  select count(distinct coalesce(nullif(member_id,''), 'row:' || id::text)) into checkins from public.gm_attendance
   where date = v_today and result in ('정상','재입실','관리자출석','레슨');
  cooldown := coalesce(nullif(public.gm_num(s->>'재입실대기분'), 0), 10);
  return jsonb_build_object('ok', true, 'today', v_today,
    'academy', coalesce(nullif(s->>'아카데미명',''), '레이크프리미엄골프아카데미'),
    'phone', coalesce(nullif(s->>'연락처',''), '031-815-3788'),
    'visiting', visiting, 'checkins', checkins, 'cooldown', cooldown);
end $$;

-- ── 키오스크: 연락처 뒤 4자리 조회 (Code.gs lookupCheckin) ─────────────────────
create or replace function public.gm_kiosk_lookup(p_suffix text)
returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_today text := public.gm_today_s();
  v_tail text := public.gm_digits(p_suffix);
  v_now_min int := public.gm_minutes_of(public.gm_time_s());
  s jsonb := public.gm_settings_json();
  v_cooldown numeric;
  m public.gm_members%rowtype;
  v_phone text; v_hit boolean;
  ms public.gm_memberships%rowtype; pd public.gm_products%rowtype; v_has_prod boolean;
  v_view jsonb; list jsonb; v_cnt int; v_latest_at text; v_last_at text; v_last_min int; v_diff int;
  v_blocker text; v_wait int; v_window_ok boolean; v_w int; v_e int; v_pickable boolean;
  v_item jsonb; v_matches jsonb := '[]'::jsonb; v_lockers int[]; v_locker_text text;
begin
  if length(v_tail) < 4 then
    return jsonb_build_object('ok', false, 'message', '연락처 뒤 4자리를 입력해 주세요.', 'matches', '[]'::jsonb);
  end if;
  v_cooldown := coalesce(nullif(public.gm_num(s->>'재입실대기분'), 0), 10);
  for m in select * from public.gm_members order by id loop
    v_phone := public.gm_digits(m.phone);
    v_hit := (length(v_phone) >= 4 and right(v_phone, 4) = v_tail) or coalesce(m.no,'') = v_tail;
    if not v_hit then continue; end if;
    list := '[]'::jsonb;
    for ms in select * from public.gm_memberships where member_id = m.id order by id loop
      select * into pd from public.gm_products where id = ms.product_id;
      v_has_prod := found;
      v_view := public.gm_membership_view_json(ms, case when v_has_prod then to_jsonb(pd) else null end, v_today::date);
      if v_view->>'status' = '환불' then continue; end if;
      select count(*), max(at) into v_cnt, v_latest_at from public.gm_attendance
        where date = v_today and membership_id = v_view->>'id' and result in ('정상','재입실','관리자출석','레슨');
      v_blocker := ''; v_wait := 0; v_last_at := '';
      if v_cnt > 0 then
        v_last_at := case when length(coalesce(v_latest_at,'')) >= 16 then substr(v_latest_at, 12, 5) else '' end;
        v_last_min := public.gm_minutes_of(case when length(coalesce(v_latest_at,'')) >= 16 then substr(v_latest_at, 12, 5) else '' end);
        v_diff := case when v_now_min is not null and v_last_min is not null then v_now_min - v_last_min else 999 end;
        if v_diff < v_cooldown then
          v_blocker := '쿨다운'; v_wait := round(v_cooldown - v_diff)::int;
        elsif coalesce((v_view->>'dailyLimit')::int, 1) > 0 and v_cnt >= coalesce((v_view->>'dailyLimit')::int, 1) then
          v_blocker := '제한';
        end if;
      end if;
      v_window_ok := true;
      if coalesce(v_view->>'windowStart','') <> '' and coalesce(v_view->>'windowEnd','') <> '' then
        v_w := public.gm_minutes_of(v_view->>'windowStart'); v_e := public.gm_minutes_of(v_view->>'windowEnd');
        if v_now_min is not null and v_w is not null and v_e is not null and (v_now_min < v_w or v_now_min > v_e) then
          v_window_ok := false;
        end if;
      end if;
      v_pickable := (v_view->>'status') not in ('만료','환불');
      v_item := jsonb_build_object('id', v_view->>'id', 'name', v_view->>'name', 'status', v_view->>'status',
        'remain', v_view->'remain', 'total', v_view->'total', 'sessionBased', v_view->'sessionBased',
        'daysLeft', v_view->'daysLeft', 'end', v_view->>'end', 'window', v_view->>'window',
        'windowKind', v_view->>'windowKind', 'windowStart', v_view->>'windowStart', 'windowEnd', v_view->>'windowEnd',
        'windowOk', v_window_ok, 'dailyLimit', v_view->'dailyLimit', 'todayCount', v_cnt, 'lastAt', v_last_at,
        'blocker', v_blocker, 'waitMinutes', v_wait, 'pickable', v_pickable);
      list := list || jsonb_build_array(v_item);
    end loop;
    select coalesce(jsonb_agg(x order by case x->>'status'
        when '유효' then 0 when '만기예정' then 1 when '미납' then 2 when '연기' then 3 when '만료' then 4 else 9 end,
        (x->>'id') collate "C"), '[]'::jsonb) into list
    from jsonb_array_elements(list) x;
    v_lockers := public.gm_member_locker_nos(m.id);
    v_locker_text := case when coalesce(array_length(v_lockers, 1), 0) > 0 then array_to_string(v_lockers, ', ') || '번' else '' end;
    v_matches := v_matches || jsonb_build_array(jsonb_build_object('id', m.id, 'no', coalesce(m.no,''),
      'name', coalesce(m.name,''), 'gender', coalesce(m.gender,''), 'phone', coalesce(m.phone,''),
      'lockers', to_jsonb(v_lockers), 'lockerText', v_locker_text, 'memberships', list));
  end loop;
  select coalesce(jsonb_agg(x order by (x->>'name') collate "C"), '[]'::jsonb) into v_matches
  from jsonb_array_elements(v_matches) x;
  if jsonb_array_length(v_matches) = 0 then
    return jsonb_build_object('ok', false, 'message', '등록된 회원을 찾지 못했습니다.', 'matches', '[]'::jsonb);
  end if;
  return jsonb_build_object('ok', true, 'suffix', v_tail, 'matches', v_matches, 'today', v_today, 'cooldown', v_cooldown);
end $$;

-- ── 키오스크: 출석 처리 (Code.gs doCheckin) ──────────────────────────────────
create or replace function public.gm_kiosk_checkin(p_member_id text, p_membership_id text default null)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_today text := public.gm_today_s();
  v_time text := public.gm_time_s();
  m public.gm_members%rowtype;
  v_lesson jsonb;
  r record; v_view jsonb;
  v_has_candidates boolean := false;
  v_pick public.gm_memberships%rowtype; v_pick_prod public.gm_products%rowtype; v_pick_found boolean := false;
  v_first public.gm_memberships%rowtype; v_first_prod public.gm_products%rowtype; v_first_found boolean := false;
  v_cur_ms public.gm_memberships%rowtype; v_cur_prod public.gm_products%rowtype;
  v_now_min int; v_lockers int[]; v_locker_text text; v_cooldown numeric;
  v_cnt int; v_latest_at text; v_last_min int; v_diff int;
  v_s int; v_e int; v_status text; v_session boolean; v_remain numeric;
  v_win_start text; v_win_end text; v_win_kind text; v_daily int;
  v_note text := ''; v_info jsonb; v_rsv public.gm_attendance%rowtype; v_rsv_found boolean := false;
  v_best_gap int; v_gap int; v_plan_min int; v_plan text;
  v_p jsonb; v_empty jsonb := '{}'::jsonb; v_stamped int := 0;
begin
  select * into m from public.gm_members where id = p_member_id;
  if not found then
    v_lesson := public.gm_kiosk_lesson_info('', v_today);
    return public.gm_kiosk_payload('{}'::jsonb, null::public.gm_members, '', '{}'::int[], false, '없음', '회원을 찾을 수 없습니다.', v_lesson);
  end if;
  v_lesson := public.gm_kiosk_lesson_info(p_member_id, v_today);
  v_now_min := public.gm_minutes_of(v_time);
  for r in select id from public.gm_memberships
           where member_id = p_member_id and coalesce(status,'') <> '환불' order by id loop
    select * into v_cur_ms from public.gm_memberships where id = r.id;
    select * into v_cur_prod from public.gm_products where id = v_cur_ms.product_id;
    v_has_candidates := true;
    v_view := public.gm_membership_view_json(v_cur_ms, to_jsonb(v_cur_prod), v_today::date);
    if not v_first_found then v_first := v_cur_ms; v_first_prod := v_cur_prod; v_first_found := true; end if;
    if coalesce(p_membership_id,'') <> '' then
      if not v_pick_found and (v_view->>'id') = p_membership_id then
        v_pick := v_cur_ms; v_pick_prod := v_cur_prod; v_pick_found := true;
      end if;
    else
      if not v_pick_found and (v_view->>'status') in ('유효','만기예정') then
        v_pick := v_cur_ms; v_pick_prod := v_cur_prod; v_pick_found := true;
      end if;
    end if;
  end loop;
  if not v_has_candidates then
    return public.gm_kiosk_payload('{}'::jsonb, m, '', '{}'::int[], false, '없음',
      '등록된 수강권이 없습니다. 프런트에 문의해 주세요.', v_lesson);
  end if;
  if coalesce(p_membership_id,'') <> '' then
    if not v_pick_found then
      return public.gm_kiosk_payload('{}'::jsonb, m, '', '{}'::int[], false, '없음',
        '선택한 수강권을 찾을 수 없습니다.', v_lesson);
    end if;
  elsif not v_pick_found then
    v_pick := v_first; v_pick_prod := v_first_prod;
  end if;

  v_view := public.gm_membership_view_json(v_pick, to_jsonb(v_pick_prod), v_today::date);
  v_status := v_view->>'status';
  v_session := coalesce((v_view->>'sessionBased')::boolean, false);
  v_remain := coalesce((v_view->>'remain')::numeric, 0);
  v_win_start := coalesce(v_view->>'windowStart','');
  v_win_end := coalesce(v_view->>'windowEnd','');
  v_win_kind := coalesce(v_view->>'windowKind','');
  v_daily := coalesce((v_view->>'dailyLimit')::int, 1);

  if coalesce(v_view->>'start','') <> '' and (v_view->>'start') > v_today then
    perform public.gm_alert_log('조기방문', m.id, coalesce(m.name,''), v_view->>'id',
      coalesce(v_view->>'name','') || ' 수강 시작일(' || (v_view->>'start') || ') 전 입실 시도');
  end if;
  v_lockers := public.gm_member_locker_nos(m.id);
  v_locker_text := coalesce(array_to_string(v_lockers, ', '), '');
  v_cooldown := coalesce(nullif(public.gm_num(public.gm_settings_json()->>'재입실대기분'), 0), 10);
  select count(*), max(at) into v_cnt, v_latest_at from public.gm_attendance
    where date = v_today and membership_id = v_view->>'id' and result in ('정상','재입실','관리자출석','레슨');

  if v_status = '만료' then
    perform public.gm_kiosk_write_attendance(m.id, m.name, v_view->>'id', v_view->>'name', '만료', v_remain, v_locker_text);
    return public.gm_kiosk_payload(v_view, m, v_locker_text, v_lockers, true, '만료',
      coalesce(m.name,'') || '님은 수강권이 만료되었습니다. 프런트에 문의해 주세요.', v_lesson);
  end if;
  if v_status = '미납' then
    perform public.gm_kiosk_write_attendance(m.id, m.name, v_view->>'id', v_view->>'name', '미납', v_remain, v_locker_text);
    return public.gm_kiosk_payload(v_view, m, v_locker_text, v_lockers, true, '미납',
      coalesce(m.name,'') || '님은 미납이 있습니다. 프런트에서 수납해 주세요.', v_lesson);
  end if;
  if v_win_start <> '' and v_win_end <> '' then
    v_s := public.gm_minutes_of(v_win_start); v_e := public.gm_minutes_of(v_win_end);
    if v_now_min is not null and v_s is not null and v_e is not null and (v_now_min < v_s or v_now_min > v_e) then
      return public.gm_kiosk_payload(v_view, m, v_locker_text, v_lockers, false, '시간제한',
        public.gm_entry_blocked_message(v_view, v_time), v_lesson)
        || jsonb_build_object('headline', '입장가능한 시간이 아닙니다.', 'windowKind', v_win_kind,
          'windowStart', v_win_start, 'windowEnd', v_win_end, 'windowText', v_win_start || '~' || v_win_end,
          'nowTime', substr(v_time, 1, 5));
    end if;
  end if;
  if v_cnt > 0 then
    v_last_min := public.gm_minutes_of(substr(coalesce(v_latest_at,''), 12, 5));
    v_diff := case when v_now_min is not null and v_last_min is not null then v_now_min - v_last_min else 999 end;
    if v_diff < v_cooldown then
      return public.gm_kiosk_payload(v_view, m, v_locker_text, v_lockers, false, '쿨다운',
        '방금 출석했습니다. ' || round(v_cooldown - v_diff) || '분 뒤에 다시 해 주세요.', v_lesson);
    end if;
    if v_daily > 0 and v_cnt >= v_daily then
      return public.gm_kiosk_payload(v_view, m, v_locker_text, v_lockers, false, '제한',
        '오늘 입실 횟수를 모두 사용했습니다. (' || v_cnt || '/' || v_daily || '회)', v_lesson);
    end if;
    perform public.gm_kiosk_write_attendance(m.id, m.name, v_view->>'id', v_view->>'name', '재입실', v_remain, v_locker_text);
    -- v10.21: 오늘 수강권 출석 → 오늘의 레슨예약 행에도 실제 방문시간 기록(출석 처리)
    v_stamped := public.gm_stamp_today_lessons(m.id, v_today, v_time);
    if v_stamped > 0 then v_lesson := public.gm_kiosk_lesson_info(p_member_id, v_today); end if;
    return public.gm_kiosk_payload(v_view, m, v_locker_text, v_lockers, true, '재입실',
      coalesce(m.name,'') || '님 재입실 확인', v_lesson) || jsonb_build_object('alreadyCheckedIn', true, 'lessonStamped', v_stamped);
  end if;

  -- v10.19: 연기 중이면 출석으로 자동 해제
  if v_status = '연기' then
    v_info := public.gm_apply_hold_release(v_pick.id, v_today, true, '', '출석으로 자동 해제');
    select * into v_pick from public.gm_memberships where id = v_pick.id;
    v_view := public.gm_membership_view_json(v_pick, to_jsonb(v_pick_prod), v_today::date);
    v_session := coalesce((v_view->>'sessionBased')::boolean, false);
    v_remain := coalesce((v_view->>'remain')::numeric, 0);
    v_note := '연기가 자동으로 해제되었습니다.';
  end if;

  if v_session then
    -- 오늘 [개인예약] 회차 중 현재 시각과 가장 가까운 예약
    for r in select * from public.gm_attendance
             where membership_id = v_view->>'id' and date = v_today and result = '레슨예약' order by id loop
      v_rsv := r;
      v_plan_min := public.gm_minutes_of(r.reserved_time);
      v_gap := case when v_plan_min is not null and v_now_min is not null then abs(v_plan_min - v_now_min) else 9999 end;
      if not v_rsv_found or v_gap < v_best_gap then
        v_rsv_found := true; v_best_gap := v_gap; v_plan := coalesce(r.reserved_time,'');
        -- 저장용 id
        v_rsv := r;
      end if;
    end loop;
    if not v_rsv_found then
      return public.gm_kiosk_payload(v_view, m, v_locker_text, v_lockers, false, '레슨예약없음',
        '금일 개인레슨 예약이 없습니다. 하단 [개인예약] 회차 창에서 입력해 주세요.', v_lesson);
    end if;
    update public.gm_attendance set
      at = v_today || ' ' || v_time,
      result = '레슨',
      locker = case when v_locker_text <> '' then v_locker_text else locker end
    where id = v_rsv.id returning * into v_rsv;
    -- v10.21: 출석 처리 뒤의 오늘 레슨 현황(출석완료)을 팝업에 반영
    v_lesson := public.gm_kiosk_lesson_info(p_member_id, v_today);
    v_p := public.gm_kiosk_payload(v_view, m, v_locker_text, v_lockers, true, '레슨',
      coalesce(m.name,'') || '님 개인레슨 출석 완료 (잔여 ' || public.gm_fmt_num(v_remain) || '회)' ||
      case when v_note <> '' then ' · ' || v_note else '' end, v_lesson)
      || jsonb_build_object('alreadyCheckedIn', false,
           'note', '레슨 횟수는 [개인예약] 회차 창에서 입력할 때 차감됩니다. 이 출석으로는 줄지 않습니다.' ||
             case when v_note <> '' then ' ' || v_note else '' end,
           'lesson', jsonb_build_object('date', v_today, 'plan', coalesce(v_rsv.reserved_time,''), 'teacher', coalesce(v_rsv.teacher,'')));
    return v_p;
  end if;

  perform public.gm_kiosk_write_attendance(m.id, m.name, v_view->>'id', v_view->>'name', '정상', v_remain, v_locker_text);
  -- v10.21: 오늘 수강권 출석 → 오늘의 레슨예약 행에도 실제 방문시간 기록(출석 처리)
  v_stamped := public.gm_stamp_today_lessons(m.id, v_today, v_time);
  if v_stamped > 0 then v_lesson := public.gm_kiosk_lesson_info(p_member_id, v_today); end if;
  return public.gm_kiosk_payload(v_view, m, v_locker_text, v_lockers, true, '정상',
    coalesce(m.name,'') || '님 출석 완료' || case when v_note <> '' then ' · ' || v_note else '' end ||
    case when v_stamped > 0 then ' · 오늘 레슨 ' || v_stamped || '건도 출석완료' else '' end, v_lesson)
    || jsonb_build_object('note', v_note, 'alreadyCheckedIn', false, 'lessonStamped', v_stamped);
end $$;

-- ── 관리자 화면: 출석(퇴실) 처리는 키오스크와 같은 함수 사용 (Code.gs checkoutVisitor) ──
create or replace function public.gm_checkout_visitor(p_pin text, p_at text, p_member_id text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_today text := public.gm_today_s(); v_exit text := public.gm_time_s();
        r public.gm_attendance%rowtype; v_cnt int := 0; v_name text := '';
begin
  if not public.gm_pin_ok(p_pin) then return public.gm_fail('관리자 비밀번호가 올바르지 않습니다.'); end if;
  perform public.gm_lock();
  for r in select * from public.gm_attendance
           where at = coalesce(p_at,'') and member_id = coalesce(p_member_id,'') and date = v_today
             and coalesce(exit_at,'') = '' order by id loop
    if v_cnt = 0 then v_name := coalesce(r.member_name,''); end if;
    update public.gm_attendance set exit_at = v_exit where id = r.id;
    v_cnt := v_cnt + 1;
  end loop;
  if v_cnt = 0 then return public.gm_fail('방문 중인 기록을 찾을 수 없습니다.'); end if;
  return jsonb_build_object('ok', true, 'message', v_name || '님 퇴실 처리했습니다.');
end $$;
-- ── 권한: helper 는 모두 회수, 아래 공개 RPC 만 anon/authenticated 실행 허용 ─────────
revoke all on function public.gm_access_kind(text, text) from public, anon, authenticated;
revoke all on function public.gm_add_admin_attendance(text, text, text, text, text) from public, anon, authenticated;
revoke all on function public.gm_add_cash_entry(text, jsonb) from public, anon, authenticated;
revoke all on function public.gm_add_days(text, int) from public, anon, authenticated;
revoke all on function public.gm_add_membership(text, text, jsonb) from public, anon, authenticated;
revoke all on function public.gm_add_sale(text, text, text, text, text, numeric, numeric, numeric, text, text, text, numeric, numeric) from public, anon, authenticated;
revoke all on function public.gm_add_teacher(text, text) from public, anon, authenticated;
revoke all on function public.gm_adjust_remain(text, text, text, text) from public, anon, authenticated;
revoke all on function public.gm_alert_log(text, text, text, text, text) from public, anon, authenticated;
revoke all on function public.gm_append_line(text, text) from public, anon, authenticated;
revoke all on function public.gm_append_member_memo(text, text) from public, anon, authenticated;
revoke all on function public.gm_apply_hold_release(text, text, boolean, text, text) from public, anon, authenticated;
revoke all on function public.gm_assign_locker(text, text, text, text, text, text, jsonb, text, text, text) from public, anon, authenticated;
revoke all on function public.gm_assign_locker_row(text, text, text, text, text, text, text) from public, anon, authenticated;
revoke all on function public.gm_assign_teacher(text, text, jsonb) from public, anon, authenticated;
revoke all on function public.gm_attendance_view_json(public.gm_attendance) from public, anon, authenticated;
revoke all on function public.gm_auto_extend_preview(jsonb) from public, anon, authenticated;
revoke all on function public.gm_batch_extend(text, jsonb) from public, anon, authenticated;
revoke all on function public.gm_build_lesson_split_row(jsonb, public.gm_products, int, text, text) from public, anon, authenticated;
revoke all on function public.gm_build_membership_row(text, text, text, text, text) from public, anon, authenticated;
revoke all on function public.gm_cancel_sale(text, text, text) from public, anon, authenticated;
revoke all on function public.gm_change_locker(text, text, text, text, text) from public, anon, authenticated;
revoke all on function public.gm_check_pin(text) from public, anon, authenticated;
revoke all on function public.gm_checkout_visitor(text, text, text) from public, anon, authenticated;
revoke all on function public.gm_clean_teacher(text) from public, anon, authenticated;
revoke all on function public.gm_combo_sessions(public.gm_prices, public.gm_products) from public, anon, authenticated;
revoke all on function public.gm_combo_sibling_row(public.gm_memberships) from public, anon, authenticated;
revoke all on function public.gm_day_attendance(text, text, text) from public, anon, authenticated;
revoke all on function public.gm_default_teacher() from public, anon, authenticated;
revoke all on function public.gm_delete_attendance(text, text) from public, anon, authenticated;
revoke all on function public.gm_delete_member(text, text) from public, anon, authenticated;
revoke all on function public.gm_delete_price_row(text, text) from public, anon, authenticated;
revoke all on function public.gm_delete_product(text, text) from public, anon, authenticated;
revoke all on function public.gm_delete_teacher(text, text, text) from public, anon, authenticated;
revoke all on function public.gm_diff_days(text, text) from public, anon, authenticated;
revoke all on function public.gm_digits(text) from public, anon, authenticated;
revoke all on function public.gm_dot1(text) from public, anon, authenticated;
revoke all on function public.gm_dot_range(text, text) from public, anon, authenticated;
revoke all on function public.gm_entry_blocked_message(jsonb, text) from public, anon, authenticated;
revoke all on function public.gm_export_all(text) from public, anon, authenticated;
revoke all on function public.gm_extend_days(text, text, jsonb) from public, anon, authenticated;
revoke all on function public.gm_extend_membership(text, text, jsonb) from public, anon, authenticated;
revoke all on function public.gm_fail(text) from public, anon, authenticated;
revoke all on function public.gm_fmt_num(numeric) from public, anon, authenticated;
revoke all on function public.gm_get_admin_data(text, text) from public, anon, authenticated;
revoke all on function public.gm_hhmm(text) from public, anon, authenticated;
revoke all on function public.gm_hold_policy(int) from public, anon, authenticated;
revoke all on function public.gm_hold_settle_info(public.gm_memberships, text) from public, anon, authenticated;
revoke all on function public.gm_hold_used(public.gm_memberships) from public, anon, authenticated;
revoke all on function public.gm_is_split_child_memo(text) from public, anon, authenticated;
revoke all on function public.gm_kiosk_checkin(text, text) from public, anon, authenticated;
revoke all on function public.gm_kiosk_info() from public, anon, authenticated;
revoke all on function public.gm_kiosk_lesson_info(text, text) from public, anon, authenticated;
revoke all on function public.gm_kiosk_lookup(text) from public, anon, authenticated;
revoke all on function public.gm_kiosk_payload(jsonb, public.gm_members, text, int[], boolean, text, text, jsonb) from public, anon, authenticated;
revoke all on function public.gm_kiosk_write_attendance(text, text, text, text, text, numeric, text) from public, anon, authenticated;
revoke all on function public.gm_lesson_split_name(public.gm_products, int, text) from public, anon, authenticated;
revoke all on function public.gm_linked_membership_row(text, text, text) from public, anon, authenticated;
revoke all on function public.gm_lock() from public, anon, authenticated;
revoke all on function public.gm_locker_floor(int) from public, anon, authenticated;
revoke all on function public.gm_locker_rate(text, jsonb) from public, anon, authenticated;
revoke all on function public.gm_locker_target(int, jsonb) from public, anon, authenticated;
revoke all on function public.gm_log_history(public.gm_memberships, text, text, text, text, numeric, text, text, text) from public, anon, authenticated;
revoke all on function public.gm_mark_alerts_read(text, jsonb) from public, anon, authenticated;
revoke all on function public.gm_member_locker_nos(text) from public, anon, authenticated;
revoke all on function public.gm_member_view_json(public.gm_members, date) from public, anon, authenticated;
revoke all on function public.gm_membership_history(text, text) from public, anon, authenticated;
revoke all on function public.gm_membership_view_json(public.gm_memberships, jsonb, date) from public, anon, authenticated;
revoke all on function public.gm_minutes_of(text) from public, anon, authenticated;
revoke all on function public.gm_month_s() from public, anon, authenticated;
revoke all on function public.gm_ms_view_by_id(text, date) from public, anon, authenticated;
revoke all on function public.gm_next_alert_id() from public, anon, authenticated;
revoke all on function public.gm_next_extend_id() from public, anon, authenticated;
revoke all on function public.gm_next_history_id() from public, anon, authenticated;
revoke all on function public.gm_next_la_id() from public, anon, authenticated;
revoke all on function public.gm_next_pl_id() from public, anon, authenticated;
revoke all on function public.gm_next_member_id() from public, anon, authenticated;
revoke all on function public.gm_next_ms_id() from public, anon, authenticated;
revoke all on function public.gm_next_price_id() from public, anon, authenticated;
revoke all on function public.gm_next_product_id() from public, anon, authenticated;
revoke all on function public.gm_norm_pay_method(text) from public, anon, authenticated;
revoke all on function public.gm_now_s() from public, anon, authenticated;
revoke all on function public.gm_num(text) from public, anon, authenticated;
revoke all on function public.gm_num_history(text, text) from public, anon, authenticated;
revoke all on function public.gm_pad2(int) from public, anon, authenticated;
revoke all on function public.gm_pad_num(bigint, int) from public, anon, authenticated;
revoke all on function public.gm_pay_items_from(jsonb, text, text, jsonb) from public, anon, authenticated;
revoke all on function public.gm_pay_plan(text, numeric, numeric, numeric) from public, anon, authenticated;
revoke all on function public.gm_pay_plan_for(numeric[], jsonb) from public, anon, authenticated;
revoke all on function public.gm_pin_ok(text) from public, anon, authenticated;
revoke all on function public.gm_pin_value() from public, anon, authenticated;
revoke all on function public.gm_price_label(public.gm_products, public.gm_prices) from public, anon, authenticated;
revoke all on function public.gm_refresh_alerts() from public, anon, authenticated;
revoke all on function public.gm_refund_membership(text, text, text, text) from public, anon, authenticated;
revoke all on function public.gm_refund_preview(text, text) from public, anon, authenticated;
revoke all on function public.gm_refund_preview_core(text) from public, anon, authenticated;
revoke all on function public.gm_register_member(text, jsonb) from public, anon, authenticated;
revoke all on function public.gm_release_locker(text, text) from public, anon, authenticated;
revoke all on function public.gm_rename_teacher(text, text, text, boolean) from public, anon, authenticated;
revoke all on function public.gm_sale_split(text, numeric, numeric, numeric, numeric) from public, anon, authenticated;
revoke all on function public.gm_sale_view_json(public.gm_sales) from public, anon, authenticated;
revoke all on function public.gm_save_lesson_rows(text, text, jsonb) from public, anon, authenticated;
revoke all on function public.gm_save_price_row(text, jsonb) from public, anon, authenticated;
revoke all on function public.gm_save_product(text, jsonb) from public, anon, authenticated;
revoke all on function public.gm_save_settings(text, jsonb) from public, anon, authenticated;
revoke all on function public.gm_save_teacher_list(jsonb) from public, anon, authenticated;
revoke all on function public.gm_session_view_json(public.gm_attendance) from public, anon, authenticated;
revoke all on function public.gm_set_hold(text, text, boolean, jsonb) from public, anon, authenticated;
revoke all on function public.gm_set_member_teacher(text, text, text) from public, anon, authenticated;
revoke all on function public.gm_set_product_active(text, text, boolean) from public, anon, authenticated;
revoke all on function public.gm_set_setting(text, text, text) from public, anon, authenticated;
revoke all on function public.gm_settings_json() from public, anon, authenticated;
revoke all on function public.gm_settle_unpaid(text, text, text) from public, anon, authenticated;
revoke all on function public.gm_split_parent_name(text) from public, anon, authenticated;
revoke all on function public.gm_stamp_today_lessons(text, text, text) from public, anon, authenticated;
revoke all on function public.gm_sync_deduct_count(text) from public, anon, authenticated;
revoke all on function public.gm_teachers() from public, anon, authenticated;
revoke all on function public.gm_time_s() from public, anon, authenticated;
revoke all on function public.gm_to_date(text) from public, anon, authenticated;
revoke all on function public.gm_today() from public, anon, authenticated;
revoke all on function public.gm_today_s() from public, anon, authenticated;
revoke all on function public.gm_transfer_membership(text, text, jsonb) from public, anon, authenticated;
revoke all on function public.gm_trim(text) from public, anon, authenticated;
revoke all on function public.gm_unique_member_no(text) from public, anon, authenticated;
revoke all on function public.gm_update_member(text, text, jsonb) from public, anon, authenticated;
revoke all on function public.gm_update_payment_detail(text, text, jsonb) from public, anon, authenticated;
revoke all on function public.gm_valid_ymd(text) from public, anon, authenticated;
revoke all on function public.gm_write_pay_items(jsonb, jsonb, jsonb) from public, anon, authenticated;

grant execute on function public.gm_add_admin_attendance(text, text, text, text, text) to anon, authenticated;
grant execute on function public.gm_add_cash_entry(text, jsonb) to anon, authenticated;
grant execute on function public.gm_add_membership(text, text, jsonb) to anon, authenticated;
grant execute on function public.gm_add_teacher(text, text) to anon, authenticated;
grant execute on function public.gm_adjust_remain(text, text, text, text) to anon, authenticated;
grant execute on function public.gm_assign_locker(text, text, text, text, text, text, jsonb, text, text, text) to anon, authenticated;
grant execute on function public.gm_assign_teacher(text, text, jsonb) to anon, authenticated;
grant execute on function public.gm_auto_extend_preview(jsonb) to anon, authenticated;
grant execute on function public.gm_batch_extend(text, jsonb) to anon, authenticated;
grant execute on function public.gm_cancel_sale(text, text, text) to anon, authenticated;
grant execute on function public.gm_change_locker(text, text, text, text, text) to anon, authenticated;
grant execute on function public.gm_check_pin(text) to anon, authenticated;
grant execute on function public.gm_checkout_visitor(text, text, text) to anon, authenticated;
grant execute on function public.gm_day_attendance(text, text, text) to anon, authenticated;
grant execute on function public.gm_delete_attendance(text, text) to anon, authenticated;
grant execute on function public.gm_delete_member(text, text) to anon, authenticated;
grant execute on function public.gm_delete_price_row(text, text) to anon, authenticated;
grant execute on function public.gm_delete_product(text, text) to anon, authenticated;
grant execute on function public.gm_delete_teacher(text, text, text) to anon, authenticated;
grant execute on function public.gm_export_all(text) to anon, authenticated;
grant execute on function public.gm_extend_days(text, text, jsonb) to anon, authenticated;
grant execute on function public.gm_extend_membership(text, text, jsonb) to anon, authenticated;
grant execute on function public.gm_get_admin_data(text, text) to anon, authenticated;
grant execute on function public.gm_kiosk_checkin(text, text) to anon, authenticated;
grant execute on function public.gm_kiosk_info() to anon, authenticated;
grant execute on function public.gm_kiosk_lookup(text) to anon, authenticated;
grant execute on function public.gm_mark_alerts_read(text, jsonb) to anon, authenticated;
grant execute on function public.gm_membership_history(text, text) to anon, authenticated;
grant execute on function public.gm_num_history(text, text) to anon, authenticated;
grant execute on function public.gm_refund_membership(text, text, text, text) to anon, authenticated;
grant execute on function public.gm_refund_preview(text, text) to anon, authenticated;
grant execute on function public.gm_register_member(text, jsonb) to anon, authenticated;
grant execute on function public.gm_release_locker(text, text) to anon, authenticated;
grant execute on function public.gm_rename_teacher(text, text, text, boolean) to anon, authenticated;
grant execute on function public.gm_save_lesson_rows(text, text, jsonb) to anon, authenticated;
grant execute on function public.gm_save_price_row(text, jsonb) to anon, authenticated;
grant execute on function public.gm_save_product(text, jsonb) to anon, authenticated;
grant execute on function public.gm_save_settings(text, jsonb) to anon, authenticated;
grant execute on function public.gm_set_hold(text, text, boolean, jsonb) to anon, authenticated;
grant execute on function public.gm_set_member_teacher(text, text, text) to anon, authenticated;
grant execute on function public.gm_set_product_active(text, text, boolean) to anon, authenticated;
grant execute on function public.gm_settle_unpaid(text, text, text) to anon, authenticated;
grant execute on function public.gm_transfer_membership(text, text, jsonb) to anon, authenticated;
grant execute on function public.gm_update_member(text, text, jsonb) to anon, authenticated;
grant execute on function public.gm_update_payment_detail(text, text, jsonb) to anon, authenticated;
