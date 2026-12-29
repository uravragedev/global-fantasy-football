-- Countries now play in the real international breaks (docs/02 2.14). A break has as many rounds as
-- national teams play in it. Club players rest then, so round 1, 2, ... use the scores of the last
-- gameweeks before the break, and each result appears at its own kickoff.

create table international_breaks (
  id        int generated always as identity primary key,
  season_id int not null references seasons,
  starts_on date not null,
  ends_on   date not null,
  matches   smallint not null check (matches between 1 and 6),  -- per national team, from FIFA's calendar
  opened_at timestamptz,                                        -- set when the countries were paired
  unique (season_id, starts_on),
  check (ends_on > starts_on + 3)
);

-- A gameweek belongs to a break when its Saturday does.
create or replace function is_break_gameweek(p_gameweek_id int)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from gameweeks g join international_breaks b on b.season_id = g.season_id
    where g.id = p_gameweek_id and (g.opens_at at time zone 'UTC')::date + 5 between b.starts_on and b.ends_on)
$$;

drop function open_country_week(int);
alter table country_matches add column break_id int not null references international_breaks,
  add column round smallint not null, add column kicks_off_at timestamptz not null;
comment on column country_matches.gameweek_id is 'The gameweek whose scores decide this match.';

update app_config set value = (value - 'country_title_gameweeks') || '{"country_title_matches": 5}'
 where key = 'social';

-- Results stay secret until kickoff, so nobody reads the table directly any more.
drop policy read_all on country_matches;
revoke select on country_matches from authenticated;

drop view country_standings;
create view country_standings with (security_barrier = true) as
with played as (select * from country_matches where resolved_at is not null and kicks_off_at <= now()),
sides as (
  select season_id, home_country country, home_points pf, away_points pa from played
  union all
  select season_id, away_country, away_points, home_points from played where away_country is not null)
select season_id, country, count(*)::int played,
  count(*) filter (where pf > pa)::int won, count(*) filter (where pf = pa)::int drawn,
  count(*) filter (where pf < pa)::int lost,
  (3 * count(*) filter (where pf > pa) + count(*) filter (where pf = pa))::int points,
  sum(pf) points_for
from sides group by season_id, country;

-- The caller's matches of this season, oldest first. Points are null before kickoff.
create or replace function get_my_country_matches()
returns table (break_id int, round smallint, gameweek_number smallint, counts_for text, home_country text,
               away_country text, home_points numeric, away_points numeric, kicks_off_at timestamptz)
language sql stable security definer set search_path = public as $$
  select m.break_id, m.round, g.number, sg.counts_for, m.home_country, m.away_country,
         case when m.kicks_off_at <= now() then m.home_points end,
         case when m.kicks_off_at <= now() then m.away_points end, m.kicks_off_at
  from squad_gameweeks sg
  join country_matches m on m.gameweek_id = sg.gameweek_id and sg.counts_for in (m.home_country, m.away_country)
  join gameweeks g on g.id = m.gameweek_id
  join seasons s on s.id = m.season_id and s.status <> 'completed'
  where sg.squad_id in (select my_squad_ids())
  order by m.kicks_off_at
$$;

-- Pairs countries of similar rank as home, away, home, away, ... '' is the average of all countries.
-- The first try is strictly by rank. If it repeats a recent match, the order is shuffled more and more.
create or replace function pair_countries(p_order text[], p_recent text[])
returns text[] language plpgsql volatile set search_path = public as $$
declare v_left text[]; v_pairs text[]; v_best text[]; a text; b text; c text;
        v_repeats int; v_best_repeats int; v_try int;
