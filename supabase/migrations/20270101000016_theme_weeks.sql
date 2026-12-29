-- Optional challenges that score part of the squad the user already has (docs/02 2.14).

insert into app_config (key, is_public, value) values ('themes', true, '[
  {"theme": "under_21", "name": "Under-21s only", "under_age": 21, "best_of": 5},
  {"theme": "beyond_big_five", "name": "Beyond the big five",
   "exclude_leagues": ["ENG1","ESP1","ITA1","GER1","FRA1"], "best_of": 5},
  {"theme": "hidden_gems", "name": "Hidden gems", "max_ownership": 5, "best_of": 5},
  {"theme": "world_tour", "name": "One per continent", "one_per_confederation": true, "best_of": 5}]');

create unique index one_theme_per_gameweek on fantasy_leagues (season_id, start_gameweek) where kind = 'event';

-- Does a player fit a rule? Unknown birth dates never fit an age theme.
create or replace function matches_rule(p_rule jsonb, p_player_id bigint, p_gameweek_id int)
returns boolean language sql stable security definer set search_path = public as $$
  select (not p_rule ? 'tiers' or p_rule->'tiers' ? lg.tier::text)
     and (not p_rule ? 'confederations' or p_rule->'confederations' ? lg.confederation)
     and (not p_rule ? 'exclude_leagues' or not p_rule->'exclude_leagues' ? lg.code)
     and (not p_rule ? 'under_age' or coalesce(
           p.birth_date > (g.opens_at at time zone 'UTC')::date
             - make_interval(years => (p_rule->>'under_age')::int), false))
     and (not p_rule ? 'max_ownership' or coalesce(
           (select ownership_pct from player_prices where player_id = p.id and gameweek_id = g.id)
             < (p_rule->>'max_ownership')::numeric, false))
  from players p join clubs c on c.id = p.club_id join leagues lg on lg.id = c.league_id
  cross join gameweeks g where p.id = p_player_id and g.id = p_gameweek_id
$$;

-- As in 0008, plus themes: with "best_of" the best matching starters count, without captain
-- doubling. Players who were not eligible no longer score here; they never did in the squad total.
create or replace function refresh_league_points(p_fantasy_league_id bigint)
returns void language sql security definer set search_path = public as $$
  with fl as (select * from fantasy_leagues where id = p_fantasy_league_id and kind in ('global','event')),
  totals as (
    select m.squad_id, coalesce(sum(case when fl.rule = '{}' then sg.points else t.pts end), 0) pts
    from fl join fantasy_league_members m on m.fantasy_league_id = fl.id
    left join gameweeks g on g.season_id = fl.season_id and g.number >= fl.start_gameweek
         and g.number <= coalesce(fl.end_gameweek, 32767)
    left join squad_gameweeks sg on sg.squad_id = m.squad_id and sg.gameweek_id = g.id
    left join lateral (
      select sum(x.pts) pts from (
        select q.pts, row_number() over (order by q.pts desc, q.player_id) place
        from (
          select l.player_id,
                 gp.points * case when fl.rule ? 'best_of' then 1 else l.multiplier end pts,
                 row_number() over (partition by lg.confederation order by gp.points desc, l.player_id) in_region
          from lineup_players l
          join player_gameweek_points gp on gp.player_id = l.player_id and gp.gameweek_id = l.gameweek_id
          join players p on p.id = l.player_id join clubs c on c.id = p.club_id
          join leagues lg on lg.id = c.league_id
          where fl.rule <> '{}' and l.squad_id = m.squad_id and l.gameweek_id = g.id
            and l.multiplier > 0 and l.is_eligible
            and (not fl.rule ? 'best_of' or l.slot <= 11)
            and matches_rule(fl.rule, l.player_id, l.gameweek_id)) q
        where not fl.rule ? 'one_per_confederation' or q.in_region = 1) x
      where x.place <= coalesce((fl.rule->>'best_of')::int, 15)) t on true
    group by m.squad_id),
  ranked as (select squad_id, pts, rank() over (order by pts desc) rk from totals)
  update fantasy_league_members m set points = r.pts, rank = r.rk
    from ranked r where m.fantasy_league_id = p_fantasy_league_id and m.squad_id = r.squad_id
$$;

-- Announces themes up to theme_notice gameweeks ahead. Safe to repeat.
create or replace function create_theme_weeks()
returns int language plpgsql security definer set search_path = public as $$
declare v_now gameweeks; v_every int := social_setting('theme_every'); v_list jsonb; n int;
begin
  select * into v_now from gameweeks where id = current_gameweek_id();
  if not found then return 0; end if;
  select value into v_list from app_config where key = 'themes';
  insert into fantasy_leagues (season_id, kind, name, start_gameweek, end_gameweek, rule)
    select g.season_id, 'event', t.item->>'name', g.number, g.number, t.item - 'name'
    from gameweeks g
    cross join lateral (select v_list->((g.number / v_every - 1) % jsonb_array_length(v_list)) item) t
    where g.season_id = v_now.season_id and g.number % v_every = 0
      and g.number between v_now.number + 1 and v_now.number + social_setting('theme_notice')
  on conflict do nothing;
  get diagnostics n = row_count;
  return n;
