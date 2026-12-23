-- 보강 신청 + 수업 시간 조사 설치 SQL
-- Supabase 의 SQL Editor 에 통째로 붙여넣고 Run 을 누르면 된다.
-- 여러 번 실행해도 안전하고, 예전 버전 위에 실행하면 새 기능이 더해진다 (쌓인 신청은 그대로).

-- 1. 표 ------------------------------------------------------------------
create table if not exists academy (
  id         uuid primary key default gen_random_uuid(),
  code       text not null unique,
  name       text not null,
  round      text not null default '',
  notice     text not null default '',
  max_pick   int  not null default 3,
  admin_key  text not null,
  created_at timestamptz not null default now(),
  round_started_at timestamptz not null default now(),
  reset_dow  smallint not null default 6      -- ISO 요일. 1=월 … 6=토, 7=일
);
alter table academy add column if not exists notify_topic text not null default '';  -- 휴대폰 알림(ntfy) 주제 이름
alter table academy add column if not exists kind text not null default 'etc';       -- 학원 종류 (화면의 로고와 색)
alter table academy add column if not exists logo text not null default '';          -- 학부모 화면 표지에 나오는 학원 로고 (작게 줄인 그림)
alter table academy add column if not exists tagline text not null default '';       -- 표지의 소개 한 줄
alter table academy add column if not exists photo text not null default '';         -- 표지에 쓸 우리 학원 사진 (작게 줄인 그림)
alter table academy add column if not exists look jsonb not null default '{}';        -- 꾸미기: 표지 그림·색·글씨·화면 구성

create table if not exists slot (
  academy_id uuid not null references academy(id) on delete cascade,
  slot_day   text not null,
  slot_time  text not null,
  capacity   int  not null default 0,
  primary key (academy_id, slot_day, slot_time)
);

create table if not exists booking (
  id           bigint generated always as identity primary key,
  academy_id   uuid not null references academy(id) on delete cascade,
  slot_day     text not null,
  slot_time    text not null,
  student_name text not null,
  phone        text not null,
  memo         text not null default '',
  cancelled    boolean not null default false,
  created_at   timestamptz not null default now(),
  round        text not null default ''
);
alter table booking add column if not exists batch uuid;                 -- 한 번에 보낸 신청 묶음
alter table booking add column if not exists lesson_date date;           -- 실제 보강 날짜
alter table booking add column if not exists confirmed_at timestamptz;   -- 원장이 확정한 시각
alter table booking add column if not exists by_parent boolean not null default false;  -- 학부모가 스스로 취소했는지
-- 반(클래스). 반 하나가 학원 한 줄이라, 보강 시간표·수업 시간 조사·신청·엑셀이 반마다 따로 모인다
alter table academy add column if not exists parent_id uuid references academy(id) on delete cascade;  -- 반이면 본 학원
alter table academy add column if not exists class_name text not null default '';                     -- 반 이름
alter table academy add column if not exists hidden boolean not null default false;                   -- 지운 반 (자료는 남긴다)
create index if not exists booking_academy_created on booking (academy_id, created_at);

alter table academy add column if not exists weeks int not null default 4;                  -- 보강을 몇 주 뒤까지 받을지
alter table academy add column if not exists term_title text not null default '';           -- 수업 시간 조사 이름
alter table academy add column if not exists term_open boolean not null default false;      -- 조사를 받고 있는지
alter table academy add column if not exists term_max int not null default 5;               -- 한 사람이 고를 수 있는 칸 수
alter table academy add column if not exists term_started_at timestamptz not null default now();

-- 보강을 받지 않는 날 (휴원일)
create table if not exists day_off (
  academy_id uuid not null references academy(id) on delete cascade,
  d          date not null,
  primary key (academy_id, d)
);

-- 수업 시간 조사 (반기·학기마다 정규 수업 시간을 모은다). 요일 × 시간 칸과 정원
create table if not exists term_slot (
  academy_id uuid not null references academy(id) on delete cascade,
  slot_day   text not null,
  slot_time  text not null,
  capacity   int  not null default 0,
  primary key (academy_id, slot_day, slot_time)
);
create table if not exists term_pick (
  id           bigint generated always as identity primary key,
  academy_id   uuid not null references academy(id) on delete cascade,
  batch        uuid not null,
  slot_day     text not null,
  slot_time    text not null,
  student_name text not null,
  phone        text not null,
  memo         text not null default '',
  weekly       int  not null default 1,          -- 주 몇 회를 원하는지
  assigned     boolean not null default false,   -- 원장이 이 시간으로 배정했는지
  cancelled    boolean not null default false,
  created_at   timestamptz not null default now()
);
create index if not exists term_pick_academy on term_pick (academy_id, created_at);
-- 끝낸 조사. 이름과 기간만 적어 두고, 응답은 term_pick 에 그대로 있다 (그 기간에 들어온 것이 그 조사의 응답)
create table if not exists term_round (
  id         bigint generated always as identity primary key,
  academy_id uuid not null references academy(id) on delete cascade,
  title      text not null default '',
  started_at timestamptz not null,
  ended_at   timestamptz not null default now()
);
alter table term_round add column if not exists restored boolean not null default false;  -- 되돌려서 다시 지금 조사가 된 것 (목록에서 뺀다)

-- 2. 표를 직접 만지는 길을 막는다 (정책 없음 = 아무도 못 읽고 못 쓴다) -----------
alter table academy   enable row level security;
alter table slot      enable row level security;
alter table booking   enable row level security;
alter table day_off   enable row level security;
alter table term_slot enable row level security;
alter table term_pick enable row level security;
alter table term_round enable row level security;
revoke all on academy, slot, booking, day_off, term_slot, term_pick, term_round from anon, authenticated;

