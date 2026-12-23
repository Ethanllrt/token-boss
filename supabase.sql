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

-- 2026-12-23: a fight ends 35 s after the first clap, but claps were erased after 30 s: the crew
-- vanished and long fights were lost. Back to 90 s, as fight_claps() expects.
create or replace function public.clap(p_owner uuid)
returns timestamptz language plpgsql security definer set search_path = '' as $$
declare t timestamptz;
begin
  delete from public.claps where at < clock_timestamp() - interval '90 seconds';
  if (select count(*) from public.claps where owner = p_owner and at > clock_timestamp() - interval '1 second') >= 12 then
    return clock_timestamp();
  end if;
  insert into public.claps (owner) values (p_owner) returning at into t;
  return t;
end;
$$;

-- NOT ON THE SERVER YET: everything below waits for Ethan to say yes.
-- 2026-12-23, V7: world and country rankings, crews for the mega clap, moderation.
-- Every function the installed versions call keeps its name, arguments and columns. What only the server
-- needs lives in the schema "tb", which the public key cannot reach.
begin;
create schema tb;
revoke all on schema tb from public, anon, authenticated;

create function tb.week(p_at timestamptz) returns text language sql stable set search_path = '' as $$
  select to_char(p_at at time zone 'Europe/Paris', 'IYYY"-W"IW');
$$;

-- "id" is how a player is named to the others: it never changes and does not give "owner" away.
alter table public.scores
  add column id text generated always as (left(md5(owner::text), 16)) stored,
  add column country text check (country ~ '^[A-Z]{2}$'),
  add column country_at timestamptz;
create unique index scores_id on public.scores (id);

-- One narrow line per player and period ('all', '2026-W52'…): a finished week stays, so do its ranks.
create table tb.results (
  period text not null, owner uuid not null, country text,
  whips int not null check (whips >= 0), whipped int not null check (whipped >= 0),
  kind int not null check (kind >= 0), streak int not null check (streak >= 0),
  primary key (period, owner)
);
create index on tb.results (owner);
insert into tb.results (period, owner, whips, whipped, kind, streak)
  select 'all', owner, whips, whipped, kind, streak from public.scores where avatar is not null;
insert into tb.results (period, owner, whips, whipped, kind, streak)
  select week->>'id', owner, coalesce((week->>'whips')::int, 0), coalesce((week->>'whipped')::int, 0),
    coalesce((week->>'kind')::int, 0), coalesce((week->>'streak')::int, 0)
  from public.scores where avatar is not null and week->>'id' ~ '^\d{4}-W\d\d$';

-- Names. "whole": only as a word of its own ("con" must not block "Falcon"). Add a line to block one more.
create table tb.words (word text primary key, whole boolean not null default false);
insert into tb.words (word, whole) values
  ('hitler', false), ('nazi', true), ('nazis', true), ('heil', true), ('kkk', true), ('siegheil', false),
  ('nigger', false), ('nigga', false), ('faggot', false), ('fag', true), ('retard', true), ('tranny', true), ('kike', true), ('chink', true),
  ('fuck', false), ('bitch', false), ('cunt', true), ('whore', false), ('slut', true), ('pussy', true), ('dick', true), ('cock', true),
  ('penis', true), ('vagina', true), ('porn', false), ('rape', true), ('rapist', true), ('pedo', true), ('asshole', false),
  ('pute', true), ('putes', true), ('salope', false), ('encule', false), ('connard', false), ('connasse', false), ('negre', true),
  ('bougnoule', false), ('pd', true), ('tapette', true), ('bite', true), ('ntm', true), ('fdp', true), ('youpin', true), ('violeur', true),
  ('puta', true), ('puto', true), ('maricon', true), ('verga', true), ('polla', true), ('gilipollas', false), ('pendejo', true), ('hijodeputa', false),
  ('caralho', false), ('buceta', false), ('viado', true), ('arrombado', false), ('foda', true), ('filhodaputa', false),
  ('fotze', false), ('hurensohn', false), ('schlampe', false), ('wichser', false), ('arschloch', false), ('schwuchtel', false), ('missgeburt', false),
  ('cazzo', true), ('troia', true), ('puttana', false), ('frocio', true), ('vaffanculo', false),
  ('まんこ', false), ('ちんこ', false), ('ちんぽ', false), ('死ね', false), ('肏', false), ('傻逼', false), ('操你', false), ('强奸', false),
  ('씨발', false), ('병신', true), ('개새끼', false), ('хуй', false), ('пизда', false), ('пидор', false), ('блядь', false), ('сука', true),
  ('شرموطة', false), ('كسمك', false), ('चूतिया', false), ('मादरचोद', false), ('भोसड़ी', false);

