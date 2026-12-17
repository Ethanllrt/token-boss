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
