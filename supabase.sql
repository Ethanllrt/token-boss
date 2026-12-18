-- Classement Token Boss. The app's key is public, so the table itself is closed: everything goes
-- through three functions. "owner" is a random secret kept by each Mac and never readable.
create table public.scores (
  owner uuid primary key,
  pseudo text not null check (char_length(pseudo) between 1 and 20),
  whips int not null check (whips between 0 and 10000000),
  whipped int not null check (whipped between 0 and 10000000),
  kind int not null check (kind between 0 and 10000000),
  streak int not null check (streak between 0 and 100000),
  updated timestamptz not null default now()
);
alter table public.scores enable row level security;
revoke all on public.scores from anon, authenticated;

create function public.push_score(p_owner uuid, p_pseudo text, p_whips int, p_whipped int, p_kind int, p_streak int)
returns void language sql security definer set search_path = '' as $$
  insert into public.scores (owner, pseudo, whips, whipped, kind, streak)
  values (p_owner, p_pseudo, p_whips, p_whipped, p_kind, p_streak)
  on conflict (owner) do update set pseudo = excluded.pseudo, whips = excluded.whips,
    whipped = excluded.whipped, kind = excluded.kind, streak = excluded.streak, updated = now();
$$;

create function public.leaderboard()
returns table (pseudo text, whips int, whipped int, kind int, streak int)
language sql security definer set search_path = '' as $$
  select pseudo, whips, whipped, kind, streak from public.scores order by updated desc limit 200;
$$;

create function public.leave_board(p_owner uuid)
returns void language sql security definer set search_path = '' as $$
  delete from public.scores where owner = p_owner;
$$;

grant execute on function public.push_score, public.leaderboard, public.leave_board to anon;

-- 2026-12-17: each participant's own pixel art. Only rows that have one are listed.
alter table public.scores add column avatar jsonb
  check (avatar is null or (jsonb_typeof(avatar) = 'object' and octet_length(avatar::text) <= 4000));
drop function public.push_score(uuid, text, int, int, int, int);
drop function public.leaderboard();

create function public.push_score(p_owner uuid, p_pseudo text, p_whips int, p_whipped int, p_kind int, p_streak int, p_avatar jsonb default null)
returns void language sql security definer set search_path = '' as $$
  insert into public.scores (owner, pseudo, whips, whipped, kind, streak, avatar)
  values (p_owner, p_pseudo, p_whips, p_whipped, p_kind, p_streak, p_avatar)
  on conflict (owner) do update set pseudo = excluded.pseudo, whips = excluded.whips,
    whipped = excluded.whipped, kind = excluded.kind, streak = excluded.streak,
    avatar = coalesce(excluded.avatar, public.scores.avatar), updated = now();
$$;

create function public.leaderboard()
returns table (pseudo text, whips int, whipped int, kind int, streak int, avatar jsonb)
language sql security definer set search_path = '' as $$
  select pseudo, whips, whipped, kind, streak, avatar from public.scores
  where avatar is not null order by updated desc limit 200;
$$;

grant execute on function public.push_score, public.leaderboard to anon;

-- 2026-12-17: the weekly ranking, {id: "2026-W51", whips, whipped, kind, streak}.
alter table public.scores add column week jsonb
  check (week is null or (jsonb_typeof(week) = 'object' and octet_length(week::text) <= 300));
drop function public.push_score(uuid, text, int, int, int, int, jsonb);
drop function public.leaderboard();

create function public.push_score(p_owner uuid, p_pseudo text, p_whips int, p_whipped int, p_kind int, p_streak int, p_avatar jsonb default null, p_week jsonb default null)
returns void language sql security definer set search_path = '' as $$
  insert into public.scores (owner, pseudo, whips, whipped, kind, streak, avatar, week)
  values (p_owner, p_pseudo, p_whips, p_whipped, p_kind, p_streak, p_avatar, p_week)
  on conflict (owner) do update set pseudo = excluded.pseudo, whips = excluded.whips,
    whipped = excluded.whipped, kind = excluded.kind, streak = excluded.streak,
    avatar = coalesce(excluded.avatar, public.scores.avatar),
    week = coalesce(excluded.week, public.scores.week), updated = now();
