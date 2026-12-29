-- The app asks for the 16+ confirmation. The database now insists on it.
alter table profiles add constraint profiles_must_be_16_plus check (is_16_plus);

-- Up to three free usernames close to the one that was taken.
create or replace function suggest_usernames(p_username text)
returns setof text language plpgsql volatile security definer set search_path = public as $$
declare v_base text := left(regexp_replace(p_username, '[^A-Za-z0-9_]', '', 'g'), 16);
begin
  if auth.uid() is null then raise exception 'NOT_AUTHENTICATED'; end if;
  if coalesce(v_base, '') = '' then return; end if;
  return query
    -- Three digits first. Four digits only when those are nearly used up.
    select c.name from (
      select v_base || n as name, 1 as preference from generate_series(100, 999) n
      union all
      select v_base || n, 2 from generate_series(1000, 9999) n
    ) c
    where not exists (select 1 from profiles p where lower(p.username) = lower(c.name))
    order by c.preference, random() limit 3;
end $$;

revoke execute on function suggest_usernames from public, anon, authenticated;
grant execute on function suggest_usernames to authenticated, service_role;
