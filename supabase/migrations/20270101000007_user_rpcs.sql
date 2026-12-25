-- p_player_ids: 15 ids in slot order (1-11 starters, 12 bench GK, 13-15 bench).
create or replace function create_squad(
  p_name text, p_player_ids bigint[], p_captain_id bigint, p_vice_captain_id bigint)
returns bigint language plpgsql security definer set search_path = public as $$
declare gw gameweeks; v_cost numeric; v_id bigint; c record; v_budget numeric := 100.0;
begin
  if auth.uid() is null then raise exception 'NOT_AUTHENTICATED'; end if;
  select * into gw from gameweeks where id = current_gameweek_id();
  if not found then raise exception 'MARKET_CLOSED'; end if;
  if cardinality(p_player_ids) <> 15
     or (select count(distinct x) from unnest(p_player_ids) x) <> 15
    then raise exception 'SQUAD_SIZE'; end if;

  select sum(current_price) cost,
         count(*) filter (where position='GK')  gk,  count(*) filter (where position='DEF') def,
         count(*) filter (where position='MID') mid, count(*) filter (where position='FWD') fwd,
         count(*) n
    into c from players where id = any(p_player_ids) and is_selectable;
  if c.n <> 15 then raise exception 'PLAYER_UNAVAILABLE'; end if;
  if (c.gk, c.def, c.mid, c.fwd) is distinct from (2::bigint, 5::bigint, 5::bigint, 3::bigint)
    then raise exception 'SQUAD_COMPOSITION'; end if;
  if c.cost > v_budget then raise exception 'OVER_BUDGET'; end if;
  if exists (select 1 from players where id = any(p_player_ids) group by club_id having count(*) > 3)
    then raise exception 'CLUB_LIMIT'; end if;

  insert into squads (user_id, season_id, name, bank, joined_gameweek_id)
  values (auth.uid(), gw.season_id, p_name, v_budget - c.cost, gw.id) returning id into v_id;
  insert into squad_players (squad_id, player_id, purchase_price)
    select v_id, id, current_price from players where id = any(p_player_ids);
  insert into squad_gameweeks (squad_id, gameweek_id, captain_id, vice_captain_id)
    values (v_id, gw.id, p_captain_id, p_vice_captain_id);
  insert into lineup_players (squad_id, gameweek_id, player_id, slot, is_eligible)
    select v_id, gw.id, x.id, x.ord, not is_player_locked(x.id, gw.id)
    from unnest(p_player_ids) with ordinality x(id, ord);
  perform assert_lineup(v_id, gw.id);
  return v_id;
end $$;

-- Shared shape check, used after every lineup write.
create or replace function assert_lineup(p_squad_id bigint, p_gameweek_id int)
returns void language plpgsql security definer set search_path = public as $$
declare c record; sg squad_gameweeks;
begin
  select count(*) filter (where l.slot = 1  and p.position = 'GK') g1,
         count(*) filter (where l.slot = 12 and p.position = 'GK') g12,
         count(*) filter (where l.slot <= 11 and p.position = 'DEF') d,
         count(*) filter (where l.slot <= 11 and p.position = 'MID') m,
         count(*) filter (where l.slot <= 11 and p.position = 'FWD') f, count(*) n
    into c from lineup_players l join players p on p.id = l.player_id
   where l.squad_id = p_squad_id and l.gameweek_id = p_gameweek_id;
  if c.n <> 15 or c.g1 <> 1 or c.g12 <> 1 or not is_valid_formation(c.d::int, c.m::int, c.f::int)
    then raise exception 'INVALID_FORMATION'; end if;
  select * into sg from squad_gameweeks where squad_id = p_squad_id and gameweek_id = p_gameweek_id;
  if (select count(*) from lineup_players where squad_id = p_squad_id and gameweek_id = p_gameweek_id
        and slot <= 11 and player_id in (sg.captain_id, sg.vice_captain_id)) <> 2
    then raise exception 'CAPTAIN_NOT_STARTING'; end if;
end $$;