create function tb.bad_name(p_name text) returns boolean language sql stable set search_path = '' as $$
  with plain as (
    select translate(lower(p_name), 'àáâãäåçèéêëìíîïñòóôõöùúûüýÿ', 'aaaaaaceeeeiiiinooooouuuuyy') as s),
  forms as (  -- "p0rn" and "porn77" are both "porn"
    select translate(s, '0134578@$!', 'oieastbasi') as f from plain
    union select regexp_replace(s, '[0-9]', '', 'g') from plain),
  short as (  -- so is "poooorn"
    select regexp_replace(f, '(.)\1{2,}', '\1\1', 'g') as f from forms
    union select regexp_replace(f, '(.)\1{2,}', '\1', 'g') from forms
    union select regexp_replace(f, '(.)\1+', '\1', 'g') from forms)
  select exists (select 1 from short, tb.words w where case when w.whole
    then f ~ ('(^|[^[:alpha:]])' || w.word || '($|[^[:alpha:]])')
    else position(w.word in regexp_replace(f, '[\s._*/|~-]', '', 'g')) > 0 end);
$$;
-- What the others see: no invisible or text-reversing characters, and a neutral name instead of an insult.
create function tb.shown_name(p_owner uuid, p_name text) returns text language sql stable set search_path = '' as $$
  with n as (select trim(regexp_replace(p_name, '[\u0001-\u001f\u007f\u200b\u200e\u200f\u202a-\u202e\u2060-\u2069\ufeff]', '', 'g')) as name)
  select case when name = '' or tb.bad_name(name) then 'Player ' || left(md5(p_owner::text), 4) else name end from n;
$$;
update public.scores set pseudo = tb.shown_name(owner, pseudo) where pseudo <> tb.shown_name(owner, pseudo);

create table tb.bans (owner uuid primary key, id text, pseudo text, why text, at timestamptz not null default now());

