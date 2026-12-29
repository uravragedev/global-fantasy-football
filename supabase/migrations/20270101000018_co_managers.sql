-- Two people can run one squad (docs/02 2.14). squads.user_id stays the owner.

create table squad_co_managers (
  squad_id   bigint primary key references squads on delete cascade,
  user_id    uuid not null references profiles on delete cascade,
  season_id  int not null references seasons,
  joined_at  timestamptz not null default now(),
  unique (user_id, season_id)
);
create table squad_invites (                             -- one open invite per squad
  squad_id   bigint primary key references squads on delete cascade,
  code       text not null unique,
  expires_at timestamptz not null
);

/* ---------- One squad per person ---------- */

-- Both ways in lock the profile first, so they cannot pass each other.
create or replace function forbid_second_squad() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform 1 from profiles where user_id = new.user_id for update;
  if exists (select 1 from squad_co_managers where user_id = new.user_id and season_id = new.season_id)
    then raise exception 'ALREADY_CO_MANAGER'; end if;
  return new;
end $$;
create trigger squads_one_per_person before insert on squads
  for each row execute function forbid_second_squad();

/* ---------- Who may use a squad ---------- */

create or replace function my_squad_ids() returns setof bigint
language sql stable security definer set search_path = public as $$
  select id from squads where user_id = auth.uid()
  union all
  select squad_id from squad_co_managers where user_id = auth.uid() $$;

create or replace function squad_user_ids(p_squad_id bigint)
returns setof uuid language sql stable security definer set search_path = public as $$
  select user_id from squads where id = p_squad_id
  union all
  select user_id from squad_co_managers where squad_id = p_squad_id
$$;

drop policy own_squads on squads;
create policy own_squads on squads for select to authenticated using (id in (select my_squad_ids()));

-- As in 0006. The co-manager may do what the owner may do with lineup, transfers, chips and packs.
create or replace function assert_owner(p_squad_id bigint, p_version int)
returns squads language plpgsql security definer set search_path = public as $$
declare s squads;
begin
  select * into s from squads where id = p_squad_id for update;
  if not found or not exists (select 1 from squad_user_ids(p_squad_id) u where u = auth.uid())
    then raise exception 'SQUAD_NOT_FOUND'; end if;
  if exists (select 1 from profiles where user_id in (s.user_id, auth.uid()) and is_banned)
    then raise exception 'ACCOUNT_SUSPENDED'; end if;
  if s.version <> p_version then raise exception 'STALE_VERSION'; end if;
  return s;
end $$;

/* ---------- Inviting ---------- */

-- A new invite replaces the old one.
create or replace function invite_co_manager(p_squad_id bigint)
returns table (code text, expires_at timestamptz)
language plpgsql security definer set search_path = public as $$
begin
  perform 1 from squads s join seasons e on e.id = s.season_id
    where s.id = p_squad_id and s.user_id = auth.uid() and e.status <> 'completed' for update of s;
  if not found then raise exception 'SQUAD_NOT_FOUND'; end if;
  if exists (select 1 from profiles where user_id = auth.uid() and is_banned)
    then raise exception 'ACCOUNT_SUSPENDED'; end if;
  if exists (select 1 from squad_co_managers m where m.squad_id = p_squad_id)
    then raise exception 'CO_MANAGER_EXISTS'; end if;
  return query
    insert into squad_invites as i (squad_id, code, expires_at)
      values (p_squad_id, upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 12)),
              now() + make_interval(days => social_setting('invite_days')::int))
      on conflict (squad_id) do update set code = excluded.code, expires_at = excluded.expires_at
      returning i.code, i.expires_at;
end $$;