-- p_out[i] is replaced by p_in[i]; each pair must share a position.
create or replace function make_transfers(
  p_squad_id bigint, p_out bigint[], p_in bigint[], p_version int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s squads; v_gw int := current_gameweek_id(); sg squad_gameweeks;
  n int := cardinality(p_out); i int; v_sell numeric; v_buy numeric; v_bank numeric;
  v_slot smallint; v_elig boolean; v_relief int := 0; v_paid int; v_free int; v_hits int := 0;
  v_kind text; v_is_free boolean; v_dormant boolean; v_remaining_free int; v_remaining_relief int;
begin
  if v_gw is null then raise exception 'MARKET_CLOSED'; end if;
  s := assert_owner(p_squad_id, p_version);
  if n is null or n = 0 or n <> cardinality(p_in) or n > 15
     or (select count(distinct x) from unnest(p_out || p_in) x) <> 2 * n
    then raise exception 'INVALID_TRANSFER'; end if;
  select * into sg from squad_gameweeks where squad_id = s.id and gameweek_id = v_gw for update;

  v_is_free := s.joined_gameweek_id = v_gw or sg.chip is not distinct from 'wildcard';
  v_bank := s.bank; v_remaining_free := s.free_transfers; v_remaining_relief := s.relief_transfers;

  for i in 1..n loop
    select l.slot, l.is_eligible into v_slot, v_elig from lineup_players l
     where l.squad_id = s.id and l.gameweek_id = v_gw and l.player_id = p_out[i];
    if not found then raise exception 'PLAYER_NOT_OWNED'; end if;
    if exists (select 1 from squad_players where squad_id = s.id and player_id = p_in[i])
      then raise exception 'ALREADY_OWNED'; end if;
    if (select position from players where id = p_out[i])
       is distinct from (select position from players where id = p_in[i] and is_selectable)
      then raise exception 'POSITION_MISMATCH'; end if;
    if (v_elig and is_player_locked(p_out[i], v_gw)) or is_player_locked(p_in[i], v_gw)
      then raise exception 'PLAYER_LOCKED'; end if;

    select sell_price(sp.purchase_price, p.current_price), coalesce(lg.activity <> 'active', true)
      into v_sell, v_dormant
      from squad_players sp join players p on p.id = sp.player_id
      left join clubs c on c.id = p.club_id left join leagues lg on lg.id = c.league_id
     where sp.squad_id = s.id and sp.player_id = p_out[i];
    select current_price into v_buy from players where id = p_in[i];
    v_bank := v_bank + v_sell - v_buy;

    if v_is_free then
      v_kind := case when s.joined_gameweek_id = v_gw then 'entry' else 'wildcard' end;
    elsif v_dormant and v_remaining_relief > 0 then
      v_kind := 'relief'; v_remaining_relief := v_remaining_relief - 1;
    elsif v_remaining_free > 0 then
      v_kind := 'free'; v_remaining_free := v_remaining_free - 1;
    else
      v_kind := 'hit'; v_hits := v_hits + 1;
    end if;

    delete from squad_players where squad_id = s.id and player_id = p_out[i];
    insert into squad_players values (s.id, p_in[i], v_buy);
    delete from lineup_players where squad_id = s.id and gameweek_id = v_gw and player_id = p_out[i];
    insert into lineup_players (squad_id, gameweek_id, player_id, slot)
      values (s.id, v_gw, p_in[i], v_slot);
    update squad_gameweeks set
      captain_id      = case when captain_id = p_out[i] then p_in[i] else captain_id end,
      vice_captain_id = case when vice_captain_id = p_out[i] then p_in[i] else vice_captain_id end
      where squad_id = s.id and gameweek_id = v_gw;
    if sg.spotlight_player_id = p_out[i] then raise exception 'SPOTLIGHT_PLAYER'; end if;
    insert into transfers (squad_id, gameweek_id, player_out_id, player_in_id, sell_price, buy_price, kind)
      values (s.id, v_gw, p_out[i], p_in[i], v_sell, v_buy, v_kind);
  end loop;

  if v_bank < 0 then raise exception 'OVER_BUDGET'; end if;
  if exists (select 1 from squad_players sp join players p on p.id = sp.player_id
              where sp.squad_id = s.id group by p.club_id having count(*) > 3)
    then raise exception 'CLUB_LIMIT'; end if;

  update squads set bank = v_bank, free_transfers = v_remaining_free,
         relief_transfers = v_remaining_relief, version = version + 1 where id = s.id;
  update squad_gameweeks set transfers_made = transfers_made + n, hit_points = hit_points + 4 * v_hits
   where squad_id = s.id and gameweek_id = v_gw;
  return jsonb_build_object('version', s.version + 1, 'bank', v_bank,
    'free_transfers', v_remaining_free, 'hit_points', 4 * v_hits);
end $$;

create or replace function save_lineup(
  p_squad_id bigint, p_player_ids bigint[], p_captain_id bigint, p_vice_captain_id bigint, p_version int)
returns int language plpgsql security definer set search_path = public as $$
declare s squads; v_gw int := current_gameweek_id(); sg squad_gameweeks;
begin
  if v_gw is null then raise exception 'MARKET_CLOSED'; end if;
  s := assert_owner(p_squad_id, p_version);
  if cardinality(p_player_ids) <> 15 then raise exception 'SQUAD_SIZE'; end if;
  if (select count(*) from lineup_players where squad_id = s.id and gameweek_id = v_gw
        and player_id = any(p_player_ids)) <> 15 then raise exception 'PLAYER_NOT_OWNED'; end if;
  select * into sg from squad_gameweeks where squad_id = s.id and gameweek_id = v_gw for update;

  -- Locked players may not move between pitch and bench, or change bench order.
  if exists (
    select 1 from unnest(p_player_ids) with ordinality x(id, ord)
    join lineup_players l on l.player_id = x.id and l.squad_id = s.id and l.gameweek_id = v_gw
    where l.is_eligible and is_player_locked(x.id, v_gw)
      and ((l.slot <= 11) <> (x.ord <= 11) or (l.slot > 11 and l.slot <> x.ord)))
    then raise exception 'PLAYER_LOCKED'; end if;
  if p_captain_id <> sg.captain_id
     and (is_player_locked(p_captain_id, v_gw) or is_player_locked(sg.captain_id, v_gw))
    then raise exception 'CAPTAIN_LOCKED'; end if;
  if p_vice_captain_id <> sg.vice_captain_id
     and (is_player_locked(p_vice_captain_id, v_gw) or is_player_locked(sg.vice_captain_id, v_gw))
    then raise exception 'CAPTAIN_LOCKED'; end if;
  if sg.chip = 'spotlight' and (p_captain_id = sg.spotlight_player_id
     or array_position(p_player_ids, sg.spotlight_player_id) > 11)
    then raise exception 'SPOTLIGHT_PLAYER'; end if;

  update lineup_players l set slot = x.ord
    from unnest(p_player_ids) with ordinality x(id, ord)
   where l.squad_id = s.id and l.gameweek_id = v_gw and l.player_id = x.id;
  update squad_gameweeks set captain_id = p_captain_id, vice_captain_id = p_vice_captain_id
   where squad_id = s.id and gameweek_id = v_gw;
  perform assert_lineup(s.id, v_gw);
  update squads set version = version + 1 where id = s.id;
  return s.version + 1;
end $$;

create or replace function activate_chip(
  p_squad_id bigint, p_chip text, p_spotlight_player_id bigint, p_version int)
returns int language plpgsql security definer set search_path = public as $$
declare s squads; v_gw int := current_gameweek_id(); v_no int; v_used int; v_tier char(1);
begin
  if v_gw is null then raise exception 'MARKET_CLOSED'; end if;
  s := assert_owner(p_squad_id, p_version);
  select number into v_no from gameweeks where id = v_gw;
  if exists (select 1 from squad_gameweeks where squad_id = s.id and gameweek_id = v_gw and chip is not null)
    then raise exception 'CHIP_ALREADY_ACTIVE'; end if;
  -- One of each chip per season; wildcard is one per half (GW1-21, GW22+).
  select count(*) into v_used from squad_gameweeks sg join gameweeks g on g.id = sg.gameweek_id
   where sg.squad_id = s.id and sg.chip = p_chip
     and (p_chip <> 'wildcard' or (g.number <= 21) = (v_no <= 21));
  if v_used > 0 then raise exception 'CHIP_USED'; end if;
  -- Scoring chips must be played before any starter locks.
  if p_chip <> 'wildcard' and exists (select 1 from lineup_players
       where squad_id = s.id and gameweek_id = v_gw and slot <= 11 and is_player_locked(player_id, v_gw))
    then raise exception 'CHIP_TOO_LATE'; end if;
  if p_chip = 'spotlight' then
    select lg.tier into v_tier from lineup_players l join players p on p.id = l.player_id
      join clubs c on c.id = p.club_id join leagues lg on lg.id = c.league_id
      join squad_gameweeks sg on sg.squad_id = l.squad_id and sg.gameweek_id = l.gameweek_id
     where l.squad_id = s.id and l.gameweek_id = v_gw and l.slot <= 11
       and l.player_id = p_spotlight_player_id and sg.captain_id <> l.player_id;
    if v_tier is null or v_tier not in ('C','D','E') then raise exception 'SPOTLIGHT_INELIGIBLE'; end if;
  end if;
  update squad_gameweeks set chip = p_chip,
         spotlight_player_id = case when p_chip = 'spotlight' then p_spotlight_player_id end
   where squad_id = s.id and gameweek_id = v_gw;
  if p_chip = 'wildcard' then           -- refund hits already taken this week
    update squad_gameweeks set hit_points = 0 where squad_id = s.id and gameweek_id = v_gw;
  end if;
  update squads set version = version + 1 where id = s.id;
  return s.version + 1;
end $$;

create or replace function create_private_league(p_name text, p_max_members int default 12)
returns table (fantasy_league_id bigint, invite_code text)
language plpgsql security definer set search_path = public as $$
declare v_squad squads; v_gw gameweeks; v_code text; v_id bigint;
begin
  select g.* into v_gw from gameweeks g where g.id = current_gameweek_id();
  select q.* into v_squad from squads q where q.user_id = auth.uid() and q.season_id = v_gw.season_id;
  if not found then raise exception 'SQUAD_NOT_FOUND'; end if;
  if (select count(*) from fantasy_leagues l where l.owner_user_id = auth.uid()
        and l.season_id = v_gw.season_id) >= 5 then raise exception 'LEAGUE_LIMIT'; end if;
  v_code := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));
  insert into fantasy_leagues (season_id, kind, name, owner_user_id, invite_code, max_members, start_gameweek)
  values (v_gw.season_id, 'private_h2h', p_name, auth.uid(), v_code, p_max_members, v_gw.number + 1)
  returning id into v_id;
  insert into fantasy_league_members (fantasy_league_id, squad_id) values (v_id, v_squad.id);
  return query select v_id, v_code;