-- Same as before, plus: the country (one change every seven days, ten minutes to correct a slip), the
-- finished weeks, blocked players. The spare 100 no longer comes back at every call.
create or replace function public.push_score(p_owner uuid, p_pseudo text, p_whips int, p_whipped int, p_kind int, p_streak int, p_avatar jsonb default null, p_week jsonb default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  old public.scores%rowtype;
  known boolean;
  past numeric;
  room int := 3000;
  nw int; nwd int; nk int; ns int;
  w jsonb;
  same boolean;
  ww int; wwd int; wk int; ws int;
  asked text := upper(p_avatar->>'pays');
  land text; land_at timestamptz;
begin
  if exists (select 1 from tb.bans where owner = p_owner) then return; end if;
  select * into old from public.scores where owner = p_owner for update;
  known := found;
  if known then
    past := greatest(0, extract(epoch from now() - old.updated)) * 10;
    room := least(1000000, past + least(100, past))::int;
  end if;
  nw := least(p_whips, coalesce(old.whips, 0) + room);
  nwd := least(p_whipped, coalesce(old.whipped, 0) + room);
  nk := least(p_kind, coalesce(old.kind, 0) + room);
  ns := least(p_streak, nw + nwd);
  if p_week is not null then
    same := coalesce((old.week->>'id') = (p_week->>'id'), false);
    ww := least(coalesce((p_week->>'whips')::int, 0), nw, case when same then coalesce((old.week->>'whips')::int, 0) else 0 end + room);
    wwd := least(coalesce((p_week->>'whipped')::int, 0), nwd, case when same then coalesce((old.week->>'whipped')::int, 0) else 0 end + room);
    wk := least(coalesce((p_week->>'kind')::int, 0), nk, case when same then coalesce((old.week->>'kind')::int, 0) else 0 end + room);
    ws := least(coalesce((p_week->>'streak')::int, 0), ww + wwd);
    w := jsonb_build_object('id', p_week->>'id', 'whips', ww, 'whipped', wwd, 'kind', wk, 'streak', ws);
  end if;
  if asked !~ '^[A-Z]{2}$' then asked := null; end if;
  land := old.country;
  land_at := old.country_at;
  if asked is null then
    land := null;
  elsif asked is distinct from land then
    if land_at is null or land_at < now() - interval '7 days' then
      land := asked;
      land_at := now();
    elsif land_at > now() - interval '10 minutes' then
      land := asked;
    end if;
  end if;
  if p_avatar is not null then
    p_avatar := p_avatar - 'pays' || case when land is null then '{}'::jsonb else jsonb_build_object('pays', land) end;
  end if;
  insert into public.scores (owner, pseudo, whips, whipped, kind, streak, avatar, week, country, country_at)
  values (p_owner, tb.shown_name(p_owner, p_pseudo), nw, nwd, nk, ns, p_avatar, w, land, land_at)
  on conflict (owner) do update set pseudo = excluded.pseudo, whips = excluded.whips,
    whipped = excluded.whipped, kind = excluded.kind, streak = excluded.streak,
    avatar = coalesce(excluded.avatar, public.scores.avatar),
    week = coalesce(excluded.week, public.scores.week),
    country = excluded.country, country_at = excluded.country_at, updated = now();
  if p_avatar is null and old.avatar is null then return; end if;  -- without a character: not listed
  insert into tb.results (period, owner, country, whips, whipped, kind, streak)
  values ('all', p_owner, land, nw, nwd, nk, ns)
  on conflict (period, owner) do update set country = excluded.country, whips = excluded.whips,
    whipped = excluded.whipped, kind = excluded.kind, streak = excluded.streak;
  -- Only the week under way, or the last one for an hour after it ends: a finished week is final.
  if w->>'id' in (tb.week(now()), tb.week(now() - interval '1 hour')) then
    insert into tb.results (period, owner, country, whips, whipped, kind, streak)
    values (w->>'id', p_owner, land, ww, wwd, wk, ws)
    on conflict (period, owner) do update set country = excluded.country, whips = excluded.whips,
      whipped = excluded.whipped, kind = excluded.kind, streak = excluded.streak;
    if not same then
      delete from tb.results where owner = p_owner and period <> 'all' and period < tb.week(now() - interval '56 days');
    end if;
  end if;
end;
$$;

create or replace function public.leave_board(p_owner uuid)
returns void language sql security definer set search_path = '' as $$
  delete from tb.results where owner = p_owner;
  delete from public.scores where owner = p_owner;
$$;

-- For the versions before V7, which sort by themselves: the 200 best placed in any category, this week or
-- ever, instead of the 200 latest.
create or replace function public.leaderboard()
returns table (pseudo text, whips int, whipped int, kind int, streak int, avatar jsonb, week jsonb)
language sql security definer set search_path = '' as $$
  with places as (
    select owner, least(
      row_number() over (partition by period order by whips desc, owner), row_number() over (partition by period order by whipped desc, owner),
      row_number() over (partition by period order by kind desc, owner), row_number() over (partition by period order by streak desc, owner)) as place
    from tb.results where period in ('all', tb.week(now()))),
  best as (select owner, min(place) as place from places group by owner order by 2, 1 limit 200)
  select s.pseudo, s.whips, s.whipped, s.kind, s.streak, s.avatar, s.week
  from best join public.scores s on s.owner = best.owner order by best.place, s.owner;
$$;

-- The ranking of one category (0 whips, 1 whipped, 2 kind, 3 streak), one period (null = ever) and one country
-- (null = world): the first p_top, me wherever I am, how many play, and every country's total of whips.
-- Only the podium comes with its drawings, and the fourth, who may just have been knocked off it.
create function public.board(p_owner uuid, p_cat int, p_week text, p_country text, p_top int)
returns jsonb language sql stable security definer set search_path = '' as $$
  with lines as materialized (
    select owner, country, whips, case p_cat when 0 then whips when 1 then whipped when 2 then kind else streak end as score
    from tb.results where period = coalesce(p_week, 'all')),
  shown as (select owner, score from lines where score > 0 and (p_country is null or country = p_country)),
  top as (
    select owner, score, row_number() over (order by score desc, owner) as place
    from (select owner, score from shown order by score desc, owner limit least(greatest(p_top, 3), 50)) best),
  me as (
    select m.owner, m.score, (select count(*) from shown o where o.score > m.score or (o.score = m.score and o.owner <= m.owner)) as place
    from shown m where m.owner = p_owner),
  both_ as (select * from top union select * from me)
  select jsonb_build_object(
    'total', (select count(*) from shown),
    'rows', coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', s.id, 'pseudo', s.pseudo, 'score', b.score,
        'place', b.place, 'country', s.country, 'mine', coalesce(s.owner = p_owner, false),
        'avatar', case when b.place <= 4 then s.avatar end)) order by b.place)
      from both_ b join public.scores s on s.owner = b.owner), '[]'),
    'countries', coalesce((select jsonb_agg(jsonb_build_object('code', country, 'players', n, 'whips', total) order by total desc, country)
      from (select country, count(*) as n, sum(whips) as total from lines where country is not null group by country) c), '[]'),
    'name', (select pseudo from public.scores where owner = p_owner));