begin
  if cardinality(p_order) % 2 = 1 then p_order := p_order || ''::text; end if;
  for v_try in 0..200 loop
    select array_agg(x order by ord + random() * v_try / 10.0) into v_left
      from unnest(p_order) with ordinality u(x, ord);
    v_pairs := '{}'; v_repeats := 0;
    while cardinality(v_left) > 0 loop
      a := v_left[1]; b := null;
      foreach c in array v_left[2:] loop
        if not (a || '|' || c = any(p_recent) or c || '|' || a = any(p_recent)) then b := c; exit; end if;
      end loop;
      if b is null then b := v_left[2]; v_repeats := v_repeats + 1; end if;
      v_pairs := v_pairs || case when a = '' then array[b, a] else array[a, b] end;
      v_left := array_remove(array_remove(v_left, a), b);
    end loop;
    if v_best is null or v_repeats < v_best_repeats then v_best := v_pairs; v_best_repeats := v_repeats; end if;
    exit when v_best_repeats = 0;
  end loop;
  return v_best;
end $$;

-- Run once a gameweek is final. If a break starts in the week after it, decides who counts and plays
-- every round. Returns the number of matches. Safe to repeat.
create or replace function open_country_break(p_gameweek_id int)
returns int language plpgsql security definer set search_path = public as $$
declare
  g gameweeks; b international_breaks; w record; v_min int := social_setting('country_min_squads');
  v_active int := social_setting('country_active_gameweeks'); v_weeks int[]; v_order text[]; v_recent text[];
  v_pairs text[]; v_days int; n int := 0; i int;
begin
  select * into g from gameweeks where id = p_gameweek_id and status = 'final';
  if not found then raise exception 'GAMEWEEK_STATE'; end if;
  select * into b from international_breaks x where x.season_id = g.season_id and x.opened_at is null
     and x.starts_on >= (g.closes_at at time zone 'UTC')::date
     and x.starts_on < (g.closes_at at time zone 'UTC')::date + 7 for update;
  if not found then return 0; end if;

  -- The last gameweeks before the break, one for each round.
  select array_agg(id order by number) into v_weeks from (
    select id, number from gameweeks
     where season_id = g.season_id and number <= g.number and status = 'final'
     order by number desc limit b.matches) x;

  with counting as (
    select s.id squad_id, p.country_code country
    from squads s join profiles p on p.user_id = s.user_id
    join gameweeks joined on joined.id = s.joined_gameweek_id
    where s.season_id = g.season_id and p.country_code is not null and not p.is_banned
      and (joined.number > g.number - v_active and joined.number <= g.number
        or exists (select 1 from squad_changes x join gameweeks y on y.id = x.gameweek_id
                    where x.squad_id = s.id and y.season_id = g.season_id
                      and y.number > g.number - v_active and y.number <= g.number))),
  sized as (
    select squad_id, case when count(*) over (partition by country) >= v_min then country else 'WORLD' end country
    from counting),
  -- A small rest of the world would show single scores, so it needs the minimum too.
  teams as (select squad_id, country, count(*) over (partition by country) size from sized)
  update squad_gameweeks sg set counts_for = t.country
    from teams t where t.size >= v_min and t.squad_id = sg.squad_id and sg.gameweek_id = any(v_weeks);

  update international_breaks set opened_at = now() where id = b.id;
  select array_agg(t.country order by s.points desc nulls last, s.points_for desc nulls last, t.country) into v_order
    from (select distinct counts_for country from squad_gameweeks
           where gameweek_id = any(v_weeks) and counts_for is not null) t
    left join country_standings s on s.season_id = g.season_id and s.country = t.country;
  if coalesce(cardinality(v_order), 0) < 2 then return 0; end if;

  v_days := b.ends_on - b.starts_on - 3;                          -- national teams start on a Thursday
  for w in select id, ord::int from unnest(v_weeks) with ordinality u(id, ord) order by ord loop
    select coalesce(array_agg(home_country || '|' || coalesce(away_country, '')), '{}') into v_recent
      from country_matches m where m.season_id = g.season_id and m.gameweek_id in (
        select id from gameweeks y where y.season_id = g.season_id
           and exists (select 1 from country_matches where gameweek_id = y.id)
         order by y.number desc limit 4);
    v_pairs := pair_countries(v_order, v_recent);
    for i in 1..cardinality(v_pairs) / 2 loop
      insert into country_matches (season_id, gameweek_id, break_id, round, home_country, away_country, kicks_off_at)
        values (g.season_id, w.id, b.id, w.ord, v_pairs[2 * i - 1], nullif(v_pairs[2 * i], ''),
                ((b.starts_on + 3 + round(v_days * (w.ord - 1)::numeric / greatest(1, cardinality(v_weeks) - 1))::int)
                  + time '18:00') at time zone 'UTC');
      n := n + 1;
    end loop;
    perform resolve_country_week(w.id);
  end loop;
  return n;
