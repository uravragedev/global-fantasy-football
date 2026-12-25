do $$ declare t text; begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('alter table %I enable row level security', t);
  end loop;
end $$;

-- Public football data: readable by signed-in users.
do $$ declare t text; begin
  foreach t in array array['seasons','leagues','league_seasons','gameweeks','clubs','players','fixtures',
    'player_fixture_stats','player_fixture_points','player_gameweek_points','player_prices',
    'player_analytics','cosmetics','leaderboard_entries','league_rewards'] loop
    execute format('create policy read_all on %I for select to authenticated using (true)', t);
  end loop;
end $$;

create or replace function my_squad_ids() returns setof bigint
language sql stable security definer set search_path = public as $$
  select id from squads where user_id = auth.uid() $$;
create or replace function my_league_ids() returns setof bigint
language sql stable security definer set search_path = public as $$
  select fantasy_league_id from fantasy_league_members where squad_id in (select my_squad_ids()) $$;

create policy own_profile_read on profiles for select to authenticated using (user_id = auth.uid());
create policy own_profile_insert on profiles for insert to authenticated
  with check (user_id = auth.uid() and not is_banned);
create policy own_squads on squads for select to authenticated using (user_id = auth.uid());
create policy own_squad_players on squad_players for select to authenticated using (squad_id in (select my_squad_ids()));
create policy own_squad_gameweeks on squad_gameweeks for select to authenticated using (squad_id in (select my_squad_ids()));
create policy own_lineup on lineup_players for select to authenticated using (squad_id in (select my_squad_ids()));
create policy own_transfers on transfers for select to authenticated using (squad_id in (select my_squad_ids()));
create policy own_watchlist on watchlist_items for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy league_read on fantasy_leagues for select to authenticated
  using (kind in ('global','event') or id in (select my_league_ids()));
create policy member_read on fantasy_league_members for select to authenticated
  using (fantasy_league_id in (select my_league_ids()));
create policy h2h_read on h2h_matches for select to authenticated
  using (fantasy_league_id in (select my_league_ids()));
create policy msg_read on league_messages for select to authenticated
  using (fantasy_league_id in (select my_league_ids()));
create policy msg_send on league_messages for insert to authenticated
  with check (user_id = auth.uid() and fantasy_league_id in (select my_league_ids()));
create policy own_cosmetics on user_cosmetics for select to authenticated using (user_id = auth.uid());
create policy equipped_read on equipped_cosmetics for select to authenticated using (true);
create policy own_purchases on purchases for select to authenticated using (user_id = auth.uid());
create policy own_pass on season_passes for select to authenticated using (user_id = auth.uid());
create policy own_tokens on device_tokens for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy own_notif on notification_preferences for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy report_insert on user_reports for insert to authenticated with check (reporter_user_id = auth.uid());
create policy public_config on app_config for select to anon, authenticated using (is_public);

-- Display names for rivals, without exposing profiles.
create view public_squads with (security_barrier = true) as
  select s.id squad_id, s.season_id, s.name squad_name, s.total_points, p.username, p.country_code, p.user_id
  from squads s join profiles p using (user_id) where not p.is_banned;

-- Supabase grants broad defaults to anon/authenticated, so remove writes explicitly.
revoke insert, update, delete, truncate on all tables in schema public from anon, authenticated;
grant select on all tables in schema public to authenticated;
grant select on app_config to anon;
revoke select on public_squads from anon;
grant insert on profiles, league_messages, user_reports to authenticated;
grant insert, update, delete on watchlist_items, device_tokens, notification_preferences to authenticated;
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function create_squad, make_transfers, save_lineup, activate_chip, create_private_league,
  join_league, start_private_league, get_rival_lineup, equip_cosmetic, current_gameweek_id,
  my_squad_ids, my_league_ids to authenticated;
grant all on all tables in schema public to service_role;
grant execute on all functions in schema public to service_role;
