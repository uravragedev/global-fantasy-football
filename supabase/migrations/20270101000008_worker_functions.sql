-- Best fixture counts in full, second best at 50%, others ignored (D2 2.3).
create or replace function refresh_player_gameweek_points(p_gameweek_id int)
returns void language sql security definer set search_path = public as $$
  with ranked as (
    select fp.player_id, fp.points, s.minutes,
           row_number() over (partition by fp.player_id order by fp.points desc, fp.fixture_id) rn
    from player_fixture_points fp
    join player_fixture_stats s using (player_id, fixture_id)
    join fixtures f on f.id = fp.fixture_id
    where fp.gameweek_id = p_gameweek_id and s.minutes > 0
      and f.status in ('live','finished')),
  totals as (
    select player_id,
           round(sum(points * case rn when 1 then 1 when 2 then 0.5 else 0 end), 1) points,
           sum(minutes)::smallint minutes, count(*)::smallint fixtures_played
    from ranked group by player_id),
  gone as (
    delete from player_gameweek_points g where g.gameweek_id = p_gameweek_id
      and not exists (select 1 from totals t where t.player_id = g.player_id))
  insert into player_gameweek_points (player_id, gameweek_id, points, minutes, fixtures_played)
    select player_id, p_gameweek_id, points, minutes, fixtures_played from totals
  on conflict (gameweek_id, player_id) do update
    set points = excluded.points, minutes = excluded.minutes, fixtures_played = excluded.fixtures_played
$$;

-- Idempotent: recomputes one squad from scratch every time.
create or replace function score_squad_gameweek(p_squad_id bigint, p_gameweek_id int, p_apply_subs boolean)
returns numeric language plpgsql security definer set search_path = public
set client_min_messages = warning as $$
declare
  sg squad_gameweeks; r record; b record; v_total numeric := 0; v_mult int; v_active_captain bigint;
  counted bigint[]; used bigint[] := '{}'; d int; m int; f int; nd int; nm int; nf int;
begin
  select * into sg from squad_gameweeks where squad_id = p_squad_id and gameweek_id = p_gameweek_id for update;
  if not found then return null; end if;

  create temp table if not exists tmp_lineup (player_id bigint, slot int, pos text, pts numeric, mins int)
    on commit drop;
  truncate tmp_lineup;
  insert into tmp_lineup
    select l.player_id, l.slot, p.position,
           case when l.is_eligible then coalesce(g.points, 0) else 0 end,
           case when l.is_eligible then coalesce(g.minutes, 0) else 0 end
    from lineup_players l join players p on p.id = l.player_id
    left join player_gameweek_points g on g.player_id = l.player_id and g.gameweek_id = l.gameweek_id
    where l.squad_id = p_squad_id and l.gameweek_id = p_gameweek_id;

  if sg.chip is not distinct from 'bench_boost' then
    select array_agg(player_id) into counted from tmp_lineup;
  else
    select array_agg(player_id) into counted from tmp_lineup where slot <= 11;
    if p_apply_subs then
      select count(*) filter (where pos='DEF'), count(*) filter (where pos='MID'),
             count(*) filter (where pos='FWD') into d, m, f from tmp_lineup where slot <= 11;
      for r in select * from tmp_lineup where slot <= 11 and mins = 0 order by slot loop
        for b in select * from tmp_lineup where slot > 11 and mins > 0
                   and not player_id = any(used) order by slot loop
          continue when (r.pos = 'GK') <> (b.pos = 'GK');
          nd := d - (r.pos='DEF')::int + (b.pos='DEF')::int;
          nm := m - (r.pos='MID')::int + (b.pos='MID')::int;
          nf := f - (r.pos='FWD')::int + (b.pos='FWD')::int;
          continue when r.pos <> 'GK' and not is_valid_formation(nd, nm, nf);
          d := nd; m := nm; f := nf;
          used := used || b.player_id;
          counted := array_append(array_remove(counted, r.player_id), b.player_id);
          exit;
        end loop;
      end loop;
    end if;
  end if;

  -- The vice-captain takes over only if the captain played no minutes.
  v_active_captain := case
    when (select mins from tmp_lineup where player_id = sg.captain_id) > 0 then sg.captain_id
    when p_apply_subs then sg.vice_captain_id else sg.captain_id end;

  for r in select * from tmp_lineup loop
    v_mult := case when not r.player_id = any(counted) then 0
      when r.player_id = v_active_captain then case when sg.chip is not distinct from 'triple_captain' then 3 else 2 end
      when r.player_id is not distinct from sg.spotlight_player_id then 2 else 1 end;
    v_total := v_total + r.pts * v_mult;
    update lineup_players set was_counted = v_mult > 0, multiplier = v_mult
     where squad_id = p_squad_id and gameweek_id = p_gameweek_id and player_id = r.player_id;
  end loop;

  update squad_gameweeks set points = v_total - hit_points, scored_at = now()
   where squad_id = p_squad_id and gameweek_id = p_gameweek_id;
  update squads q set total_points = (select coalesce(sum(points), 0) from squad_gameweeks where squad_id = q.id)
   where q.id = p_squad_id;
  return v_total - sg.hit_points;
end $$;

