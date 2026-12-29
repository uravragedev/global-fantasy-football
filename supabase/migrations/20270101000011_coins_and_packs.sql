-- Coins are earned by playing. They are never sold, and neither are packs or cards.
-- Public, so the app can show the chances before a pack is opened.
insert into app_config (key, is_public, value) values ('packs', true, '{
  "welcome_coins": 100, "coin_rate": 1.0, "gameweek_base": 50, "gameweek_rank_max": 100, "h2h_win": 20,
  "price": 100, "packs_per_gameweek": 3, "card_players_max": 3, "guarantee_after": 6,
  "chances":     {"common": 0.60, "rare": 0.27, "epic": 0.10, "legendary": 0.03},
  "discount": {"common": 5, "rare": 8, "epic": 11, "legendary": 15},
  "fallback_coins": {"common": 15, "rare": 30, "epic": 80, "legendary": 200},
  "pool_share": 0.60,
  "pool_rarity": {"legendary": 0.08, "epic": 0.25, "rare": 0.55}
}');

alter table squads add column coins int not null default 0 check (coins >= 0);
alter table squads add column packs_since_epic smallint not null default 0;

create table coin_transactions (
  id           bigint generated always as identity primary key,
  squad_id     bigint not null references squads on delete cascade,
  gameweek_id  int not null references gameweeks,
  reason       text not null check (reason in ('welcome','gameweek','h2h_win','pack','pack_fallback')),
  amount       int not null check (amount <> 0),
  created_at   timestamptz not null default now()
);
create index coin_transactions_squad on coin_transactions (squad_id, created_at desc);
-- Each award is paid once, however often the job runs.
create unique index coin_transactions_once on coin_transactions (squad_id, gameweek_id, reason)
  where reason in ('welcome','gameweek','h2h_win');

create table pack_types (
  id         smallint primary key,
  code       text not null unique,
  name       text not null,
  sort_order smallint not null unique
);
create table pack_type_leagues (
  pack_type_id smallint not null references pack_types on delete cascade,
  league_id    smallint not null references leagues,
  primary key (pack_type_id, league_id)
);

-- Exactly who is in each pack this gameweek. Shown to users before they open one.
create table pack_pool_players (
  gameweek_id  int not null references gameweeks,
  pack_type_id smallint not null references pack_types,
  player_id    bigint not null references players,
  rarity       text not null check (rarity in ('common','rare','epic','legendary')),
  primary key (gameweek_id, pack_type_id, player_id)
);

create table pack_openings (
  id             bigint generated always as identity primary key,
  squad_id       bigint not null references squads on delete cascade,
  gameweek_id    int not null references gameweeks,
  pack_type_id   smallint not null references pack_types,
  cost           int not null,
  was_guaranteed boolean not null default false,
  created_at     timestamptz not null default now()
);
create index pack_openings_squad on pack_openings (squad_id, gameweek_id);

create table player_cards (
  id              bigint generated always as identity primary key,
  squad_id        bigint not null references squads on delete cascade,
  player_id       bigint not null references players,
  rarity          text not null check (rarity in ('common','rare','epic','legendary')),
  discount_pct    smallint not null check (discount_pct between 1 and 50),
  pack_opening_id bigint not null references pack_openings on delete cascade,
  used_at         timestamptz,
  created_at      timestamptz not null default now()
);
create unique index player_cards_one_unused on player_cards (squad_id, player_id) where used_at is null;

-- Set when a player was signed with a card: the market price on that day.
alter table squad_players add column card_market_price numeric(4,1);

/* ---------- Prices ---------- */

-- A card player sells for what he cost, plus half of any rise and minus any fall since then.
create or replace function squad_sell_price(p_purchase numeric, p_current numeric, p_card_market numeric)
returns numeric language sql immutable as $$
  select case when p_card_market is null then sell_price(p_purchase, p_current)
    when p_current > p_card_market then p_purchase + floor((p_current - p_card_market) * 5) / 10
    else greatest(0, p_purchase + p_current - p_card_market) end
