-- Captain, triple captain, Spotlight, second fixture and transfer cost now come from
-- scoring_configs, and negative halves round up as docs/02 2.4 says.

create or replace function round_half_up(p_value numeric, p_decimals int)
returns numeric language sql immutable as $$
  select round(floor(p_value * 10::numeric ^ p_decimals + 0.5) / 10::numeric ^ p_decimals, p_decimals)
$$;

-- The rules of one gameweek: the newest config that had started by then, up to the active version.
create or replace function scoring_rules(p_gameweek_id int)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_config jsonb;
begin
  select c.config into v_config from scoring_configs c
    left join gameweeks start on start.id = c.effective_gameweek_id
   where c.version <= (select version from scoring_configs where is_active)
     and (start.id is null or start.opens_at <= (select opens_at from gameweeks where id = p_gameweek_id))
   order by c.version desc limit 1;
  if v_config is null or not v_config ?& array['second_fixture_weight', 'captain', 'triple_captain', 'spotlight', 'hit']
    then raise exception 'SCORING_CONFIG'; end if;
  return v_config;
end $$;

-- As in 0008, with the weight from the config.
create or replace function refresh_player_gameweek_points(p_gameweek_id int)
returns void language sql security definer set search_path = public as $$
  with rules as (
    select (scoring_rules(p_gameweek_id)->>'second_fixture_weight')::numeric second_weight),
  ranked as (
    select fp.player_id, fp.points, s.minutes,
           row_number() over (partition by fp.player_id order by fp.points desc, fp.fixture_id) rn
    from player_fixture_points fp
    join player_fixture_stats s using (player_id, fixture_id)
    join fixtures f on f.id = fp.fixture_id
    where fp.gameweek_id = p_gameweek_id and s.minutes > 0
      and f.status in ('live','finished')),
  totals as (
    select player_id,
           round_half_up(sum(points * case rn when 1 then 1
             when 2 then (select second_weight from rules) else 0 end), 1) points,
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

-- As in 0008, with the multipliers from the config.
create or replace function score_squad_gameweek(p_squad_id bigint, p_gameweek_id int, p_apply_subs boolean)
returns numeric language plpgsql security definer set search_path = public
set client_min_messages = warning as $$
declare
  sg squad_gameweeks; r record; b record; v_total numeric := 0; v_mult int; v_active_captain bigint;
  counted bigint[]; used bigint[] := '{}'; d int; m int; f int; nd int; nm int; nf int;
  rules jsonb := scoring_rules(p_gameweek_id);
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
      when r.player_id = v_active_captain then
        (rules->>case when sg.chip is not distinct from 'triple_captain' then 'triple_captain' else 'captain' end)::int
      when r.player_id is not distinct from sg.spotlight_player_id then (rules->>'spotlight')::int
      else 1 end;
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

-- As in 0008, with half-up rounding for a bye.
create or replace function resolve_h2h(p_gameweek_id int)
returns void language sql security definer set search_path = public as $$
  update h2h_matches h set
    home_points = (select points from squad_gameweeks where squad_id = h.home_squad_id and gameweek_id = h.gameweek_id),
    away_points = coalesce(
      (select points from squad_gameweeks where squad_id = h.away_squad_id and gameweek_id = h.gameweek_id),
      (select round_half_up(avg(sg.points), 1) from fantasy_league_members m
         join squad_gameweeks sg on sg.squad_id = m.squad_id and sg.gameweek_id = h.gameweek_id
        where m.fantasy_league_id = h.fantasy_league_id)),
    resolved_at = now()
  where h.gameweek_id = p_gameweek_id
$$;

-- As in 0011, with the transfer cost from the config.
create or replace function save_squad(
  p_squad_id bigint, p_player_ids bigint[], p_captain_id bigint, p_vice_captain_id bigint,
  p_card_player_ids bigint[], p_version int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s squads; v_gw int := current_gameweek_id(); sg squad_gameweeks; cfg jsonb;
  v_out bigint[]; v_in bigint[]; v_cards bigint[] := coalesce(p_card_player_ids, '{}');
  n int; i int; v_bank numeric; v_hits int := 0; v_kind text; v_free boolean; v_dormant boolean;
  v_free_left int; v_relief_left int; v_sell numeric; v_market numeric; v_cost numeric; card player_cards;
  v_hit int;
begin
  if v_gw is null then raise exception 'MARKET_CLOSED'; end if;
  s := assert_owner(p_squad_id, p_version);
  if coalesce(cardinality(p_player_ids), 0) <> 15
     or (select count(distinct x) from unnest(p_player_ids) x) <> 15
    then raise exception 'SQUAD_SIZE'; end if;
  select value into cfg from app_config where key = 'packs';
  v_hit := (scoring_rules(v_gw)->>'hit')::int;
  select * into sg from squad_gameweeks where squad_id = s.id and gameweek_id = v_gw for update;

  select coalesce(array_agg(player_id order by player_id), '{}') into v_out
    from squad_players where squad_id = s.id and player_id <> all(p_player_ids);
  select coalesce(array_agg(x.id order by x.ord), '{}') into v_in
    from unnest(p_player_ids) with ordinality x(id, ord)
   where not exists (select 1 from squad_players where squad_id = s.id and player_id = x.id);
  n := cardinality(v_in);
  if not v_cards <@ v_in then raise exception 'INVALID_TRANSFER'; end if;
  if (select count(*) from players where id = any(v_in) and is_selectable) <> n
    then raise exception 'PLAYER_UNAVAILABLE'; end if;

  -- Players whose match has started cannot move, leave or join.
  if exists (select 1 from unnest(v_in) x where is_player_locked(x, v_gw))
     or exists (
       select 1 from lineup_players l
       left join unnest(p_player_ids) with ordinality x(id, ord) on x.id = l.player_id
       where l.squad_id = s.id and l.gameweek_id = v_gw and l.is_eligible
         and is_player_locked(l.player_id, v_gw)
         and (x.id is null or (l.slot <= 11) <> (x.ord <= 11) or (l.slot > 11 and l.slot <> x.ord)))
    then raise exception 'PLAYER_LOCKED'; end if;
  if (p_captain_id <> sg.captain_id
        and (is_player_locked(p_captain_id, v_gw) or is_player_locked(sg.captain_id, v_gw)))
     or (p_vice_captain_id <> sg.vice_captain_id
        and (is_player_locked(p_vice_captain_id, v_gw) or is_player_locked(sg.vice_captain_id, v_gw)))
    then raise exception 'CAPTAIN_LOCKED'; end if;
  if sg.chip = 'spotlight' and (p_captain_id = sg.spotlight_player_id
     or coalesce(array_position(p_player_ids, sg.spotlight_player_id), 99) > 11)
    then raise exception 'SPOTLIGHT_PLAYER'; end if;

  v_free := s.joined_gameweek_id = v_gw or sg.chip is not distinct from 'wildcard';
  v_bank := s.bank; v_free_left := s.free_transfers; v_relief_left := s.relief_transfers;

  for i in 1..n loop
    select squad_sell_price(sp.purchase_price, p.current_price, sp.card_market_price),
           coalesce(lg.activity <> 'active', true)
      into v_sell, v_dormant
      from squad_players sp join players p on p.id = sp.player_id
      left join clubs c on c.id = p.club_id left join leagues lg on lg.id = c.league_id
     where sp.squad_id = s.id and sp.player_id = v_out[i];
    select current_price into v_market from players where id = v_in[i];
    v_cost := v_market;
    card := null;
    if v_in[i] = any(v_cards) then
      select * into card from player_cards
       where squad_id = s.id and player_id = v_in[i] and used_at is null for update;
      if not found then raise exception 'CARD_NOT_OWNED'; end if;
      v_cost := card_price(v_market, card.discount_pct);
      update player_cards set used_at = now() where id = card.id;
    end if;
    v_bank := v_bank + v_sell - v_cost;

    if v_free then
      v_kind := case when s.joined_gameweek_id = v_gw then 'entry' else 'wildcard' end;
    elsif v_dormant and v_relief_left > 0 then
      v_kind := 'relief'; v_relief_left := v_relief_left - 1;
    elsif v_free_left > 0 then
      v_kind := 'free'; v_free_left := v_free_left - 1;
    else
      v_kind := 'hit'; v_hits := v_hits + 1;
    end if;

    delete from squad_players where squad_id = s.id and player_id = v_out[i];
    insert into squad_players (squad_id, player_id, purchase_price, card_market_price)
      values (s.id, v_in[i], v_cost, case when card.id is not null then v_market end);
    insert into transfers (squad_id, gameweek_id, player_out_id, player_in_id, sell_price, buy_price, kind)
      values (s.id, v_gw, v_out[i], v_in[i], v_sell, v_cost, v_kind);
  end loop;

  if v_bank < 0 then raise exception 'OVER_BUDGET'; end if;
  if exists (select 1 from squad_players sp join players p on p.id = sp.player_id
              where sp.squad_id = s.id group by p.club_id having count(*) > 3)
    then raise exception 'CLUB_LIMIT'; end if;
  if (select count(*) from squad_players where squad_id = s.id and card_market_price is not null)
     > (cfg->>'card_players_max')::int then raise exception 'CARD_LIMIT'; end if;

  delete from lineup_players where squad_id = s.id and gameweek_id = v_gw and player_id = any(v_out);
  update lineup_players l set slot = x.ord
    from unnest(p_player_ids) with ordinality x(id, ord)
   where l.squad_id = s.id and l.gameweek_id = v_gw and l.player_id = x.id;
  insert into lineup_players (squad_id, gameweek_id, player_id, slot)
    select s.id, v_gw, x.id, x.ord from unnest(p_player_ids) with ordinality x(id, ord)
     where x.id = any(v_in);
  update squad_gameweeks set captain_id = p_captain_id, vice_captain_id = p_vice_captain_id,
         transfers_made = transfers_made + n, hit_points = hit_points + v_hit * v_hits
   where squad_id = s.id and gameweek_id = v_gw;
  perform assert_lineup(s.id, v_gw);
  update squads set bank = v_bank, free_transfers = v_free_left, relief_transfers = v_relief_left,
         version = version + 1 where id = s.id;
  return jsonb_build_object('version', s.version + 1, 'bank', v_bank,
    'free_transfers', v_free_left, 'hit_points', v_hit * v_hits);
end $$;

revoke execute on function round_half_up, scoring_rules from public, anon, authenticated;
grant execute on function round_half_up, scoring_rules to service_role;
