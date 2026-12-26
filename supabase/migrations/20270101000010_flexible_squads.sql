-- A squad is 2 goalkeepers and any 13 others. A lineup has 1 to 5 players in each line.
create or replace function is_valid_formation(p_def int, p_mid int, p_fwd int)
returns boolean language sql immutable as $$
  select p_def between 1 and 5 and p_mid between 1 and 5
     and p_fwd between 1 and 5 and p_def + p_mid + p_fwd = 10
$$;

create or replace function assert_lineup(p_squad_id bigint, p_gameweek_id int)
returns void language plpgsql security definer set search_path = public as $$
declare c record; sg squad_gameweeks;
begin
  select count(*) filter (where l.slot = 1  and p.position = 'GK') g1,
         count(*) filter (where l.slot = 12 and p.position = 'GK') g12,
         count(*) filter (where p.position = 'GK') gk,
         count(*) filter (where l.slot <= 11 and p.position = 'DEF') d,
         count(*) filter (where l.slot <= 11 and p.position = 'MID') m,
         count(*) filter (where l.slot <= 11 and p.position = 'FWD') f, count(*) n
    into c from lineup_players l join players p on p.id = l.player_id
   where l.squad_id = p_squad_id and l.gameweek_id = p_gameweek_id;
  if c.n <> 15 or c.gk <> 2 then raise exception 'SQUAD_COMPOSITION'; end if;
  if c.g1 <> 1 or c.g12 <> 1 or not is_valid_formation(c.d::int, c.m::int, c.f::int)
    then raise exception 'INVALID_FORMATION'; end if;
  select * into sg from squad_gameweeks where squad_id = p_squad_id and gameweek_id = p_gameweek_id;
  if (select count(*) from lineup_players where squad_id = p_squad_id and gameweek_id = p_gameweek_id
        and slot <= 11 and player_id in (sg.captain_id, sg.vice_captain_id)) <> 2
    then raise exception 'CAPTAIN_NOT_STARTING'; end if;
end $$;