$$;

create function public.leaderboard()
returns table (pseudo text, whips int, whipped int, kind int, streak int, avatar jsonb, week jsonb)
language sql security definer set search_path = '' as $$
  select pseudo, whips, whipped, kind, streak, avatar, week from public.scores
  where avatar is not null order by updated desc limit 200;
$$;

grant execute on function public.push_score, public.leaderboard to anon;

-- 2026-12-17: the mega clap. Claps heard by several Macs at the same moment form a coalition.
create table public.claps (owner uuid not null, at timestamptz not null default clock_timestamp());
alter table public.claps enable row level security;
revoke all on public.claps from anon, authenticated;

create function public.clap(p_owner uuid)
returns timestamptz language sql security definer set search_path = '' as $$
  delete from public.claps where at < clock_timestamp() - interval '30 seconds';
  insert into public.claps (owner) values (p_owner) returning at;
$$;

-- Who clapped within 1.2 s of that moment, among ranking members, caller included.
create function public.coalition(p_at timestamptz)
returns table (pseudo text, avatar jsonb)
language sql security definer set search_path = '' as $$
  select s.pseudo, s.avatar from public.scores s
  where s.avatar is not null and exists (
    select 1 from public.claps c where c.owner = s.owner
    and c.at between p_at - interval '1.2 seconds' and p_at + interval '1.2 seconds')
  limit 30;
$$;

grant execute on function public.clap, public.coalition to anon;

-- 2026-12-18: the boss fight after a mega clap. coalition() also gives the shared start moment,
-- fight_claps() the clap times of the coalition, so every Mac computes the same fight.
create or replace function public.clap(p_owner uuid)
returns timestamptz language sql security definer set search_path = '' as $$
  delete from public.claps where at < clock_timestamp() - interval '90 seconds';
  insert into public.claps (owner) values (p_owner) returning at;
$$;

drop function public.coalition(timestamptz);
create function public.coalition(p_at timestamptz)
returns table (pseudo text, avatar jsonb, t0 timestamptz)
language sql security definer set search_path = '' as $$
  with near as (
    select s.owner, s.pseudo, s.avatar, min(c.at) as first from public.scores s
    join public.claps c on c.owner = s.owner
      and c.at between p_at - interval '1.2 seconds' and p_at + interval '1.2 seconds'
    where s.avatar is not null group by s.owner, s.pseudo, s.avatar)
  select pseudo, avatar, (select min(first) from near) from near limit 30;
$$;

create function public.fight_claps(p_t0 timestamptz)
returns table (n int, t float8)
language sql security definer set search_path = '' as $$
  with crew as (
    select s.owner from public.scores s where s.avatar is not null and exists (
      select 1 from public.claps c where c.owner = s.owner
      and c.at between p_t0 and p_t0 + interval '2.4 seconds'))
  select (dense_rank() over (order by c.owner))::int, extract(epoch from c.at - p_t0)::float8
  from public.claps c join crew on crew.owner = c.owner
  where c.at between p_t0 and p_t0 + interval '45 seconds'
  order by 2 limit 1500;
$$;

grant execute on function public.clap, public.coalition, public.fight_claps to anon;

-- 2026-12-18 (b): lives. fight_claps(p_t0, p_owner) also says which claps are the caller's and
-- each player's pseudo, and numbers the players by crew so the numbers stay put during the fight.
-- The older fight_claps(p_t0) stays for the clients that are already out there.
create function public.fight_claps(p_t0 timestamptz, p_owner uuid)
returns table (n int, t float8, mine boolean, pseudo text)
language sql security definer set search_path = '' as $$
  with crew as (
    select s.owner, s.pseudo, (dense_rank() over (order by s.owner))::int as n from public.scores s
    where s.avatar is not null and exists (
      select 1 from public.claps c where c.owner = s.owner
      and c.at between p_t0 and p_t0 + interval '2.4 seconds'))
  select crew.n, extract(epoch from c.at - p_t0)::float8, crew.owner = p_owner, crew.pseudo
  from public.claps c join crew on crew.owner = c.owner
  where c.at between p_t0 and p_t0 + interval '45 seconds'
  order by 2 limit 1500;