end $$;

create or replace function join_league(p_invite_code text default null, p_fantasy_league_id bigint default null)
returns bigint language plpgsql security definer set search_path = public as $$
declare l fantasy_leagues; v_squad_id bigint;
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
  if l.max_members is not null and (select count(*) from fantasy_league_members
       where fantasy_league_id = l.id) >= l.max_members then raise exception 'LEAGUE_FULL'; end if;
  insert into fantasy_league_members (fantasy_league_id, squad_id) values (l.id, v_squad_id)
    on conflict do nothing;
  return l.id;
end $$;

-- Owner starts the league: round-robin by the circle method, repeated to season end.
create or replace function start_private_league(p_fantasy_league_id bigint)
returns int language plpgsql security definer set search_path = public as $$
declare l fantasy_leagues; t bigint[]; n int; r int := 0; i int; a bigint; b bigint; g record; v_count int := 0;
begin
  select * into l from fantasy_leagues where id = p_fantasy_league_id
     and owner_user_id = auth.uid() and kind = 'private_h2h' for update;
  if not found then raise exception 'LEAGUE_NOT_FOUND'; end if;
  if l.status <> 'open' then raise exception 'LEAGUE_STARTED'; end if;
  select array_agg(squad_id order by md5(squad_id::text || l.id::text)) into t
    from fantasy_league_members where fantasy_league_id = l.id;
  n := cardinality(t);
  if n < 2 then raise exception 'NOT_ENOUGH_MEMBERS'; end if;
  if n % 2 = 1 then t := t || null::bigint; n := n + 1; end if;
  for g in select id from gameweeks where season_id = l.season_id and status = 'upcoming' order by number loop
    for i in 1..n/2 loop
      a := t[i]; b := t[n + 1 - i];
      if (r / (n - 1)) % 2 = 1 then select b, a into a, b; end if;  -- swap venues each cycle
      if a is null then a := b; b := null; end if;
      insert into h2h_matches (fantasy_league_id, gameweek_id, home_squad_id, away_squad_id)
        values (l.id, g.id, a, b);
      v_count := v_count + 1;
    end loop;
    t := t[1:1] || t[n:n] || t[2:n-1];                              -- rotate all but the first
    r := r + 1;
  end loop;
  update fantasy_leagues set status = 'active',
    start_gameweek = coalesce((select min(number) from gameweeks
                               where season_id = l.season_id and status = 'upcoming'), start_gameweek)
   where id = l.id;
  return v_count;