-- 3. 안에서만 쓰는 함수 -------------------------------------------------------
create or replace function mk_admin(p_code text, p_key text)
returns academy language plpgsql stable security definer set search_path to 'public' as $$
declare a academy;
begin
  select * into a from academy where code = p_code and not hidden;
  if not found then raise exception '학원을 찾을 수 없습니다.'; end if;
  if coalesce((select p.admin_key from academy p where p.id = a.parent_id), a.admin_key) is distinct from btrim(coalesce(p_key, '')) then
    raise exception '관리자 비밀번호가 맞지 않습니다.';
  end if;
  return a;
end $$;

-- 휴대폰 알림. 이름·연락처는 절대 넣지 않는다. 알림이 실패해도 신청은 막지 않는다.
do $$ begin create extension if not exists pg_net; exception when others then null; end $$;

create or replace function mk_notify(p_topic text, p_title text, p_message text)
returns boolean language plpgsql security definer set search_path to 'public' as $$
begin
  if coalesce(p_topic, '') = '' or to_regproc('net.http_post') is null then return false; end if;
  execute 'select net.http_post(url := $1, body := $2)'
    using 'https://ntfy.sh/', jsonb_build_object('topic', p_topic, 'title', p_title, 'message', p_message);
  return true;
exception when others then
  return false;
end $$;

-- 그 날짜·시간에 남은 보강 자리. 매주 같은 요일 정원에서 그 날짜 신청 수를 뺀다. 쉬는 날은 0
create or replace function mk_left(p_id uuid, p_d date, p_t text)
returns int language sql stable security definer set search_path to 'public' as $$
  select case when exists (select 1 from day_off o where o.academy_id = p_id and o.d = p_d) then 0
    else greatest(coalesce((select capacity from slot s where s.academy_id = p_id and s.slot_time = p_t
             and s.slot_day = (array['월','화','수','목','금','토','일'])[extract(isodow from p_d)::int]), 0)
         - (select count(*) from booking b where b.academy_id = p_id and b.lesson_date = p_d
             and b.slot_time = p_t and not b.cancelled)::int, 0) end;
$$;