$$;

grant execute on function public.fight_claps(timestamptz, uuid) to anon;

-- 2026-12-18 (c): the suggestion box. A closed table nobody can read or write directly; people only
-- send through suggest() (five a day each), and the owner reads them in the dashboard.
create table public.ideas (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  owner uuid not null,
  pseudo text,
  version text,
  text text not null check (char_length(text) between 3 and 500)
);
alter table public.ideas enable row level security;

create function public.suggest(p_owner uuid, p_pseudo text, p_text text, p_version text default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from public.ideas where owner = p_owner and at > now() - interval '1 day') >= 5 then
    raise exception 'too many ideas today';
  end if;
  insert into public.ideas (owner, pseudo, version, text)
  values (p_owner, left(p_pseudo, 40), left(p_version, 40), left(trim(p_text), 500));
end;
$$;

grant execute on function public.suggest to anon;

-- 2026-12-18 (d): fair play. Nobody whips more than about ten times a second, so between two updates
-- a score can only grow so far; the rest is cut. A first push is capped too. Claps are limited to
-- twelve a second per person.
create or replace function public.push_score(p_owner uuid, p_pseudo text, p_whips int, p_whipped int, p_kind int, p_streak int, p_avatar jsonb default null, p_week jsonb default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  old public.scores%rowtype;
  room int;
  nw int; nwd int; nk int;
  w jsonb := p_week;
  same boolean;
  ww int; wwd int; wk int;
begin
  select * into old from public.scores where owner = p_owner;
  if found then
    room := least(1000000, (greatest(1, extract(epoch from now() - old.updated)) * 10)::int + 100);
    nw := least(p_whips, old.whips + room);
    nwd := least(p_whipped, old.whipped + room);
    nk := least(p_kind, old.kind + room);
  else
    room := 3000;
    nw := least(p_whips, room);
    nwd := least(p_whipped, room);
    nk := least(p_kind, room);
  end if;
  if p_week is not null then
    same := coalesce(found and (old.week->>'id') = (p_week->>'id'), false);
    ww := least(coalesce((p_week->>'whips')::int, 0), nw, case when same then coalesce((old.week->>'whips')::int, 0) + room else room end);
    wwd := least(coalesce((p_week->>'whipped')::int, 0), nwd, case when same then coalesce((old.week->>'whipped')::int, 0) + room else room end);
    wk := least(coalesce((p_week->>'kind')::int, 0), nk, case when same then coalesce((old.week->>'kind')::int, 0) + room else room end);
    w := jsonb_build_object('id', p_week->>'id', 'whips', ww, 'whipped', wwd, 'kind', wk,
      'streak', least(coalesce((p_week->>'streak')::int, 0), ww + wwd));
  end if;
  insert into public.scores (owner, pseudo, whips, whipped, kind, streak, avatar, week)
  values (p_owner, p_pseudo, nw, nwd, nk, least(p_streak, nw + nwd), p_avatar, w)
  on conflict (owner) do update set pseudo = excluded.pseudo, whips = excluded.whips,
    whipped = excluded.whipped, kind = excluded.kind, streak = excluded.streak,
    avatar = coalesce(excluded.avatar, public.scores.avatar),
    week = coalesce(excluded.week, public.scores.week), updated = now();
end;
$$;

create or replace function public.clap(p_owner uuid)
returns timestamptz language plpgsql security definer set search_path = '' as $$
declare t timestamptz;
begin
  delete from public.claps where at < clock_timestamp() - interval '30 seconds';
  if (select count(*) from public.claps where owner = p_owner and at > clock_timestamp() - interval '1 second') >= 12 then
    return clock_timestamp();
  end if;
  insert into public.claps (owner) values (p_owner) returning at into t;
  return t;
end;
$$;