create or replace function resolve_h2h(p_gameweek_id int)
returns void language sql security definer set search_path = public as $$
  update h2h_matches h set
    home_points = (select points from squad_gameweeks where squad_id = h.home_squad_id and gameweek_id = h.gameweek_id),
    away_points = coalesce(
      (select points from squad_gameweeks where squad_id = h.away_squad_id and gameweek_id = h.gameweek_id),
      (select round(avg(sg.points), 1) from fantasy_league_members m
         join squad_gameweeks sg on sg.squad_id = m.squad_id and sg.gameweek_id = h.gameweek_id
        where m.fantasy_league_id = h.fantasy_league_id)),
    resolved_at = now()
  where h.gameweek_id = p_gameweek_id
$$;

create or replace view h2h_standings with (security_invoker = true) as
with sides as (
  select fantasy_league_id, home_squad_id squad_id, home_points pf, away_points pa from h2h_matches where resolved_at is not null
  union all
  select fantasy_league_id, away_squad_id, away_points, home_points from h2h_matches
   where resolved_at is not null and away_squad_id is not null)
select m.fantasy_league_id, m.squad_id, count(s.squad_id)::int played,
  count(*) filter (where s.pf > s.pa)::int won, count(*) filter (where s.pf = s.pa)::int drawn,
  count(*) filter (where s.pf < s.pa)::int lost,
  (3 * count(*) filter (where s.pf > s.pa) + count(*) filter (where s.pf = s.pa))::int league_points,
  coalesce(sum(s.pf), 0) points_for, coalesce(sum(s.pa), 0) points_against
from fantasy_league_members m
left join sides s on s.fantasy_league_id = m.fantasy_league_id and s.squad_id = m.squad_id
group by m.fantasy_league_id, m.squad_id;

-- Closes the open gameweek, opens the next, copies lineups, banks free transfers.
-- Call AFTER prices for the next gameweek are written.
create or replace function roll_gameweek(p_from int, p_to int)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if (select status from gameweeks where id = p_to) = 'open' then return 0; end if;   -- already rolled
  update gameweeks set status = 'provisional' where id = p_from and status = 'open';
  update gameweeks set status = 'open' where id = p_to and status = 'upcoming';
  if not found then raise exception 'GAMEWEEK_STATE'; end if;
  insert into squad_gameweeks (squad_id, gameweek_id, captain_id, vice_captain_id)
    select squad_id, p_to, captain_id, vice_captain_id from squad_gameweeks where gameweek_id = p_from
    on conflict do nothing;
  get diagnostics n = row_count;
  insert into lineup_players (squad_id, gameweek_id, player_id, slot)
    select squad_id, p_to, player_id, slot from lineup_players where gameweek_id = p_from
    on conflict (squad_id, gameweek_id, player_id) do nothing;
  update squads s set free_transfers = least(5, s.free_transfers + 2), version = version + 1
    where exists (select 1 from squad_gameweeks where squad_id = s.id and gameweek_id = p_to);
  return n;
end $$;

-- One relief transfer per squad player whose league just went dormant, max 3 held.
create or replace function grant_relief_transfers(p_league_id smallint)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  update squads s set relief_transfers = least(3, s.relief_transfers + x.c), version = version + 1
  from (select sp.squad_id, count(*)::int c from squad_players sp join players p on p.id = sp.player_id
          join clubs c on c.id = p.club_id where c.league_id = p_league_id group by sp.squad_id) x
  where x.squad_id = s.id and s.season_id = (select id from seasons where status = 'active');
  get diagnostics n = row_count; return n;
end $$;

-- Themed leagues count only points from matching players in the squad you already have.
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
      select sum(gp.points * l.multiplier) pts
      from lineup_players l
      join player_gameweek_points gp on gp.player_id = l.player_id and gp.gameweek_id = l.gameweek_id
      join players p on p.id = l.player_id join clubs c on c.id = p.club_id
      join leagues lg on lg.id = c.league_id
      where fl.rule <> '{}' and l.squad_id = m.squad_id and l.gameweek_id = g.id and l.multiplier > 0
        and (not fl.rule ? 'tiers' or fl.rule->'tiers' ? lg.tier::text)
        and (not fl.rule ? 'confederations' or fl.rule->'confederations' ? lg.confederation)) t on true
    group by m.squad_id),
  ranked as (select squad_id, pts, rank() over (order by pts desc) rk from totals)
  update fantasy_league_members m set points = r.pts, rank = r.rk
    from ranked r where m.fantasy_league_id = p_fantasy_league_id and m.squad_id = r.squad_id
$$;

create or replace function refresh_leaderboards(p_season_id int)
returns void language sql security definer set search_path = public as $$
  insert into leaderboard_entries (season_id, scope, scope_key, squad_id, rank, points)
    select p_season_id, 'global', '', id, rank() over (order by total_points desc), total_points
      from squads where season_id = p_season_id
    union all
    select p_season_id, 'country', p.country_code, s.id,
           rank() over (partition by p.country_code order by s.total_points desc), s.total_points
      from squads s join profiles p using (user_id)
     where s.season_id = p_season_id and p.country_code is not null
  on conflict (season_id, scope, scope_key, squad_id) do update
    set prev_rank = leaderboard_entries.rank, rank = excluded.rank, points = excluded.points
$$;