create or replace function accept_co_manager_invite(p_code text)
returns bigint language plpgsql security definer set search_path = public as $$
declare i squad_invites; s squads;
begin
  perform 1 from profiles where user_id = auth.uid() and not is_banned for update;
  if not found then raise exception 'PROFILE_NOT_FOUND'; end if;
  delete from squad_invites where code = upper(trim(p_code)) and expires_at > now() returning * into i;
  if not found then raise exception 'INVITE_INVALID'; end if;
  select q.* into s from squads q join seasons e on e.id = q.season_id
   where q.id = i.squad_id and e.status <> 'completed' for update of q;
  if not found then raise exception 'INVITE_INVALID'; end if;
  if exists (select 1 from squads where user_id = auth.uid() and season_id = s.season_id)
     or exists (select 1 from squad_co_managers where user_id = auth.uid() and season_id = s.season_id)
    then raise exception 'ALREADY_HAS_SQUAD'; end if;   -- rolls back, so the invite stays open
  insert into squad_co_managers (squad_id, user_id, season_id) values (s.id, auth.uid(), s.season_id);
  return s.id;
end $$;

-- The owner removes the co-manager, or the co-manager leaves.
create or replace function remove_co_manager(p_squad_id bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from squad_user_ids(p_squad_id) u where u = auth.uid())
    then raise exception 'SQUAD_NOT_FOUND'; end if;
  delete from squad_co_managers where squad_id = p_squad_id;
end $$;

/* ---------- Reading ---------- */

create or replace function get_squad_managers(p_squad_id bigint)
returns table (user_id uuid, username text, is_owner boolean)
language sql stable security definer set search_path = public as $$
  select p.user_id, p.username, p.user_id = s.user_id
  from squads s cross join lateral squad_user_ids(s.id) u join profiles p on p.user_id = u
  where s.id = p_squad_id and s.id in (select my_squad_ids())
  order by p.user_id = s.user_id desc
$$;

-- One row per save, newest first.
create or replace function get_squad_log(p_squad_id bigint)
returns table (changed_at timestamptz, username text, kinds text[])
language sql stable security definer set search_path = public as $$
  select c.changed_at, p.username, array_agg(c.kind order by c.kind)
  from squad_changes c left join profiles p on p.user_id = c.user_id
  where c.squad_id = p_squad_id and p_squad_id in (select my_squad_ids())
  group by c.changed_at, p.username order by c.changed_at desc limit 50
$$;

/* ---------- Deleting an account ---------- */

-- The co-manager takes over, with the leagues the owner created. Runs before the squad would go.
create or replace function hand_over_squads() returns trigger
language plpgsql security definer set search_path = public as $$
declare m squad_co_managers;
begin
  for m in select c.* from squad_co_managers c join squads s on s.id = c.squad_id where s.user_id = old.user_id loop
    delete from squad_co_managers where squad_id = m.squad_id;
    update squads set user_id = m.user_id where id = m.squad_id;
    update fantasy_leagues set owner_user_id = m.user_id
     where owner_user_id = old.user_id and season_id = m.season_id;
  end loop;
  return old;
end $$;
create trigger profiles_hand_over before delete on profiles
  for each row execute function hand_over_squads();

/* ---------- The weekly close (P16) calls these two ---------- */

create or replace function close_social_week(p_gameweek_id int)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform award_league_titles(p_gameweek_id);
  perform finish_theme_week(p_gameweek_id);
  perform resolve_country_week(p_gameweek_id);
end $$;
create or replace function open_social_week(p_gameweek_id int)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform create_theme_weeks();
  perform open_country_week(p_gameweek_id);
end $$;

/* ---------- Access ---------- */

alter table squad_co_managers enable row level security;
alter table squad_invites enable row level security;
create policy own_co_manager on squad_co_managers for select to authenticated
  using (squad_id in (select my_squad_ids()));
revoke all on squad_co_managers, squad_invites from anon, authenticated;
grant select on squad_co_managers to authenticated;
grant all on squad_co_managers, squad_invites to service_role;
revoke execute on function forbid_second_squad, hand_over_squads, invite_co_manager, accept_co_manager_invite,
  remove_co_manager, get_squad_managers, get_squad_log, close_social_week, open_social_week
  from public, anon, authenticated;
grant execute on function invite_co_manager, accept_co_manager_invite, remove_co_manager, get_squad_managers,
  get_squad_log to authenticated;
grant execute on function forbid_second_squad, hand_over_squads, invite_co_manager, accept_co_manager_invite,
  remove_co_manager, get_squad_managers, get_squad_log, close_social_week, open_social_week to service_role;
