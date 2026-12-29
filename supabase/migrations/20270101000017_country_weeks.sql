-- Countries play each other on the average score of their active squads (docs/02 2.14).

/* ---------- Who changed what. Also decides which squads are active. ---------- */

create table squad_changes (
  id          bigint generated always as identity primary key,
  squad_id    bigint not null references squads on delete cascade,
  gameweek_id int not null references gameweeks,
  user_id     uuid references profiles on delete set null,
  kind        text not null check (kind in ('lineup','captain','transfer','chip','pack')),
  changed_at  timestamptz not null default now(),        -- one save is one transaction, so one time
  unique (squad_id, gameweek_id, changed_at, kind)
);
create index squad_changes_recent on squad_changes (squad_id, gameweek_id);

-- Only changes by a user are logged. Jobs have no auth.uid().
create or replace function log_squad_change() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null then
    insert into squad_changes (squad_id, gameweek_id, user_id, kind)
      values (new.squad_id, new.gameweek_id, auth.uid(), tg_argv[0]) on conflict do nothing;
  end if;
  return null;
end $$;
create trigger log_lineup after update of slot on lineup_players
  for each row when (old.slot <> new.slot) execute function log_squad_change('lineup');
create trigger log_captain after update of captain_id, vice_captain_id on squad_gameweeks
  for each row when (old.captain_id <> new.captain_id or old.vice_captain_id <> new.vice_captain_id)
  execute function log_squad_change('captain');
create trigger log_chip after update of chip on squad_gameweeks
  for each row when (new.chip is distinct from old.chip) execute function log_squad_change('chip');
create trigger log_transfer after insert on transfers
  for each row execute function log_squad_change('transfer');
create trigger log_pack after insert on pack_openings
  for each row execute function log_squad_change('pack');

/* ---------- Choosing a country ---------- */

alter table profiles add column country_changed_season_id int references seasons;

-- The first choice is free. After that, one change a season.
create or replace function change_country(p_country_code text)
returns void language plpgsql security definer set search_path = public as $$
declare p profiles; v_season int;
begin
  select * into p from profiles where user_id = auth.uid() for update;
  if not found then raise exception 'PROFILE_NOT_FOUND'; end if;
  if p_country_code is null or p_country_code !~ '^[A-Z]{2}$' then raise exception 'COUNTRY_INVALID'; end if;
  if p.country_code is not distinct from p_country_code then return; end if;
  select id into v_season from seasons where status = 'active';
  if p.country_code is not null and p.country_changed_season_id is not distinct from v_season
     and v_season is not null then raise exception 'COUNTRY_LOCKED'; end if;
  update profiles set country_code = p_country_code,
         country_changed_season_id = case when p.country_code is null then p.country_changed_season_id else v_season end
   where user_id = p.user_id;
end $$;

/* ---------- Weekly matches ---------- */

-- The country a squad counts for that week, fixed when the gameweek opens. 'WORLD' = rest of the world.
alter table squad_gameweeks add column counts_for text;

create table country_matches (
  id           bigint generated always as identity primary key,
  season_id    int not null references seasons,
  gameweek_id  int not null references gameweeks,
  home_country text not null,
  away_country text,                                     -- null = plays the average of all countries
  home_points  numeric(6,1),
  away_points  numeric(6,1),
  home_squads  int,
  away_squads  int,
  resolved_at  timestamptz,
  unique (gameweek_id, home_country)
);
create index country_matches_season on country_matches (season_id);

create or replace view country_standings with (security_invoker = true) as
with sides as (
  select season_id, home_country country, home_points pf, away_points pa from country_matches where resolved_at is not null
  union all
  select season_id, away_country, away_points, home_points from country_matches
   where resolved_at is not null and away_country is not null)
select season_id, country, count(*)::int played,
  count(*) filter (where pf > pa)::int won, count(*) filter (where pf = pa)::int drawn,
  count(*) filter (where pf < pa)::int lost,
  (3 * count(*) filter (where pf > pa) + count(*) filter (where pf = pa))::int points,
  sum(pf) points_for
from sides group by season_id, country;

-- Run after roll_gameweek. Decides who counts, then pairs countries of similar rank. Safe to repeat.
create or replace function open_country_week(p_gameweek_id int)
returns int language plpgsql security definer set search_path = public as $$
declare
  g gameweeks; v_min int := social_setting('country_min_squads');
  v_order text[]; v_left text[]; v_recent text[]; v_pairs text[]; v_best text[];
  a text; b text; c text; v_repeats int; v_best_repeats int; v_try int; n int := 0; i int;