end $$;

-- Rivals' unlocked picks stay hidden so nobody can counter-pick.
create or replace function get_rival_lineup(p_squad_id bigint, p_gameweek_id int)
returns table (slot smallint, player_id bigint, is_hidden boolean, is_captain boolean)
language sql stable security definer set search_path = public as $$
  select l.slot, case when v.shown then l.player_id end, not v.shown,
         v.shown and l.player_id = sg.captain_id
  from lineup_players l
  join squad_gameweeks sg using (squad_id, gameweek_id)
  join gameweeks g on g.id = l.gameweek_id
  cross join lateral (select g.status in ('provisional','final')
                          or is_player_locked(l.player_id, l.gameweek_id) as shown) v
  where l.squad_id = p_squad_id and l.gameweek_id = p_gameweek_id and auth.uid() is not null
  order by l.slot
$$;

create or replace function equip_cosmetic(p_cosmetic_id int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from user_cosmetics where user_id = auth.uid()
                   and cosmetic_id = p_cosmetic_id and revoked_at is null)
    then raise exception 'COSMETIC_NOT_OWNED'; end if;
  insert into equipped_cosmetics (user_id, kind, cosmetic_id)
    select auth.uid(), kind, id from cosmetics where id = p_cosmetic_id
  on conflict (user_id, kind) do update set cosmetic_id = excluded.cosmetic_id;
end $$;