-- 4. 학부모 화면: 남은 자리 "수"만. 이름·연락처는 절대 넣지 않는다 -----------------
-- 보강: 오늘부터 몇 주 뒤까지, 날짜마다 열린 시간
create or replace function get_board(p_code text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare
  a academy;
  nowk timestamp := now() at time zone 'Asia/Seoul';
  today date := (now() at time zone 'Asia/Seoul')::date;
  days text[] := array['월','화','수','목','금','토','일'];
begin
  select * into a from academy where code = p_code and not hidden;
  if not found then raise exception '학원을 찾을 수 없습니다.'; end if;
  return jsonb_build_object(
    'academy', a.name, 'kind', a.kind, 'notice', a.notice, 'maxPick', a.max_pick,
    'today', to_char(today, 'YYYY-MM-DD'), 'until', to_char(today + a.weeks * 7 - 1, 'YYYY-MM-DD'),
    'termOpen', a.term_open, 'classes', (select coalesce(jsonb_agg(jsonb_build_object('code', c.code, 'name', c.class_name) order by c.created_at), '[]'::jsonb)
                from academy c where c.parent_id = a.id and not c.hidden),
    -- 쉬는 날과 이미 지난 시간은 내보내지 않는다
    'slots', (select coalesce(jsonb_agg(jsonb_build_object(
                'date', to_char(today + n, 'YYYY-MM-DD'), 'day', s.slot_day, 'time', s.slot_time, 'cap', s.capacity,
                'left', mk_left(a.id, today + n, s.slot_time))
                order by n, s.slot_time), '[]'::jsonb)
              from generate_series(0, a.weeks * 7 - 1) n
              join slot s on s.academy_id = a.id and s.capacity > 0
                and s.slot_day = days[extract(isodow from today + n)::int]
              where not exists (select 1 from day_off o where o.academy_id = a.id and o.d = today + n)
                and (n > 0 or s.slot_time > to_char(nowk, 'HH24:MI')))
  );
end $$;

-- 수업 시간 조사: 요일 × 시간 표. 남은 자리 = 정원 - 원장이 배정한 수
create or replace function get_term(p_code text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare a academy; days text[] := array['월','화','수','목','금','토','일'];
begin
  select * into a from academy where code = p_code and not hidden;
  if not found then raise exception '학원을 찾을 수 없습니다.'; end if;
  return jsonb_build_object(
    'academy', a.name, 'kind', a.kind, 'title', a.term_title, 'open', a.term_open, 'maxPick', a.term_max,
    'days', to_jsonb(days), 'classes', (select coalesce(jsonb_agg(jsonb_build_object('code', c.code, 'name', c.class_name) order by c.created_at), '[]'::jsonb)
                from academy c where c.parent_id = a.id and not c.hidden),
    'slots', case when not a.term_open then '[]'::jsonb else
             (select coalesce(jsonb_agg(jsonb_build_object(
                'day', s.slot_day, 'time', s.slot_time, 'cap', s.capacity,
                'left', greatest(s.capacity - (select count(*) from term_pick p
                          where p.academy_id = a.id and p.slot_day = s.slot_day and p.slot_time = s.slot_time
                            and p.assigned and not p.cancelled and p.created_at >= a.term_started_at)::int, 0))
                order by s.slot_time, array_position(days, s.slot_day)), '[]'::jsonb)
              from term_slot s where s.academy_id = a.id and s.capacity > 0) end
  );
end $$;

-- 5. 신청 ----------------------------------------------------------------
create or replace function mk_person(p_name text, p_phone text, out v_name text, out v_phone text)
language plpgsql immutable set search_path to 'public' as $$
begin
  v_name := btrim(coalesce(p_name, '')); v_phone := btrim(coalesce(p_phone, ''));
  if char_length(v_name) not between 1 and 20 then
    raise exception '학생 이름을 1~20자로 적어 주세요.';
  end if;
  if v_phone !~ '^[-0-9[:space:]]{9,15}$' then
    raise exception '연락처를 숫자로 적어 주세요. 예: 010-0000-0000';
  end if;
end $$;

create or replace function submit_booking(p_code text, p_name text, p_phone text, p_memo text, p_picks jsonb)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  a academy;
  nowk timestamp := now() at time zone 'Asia/Seoul';
  today date := (now() at time zone 'Asia/Seoul')::date;
  days text[] := array['월','화','수','목','금','토','일'];
  v_name text; v_phone text;
  v_memo  text := left(btrim(coalesce(p_memo, '')), 300);
  v_batch uuid := gen_random_uuid();
  pick jsonb; d text; t text; ld date;
  seen text[] := '{}'; acc jsonb := '[]'; rej jsonb := '[]';
begin
  select * into a from academy where code = p_code and not hidden;
  if not found then raise exception '학원을 찾을 수 없습니다.'; end if;
  select * into v_name, v_phone from mk_person(p_name, p_phone);
  if p_picks is null or jsonb_typeof(p_picks) <> 'array' or jsonb_array_length(p_picks) = 0 then
    raise exception '가능한 시간을 하나 이상 골라 주세요.';
  end if;
  if jsonb_array_length(p_picks) > a.max_pick then
    raise exception '시간은 %개까지 고를 수 있습니다.', a.max_pick;
  end if;

  -- 이 잠금이 없으면 두 사람이 동시에 누를 때 정원을 넘겨 들어간다
  perform pg_advisory_xact_lock(hashtext(p_code));

  for pick in select * from jsonb_array_elements(p_picks) loop
    d := pick->>'date'; t := pick->>'time';
    if d is null or t is null or (d || ' ' || t) = any(seen) then continue; end if;
    seen := seen || (d || ' ' || t);
    begin ld := d::date; exception when others then ld := null; end;
    if ld is null or ld < today or ld > today + a.weeks * 7 - 1
       or (ld = today and t <= to_char(nowk, 'HH24:MI')) or mk_left(a.id, ld, t) <= 0 then
      rej := rej || jsonb_build_object('date', d, 'time', t);
    else
      insert into booking (academy_id, slot_day, slot_time, student_name, phone, memo, round, batch, lesson_date)
        values (a.id, days[extract(isodow from ld)::int], t, v_name, v_phone, v_memo, a.round, v_batch, ld);
      acc := acc || jsonb_build_object('date', to_char(ld, 'YYYY-MM-DD'), 'day', days[extract(isodow from ld)::int], 'time', t);
    end if;
  end loop;

  if jsonb_array_length(acc) = 0 then
    raise exception '고르신 시간이 방금 모두 마감되었습니다. 다른 시간을 골라 주세요.';
  end if;
  perform mk_notify(a.notify_topic, a.name || ' 보강 신청',
    '새 보강 신청이 들어왔습니다 (' || to_char((acc->0->>'date')::date, 'FMMM/FMDD') || ' ' || (acc->0->>'day') || ' ' || (acc->0->>'time')
    || case when jsonb_array_length(acc) > 1 then ' 외 ' || (jsonb_array_length(acc) - 1) || '개' else '' end
    || '). 원장 화면에서 확인해 주세요.');
  return jsonb_build_object('accepted', acc, 'rejected', rej, 'name', v_name, 'batch', v_batch);
end $$;

-- 수업 시간 조사 응답. 같은 이름·연락처로 다시 보내면 앞서 보낸 것(배정 전)을 새 것으로 바꾼다
create or replace function submit_term(p_code text, p_name text, p_phone text, p_memo text, p_weekly int, p_picks jsonb)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  a academy; v_name text; v_phone text;
  v_memo  text := left(btrim(coalesce(p_memo, '')), 300);
  v_batch uuid := gen_random_uuid();
  pick jsonb; d text; t text; cap int; cnt int; n_old int;
  seen text[] := '{}'; acc jsonb := '[]'; rej jsonb := '[]';
begin
  select * into a from academy where code = p_code and not hidden;
  if not found then raise exception '학원을 찾을 수 없습니다.'; end if;
  if not a.term_open then raise exception '지금은 수업 시간 조사 기간이 아닙니다.'; end if;
  select * into v_name, v_phone from mk_person(p_name, p_phone);
  if p_weekly is null or p_weekly not between 1 and 7 then
    raise exception '주 몇 회인지 골라 주세요.';
  end if;
  if p_picks is null or jsonb_typeof(p_picks) <> 'array' or jsonb_array_length(p_picks) = 0 then
    raise exception '가능한 시간을 하나 이상 골라 주세요.';
  end if;
  if jsonb_array_length(p_picks) > a.term_max then
    raise exception '시간은 %개까지 고를 수 있습니다.', a.term_max;
  end if;

  perform pg_advisory_xact_lock(hashtext(p_code));
  for pick in select * from jsonb_array_elements(p_picks) loop
    d := pick->>'day'; t := pick->>'time';
    if d is null or t is null or (d || ' ' || t) = any(seen) then continue; end if;
    seen := seen || (d || ' ' || t);
    select capacity into cap from term_slot where academy_id = a.id and slot_day = d and slot_time = t;
    select count(*) into cnt from term_pick where academy_id = a.id and slot_day = d and slot_time = t
      and assigned and not cancelled and created_at >= a.term_started_at;
    if cap is null or cap <= 0 or cnt >= cap then
      rej := rej || jsonb_build_object('day', d, 'time', t);
    else
      acc := acc || jsonb_build_object('day', d, 'time', t);
    end if;
  end loop;
  if jsonb_array_length(acc) = 0 then
    raise exception '고르신 시간이 방금 모두 마감되었습니다. 다른 시간을 골라 주세요.';
  end if;

  update term_pick set cancelled = true
    where academy_id = a.id and student_name = v_name and not assigned and not cancelled
      and created_at >= a.term_started_at
      and regexp_replace(phone, '[^0-9]', '', 'g') = regexp_replace(v_phone, '[^0-9]', '', 'g');
  get diagnostics n_old = row_count;
  insert into term_pick (academy_id, batch, slot_day, slot_time, student_name, phone, memo, weekly)
    select a.id, v_batch, x->>'day', x->>'time', v_name, v_phone, v_memo, p_weekly from jsonb_array_elements(acc) x;

  perform mk_notify(a.notify_topic, a.name || ' 수업 시간 조사',
    '새 수업 시간 응답이 들어왔습니다 (' || jsonb_array_length(acc) || '개 시간). 원장 화면에서 확인해 주세요.');
  return jsonb_build_object('accepted', acc, 'rejected', rej, 'name', v_name, 'replaced', n_old > 0, 'batch', v_batch);
end $$;

-- 학부모가 자기 신청의 결과를 본다. 신청할 때 받은 번호(batch)를 아는 사람에게만 보인다.
-- 이름·전화번호로 찾게 하지 않는다: 남이 아이 이름과 번호만 알아도 일정을 볼 수 있게 되기 때문이다
create or replace function get_my(p_code text, p_batches jsonb)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare a academy; today date := (now() at time zone 'Asia/Seoul')::date; ids uuid[];
begin
  select * into a from academy where code = p_code and not hidden;
  if not found then raise exception '학원을 찾을 수 없습니다.'; end if;
  select coalesce(array_agg(x::uuid), '{}') into ids from (
    select x from jsonb_array_elements_text(case when jsonb_typeof(p_batches) = 'array' then p_batches else '[]'::jsonb end) x
    where x ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' limit 20) t;
  return jsonb_build_object(
    'bookings', (select coalesce(jsonb_agg(jsonb_build_object(
        'batch', b.batch, 'name', b.student_name, 'date', to_char(b.lesson_date, 'YYYY-MM-DD'), 'day', b.slot_day, 'time', b.slot_time,
        'status', case when b.cancelled then '취소' when b.confirmed_at is not null then '확정' else '신청' end,
        'canCancel', not b.cancelled and b.lesson_date > today) order by b.lesson_date, b.slot_time), '[]'::jsonb)
      from booking b where b.academy_id = a.id and b.batch = any(ids) and b.lesson_date >= today),
    'term', (select coalesce(jsonb_agg(jsonb_build_object(
        'batch', p.batch, 'name', p.student_name, 'weekly', p.weekly, 'day', p.slot_day, 'time', p.slot_time, 'assigned', p.assigned)
        order by array_position(array['월','화','수','목','금','토','일'], p.slot_day), p.slot_time), '[]'::jsonb)
      from term_pick p where p.academy_id = a.id and p.batch = any(ids) and not p.cancelled and p.created_at >= a.term_started_at)
  );
end $$;

-- 학부모가 스스로 취소한다. 당일 것은 막는다(급한 변경은 전화로). 원장에게 알림이 간다
create or replace function cancel_my(p_code text, p_batch uuid)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare a academy; today date := (now() at time zone 'Asia/Seoul')::date; n int;
begin
  select * into a from academy where code = p_code and not hidden;
  if not found then raise exception '학원을 찾을 수 없습니다.'; end if;
  update booking set cancelled = true, by_parent = true
    where academy_id = a.id and batch = p_batch and not cancelled and lesson_date > today;
  get diagnostics n = row_count;
  if n = 0 then raise exception '취소할 수 있는 신청이 없습니다. 당일 보강은 학원으로 연락해 주세요.'; end if;
  perform mk_notify(a.notify_topic, a.name || ' 보강 취소', '학부모가 보강 신청을 취소했습니다. 원장 화면에서 확인해 주세요.');
  return jsonb_build_object('cancelled', n);
end $$;

-- 6. 원장 화면 -------------------------------------------------------------
create or replace function get_admin_board(p_code text, p_key text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare
  a academy;
  today date := (now() at time zone 'Asia/Seoul')::date;
  m0 date;
  days text[] := array['월','화','수','목','금','토','일'];
  times text[]; ttimes text[];
begin
  a := mk_admin(p_code, p_key);
  m0 := date_trunc('month', today)::date;
  -- 기본 시간(13~20시)에 원장이 따로 연 시간을 더한다
  select array_agg(t order by t) into times from (
    select to_char(h, 'FM00') || ':00' as t from generate_series(13, 20) h
    union select slot_time from slot where academy_id = a.id) x;
  select array_agg(t order by t) into ttimes from (
    select to_char(h, 'FM00') || ':00' as t from generate_series(13, 20) h
    union select slot_time from term_slot where academy_id = a.id) x;
  return jsonb_build_object(
    'academy', a.name, 'kind', a.kind, 'notice', a.notice, 'maxPick', a.max_pick, 'weeks', a.weeks,
    'code', a.code, 'klass', a.class_name,
    'classes', (select coalesce(jsonb_agg(jsonb_build_object('code', c.code, 'name', c.class_name, 'main', c.parent_id is null,
                  'waiting', (select count(distinct b.batch) from booking b where b.academy_id = c.id and not b.cancelled
                                and b.confirmed_at is null and b.lesson_date >= today),
                  'term', (select count(distinct p.batch) from term_pick p where p.academy_id = c.id and not p.cancelled
                             and p.created_at >= c.term_started_at))
                  order by c.parent_id is not null, c.created_at), '[]'::jsonb)
                from academy c where not c.hidden and coalesce(a.parent_id, a.id) in (c.id, c.parent_id)),
    'notifyTopic', a.notify_topic, 'canNotify', to_regproc('net.http_post') is not null,
    'today', to_char(today, 'YYYY-MM-DD'), 'until', to_char(today + a.weeks * 7 - 1, 'YYYY-MM-DD'),
    'days', to_jsonb(days), 'times', to_jsonb(times),
    -- 매주 되풀이되는 보강 시간과 정원
    'cells', (select coalesce(jsonb_agg(jsonb_build_object('day', s.slot_day, 'time', s.slot_time, 'cap', s.capacity)), '[]'::jsonb)
              from slot s where s.academy_id = a.id and s.capacity > 0),
    'offs', (select coalesce(jsonb_agg(to_char(o.d, 'YYYY-MM-DD') order by o.d), '[]'::jsonb)
             from day_off o where o.academy_id = a.id and o.d >= m0),
    -- 이번 달 1일 이후 날짜의 보강 신청
    -- shortcut: 최근 500건까지만 보낸다, 한 달에 500건을 넘는 학원이 생기면 달 단위로 나눠 받기
    'list', (select coalesce(jsonb_agg(row_to_json(r) order by r.id desc), '[]'::jsonb) from (
               select b.id, b.batch, to_char(b.created_at at time zone 'Asia/Seoul', 'FMMM/FMDD HH24:MI') as at,
                      b.student_name as name, b.phone, b.slot_day as day, b.slot_time as time,
                      to_char(b.lesson_date, 'YYYY-MM-DD') as date, b.memo,
                      case when b.cancelled then '취소' when b.confirmed_at is not null then '확정' else '신청' end as status,
                      b.by_parent as "byParent", b.confirmed_at is not null as "wasConfirmed"
               from booking b where b.academy_id = a.id and b.lesson_date >= m0
               order by b.id desc limit 500) r),
    'newestId', (select coalesce(max(id), 0) from booking b where b.academy_id = a.id)
              + (select coalesce(max(id), 0) from term_pick p where p.academy_id = a.id),
    'pastCount', (select count(*) from booking b where b.academy_id = a.id and (b.lesson_date < m0 or b.lesson_date is null)),
    'term', jsonb_build_object(
      'title', a.term_title, 'open', a.term_open, 'maxPick', a.term_max, 'times', to_jsonb(ttimes),
      'cells', (select coalesce(jsonb_agg(jsonb_build_object('day', s.slot_day, 'time', s.slot_time, 'cap', s.capacity)), '[]'::jsonb)
                from term_slot s where s.academy_id = a.id and s.capacity > 0),
      'picks', (select coalesce(jsonb_agg(row_to_json(r) order by r.id), '[]'::jsonb) from (
                 select p.id, p.batch, to_char(p.created_at at time zone 'Asia/Seoul', 'FMMM/FMDD HH24:MI') as at,
                        p.student_name as name, p.phone, p.memo, p.weekly, p.slot_day as day, p.slot_time as time, p.assigned
                 from term_pick p where p.academy_id = a.id and not p.cancelled and p.created_at >= a.term_started_at
                 order by p.id) r),
      'pastCount', (select count(distinct batch) from term_pick p where p.academy_id = a.id and p.created_at < a.term_started_at),
      -- 끝낸 조사 목록 (최근 것부터)
      'rounds', (select coalesce(jsonb_agg(row_to_json(x) order by x.id desc), '[]'::jsonb) from (
         select r.id, r.title, to_char(r.started_at at time zone 'Asia/Seoul', 'YYYY-MM-DD') as "from",
                to_char(r.ended_at at time zone 'Asia/Seoul', 'YYYY-MM-DD') as "to",
                (select count(distinct p.student_name || regexp_replace(p.phone, '[^0-9]', '', 'g')) from term_pick p
                   where p.academy_id = a.id and not p.cancelled and p.created_at >= r.started_at and p.created_at < r.ended_at) as students,
                (select count(*) from term_pick p where p.academy_id = a.id and not p.cancelled and p.assigned
                   and p.created_at >= r.started_at and p.created_at < r.ended_at) as assigned
         from term_round r where r.academy_id = a.id and not r.restored order by r.id desc limit 30) x))
  );
end $$;

create or replace function mk_slot_check(p_day text, p_time text, p_cap int, p_max int)
returns void language plpgsql immutable set search_path to 'public' as $$
begin
  if p_day is null or p_day <> all (array['월','화','수','목','금','토','일']) then
    raise exception '요일이 올바르지 않습니다.';
  end if;
  if p_time is null or p_time !~ '^[0-2][0-9]:[0-5][0-9]$' then
    raise exception '시간은 14:00 처럼 적어 주세요.';
  end if;
  if p_cap is null or p_cap not between 0 and p_max then
    raise exception '정원은 0~%명 사이로 정해 주세요.', p_max;
  end if;
end $$;

-- 보강 시간: 매주 그 요일·시간에 받을 정원
create or replace function set_capacity(p_code text, p_key text, p_day text, p_time text, p_cap int)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare a academy;
begin
  a := mk_admin(p_code, p_key);
  perform mk_slot_check(p_day, p_time, p_cap, 20);
  insert into slot (academy_id, slot_day, slot_time, capacity) values (a.id, p_day, p_time, p_cap)
    on conflict (academy_id, slot_day, slot_time) do update set capacity = excluded.capacity;
  return get_admin_board(p_code, p_key);
end $$;

-- 쉬는 날: 그 날짜는 보강을 받지 않는다
create or replace function set_day_off(p_code text, p_key text, p_date date, p_off boolean)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare a academy;
begin
  a := mk_admin(p_code, p_key);
  if p_date is null then raise exception '날짜가 올바르지 않습니다.'; end if;
  if p_off then insert into day_off (academy_id, d) values (a.id, p_date) on conflict do nothing;
  else delete from day_off where academy_id = a.id and d = p_date; end if;
  return get_admin_board(p_code, p_key);
end $$;

-- 확정: 이 시간으로 정하고, 같이 보낸 나머지 시간은 자리를 비워 준다
create or replace function confirm_booking(p_code text, p_key text, p_id bigint)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare a academy; b booking;
begin
  a := mk_admin(p_code, p_key);
  update booking set confirmed_at = now() where id = p_id and academy_id = a.id and not cancelled returning * into b;
  if not found then raise exception '신청을 찾을 수 없습니다.'; end if;
  update booking set cancelled = true
    where academy_id = a.id and batch = b.batch and id <> b.id and confirmed_at is null and not cancelled;
  return get_admin_board(p_code, p_key);
end $$;

-- 지우지 않고 취소 표시만 한다
create or replace function cancel_booking(p_code text, p_key text, p_id bigint)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare a academy;
begin
  a := mk_admin(p_code, p_key);
  update booking set cancelled = true where id = p_id and academy_id = a.id;
  if not found then raise exception '신청을 찾을 수 없습니다.'; end if;
  return get_admin_board(p_code, p_key);
end $$;

-- 되돌리기: 취소·확정을 풀어 '신청' 상태로. 그 사이 자리가 찼으면 되돌릴 수 없다.
create or replace function undo_booking(p_code text, p_key text, p_id bigint)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare a academy; b booking;
begin
  a := mk_admin(p_code, p_key);
  perform pg_advisory_xact_lock(hashtext(p_code));
  select * into b from booking where id = p_id and academy_id = a.id;
  if not found then raise exception '신청을 찾을 수 없습니다.'; end if;
  if b.cancelled and mk_left(a.id, b.lesson_date, b.slot_time) <= 0 then
    raise exception '그 시간은 이미 자리가 찼습니다. 정원을 늘린 뒤 되돌려 주세요.';
  end if;
  update booking set cancelled = false, confirmed_at = null, by_parent = false where id = b.id;
  return get_admin_board(p_code, p_key);
end $$;

-- 설정: 학원 종류, 안내문, 고를 수 있는 시간 수, 휴대폰 알림 주제, 보강을 몇 주 뒤까지 받을지
create or replace function save_settings(p_code text, p_key text, p_kind text, p_notice text, p_max_pick int, p_topic text, p_weeks int)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare a academy; v_topic text := btrim(coalesce(p_topic, ''));
begin
  a := mk_admin(p_code, p_key);
  if p_kind is null or p_kind <> all (array['music','study','lang','sports','art','code','lesson','etc']) then
    raise exception '학원 종류가 올바르지 않습니다.';
  end if;
  if p_max_pick is null or p_max_pick not between 1 and 10 then
    raise exception '고를 수 있는 시간은 1~10개 사이로 정해 주세요.';
  end if;
  if p_weeks is null or p_weeks not between 1 and 12 then
    raise exception '보강은 1~12주 뒤까지 받을 수 있습니다.';
  end if;
  if v_topic <> '' and v_topic !~ '^[A-Za-z0-9_-]{12,64}$' then
    raise exception '알림 이름은 영문·숫자 12자 이상이어야 합니다.';
  end if;
  update academy set kind = p_kind, notice = left(btrim(coalesce(p_notice, '')), 500), max_pick = p_max_pick,
    notify_topic = v_topic, weeks = p_weeks where id = a.id;
  update academy set kind = p_kind, notify_topic = v_topic where coalesce(a.parent_id, a.id) in (id, parent_id);
  return get_admin_board(p_code, p_key);
end $$;

create or replace function send_test_alarm(p_code text, p_key text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare a academy;
begin
  a := mk_admin(p_code, p_key);
  return jsonb_build_object('sent', mk_notify(a.notify_topic, a.name || ' 보강 신청', '시험 알림입니다. 이 알림이 보이면 설정이 끝난 것입니다.'));
end $$;

-- 7. 원장 화면: 수업 시간 조사 ------------------------------------------------
create or replace function set_term_capacity(p_code text, p_key text, p_day text, p_time text, p_cap int)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare a academy;
begin
  a := mk_admin(p_code, p_key);
  perform mk_slot_check(p_day, p_time, p_cap, 50);
  insert into term_slot (academy_id, slot_day, slot_time, capacity) values (a.id, p_day, p_time, p_cap)
    on conflict (academy_id, slot_day, slot_time) do update set capacity = excluded.capacity;
  return get_admin_board(p_code, p_key);
end $$;

-- 조사 이름, 받는 중인지, 한 사람이 고를 수 있는 칸 수
create or replace function save_term(p_code text, p_key text, p_title text, p_open boolean, p_max_pick int)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare a academy;
begin
  a := mk_admin(p_code, p_key);
  if p_max_pick is null or p_max_pick not between 1 and 30 then
    raise exception '고를 수 있는 시간은 1~30개 사이로 정해 주세요.';
  end if;
  update academy set term_title = left(btrim(coalesce(p_title, '')), 40), term_open = coalesce(p_open, false), term_max = p_max_pick
    where id = a.id;
  return get_admin_board(p_code, p_key);
end $$;

-- 배정: 이 학생을 이 시간에 넣는다 (다시 누르면 뺀다). 정원을 넘기지 않는다
create or replace function assign_term(p_code text, p_key text, p_id bigint, p_on boolean)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare a academy; p term_pick; cap int; cnt int;
begin
  a := mk_admin(p_code, p_key);
  perform pg_advisory_xact_lock(hashtext(p_code));
  select * into p from term_pick where id = p_id and academy_id = a.id and not cancelled;
  if not found then raise exception '응답을 찾을 수 없습니다.'; end if;
  if p_on and not p.assigned then
    select capacity into cap from term_slot where academy_id = a.id and slot_day = p.slot_day and slot_time = p.slot_time;
    select count(*) into cnt from term_pick where academy_id = a.id and slot_day = p.slot_day and slot_time = p.slot_time
      and assigned and not cancelled and created_at >= a.term_started_at;
    if cnt >= coalesce(cap, 0) then
      raise exception '그 시간은 정원이 찼습니다. 정원을 늘린 뒤 배정해 주세요.';
    end if;
  end if;
  update term_pick set assigned = coalesce(p_on, false) where id = p.id;
  return get_admin_board(p_code, p_key);
end $$;

-- 한 학생의 응답을 뺀다 (지우지 않고 표시만)
create or replace function remove_term(p_code text, p_key text, p_batch uuid)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare a academy;
begin
  a := mk_admin(p_code, p_key);
  update term_pick set cancelled = true where batch = p_batch and academy_id = a.id;
  if not found then raise exception '응답을 찾을 수 없습니다.'; end if;
  return get_admin_board(p_code, p_key);
end $$;

-- 새 조사 시작: 지금 조사를 이름·기간과 함께 "지난 조사"로 넘기고 표를 비운다. 조사는 닫히고 이름은 비워진다.
-- 시간과 정원은 그대로 둔다. 응답이 하나도 없으면 넘길 것이 없으니 비우기만 한다
create or replace function new_term(p_code text, p_key text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare a academy; t timestamptz := clock_timestamp();
begin
  a := mk_admin(p_code, p_key);
  if exists (select 1 from term_pick p where p.academy_id = a.id and not p.cancelled and p.created_at >= a.term_started_at) then
    insert into term_round (academy_id, title, started_at, ended_at) values (a.id, a.term_title, a.term_started_at, t);
  end if;
  update academy set term_started_at = t, term_open = false, term_title = '' where id = a.id;
  return get_admin_board(p_code, p_key);
end $$;

-- 지난 조사 하나의 응답 (엑셀로 다시 받을 때)
create or replace function get_term_round(p_code text, p_key text, p_id bigint)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare a academy; r term_round;
begin
  a := mk_admin(p_code, p_key);
  select * into r from term_round where id = p_id and academy_id = a.id and not restored;
  if not found then raise exception '지난 조사를 찾을 수 없습니다.'; end if;
  return jsonb_build_object('title', r.title,
    'picks', (select coalesce(jsonb_agg(row_to_json(x) order by x.id), '[]'::jsonb) from (
       select p.id, p.batch, to_char(p.created_at at time zone 'Asia/Seoul', 'FMMM/FMDD HH24:MI') as at,
              p.student_name as name, p.phone, p.memo, p.weekly, p.slot_day as day, p.slot_time as time, p.assigned
       from term_pick p where p.academy_id = a.id and not p.cancelled
         and p.created_at >= r.started_at and p.created_at < r.ended_at order by p.id) x));
end $$;

-- 되돌리기: 실수로 새 조사를 시작했을 때, 바로 앞 조사를 다시 지금 조사로 가져온다.
-- 새 조사에 이미 응답이 들어왔으면 섞이므로 막는다
create or replace function restore_term(p_code text, p_key text, p_id bigint)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare a academy; r term_round;
begin
  a := mk_admin(p_code, p_key);
  select * into r from term_round where academy_id = a.id and not restored order by id desc limit 1;
  if not found or r.id <> p_id then raise exception '가장 최근에 끝낸 조사만 되돌릴 수 있습니다.'; end if;
  if exists (select 1 from term_pick p where p.academy_id = a.id and not p.cancelled and p.created_at >= a.term_started_at) then
    raise exception '지금 조사에 이미 응답이 있어 되돌릴 수 없습니다. 지금 조사를 먼저 끝내 주세요.';
  end if;
  update academy set term_started_at = r.started_at, term_title = r.title, term_open = false where id = a.id;
  -- 지우지 않고 표시만 한다 (설치 글에 지우는 명령이 있으면 Supabase 가 경고 창을 띄워 원장님이 놀란다)
  update term_round set restored = true where id = r.id;
  return get_admin_board(p_code, p_key);
end $$;

-- 반 만들기. 지금 보고 있는 반의 시간표·설정을 그대로 베껴 시작한다 (다시 칠 필요가 없게)
create or replace function add_class(p_code text, p_key text, p_name text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare a academy; r academy; v_name text := btrim(coalesce(p_name, '')); v_code text; v_id uuid;
begin
  a := mk_admin(p_code, p_key);
  select * into r from academy where id = coalesce(a.parent_id, a.id);
  if char_length(v_name) not between 1 and 20 then raise exception '반 이름을 1~20자로 적어 주세요.'; end if;
  if exists (select 1 from academy where parent_id = r.id and not hidden and class_name = v_name) then
    raise exception '같은 이름의 반이 이미 있습니다.';
  end if;
  if (select count(*) from academy where parent_id = r.id and not hidden) >= 30 then
    raise exception '반은 30개까지 만들 수 있습니다.';
  end if;
  v_code := 'k' || left(replace(gen_random_uuid()::text, '-', ''), 10);
  insert into academy (code, name, admin_key, parent_id, class_name, kind, notice, max_pick, weeks, notify_topic, term_max)
    values (v_code, r.name || ' ' || v_name, r.admin_key, r.id, v_name, r.kind, a.notice, a.max_pick, a.weeks, r.notify_topic, a.term_max)
    returning id into v_id;
  insert into slot (academy_id, slot_day, slot_time, capacity)
    select v_id, slot_day, slot_time, capacity from slot where academy_id = a.id;
  insert into term_slot (academy_id, slot_day, slot_time, capacity)
    select v_id, slot_day, slot_time, capacity from term_slot where academy_id = a.id;
  return jsonb_build_object('code', v_code);
end $$;

create or replace function rename_class(p_code text, p_key text, p_name text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare a academy; v_name text := btrim(coalesce(p_name, ''));
begin
  a := mk_admin(p_code, p_key);
  if a.parent_id is null then raise exception '기본 화면은 이름을 바꿀 수 없습니다.'; end if;
  if char_length(v_name) not between 1 and 20 then raise exception '반 이름을 1~20자로 적어 주세요.'; end if;
  if exists (select 1 from academy where parent_id = a.parent_id and not hidden and class_name = v_name and id <> a.id) then
    raise exception '같은 이름의 반이 이미 있습니다.';
  end if;
  update academy set class_name = v_name, name = (select name from academy where id = a.parent_id) || ' ' || v_name where id = a.id;
  return get_admin_board(p_code, p_key);
end $$;

-- 반 지우기. 자료는 남기고 목록과 학부모 주소에서만 뺀다
create or replace function remove_class(p_code text, p_key text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare a academy;
begin
  a := mk_admin(p_code, p_key);
  if a.parent_id is null then raise exception '기본 화면은 지울 수 없습니다.'; end if;
  update academy set hidden = true where id = a.id;
  return jsonb_build_object('code', (select code from academy where id = a.parent_id));
end $$;

-- 꾸미기: 학원 이름·로고·사진·소개 한 줄과 화면 모양. 반 화면에도 본 학원 것이 나온다. 그림이 커서 3초마다 읽는 get_board 에는 넣지 않는다
create or replace function get_brand(p_code text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare a academy; r academy;
begin
  select * into a from academy where code = p_code and not hidden;
  if not found then raise exception '학원을 찾을 수 없습니다.'; end if;
  select * into r from academy where id = coalesce(a.parent_id, a.id);
  return jsonb_build_object('name', r.name, 'className', a.class_name, 'logo', r.logo, 'photo', r.photo, 'tagline', r.tagline, 'look', r.look);
end $$;

create or replace function save_brand(p_code text, p_key text, p_name text, p_tagline text, p_logo text, p_photo text, p_look jsonb)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  a academy; v_id uuid;
  v_name text := btrim(coalesce(p_name, '')); v_tag text := btrim(coalesce(p_tagline, ''));
  v_look jsonb := coalesce(p_look, '{}'::jsonb); pic text;
begin
  a := mk_admin(p_code, p_key); v_id := coalesce(a.parent_id, a.id);
  if char_length(v_name) not between 1 and 40 then raise exception '학원 이름을 1~40자로 적어 주세요.'; end if;
  if char_length(v_tag) > 40 then raise exception '소개는 40자까지 적을 수 있습니다.'; end if;
  if char_length(coalesce(p_logo, '')) > 200000 or char_length(coalesce(p_photo, '')) > 500000 then raise exception '그림이 너무 큽니다.'; end if;
  foreach pic in array array[coalesce(p_logo, ''), coalesce(p_photo, '')] loop
    if pic <> '' and pic !~ '^data:image/(png|webp|jpeg);base64,[A-Za-z0-9+/]+=*$' then raise exception '그림 파일만 넣을 수 있습니다.'; end if;
  end loop;
  if jsonb_typeof(v_look) <> 'object' or char_length(v_look::text) > 1500 or coalesce(v_look->>'color', '') !~ '^(#[0-9a-f]{6})?$' then
    raise exception '꾸미기 값이 올바르지 않습니다.';
  end if;
  update academy set name = v_name, tagline = v_tag, logo = coalesce(p_logo, ''), photo = coalesce(p_photo, ''), look = v_look where id = v_id;
  update academy set name = v_name || ' ' || class_name where parent_id = v_id;   -- 반 화면의 이름도 같이 바뀐다
  return get_brand(p_code);
end $$;

-- 8. 공개 키로는 아래 함수만 부를 수 있다 ---------------------------------------
-- 설치 도우미가 부른다. 학원이 하나도 없을 때 한 번만 등록된다 (그 뒤에는 남이 학원을 더 만들 수 없다)
create or replace function register_academy(p_name text, p_key text)
returns json language plpgsql security definer set search_path to 'public' as $$
begin
  lock table academy in exclusive mode;
  if exists (select 1 from academy) then
    raise exception '이미 학원이 등록되어 있습니다. 원장 화면으로 들어가세요.';
  end if;
  if char_length(btrim(coalesce(p_name, ''))) not between 1 and 40 then
    raise exception '학원 이름을 1~40자로 적어 주세요.';
  end if;
  if coalesce(p_key, '') !~ '^[0-9]{12}$' then
    raise exception '비밀번호는 숫자 12자리로 정해 주세요.';
  end if;
  insert into academy (code, name, admin_key) values ('main', btrim(p_name), p_key);
  return json_build_object('code', 'main');
end $$;

revoke all on function mk_admin(text, text), mk_notify(text, text, text), mk_left(uuid, date, text),
  mk_person(text, text), mk_slot_check(text, text, int, int) from public, anon, authenticated;
grant execute on function
  get_board(text),
  get_term(text),
  get_brand(text),
  save_brand(text, text, text, text, text, text, jsonb),
  submit_booking(text, text, text, text, jsonb),
  submit_term(text, text, text, text, int, jsonb),
  get_admin_board(text, text),
  set_capacity(text, text, text, text, int),
  set_day_off(text, text, date, boolean),
  confirm_booking(text, text, bigint),
  cancel_booking(text, text, bigint),
  undo_booking(text, text, bigint),
  save_settings(text, text, text, text, int, text, int),
  send_test_alarm(text, text),
  set_term_capacity(text, text, text, text, int),
  save_term(text, text, text, boolean, int),
  assign_term(text, text, bigint, boolean),
  remove_term(text, text, uuid),
  new_term(text, text),
  register_academy(text, text),
  get_my(text, jsonb),
  get_term_round(text, text, bigint),
  restore_term(text, text, bigint),
  cancel_my(text, uuid),
  add_class(text, text, text),
  rename_class(text, text, text),
  remove_class(text, text)
  to anon, authenticated;
