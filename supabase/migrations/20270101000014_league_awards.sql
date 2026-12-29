-- Weekly titles in private leagues (docs/02 2.14).

insert into app_config (key, is_public, value) values ('social', true, '{
  "best_find_max_ownership": 5,
  "theme_every": 4, "theme_notice": 2, "theme_top_pct": 5,
  "country_min_squads": 20, "country_active_gameweeks": 4, "country_title_gameweeks": 10,
  "invite_days": 7}');

create or replace function social_setting(p_key text)
returns numeric language sql stable security definer set search_path = public as $$
  select (value->>p_key)::numeric from app_config where key = 'social'
$$;

create table league_awards (
  fantasy_league_id bigint not null references fantasy_leagues on delete cascade,
  gameweek_id int not null references gameweeks,
  award       text not null check (award in ('best_captain','worst_bench','best_find')),
  squad_id    bigint not null references squads on delete cascade,
  player_id   bigint references players,                 -- null for worst_bench
  value       numeric(6,1) not null check (value > 0),
  primary key (fantasy_league_id, gameweek_id, award, squad_id)
);
create index league_awards_squad on league_awards (squad_id);

-- Run once a gameweek is final, and again after a correction. Replaces that week's awards.
create or replace function award_league_titles(p_gameweek_id int)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not exists (select 1 from gameweeks where id = p_gameweek_id and status = 'final')
    then raise exception 'GAMEWEEK_STATE'; end if;
  delete from league_awards where gameweek_id = p_gameweek_id;
  with lineups as (
    select l.squad_id, l.player_id, l.slot, coalesce(l.multiplier, 0) multiplier, sg.chip,
           l.player_id = sg.captain_id is_captain,
           l.player_id = sg.vice_captain_id
             and l.player_id is distinct from sg.spotlight_player_id is_vice,
           case when l.is_eligible then coalesce(gp.points, 0) else 0 end points
    from lineup_players l
    join squad_gameweeks sg using (squad_id, gameweek_id)
    left join player_gameweek_points gp on gp.player_id = l.player_id and gp.gameweek_id = l.gameweek_id
    where l.gameweek_id = p_gameweek_id and sg.scored_at is not null),
  candidates as (
    -- The vice-captain counts when he took over.
    select * from (
      select distinct on (squad_id) 'best_captain' award, squad_id, player_id, points * multiplier value
      from lineups where (is_captain or is_vice) and multiplier >= 2
      order by squad_id, is_captain desc) captains
    union all
    select 'worst_bench', squad_id, null, sum(points)
      from lineups where multiplier = 0 and chip is distinct from 'bench_boost' group by squad_id
    union all
    select * from (
      select distinct on (l.squad_id) 'best_find', l.squad_id, l.player_id, l.points
      from lineups l
      join player_prices pp on pp.player_id = l.player_id and pp.gameweek_id = p_gameweek_id
      where l.slot <= 11 and l.multiplier > 0
        and pp.ownership_pct < social_setting('best_find_max_ownership')
      order by l.squad_id, l.points desc, l.player_id) finds),
  ranked as (
    select m.fantasy_league_id, c.*,
           rank() over (partition by m.fantasy_league_id, c.award order by c.value desc) place
    from candidates c
    join fantasy_league_members m on m.squad_id = c.squad_id
    join fantasy_leagues f on f.id = m.fantasy_league_id
    join gameweeks g on g.id = p_gameweek_id and g.season_id = f.season_id
    where f.kind = 'private_h2h' and f.status <> 'open' and g.number >= f.start_gameweek)
  insert into league_awards (fantasy_league_id, gameweek_id, award, squad_id, player_id, value)
    select fantasy_league_id, p_gameweek_id, award, squad_id, player_id, value
      from ranked where place = 1 and value > 0;
  get diagnostics n = row_count;
  return n;
end $$;

alter table league_awards enable row level security;
create policy award_read on league_awards for select to authenticated
  using (fantasy_league_id in (select my_league_ids()));
revoke all on league_awards from anon, authenticated;
grant select on league_awards to authenticated;
grant all on league_awards to service_role;
revoke execute on function social_setting, award_league_titles from public, anon, authenticated;
grant execute on function social_setting, award_league_titles to service_role;
