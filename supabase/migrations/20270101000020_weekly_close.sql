-- What the weekly close needs (docs/03 3.6).

-- Writes prices and ownership for the next gameweek. p_prices: [{"player_id", "price", "fair_value",
-- "net_transfers_pct", "components"}]. Players who are not in it keep their price.
create or replace function write_gameweek_prices(p_from int, p_to int, p_prices jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare v_from gameweeks; v_squads numeric; v_moved numeric; n int;
begin
  select * into v_from from gameweeks where id = p_from;
  create temp table new_prices on commit drop as
    select p.id player_id, p.current_price old_price, coalesce(x.price, p.current_price) price,
           coalesce(x.fair_value, p.current_price) fair_value, coalesce(x.net_transfers_pct, 0) net,
           coalesce(x.components, '{}') components, x.player_id is not null is_priced
    from players p left join jsonb_to_recordset(p_prices)
      x(player_id bigint, price numeric, fair_value numeric, net_transfers_pct numeric, components jsonb)
      on x.player_id = p.id;

  -- The limits of docs/02 2.10. A price that breaks one stops everything.
  select avg((price <> old_price)::int) into v_moved from new_prices where is_priced;
  if coalesce(v_moved, 0) > 0.30
     or exists (select 1 from new_prices where is_priced and (abs(price - old_price) > 0.3 or price not between 4.0 and 15.0))
    then raise exception 'PRICE_CHECK'; end if;

  -- Eligible squads: not new, not banned, changed in the last 4 gameweeks.
  create temp table eligible_squads on commit drop as
    select s.id from squads s join profiles p on p.user_id = s.user_id
     where s.season_id = v_from.season_id and not p.is_banned and p.created_at <= now() - interval '7 days'
       and exists (select 1 from squad_changes c join gameweeks g on g.id = c.gameweek_id
                    where c.squad_id = s.id and g.season_id = v_from.season_id
                      and g.number between v_from.number - 3 and v_from.number);
  select greatest(1, count(*)) into v_squads from eligible_squads;

  insert into player_prices (player_id, gameweek_id, price, delta, fair_value, ownership_pct, net_transfers_pct, components)
    select n.player_id, p_to, n.price, n.price - n.old_price, n.fair_value,
           round(100 * coalesce(o.owners, 0) / v_squads, 2), n.net, n.components
    from new_prices n
    left join (select player_id, count(*) owners from squad_players
                where squad_id in (select id from eligible_squads) group by player_id) o using (player_id)
  on conflict (player_id, gameweek_id) do nothing;
  get diagnostics n = row_count;
  update players p set current_price = x.price, ownership_pct = x.ownership_pct
    from player_prices x where x.player_id = p.id and x.gameweek_id = p_to;
  drop table new_prices, eligible_squads;
  return n;
end $$;

-- Sets every league to active, break or ended (docs/02 2.3) and gives relief transfers once for each
-- league that just went quiet. Leagues without any stored match are left alone: we know nothing yet.
create or replace function refresh_league_activity(p_at timestamptz default now())
returns int[] language plpgsql security definer set search_path = public as $$
declare r record; v_quiet int[] := '{}';
begin
  for r in
    select l.id, l.activity old, x.next_match, y.next_season,
           case when x.next_match <= p_at + interval '21 days' then 'active'
                when x.next_match is not null or y.next_season is not null or y.is_running then 'break'
                else 'ended' end new
    from leagues l
    cross join lateral (
      select min(f.kickoff_at) filter (where f.kickoff_at >= p_at - interval '1 day'
                                         and f.status in ('scheduled','live','finished')) next_match, count(*) known
      from fixtures f join league_seasons s on s.id = f.league_season_id where s.league_id = l.id) x
    cross join lateral (
      select min(starts_on) filter (where starts_on > p_at::date) next_season,
             coalesce(bool_or(p_at::date between starts_on and ends_on and finished_at is null), false) is_running
      from league_seasons where league_id = l.id) y
    where x.known > 0 order by l.id for update of l
  loop
    update leagues set activity = r.new,
           resumes_on = case when r.new = 'break' then coalesce(r.next_match::date, r.next_season) end where id = r.id;
    if r.old = 'active' and r.new <> 'active' then
      perform grant_relief_transfers(r.id);
      v_quiet := v_quiet || r.id::int;
    end if;
  end loop;
  return v_quiet;
end $$;

revoke execute on function write_gameweek_prices, refresh_league_activity from public, anon, authenticated;
grant execute on function write_gameweek_prices, refresh_league_activity to service_role;