$$;

-- My final places in a finished week, world and country, for Monday's letter.
create function public.week_ranks(p_owner uuid, p_week text)
returns table (cat int, country text, place int) language sql stable security definer set search_path = '' as $$
  with me as (select * from tb.results where period = p_week and owner = p_owner),
  mine as (
    select v.cat, v.score, scope.country from me
    cross join lateral (values (0, me.whips), (1, me.whipped), (2, me.kind), (3, me.streak)) v (cat, score)
    cross join lateral (select null::text as country union select me.country) scope where v.score > 0)
  select mine.cat, mine.country, (
    select count(*)::int from tb.results r
    cross join lateral (select case mine.cat when 0 then r.whips when 1 then r.whipped when 2 then r.kind else r.streak end as score) o
    where r.period = p_week and (mine.country is null or r.country = mine.country)
      and (o.score > mine.score or (o.score = mine.score and r.owner <= p_owner)))
  from mine order by 1, 2 nulls first;
$$;

-- The mega clap. A crew gathers the claps of one room within 1.2 s, eight people at most, and keeps the same
-- members and start on every Mac. Rooms: '' for the versions before V7 and those who come from them, 'monde',
-- or a team's code. In 'monde', at least 20 minutes between two shows for the same person.
create table tb.crews (id bigint generated always as identity primary key, room text not null, t0 timestamptz not null, n int not null default 1);
create index on tb.crews (room, t0);
create index on tb.crews (t0);
create table tb.crew_members (crew bigint not null references tb.crews on delete cascade, owner uuid not null, n int not null, primary key (crew, owner));
create index on tb.crew_members (owner);
alter table public.claps add column crew bigint;
create index on public.claps (at);
create index on public.claps (owner, at);
create index on public.claps (crew, at);

create function public.clap(p_owner uuid, p_room text)
returns timestamptz language plpgsql security definer set search_path = '' as $$
declare
  t timestamptz := clock_timestamp();
  place text := case when p_room in ('', 'monde') then p_room else upper(p_room) end;
  c tb.crews%rowtype;