end $$;

-- Which players in the caller's lineup fit a theme.
create or replace function get_theme_matches(p_fantasy_league_id bigint)
returns table (player_id bigint, name text, is_starter boolean)
language sql stable security definer set search_path = public as $$
  select l.player_id, p.name, l.slot <= 11 from fantasy_leagues f
  join lineup_players l on l.gameweek_id = coalesce(
         (select id from gameweeks where season_id = f.season_id and number = f.start_gameweek
             and status <> 'upcoming'), current_gameweek_id())
  join players p on p.id = l.player_id
  where f.id = p_fantasy_league_id and f.kind = 'event' and l.squad_id in (select my_squad_ids())
    and matches_rule(f.rule, l.player_id, l.gameweek_id)
  order by l.slot
$$;

-- As in 0007. A theme can be joined until the first player of the squad locks.
create or replace function join_league(p_invite_code text default null, p_fantasy_league_id bigint default null)
returns bigint language plpgsql security definer set search_path = public as $$
declare l fantasy_leagues; v_squad_id bigint; v_gw gameweeks;
begin
  select * into l from fantasy_leagues
   where (p_invite_code is not null and invite_code = upper(trim(p_invite_code)))
      or (p_invite_code is null and id = p_fantasy_league_id and kind in ('global','event'))
   for update;
  if not found then raise exception 'LEAGUE_NOT_FOUND'; end if;
  if l.status = 'completed' or (l.kind = 'private_h2h' and l.status <> 'open')
    then raise exception 'LEAGUE_STARTED'; end if;
  select id into v_squad_id from squads where user_id = auth.uid() and season_id = l.season_id;
  if v_squad_id is null then raise exception 'SQUAD_NOT_FOUND'; end if;
  if l.kind = 'event' then
    select * into v_gw from gameweeks where season_id = l.season_id and number = l.start_gameweek;
    if v_gw.status not in ('upcoming','open') or exists (
         select 1 from lineup_players where squad_id = v_squad_id and gameweek_id = v_gw.id
            and is_player_locked(player_id, v_gw.id)) then raise exception 'THEME_CLOSED'; end if;
  end if;
  if l.max_members is not null and (select count(*) from fantasy_league_members
       where fantasy_league_id = l.id) >= l.max_members then raise exception 'LEAGUE_FULL'; end if;
  insert into fantasy_league_members (fantasy_league_id, squad_id) values (l.id, v_squad_id)
    on conflict do nothing;
  return l.id;
end $$;

-- Closes the theme of a final gameweek and gives the top 5% a badge. Ties at the edge all get it.
create or replace function finish_theme_week(p_gameweek_id int)
returns int language plpgsql security definer set search_path = public as $$
declare l fantasy_leagues; g gameweeks; v_badge int; n int := 0;
begin
  select * into g from gameweeks where id = p_gameweek_id;
  if g.status is distinct from 'final' then raise exception 'GAMEWEEK_STATE'; end if;
  select * into l from fantasy_leagues
   where season_id = g.season_id and kind = 'event' and start_gameweek = g.number for update;
  if not found then return 0; end if;
  perform refresh_league_points(l.id);
  update fantasy_leagues set status = 'completed' where id = l.id;
  insert into cosmetics (code, kind, rarity, source, asset_path, season_id)
    values (format('theme_s%s_gw%s', g.season_id, g.number), 'badge', 'epic', 'earned',
            'badges/theme_week', g.season_id)
    on conflict (code) do update set code = excluded.code returning id into v_badge;
  insert into user_cosmetics (user_id, cosmetic_id, acquired_via)
    select u, v_badge, 'reward' from fantasy_league_members m
    cross join lateral squad_user_ids(m.squad_id) u
    where m.fantasy_league_id = l.id and m.points > 0
      and m.rank <= greatest(1, ceil((select count(*) from fantasy_league_members where fantasy_league_id = l.id)
                                     * social_setting('theme_top_pct') / 100))
    on conflict do nothing;
  get diagnostics n = row_count;
  return n;
end $$;

-- Everyone who receives what a squad wins. Migration 0018 adds the co-manager.
create or replace function squad_user_ids(p_squad_id bigint)
returns setof uuid language sql stable security definer set search_path = public as $$
  select user_id from squads where id = p_squad_id
$$;

revoke execute on function matches_rule, create_theme_weeks, get_theme_matches, finish_theme_week,
  squad_user_ids from public, anon, authenticated;
grant execute on function get_theme_matches to authenticated;
grant execute on function matches_rule, create_theme_weeks, get_theme_matches, finish_theme_week,
  squad_user_ids to service_role;
