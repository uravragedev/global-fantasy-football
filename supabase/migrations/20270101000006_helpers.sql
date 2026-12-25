create or replace function current_gameweek_id() returns int
language sql stable security definer set search_path = public as $$
  select id from gameweeks where status = 'open' and now() < closes_at
$$;

-- A player locks when his club's first fixture in the gameweek kicks off.
create or replace function is_player_locked(p_player_id bigint, p_gameweek_id int)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from players p
    join fixtures f on p.club_id in (f.home_club_id, f.away_club_id)
    where p.id = p_player_id
      and f.gameweek_id = p_gameweek_id
      and f.kickoff_at <= now()
      and f.status not in ('postponed','cancelled'))
$$;

-- Sell at purchase price plus half of any profit, rounded down to 0.1.
create or replace function sell_price(p_purchase numeric, p_current numeric)
returns numeric language sql immutable as $$
  select case when p_current <= p_purchase then p_current
              else p_purchase + floor((p_current - p_purchase) * 5) / 10 end
$$;

create or replace function is_valid_formation(p_def int, p_mid int, p_fwd int)
returns boolean language sql immutable as $$
  select p_def between 3 and 5 and p_mid between 2 and 5
     and p_fwd between 1 and 3 and p_def + p_mid + p_fwd = 10
$$;

create or replace function assert_owner(p_squad_id bigint, p_version int)
returns squads language plpgsql security definer set search_path = public as $$
declare s squads;
begin
  select * into s from squads where id = p_squad_id and user_id = auth.uid() for update;
  if not found then raise exception 'SQUAD_NOT_FOUND'; end if;
  if exists (select 1 from profiles where user_id = s.user_id and is_banned)
    then raise exception 'ACCOUNT_SUSPENDED'; end if;
  if s.version <> p_version then raise exception 'STALE_VERSION'; end if;
  return s;
end $$;