$$;

create or replace function card_price(p_price numeric, p_discount_pct int)
returns numeric language sql immutable as $$
  select round(p_price * (100 - p_discount_pct) / 100, 1)
$$;

/* ---------- Squad creation: any outfield mix, plus welcome coins ---------- */

create or replace function create_squad(
  p_name text, p_player_ids bigint[], p_captain_id bigint, p_vice_captain_id bigint)
returns bigint language plpgsql security definer set search_path = public as $$
declare gw gameweeks; v_id bigint; c record; v_budget numeric := 100.0; v_welcome int;
begin
  if auth.uid() is null then raise exception 'NOT_AUTHENTICATED'; end if;
  select * into gw from gameweeks where id = current_gameweek_id();
  if not found then raise exception 'MARKET_CLOSED'; end if;
  if coalesce(cardinality(p_player_ids), 0) <> 15
     or (select count(distinct x) from unnest(p_player_ids) x) <> 15
    then raise exception 'SQUAD_SIZE'; end if;

  select sum(current_price) cost, count(*) filter (where position = 'GK') gk, count(*) n
    into c from players where id = any(p_player_ids) and is_selectable;
  if c.n <> 15 then raise exception 'PLAYER_UNAVAILABLE'; end if;
  if c.gk <> 2 then raise exception 'SQUAD_COMPOSITION'; end if;
  if c.cost > v_budget then raise exception 'OVER_BUDGET'; end if;
  if exists (select 1 from players where id = any(p_player_ids) group by club_id having count(*) > 3)
    then raise exception 'CLUB_LIMIT'; end if;

  select (value->>'welcome_coins')::int into v_welcome from app_config where key = 'packs';
  insert into squads (user_id, season_id, name, bank, joined_gameweek_id, coins)
  values (auth.uid(), gw.season_id, p_name, v_budget - c.cost, gw.id, v_welcome) returning id into v_id;
  if v_welcome > 0 then
    insert into coin_transactions (squad_id, gameweek_id, reason, amount) values (v_id, gw.id, 'welcome', v_welcome);
  end if;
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

/* ---------- One save for lineup changes, transfers and cards ---------- */

