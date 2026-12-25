-- LOCAL DEVELOPMENT ONLY. Moves the seeded season so that gameweek 1 is open now.
-- Run: psql postgresql://postgres:postgres@127.0.0.1:54322/postgres -f supabase/dev_open_gameweek.sql
with shift as (
  select date_trunc('day', now()) - interval '1 day' - min(opens_at) as by from gameweeks
)
update gameweeks set opens_at = opens_at + shift.by, closes_at = closes_at + shift.by from shift;
update gameweeks set status = case when number = 1 then 'open' else 'upcoming' end;