end $$;

-- As in 0017, counted in matches.
create or replace function award_country_title(p_season_id int)
returns int language plpgsql security definer set search_path = public as $$
declare v_badge int; n int;
begin
  if not exists (select 1 from country_standings where season_id = p_season_id) then return 0; end if;
  insert into cosmetics (code, kind, rarity, source, asset_path, season_id)
    values (format('country_title_s%s', p_season_id), 'badge', 'legendary', 'earned', 'badges/country_title', p_season_id)
    on conflict (code) do update set code = excluded.code returning id into v_badge;
  insert into user_cosmetics (user_id, cosmetic_id, acquired_via)
    select distinct u, v_badge, 'reward'
    from (select sg.squad_id from squad_gameweeks sg
           join gameweeks g on g.id = sg.gameweek_id and g.season_id = p_season_id
          where sg.counts_for = (
            select country from country_standings where season_id = p_season_id and country <> 'WORLD'
             order by points desc, points_for desc, country limit 1)
          group by sg.squad_id having count(*) >= social_setting('country_title_matches')) w
    cross join lateral squad_user_ids(w.squad_id) u
    on conflict do nothing;
  get diagnostics n = row_count;
  return n;
end $$;

-- As in 0016. In a break too few players have a match, so its theme moves to the first week after.
create or replace function create_theme_weeks()
returns int language plpgsql security definer set search_path = public as $$
declare v_now gameweeks; v_every int := social_setting('theme_every'); v_list jsonb; n int;
begin
  select * into v_now from gameweeks where id = current_gameweek_id();
  if not found then return 0; end if;
  select value into v_list from app_config where key = 'themes';
  insert into fantasy_leagues (season_id, kind, name, start_gameweek, end_gameweek, rule)
    select v_now.season_id, 'event', t.item->>'name', g.number, g.number, t.item - 'name'
    from generate_series(v_every, (select max(number) from gameweeks where season_id = v_now.season_id), v_every) planned
    cross join lateral (
      select x.number from gameweeks x where x.season_id = v_now.season_id and x.number >= planned
         and x.number < planned + v_every and not is_break_gameweek(x.id) order by x.number limit 1) g
    cross join lateral (select v_list->((planned / v_every - 1) % jsonb_array_length(v_list)) item) t
    where g.number between v_now.number + 1 and v_now.number + social_setting('theme_notice')
  on conflict do nothing;
  get diagnostics n = row_count;
  return n;
end $$;

-- As in 0018, with the break in place of the weekly pairing.
create or replace function close_social_week(p_gameweek_id int)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform award_league_titles(p_gameweek_id);
  perform finish_theme_week(p_gameweek_id);
  perform resolve_country_week(p_gameweek_id);                    -- after a correction
  perform open_country_break(p_gameweek_id);
end $$;
create or replace function open_social_week(p_gameweek_id int)
returns void language sql security definer set search_path = public as $$
  select create_theme_weeks()
$$;

alter table international_breaks enable row level security;
create policy read_all on international_breaks for select to authenticated using (true);
revoke all on international_breaks, country_standings from anon, authenticated;
grant select on international_breaks, country_standings to authenticated;
grant all on international_breaks to service_role;
grant select on country_standings to service_role;
revoke execute on function is_break_gameweek, get_my_country_matches, pair_countries, open_country_break
  from public, anon, authenticated;
grant execute on function get_my_country_matches to authenticated;
grant execute on function is_break_gameweek, get_my_country_matches, pair_countries, open_country_break
  to service_role;