-- p_player_ids: the 15 wanted players in slot order. Anyone new is bought, anyone missing is sold.
-- p_card_player_ids: new players to sign with a card the squad holds.
create or replace function save_squad(
  p_squad_id bigint, p_player_ids bigint[], p_captain_id bigint, p_vice_captain_id bigint,
  p_card_player_ids bigint[], p_version int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s squads; v_gw int := current_gameweek_id(); sg squad_gameweeks; cfg jsonb;
  v_out bigint[]; v_in bigint[]; v_cards bigint[] := coalesce(p_card_player_ids, '{}');
  n int; i int; v_bank numeric; v_hits int := 0; v_kind text; v_free boolean; v_dormant boolean;
  v_free_left int; v_relief_left int; v_sell numeric; v_market numeric; v_cost numeric; card player_cards;
begin
  if v_gw is null then raise exception 'MARKET_CLOSED'; end if;
  s := assert_owner(p_squad_id, p_version);
  if coalesce(cardinality(p_player_ids), 0) <> 15
     or (select count(distinct x) from unnest(p_player_ids) x) <> 15
    then raise exception 'SQUAD_SIZE'; end if;
  select value into cfg from app_config where key = 'packs';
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
         transfers_made = transfers_made + n, hit_points = hit_points + 4 * v_hits
   where squad_id = s.id and gameweek_id = v_gw;
  perform assert_lineup(s.id, v_gw);
  update squads set bank = v_bank, free_transfers = v_free_left, relief_transfers = v_relief_left,
         version = version + 1 where id = s.id;
  return jsonb_build_object('version', s.version + 1, 'bank', v_bank,
    'free_transfers', v_free_left, 'hit_points', 4 * v_hits);
end $$;

-- Quick like-for-like transfers keep their old signature and now share save_squad's checks.
create or replace function make_transfers(
  p_squad_id bigint, p_out bigint[], p_in bigint[], p_version int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare s squads; v_gw int := current_gameweek_id(); sg squad_gameweeks; n int := cardinality(p_out);
  i int; v_ids bigint[]; v_captain bigint; v_vice bigint;
begin
  if v_gw is null then raise exception 'MARKET_CLOSED'; end if;
  s := assert_owner(p_squad_id, p_version);
  if n is null or n = 0 or n <> cardinality(p_in) or n > 15
     or (select count(distinct x) from unnest(p_out || p_in) x) <> 2 * n
    then raise exception 'INVALID_TRANSFER'; end if;
  select * into sg from squad_gameweeks where squad_id = s.id and gameweek_id = v_gw;
  select array_agg(player_id order by slot) into v_ids
    from lineup_players where squad_id = s.id and gameweek_id = v_gw;
  v_captain := sg.captain_id; v_vice := sg.vice_captain_id;
  for i in 1..n loop
    if not p_out[i] = any(v_ids) then raise exception 'PLAYER_NOT_OWNED'; end if;
    if p_in[i] = any(v_ids) then raise exception 'ALREADY_OWNED'; end if;
    if (select position from players where id = p_out[i])
       is distinct from (select position from players where id = p_in[i] and is_selectable)
      then raise exception 'POSITION_MISMATCH'; end if;
    if p_out[i] = sg.spotlight_player_id then raise exception 'SPOTLIGHT_PLAYER'; end if;
    if is_player_locked(p_in[i], v_gw) or (is_player_locked(p_out[i], v_gw) and exists (
        select 1 from lineup_players where squad_id = s.id and gameweek_id = v_gw
           and player_id = p_out[i] and is_eligible)) then raise exception 'PLAYER_LOCKED'; end if;
    v_ids := array_replace(v_ids, p_out[i], p_in[i]);
    if v_captain = p_out[i] then v_captain := p_in[i]; end if;
    if v_vice = p_out[i] then v_vice := p_in[i]; end if;
  end loop;
  return save_squad(s.id, v_ids, v_captain, v_vice, '{}', p_version);
end $$;

/* ---------- Packs ---------- */

-- Three pack types each gameweek, in order, so all of them return every few weeks.
create or replace function gameweek_pack_type_ids(p_gameweek_id int) returns setof smallint
language sql stable security definer set search_path = public as $$
  with t as (select id, row_number() over (order by sort_order) - 1 k, count(*) over () n from pack_types),
       g as (select ((number - 1) * 3)::int s from gameweeks where id = p_gameweek_id)
  select t.id from t, g where (t.k - g.s % t.n + t.n) % t.n < 3 order by (t.k - g.s % t.n + t.n) % t.n
$$;

create or replace function open_pack(p_squad_id bigint, p_pack_type_id smallint, p_version int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s squads; v_gw int := current_gameweek_id(); cfg jsonb; v_price int; v_opening bigint;
  v_rarities text[] := '{}'; r text; u numeric; k int; v_player bigint; v_since int; v_guaranteed boolean := false;
  v_cards jsonb := '[]'; v_coins int; v_order constant text[] := array['common','rare','epic','legendary'];
begin
  if v_gw is null then raise exception 'MARKET_CLOSED'; end if;
  s := assert_owner(p_squad_id, p_version);
  select value into cfg from app_config where key = 'packs';
  v_price := (cfg->>'price')::int;
  if p_pack_type_id not in (select gameweek_pack_type_ids(v_gw)) then raise exception 'PACK_NOT_AVAILABLE'; end if;
  if not exists (select 1 from pack_pool_players where gameweek_id = v_gw and pack_type_id = p_pack_type_id)
    then raise exception 'PACK_NOT_AVAILABLE'; end if;
  if (select count(*) from pack_openings where squad_id = s.id and gameweek_id = v_gw)
     >= (cfg->>'packs_per_gameweek')::int then raise exception 'PACK_LIMIT'; end if;
  if s.coins < v_price then raise exception 'NOT_ENOUGH_COINS'; end if;

  for k in 1..3 loop
    u := random();
    foreach r in array v_order loop
      u := u - (cfg->'chances'->>r)::numeric;
      exit when u < 0;
    end loop;
    v_rarities := v_rarities || r;
  end loop;
  v_since := s.packs_since_epic + 1;
  if v_rarities && array['epic','legendary'] then v_since := 0;
  elsif v_since >= (cfg->>'guarantee_after')::int then
    v_rarities[1] := 'epic'; v_since := 0; v_guaranteed := true;
  end if;

  insert into pack_openings (squad_id, gameweek_id, pack_type_id, cost, was_guaranteed)
    values (s.id, v_gw, p_pack_type_id, v_price, v_guaranteed) returning id into v_opening;
  insert into coin_transactions (squad_id, gameweek_id, reason, amount) values (s.id, v_gw, 'pack', -v_price);
  v_coins := s.coins - v_price;

  foreach r in array v_rarities loop
    -- Skip players already owned or already held as a card.
    select pp.player_id into v_player from pack_pool_players pp
     where pp.gameweek_id = v_gw and pp.pack_type_id = p_pack_type_id and pp.rarity = r
       and not exists (select 1 from squad_players sp where sp.squad_id = s.id and sp.player_id = pp.player_id)
       and not exists (select 1 from player_cards pc where pc.squad_id = s.id
                         and pc.player_id = pp.player_id and pc.used_at is null)
     order by random() limit 1;
    if v_player is null then
      k := (cfg->'fallback_coins'->>r)::int;
      insert into coin_transactions (squad_id, gameweek_id, reason, amount) values (s.id, v_gw, 'pack_fallback', k);
      v_coins := v_coins + k;
      v_cards := v_cards || jsonb_build_object('rarity', r, 'coins', k);
    else
      insert into player_cards (squad_id, player_id, rarity, discount_pct, pack_opening_id)
        values (s.id, v_player, r, (cfg->'discount'->>r)::int, v_opening);
      v_cards := v_cards || jsonb_build_object('rarity', r, 'player_id', v_player,
                                               'discount_pct', (cfg->'discount'->>r)::int);
    end if;
  end loop;

  update squads set coins = v_coins, packs_since_epic = v_since, version = version + 1 where id = s.id;
  return jsonb_build_object('version', s.version + 1, 'coins', v_coins, 'cards', v_cards,
                            'was_guaranteed', v_guaranteed);
end $$;

/* ---------- Worker functions ---------- */

-- Run after prices are set and before the gameweek opens. The best players in each region, by price.
create or replace function refresh_pack_pools(p_gameweek_id int)
returns int language plpgsql security definer set search_path = public as $$
declare n int; v_share numeric; cuts jsonb;
begin
  if exists (select 1 from pack_openings where gameweek_id = p_gameweek_id) then return 0; end if;
  select (value->>'pool_share')::numeric, value->'pool_rarity' into v_share, cuts from app_config where key = 'packs';
  delete from pack_pool_players where gameweek_id = p_gameweek_id;
  insert into pack_pool_players (gameweek_id, pack_type_id, player_id, rarity)
  select p_gameweek_id, pack_type_id, id,
         case when q <= (cuts->>'legendary')::numeric then 'legendary' when q <= (cuts->>'epic')::numeric then 'epic'
              when q <= (cuts->>'rare')::numeric then 'rare' else 'common' end
  from (select ptl.pack_type_id, p.id,
               row_number() over w / (v_share * count(*) over (partition by ptl.pack_type_id)) q
        from pack_type_leagues ptl join clubs c on c.league_id = ptl.league_id
        join leagues lg on lg.id = ptl.league_id and lg.is_enabled and lg.activity = 'active'
        join players p on p.club_id = c.id and p.is_selectable and p.availability <> 'left'
        where ptl.pack_type_id in (select gameweek_pack_type_ids(p_gameweek_id))
        window w as (partition by ptl.pack_type_id order by p.current_price desc, p.id)) ranked
  where q <= 1;
  get diagnostics n = row_count;
  return n;
end $$;

-- Run once a gameweek is final. Safe to repeat.
create or replace function award_gameweek_coins(p_gameweek_id int)
returns int language plpgsql security definer set search_path = public as $$
declare cfg jsonb; n int;
begin
  if not exists (select 1 from gameweeks where id = p_gameweek_id and status = 'final')
    then raise exception 'GAMEWEEK_STATE'; end if;
  select value into cfg from app_config where key = 'packs';
  with ranked as (
    -- percent_rank is the share of other squads with fewer points.
    select squad_id, percent_rank() over (order by points) beaten
      from squad_gameweeks where gameweek_id = p_gameweek_id and scored_at is not null),
  winners as (
    select distinct case when home_points > away_points then home_squad_id else away_squad_id end squad_id
      from h2h_matches where gameweek_id = p_gameweek_id and resolved_at is not null and home_points <> away_points),
  due as (
    select squad_id, 'gameweek' reason, round(((cfg->>'gameweek_base')::numeric
             + (cfg->>'gameweek_rank_max')::numeric * beaten::numeric) * (cfg->>'coin_rate')::numeric)::int amount
      from ranked
    union all  -- once a week, however many leagues the user is in
    select squad_id, 'h2h_win', (cfg->>'h2h_win')::int from winners where squad_id is not null),
  paid as (
    insert into coin_transactions (squad_id, gameweek_id, reason, amount)
      select squad_id, p_gameweek_id, reason, amount from due where amount > 0
      on conflict (squad_id, gameweek_id, reason) where reason in ('welcome','gameweek','h2h_win') do nothing
      returning squad_id, amount),
  sums as (select squad_id, sum(amount)::int amount from paid group by squad_id)
  update squads s set coins = s.coins + sums.amount
    from sums where s.id = sums.squad_id;
  get diagnostics n = row_count;
  return n;
end $$;

/* ---------- Access ---------- */

alter table coin_transactions  enable row level security;
alter table pack_types         enable row level security;
alter table pack_type_leagues  enable row level security;
alter table pack_pool_players  enable row level security;
alter table pack_openings      enable row level security;
alter table player_cards       enable row level security;
create policy read_all on pack_types        for select to authenticated using (true);
create policy read_all on pack_type_leagues for select to authenticated using (true);
create policy read_all on pack_pool_players for select to authenticated using (true);
create policy own_coins    on coin_transactions for select to authenticated using (squad_id in (select my_squad_ids()));
create policy own_openings on pack_openings     for select to authenticated using (squad_id in (select my_squad_ids()));
create policy own_cards    on player_cards      for select to authenticated using (squad_id in (select my_squad_ids()));

revoke all on coin_transactions, pack_types, pack_type_leagues, pack_pool_players, pack_openings, player_cards
  from anon, authenticated;
grant select on coin_transactions, pack_types, pack_type_leagues, pack_pool_players, pack_openings, player_cards
  to authenticated;
grant all on coin_transactions, pack_types, pack_type_leagues, pack_pool_players, pack_openings, player_cards
  to service_role;
revoke execute on function save_squad, open_pack, gameweek_pack_type_ids, refresh_pack_pools,
  award_gameweek_coins, squad_sell_price, card_price from public, anon, authenticated;
grant execute on function save_squad, open_pack, gameweek_pack_type_ids to authenticated;
grant execute on function save_squad, open_pack, gameweek_pack_type_ids, refresh_pack_pools,
  award_gameweek_coins, squad_sell_price, card_price to service_role;