begin
  if place is null or (place not in ('', 'monde') and place !~ '^[A-Z2-9]{6}$') then raise exception 'bad room'; end if;
  if random() < 0.02 then
    delete from public.claps where at < t - interval '90 seconds';
    delete from tb.crews where t0 < t - interval '1 hour' or (n = 1 and t0 < t - interval '90 seconds');
  end if;
  if (select count(*) from public.claps where owner = p_owner and at > t - interval '1 second') >= 12
    or not exists (select 1 from public.scores where owner = p_owner and avatar is not null) then
    return t;
  end if;
  -- In a fight (it ends 35 s after the crew's first clap): the clap is a blow.
  select cr.* into c from tb.crew_members m join tb.crews cr on cr.id = m.crew
    where m.owner = p_owner and cr.n > 1 and cr.t0 > t - interval '37 seconds' order by cr.t0 desc limit 1;
  if not found then
    if place = 'monde' and exists (select 1 from tb.crew_members m join tb.crews cr on cr.id = m.crew
      where m.owner = p_owner and cr.room = 'monde' and cr.n > 1 and cr.t0 > t - interval '20 minutes') then
      return t;
    end if;
    perform pg_advisory_xact_lock(hashtextextended(place, 7));  -- one at a time in a room
    t := clock_timestamp();
    select cr.* into c from tb.crew_members m join tb.crews cr on cr.id = m.crew
      where m.owner = p_owner and cr.room = place and cr.t0 > t - interval '1.2 seconds' order by cr.t0 desc limit 1;
    if found then
      if c.n = 1 then update tb.crews set t0 = t where id = c.id; end if;  -- still alone: the wait starts again
    else
      select * into c from tb.crews where room = place and n < 8 and t0 > t - interval '1.2 seconds' order by t0 limit 1;
      if found then
        update tb.crews set n = n + 1 where id = c.id returning * into c;
      else
        insert into tb.crews (room, t0) values (place, t) returning * into c;
      end if;
      insert into tb.crew_members (crew, owner, n) values (c.id, p_owner, c.n);
    end if;
  end if;
  insert into public.claps (owner, at, crew) values (p_owner, t, c.id);
  return t;
end;
$$;
create or replace function public.clap(p_owner uuid)
returns timestamptz language sql security definer set search_path = '' as $$ select public.clap(p_owner, ''); $$;

-- p_at is what clap() answered. Nothing before the crew is complete, nor for a clap given during the fight.
-- "id" is new, for the players hidden on a Mac; the older versions ignore it.
drop function public.coalition(timestamptz);
create function public.coalition(p_at timestamptz)
returns table (pseudo text, avatar jsonb, t0 timestamptz, id text)
language sql security definer set search_path = '' as $$
  select s.pseudo, s.avatar, cr.t0, s.id
  from (select crew from public.claps where at = p_at limit 1) c
  join tb.crews cr on cr.id = c.crew and cr.n > 1
    and p_at <= cr.t0 + interval '1.2 seconds' and clock_timestamp() > cr.t0 + interval '1.2 seconds'
  join tb.crew_members m on m.crew = cr.id join public.scores s on s.owner = m.owner order by m.n;
$$;
create or replace function public.fight_claps(p_t0 timestamptz, p_owner uuid)
returns table (n int, t float8, mine boolean, pseudo text)
language sql security definer set search_path = '' as $$
  select m.n, extract(epoch from c.at - cr.t0)::float8, coalesce(m.owner = p_owner, false), s.pseudo
  from (select id, t0 from tb.crews where crews.t0 = p_t0 and crews.n > 1 order by id limit 1) cr
  join public.claps c on c.crew = cr.id and c.at between cr.t0 and cr.t0 + interval '45 seconds'
  join tb.crew_members m on m.crew = cr.id and m.owner = c.owner
  join public.scores s on s.owner = m.owner order by 2 limit 4000;
$$;
create or replace function public.fight_claps(p_t0 timestamptz)
returns table (n int, t float8) language sql security definer set search_path = '' as $$
  select n, t from public.fight_claps(p_t0, null);
$$;

-- Moderation. A report never hides anyone by itself: a few fake accounts could silence an honest player.
create table tb.reports (id text not null, reporter uuid not null, why text not null check (why in ('pseudo', 'dessin', 'triche')),
  at timestamptz not null default now(), primary key (id, reporter));
create function public.report(p_owner uuid, p_id text, p_why text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from tb.reports where reporter = p_owner and at > now() - interval '1 day') >= 10
    or (select count(*) from tb.reports where id = p_id) >= 50
    or not exists (select 1 from public.scores where id = p_id) then return; end if;
  insert into tb.reports (id, reporter, why) values (p_id, p_owner, p_why) on conflict do nothing;
end;
$$;
grant execute on function public.coalition, public.board, public.week_ranks, public.clap(uuid, text), public.report to anon;

-- For Ethan, in the SQL editor.
create view tb.joueurs as
  select id, pseudo, country as pays, whips as coups, whipped as touches, kind as soins, streak as serie, updated as vu from public.scores order by whips desc;
create view tb.signalements as
  select r.id, s.pseudo, count(*) as fois, string_agg(distinct r.why, ', ') as motifs, max(r.at) as dernier, s.whips as coups, s.avatar as dessin
  from tb.reports r join public.scores s on s.id = r.id group by r.id, s.pseudo, s.whips, s.avatar order by 3 desc;
create function tb.retirer(p_id text) returns text language plpgsql set search_path = '' as $$
declare who public.scores%rowtype;
begin
  select * into who from public.scores where id = p_id;
  if not found then return 'Personne avec ce numéro'; end if;
  perform public.leave_board(who.owner);
  delete from tb.reports where id = p_id;
  return who.pseudo || ' est retiré du classement';
end;
$$;
create function tb.bloquer(p_id text, p_why text default null) returns text language plpgsql set search_path = '' as $$
begin
  insert into tb.bans (owner, id, pseudo, why) select owner, id, pseudo, p_why from public.scores where id = p_id on conflict do nothing;
  return tb.retirer(p_id) || ', et ne peut plus revenir';
end;
$$;
create function tb.debloquer(p_id text) returns text language sql set search_path = '' as $$
  delete from tb.bans where id = p_id returning pseudo || ' peut revenir';
$$;
commit;