begin
  select * into g from gameweeks where id = p_gameweek_id and status = 'open' for update;
  if not found then raise exception 'GAMEWEEK_STATE'; end if;
  if exists (select 1 from country_matches where gameweek_id = g.id) then return 0; end if;

  with counting as (
    select s.id squad_id, p.country_code country
    from squads s join profiles p on p.user_id = s.user_id
    join gameweeks joined on joined.id = s.joined_gameweek_id
    where s.season_id = g.season_id and p.country_code is not null and not p.is_banned
      and (joined.number between g.number - social_setting('country_active_gameweeks') and g.number - 1
        or exists (select 1 from squad_changes x join gameweeks w on w.id = x.gameweek_id
                    where x.squad_id = s.id and w.season_id = g.season_id
                      and w.number between g.number - social_setting('country_active_gameweeks') and g.number - 1))),
  sized as (
    select squad_id, case when count(*) over (partition by country) >= v_min then country else 'WORLD' end country
    from counting),
  -- A small rest of the world would show single scores, so it needs the minimum too.
  teams as (select squad_id, country, count(*) over (partition by country) size from sized)
  update squad_gameweeks sg set counts_for = case when t.size >= v_min then t.country end
    from teams t where t.squad_id = sg.squad_id and sg.gameweek_id = g.id;

  select array_agg(t.country order by s.points desc nulls last, s.points_for desc nulls last, t.country) into v_order
    from (select distinct counts_for country from squad_gameweeks
           where gameweek_id = g.id and counts_for is not null) t
    left join country_standings s on s.season_id = g.season_id and s.country = t.country;
  if coalesce(cardinality(v_order), 0) < 2 then return 0; end if;
  if cardinality(v_order) % 2 = 1 then v_order := v_order || ''::text; end if;  -- '' = the average

  select coalesce(array_agg(home_country || '|' || coalesce(away_country, '')), '{}') into v_recent
    from country_matches m join gameweeks w on w.id = m.gameweek_id
   where m.season_id = g.season_id and w.number between g.number - 4 and g.number - 1;

  -- First try is strictly by rank. If that repeats a match, shuffle more and more.
  for v_try in 0..200 loop
    select array_agg(x order by ord + random() * v_try / 10.0) into v_left
      from unnest(v_order) with ordinality u(x, ord);
    v_pairs := '{}'; v_repeats := 0;
    while cardinality(v_left) > 0 loop
      a := v_left[1]; b := null;
      foreach c in array v_left[2:] loop
        if not (a || '|' || c = any(v_recent) or c || '|' || a = any(v_recent)) then b := c; exit; end if;
      end loop;
      if b is null then b := v_left[2]; v_repeats := v_repeats + 1; end if;
      v_pairs := v_pairs || case when a = '' then array[b, a] else array[a, b] end;
      v_left := array_remove(array_remove(v_left, a), b);
    end loop;
    if v_best is null or v_repeats < v_best_repeats then v_best := v_pairs; v_best_repeats := v_repeats; end if;
    exit when v_best_repeats = 0;
  end loop;

  for i in 1..cardinality(v_best) / 2 loop
    insert into country_matches (season_id, gameweek_id, home_country, away_country)
      values (g.season_id, g.id, v_best[2 * i - 1], nullif(v_best[2 * i], ''));
    n := n + 1;
  end loop;
  return n;
end $$;

-- Run when scores change and once the gameweek is final. Safe to repeat.
create or replace function resolve_country_week(p_gameweek_id int)
returns void language sql security definer set search_path = public as $$
  with scores as (
    select counts_for country, avg(points) average, count(*)::int squads from squad_gameweeks
     where gameweek_id = p_gameweek_id and counts_for is not null and scored_at is not null group by counts_for)
  update country_matches m set
    home_points = round_half_up(coalesce((select average from scores where country = m.home_country), 0), 1),
    away_points = round_half_up(coalesce(case when m.away_country is null then (select avg(average) from scores)
      else (select average from scores where country = m.away_country) end, 0), 1),
    home_squads = coalesce((select squads from scores where country = m.home_country), 0),
    away_squads = (select squads from scores where country = m.away_country),
    resolved_at = now()
  where m.gameweek_id = p_gameweek_id
$$;

-- Season end: a badge for everyone who counted often enough for the winner. Not for 'WORLD'.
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
          group by sg.squad_id having count(*) >= social_setting('country_title_gameweeks')) w
    cross join lateral squad_user_ids(w.squad_id) u
    on conflict do nothing;
  get diagnostics n = row_count;
  return n;
end $$;

/* ---------- Access ---------- */

alter table squad_changes enable row level security;
alter table country_matches enable row level security;
create policy own_changes on squad_changes for select to authenticated using (squad_id in (select my_squad_ids()));
create policy read_all on country_matches for select to authenticated using (true);
revoke all on squad_changes, country_matches, country_standings from anon, authenticated;
grant select on squad_changes, country_matches, country_standings to authenticated;
grant all on squad_changes, country_matches to service_role;
grant select on country_standings to service_role;
revoke execute on function log_squad_change, change_country, open_country_week, resolve_country_week,
  award_country_title from public, anon, authenticated;
grant execute on function change_country to authenticated;
grant execute on function log_squad_change, change_country, open_country_week, resolve_country_week,
  award_country_title to service_role;
