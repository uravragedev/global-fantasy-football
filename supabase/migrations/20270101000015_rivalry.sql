-- Every final head-to-head week between the caller and one opponent, newest first (docs/02 2.14).

create index h2h_matches_home on h2h_matches (home_squad_id);

create or replace function get_rivalry(p_opponent_user_id uuid)
returns table (season_id int, gameweek_number smallint, my_points numeric, opponent_points numeric)
language sql stable security definer set search_path = public as $$
  -- Two shared leagues in one gameweek give the same result twice, so it counts once.
  select distinct on (g.opens_at, g.id) g.season_id, g.number,
         case when mine.is_home then h.home_points else h.away_points end,
         case when mine.is_home then h.away_points else h.home_points end
  from h2h_matches h
  join gameweeks g on g.id = h.gameweek_id and g.status = 'final'
  cross join lateral (select h.home_squad_id in (select my_squad_ids()) is_home) mine
  join squads opponent
    on opponent.id = case when mine.is_home then h.away_squad_id else h.home_squad_id end
  where opponent.user_id = p_opponent_user_id and h.resolved_at is not null
    and (h.home_squad_id in (select my_squad_ids()) or h.away_squad_id in (select my_squad_ids()))
  order by g.opens_at desc, g.id, h.id
$$;

revoke execute on function get_rivalry from public, anon, authenticated;
grant execute on function get_rivalry to authenticated, service_role;
