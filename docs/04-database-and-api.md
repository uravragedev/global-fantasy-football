# 4. Database Schema and API Specification

Target: Supabase (Postgres 15+). Every SQL block below runs in order as migrations `0001`–`0013`. They were executed and behaviour-tested on PostgreSQL 16 with a stub `auth` schema; re-run them with `supabase db reset` on your own project before relying on them.

## 4.1 Conventions

- Tables: plural `snake_case`. Primary keys: `id`; foreign keys: `<singular>_id`. The one exception is `profiles.user_id`, which equals `auth.users.id`.
- Timestamps: `timestamptz`, UTC, suffixed `_at`. Money: `numeric(5,1)`, in millions. Points: `numeric(6,1)`.
- Provider IDs live only in `provider_id` columns. App code never uses them as keys, so the data provider can be replaced.
- Status fields are `text` with a `check`, not Postgres enums, so values can be added in a simple migration.
- Clients **never write game tables directly**. All mutations go through `security definer` RPCs (4.4). The worker uses the service role.

## 4.2 Entity map

```mermaid
erDiagram
  seasons ||--o{ gameweeks : contains
  seasons ||--o{ league_seasons : binds
  leagues ||--o{ league_seasons : has
  leagues ||--o{ clubs : has
  clubs ||--o{ players : employs
  league_seasons ||--o{ fixtures : schedules
  gameweeks ||--o{ fixtures : windows
  players ||--o{ player_fixture_stats : records
  fixtures ||--o{ player_fixture_stats : produces
  player_fixture_stats ||--|| player_fixture_points : scores
  players ||--o{ player_gameweek_points : totals
  players ||--o{ player_prices : priced
  players ||--o{ player_analytics : profiled
  profiles ||--o{ squads : owns
  squads ||--|{ squad_players : holds
  squads ||--o{ squad_gameweeks : plays
  squad_gameweeks ||--|{ lineup_players : fields
  squads ||--o{ transfers : makes
  squads ||--o{ coin_transactions : earns
  squads ||--o{ pack_openings : opens
  pack_types ||--o{ pack_openings : offered_as
  pack_types ||--|{ pack_type_leagues : covers
  leagues ||--o{ pack_type_leagues : in
  pack_types ||--o{ pack_pool_players : contains
  pack_openings ||--o{ player_cards : gives
  fantasy_leagues ||--o{ fantasy_league_members : has
  squads ||--o{ fantasy_league_members : joins
  fantasy_leagues ||--o{ h2h_matches : schedules
  cosmetics ||--o{ user_cosmetics : owned_as
  profiles ||--o{ user_cosmetics : owns
```

## 4.3 Tables

### Migration 0001: football reference data

```sql
create table seasons (
  id            int generated always as identity primary key,
  name          text not null unique,                    -- '2027/28'
  status        text not null default 'upcoming'
                check (status in ('upcoming','active','completed')),
  starts_at     timestamptz not null,
  long_stop_at  timestamptz not null,                    -- hard end, see D2 2.3
  ended_at      timestamptz
);
create unique index seasons_one_active on seasons (status) where status = 'active';

create table leagues (
  id               smallint primary key,
  provider_id      int unique not null,
  code             text unique not null,                 -- 'ENG1'
  name             text not null,
  country_code     text not null,
  confederation    text not null,
  tier             char(1) not null check (tier in ('A','B','C','D','E')),
  strength         numeric(4,1) not null,
  goals_per_match  numeric(4,2) not null,
  attack_mult      numeric(4,2) not null check (attack_mult between 0.80 and 1.35),
  defence_mult     numeric(4,2) not null check (defence_mult between 0.80 and 1.35),
  has_xg           boolean not null default false,
  activity         text not null default 'active'
                   check (activity in ('active','break','ended')),
  resumes_on       date,
  is_enabled       boolean not null default true
);

create table league_seasons (
  id           int generated always as identity primary key,
  provider_id  int unique not null,
  league_id    smallint not null references leagues,
  season_id    int references seasons,
  label        text not null,
  starts_on    date not null,
  ends_on      date not null,
  is_bound     boolean not null default false,           -- counts toward season end
  finished_at  timestamptz
);
create unique index league_seasons_one_bound
  on league_seasons (season_id, league_id) where is_bound;

create table gameweeks (
  id            int generated always as identity primary key,
  season_id     int not null references seasons,
  number        smallint not null,
  opens_at      timestamptz not null,                    -- Monday 10:00 UTC
  closes_at     timestamptz not null,                    -- next Monday 10:00 UTC
  status        text not null default 'upcoming'
                check (status in ('upcoming','open','provisional','final')),
  finalised_at  timestamptz,
  unique (season_id, number),
  check (closes_at > opens_at)
);
create unique index gameweeks_one_open on gameweeks (status) where status = 'open';
create index gameweeks_window on gameweeks (opens_at, closes_at);

create table clubs (
  id               int generated always as identity primary key,
  provider_id      int unique not null,
  league_id        smallint not null references leagues,
  name             text not null,
  short_name       text not null,
  elo              numeric(6,1) not null default 1500,
  primary_colour   text not null default '#64748B',      -- own palette, never scraped kits
  secondary_colour text not null default '#E2E8F0'
);
create index clubs_league on clubs (league_id);

create table players (
  id              bigint generated always as identity primary key,
  provider_id     bigint unique not null,
  club_id         int references clubs,
  name            text not null,
  search_name     text not null,                         -- lower-case, accents removed
  position        text not null check (position in ('GK','DEF','MID','FWD')),
  birth_date      date,
  nationality     text,
  availability    text not null default 'available'
                  check (availability in ('available','doubtful','injured','suspended','left')),
  availability_note text,
  initial_price   numeric(4,1) not null check (initial_price between 4.0 and 15.0),
  current_price   numeric(4,1) not null check (current_price between 4.0 and 15.0),
  ownership_pct   numeric(5,2) not null default 0,
  avatar_seed     int not null default 0,
  is_selectable   boolean not null default true,
  updated_at      timestamptz not null default now()
);
create index players_club on players (club_id);
create index players_market on players (position, current_price desc) where is_selectable;
create index players_search on players (search_name text_pattern_ops);

create table fixtures (
  id                bigint generated always as identity primary key,
  provider_id       bigint unique not null,
  league_season_id  int not null references league_seasons,
  gameweek_id       int references gameweeks,            -- derived from kickoff_at
  home_club_id      int not null references clubs,
  away_club_id      int not null references clubs,
  kickoff_at        timestamptz not null,
  status            text not null default 'scheduled'
                    check (status in ('scheduled','live','finished','postponed','abandoned','cancelled')),
  minute            smallint,
  home_score        smallint,
  away_score        smallint,
  home_elo          numeric(6,1),                        -- frozen at kickoff
  away_elo          numeric(6,1),
  stats_version     int not null default 0,              -- +1 on every changed stats payload
  finalised_at      timestamptz,
  check (home_club_id <> away_club_id)
);
create index fixtures_gameweek on fixtures (gameweek_id, kickoff_at);
create index fixtures_home on fixtures (home_club_id, gameweek_id);
create index fixtures_away on fixtures (away_club_id, gameweek_id);
create index fixtures_live on fixtures (status) where status = 'live';
```

### Migration 0002: stats, points, prices, analytics

```sql
create table scoring_configs (
  version       int primary key,
  config        jsonb not null,                          -- shape in D2 2.6
  effective_gameweek_id int references gameweeks,
  is_active     boolean not null default false,
  created_at    timestamptz not null default now()
);
create unique index scoring_configs_one_active on scoring_configs (is_active) where is_active;

create table player_fixture_stats (
  player_id         bigint not null references players,
  fixture_id        bigint not null references fixtures on delete cascade,
  club_id           int not null references clubs,
  started           boolean not null default false,
  minutes           smallint not null default 0,
  goals             smallint not null default 0,
  assists           smallint not null default 0,
  own_goals         smallint not null default 0,
  penalties_missed  smallint not null default 0,
  penalties_saved   smallint not null default 0,
  yellow_cards      smallint not null default 0,
  red_cards         smallint not null default 0,         -- a second yellow is stored as 1 red, 0 yellow
  goals_conceded_on_pitch smallint not null default 0,
  saves             smallint not null default 0,
  shots             smallint not null default 0,
  shots_on_target   smallint not null default 0,
  key_passes        smallint not null default 0,
  big_chances_created smallint not null default 0,
  passes            smallint not null default 0,
  passes_accurate   smallint not null default 0,
  long_balls_won    smallint not null default 0,
  through_balls_won smallint not null default 0,
  dribbles_won      smallint not null default 0,
  tackles           smallint not null default 0,
  interceptions     smallint not null default 0,
  clearances        smallint not null default 0,
  shots_blocked     smallint not null default 0,         -- opponent shots this player blocked
  duels             smallint not null default 0,
  duels_won         smallint not null default 0,
  aerials_won       smallint not null default 0,
  rating            numeric(3,1),                        -- null when the provider has none
  xg                numeric(5,2),                        -- null when the league has no xG feed
  xg_est            numeric(5,2) not null default 0,     -- always filled, D2 2.8
  xa_est            numeric(5,2) not null default 0,     -- always our own estimate
  formation_slot    text,                                -- '4:3' grid cell from lineup
  source_hash       text not null,
  updated_at        timestamptz not null default now(),
  primary key (player_id, fixture_id)
);
create index player_fixture_stats_fixture on player_fixture_stats (fixture_id);

create table player_fixture_points (
  player_id       bigint not null,
  fixture_id      bigint not null,
  gameweek_id     int not null references gameweeks,
  base_points     numeric(6,1) not null,
  points          numeric(6,1) not null,
  breakdown       jsonb not null,                        -- [{key, count, base, mult, points}]
  config_version  int not null references scoring_configs,
  stats_version   int not null,
  primary key (player_id, fixture_id),
  foreign key (player_id, fixture_id)
    references player_fixture_stats on delete cascade
);
create index player_fixture_points_gw on player_fixture_points (gameweek_id, player_id);

create table player_gameweek_points (
  player_id    bigint not null references players,
  gameweek_id  int not null references gameweeks,
  points       numeric(6,1) not null,
  minutes      smallint not null,
  fixtures_played smallint not null,
  primary key (gameweek_id, player_id)
);
create index player_gameweek_points_player on player_gameweek_points (player_id);

create table player_prices (
  player_id     bigint not null references players,
  gameweek_id   int not null references gameweeks,       -- the week this price is valid for
  price         numeric(4,1) not null,
  delta         numeric(3,1) not null,
  fair_value    numeric(4,1) not null,
  ownership_pct numeric(5,2) not null,
  net_transfers_pct numeric(6,3) not null default 0,
  components    jsonb not null,                          -- {value_gap, demand, underlying, form, prior}
  primary key (player_id, gameweek_id)
);
create index player_prices_gw on player_prices (gameweek_id, delta);

create table player_analytics (
  player_id       bigint primary key references players,
  gameweek_id     int not null references gameweeks,
  role            text not null,                         -- D2 2.9 role key
  minutes_sample  int not null,
  per90           jsonb not null,
  pct_league      jsonb not null,                        -- metric -> 0..100
  pct_global      jsonb not null,
  attributes      jsonb not null,                        -- six radar axes, 0..100
  form            numeric(4,1) not null default 0,       -- mean points, last 5 fixtures
  value_score     numeric(5,2) not null default 0,       -- form / price
  updated_at      timestamptz not null default now()
);
create index player_analytics_form on player_analytics (form desc);
create index player_analytics_value on player_analytics (value_score desc);
```

### Migration 0003: users and squads

```sql
create table profiles (
  user_id       uuid primary key references auth.users on delete cascade,
  username      text not null unique check (username ~ '^[A-Za-z0-9_]{3,20}$'),
  country_code  text,
  locale        text not null default 'en',
  is_16_plus    boolean not null default false,          -- declared age band only; no birth date kept
  is_banned     boolean not null default false,
  created_at    timestamptz not null default now()
);
create unique index profiles_username_ci on profiles (lower(username));

create table squads (
  id               bigint generated always as identity primary key,
  user_id          uuid not null references profiles on delete cascade,
  season_id        int not null references seasons,
  name             text not null check (char_length(name) between 3 and 24),
  bank             numeric(5,1) not null check (bank >= 0),
  free_transfers   smallint not null default 0 check (free_transfers between 0 and 5),
  relief_transfers smallint not null default 0 check (relief_transfers >= 0),
  joined_gameweek_id int not null references gameweeks,
  total_points     numeric(8,1) not null default 0,
  version          int not null default 1,               -- optimistic concurrency
  created_at       timestamptz not null default now(),
  unique (user_id, season_id)
);
create index squads_rank on squads (season_id, total_points desc);

create table squad_players (
  squad_id       bigint not null references squads on delete cascade,
  player_id      bigint not null references players,
  purchase_price numeric(4,1) not null,
  primary key (squad_id, player_id)
);
create index squad_players_player on squad_players (player_id);

create table squad_gameweeks (
  squad_id         bigint not null references squads on delete cascade,
  gameweek_id      int not null references gameweeks,
  captain_id       bigint not null references players,
  vice_captain_id  bigint not null references players,
  chip             text check (chip in ('wildcard','triple_captain','bench_boost','spotlight')),
  spotlight_player_id bigint references players,
  transfers_made   smallint not null default 0,
  hit_points       smallint not null default 0,          -- positive number, subtracted
  points           numeric(6,1) not null default 0,      -- net of hits
  scored_at        timestamptz,
  primary key (squad_id, gameweek_id),
  check (captain_id <> vice_captain_id),
  check ((chip = 'spotlight') = (spotlight_player_id is not null))
);
create index squad_gameweeks_gw on squad_gameweeks (gameweek_id, points desc);

create table lineup_players (
  squad_id     bigint not null,
  gameweek_id  int not null,
  player_id    bigint not null references players,
  slot         smallint not null check (slot between 1 and 15), -- 1-11 start, 12 bench GK, 13-15 bench order
  is_eligible  boolean not null default true,            -- false if already kicked off when squad was created
  was_counted  boolean,
  multiplier   smallint,
  primary key (squad_id, gameweek_id, player_id),
  unique (squad_id, gameweek_id, slot) deferrable initially deferred,
  foreign key (squad_id, gameweek_id) references squad_gameweeks on delete cascade
);

create table transfers (
  id            bigint generated always as identity primary key,
  squad_id      bigint not null references squads on delete cascade,
  gameweek_id   int not null references gameweeks,
  player_out_id bigint not null references players,
  player_in_id  bigint not null references players,
  sell_price    numeric(4,1) not null,
  buy_price     numeric(4,1) not null,
  kind          text not null check (kind in ('free','relief','hit','wildcard','entry')),
  created_at    timestamptz not null default now()
);
create index transfers_squad on transfers (squad_id, gameweek_id);
create index transfers_in on transfers (gameweek_id, player_in_id);
create index transfers_out on transfers (gameweek_id, player_out_id);

create table watchlist_items (
  user_id    uuid not null references profiles on delete cascade,
  player_id  bigint not null references players,
  created_at timestamptz not null default now(),
  primary key (user_id, player_id)
);
```

### Migration 0004: fantasy leagues, social, leaderboards

```sql
create table fantasy_leagues (
  id            bigint generated always as identity primary key,
  season_id     int not null references seasons,
  kind          text not null check (kind in ('private_h2h','global','event')),
  name          text not null check (char_length(name) between 3 and 40),
  owner_user_id uuid references profiles on delete set null,  -- null for system leagues
  invite_code   text unique,
  max_members   int,
  start_gameweek smallint not null,
  end_gameweek  smallint,                                -- null = season end
  rule          jsonb not null default '{}',             -- {"tiers":["C","D","E"]} or {"confederations":["CONMEBOL"]}
  status        text not null default 'open'
                check (status in ('open','active','completed')),
  created_at    timestamptz not null default now(),
  check (kind <> 'private_h2h' or (invite_code is not null and max_members between 2 and 20))
);
create index fantasy_leagues_kind on fantasy_leagues (season_id, kind, status);

create table fantasy_league_members (
  fantasy_league_id bigint not null references fantasy_leagues on delete cascade,
  squad_id    bigint not null references squads on delete cascade,
  points      numeric(8,1) not null default 0,           -- within the league window
  rank        int,
  joined_at   timestamptz not null default now(),
  primary key (fantasy_league_id, squad_id)
);
create index fantasy_league_members_squad on fantasy_league_members (squad_id);
create index fantasy_league_members_rank on fantasy_league_members (fantasy_league_id, points desc);

create table h2h_matches (
  id                bigint generated always as identity primary key,
  fantasy_league_id bigint not null references fantasy_leagues on delete cascade,
  gameweek_id       int not null references gameweeks,
  home_squad_id     bigint not null references squads on delete cascade,
  away_squad_id     bigint references squads on delete set null, -- null = plays the league average
  home_points       numeric(6,1),
  away_points       numeric(6,1),
  resolved_at       timestamptz,
  unique (fantasy_league_id, gameweek_id, home_squad_id)
);
create index h2h_matches_gw on h2h_matches (gameweek_id);
create index h2h_matches_away on h2h_matches (away_squad_id);

-- When an account is deleted, opponents keep their matches and results.
create or replace function keep_opponent_matches() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update h2h_matches set home_squad_id = away_squad_id, home_points = away_points,
         away_squad_id = null, away_points = home_points
   where home_squad_id = old.id and away_squad_id is not null;
  return old;
end $$;
create trigger squads_keep_opponent_matches before delete on squads
  for each row execute function keep_opponent_matches();

create table league_messages (                           -- preset phrases only in MVP
  id                bigint generated always as identity primary key,
  fantasy_league_id bigint not null references fantasy_leagues on delete cascade,
  user_id           uuid not null references profiles on delete cascade,
  preset_code       text not null check (preset_code ~ '^[a-z_]{2,30}$'),
  created_at        timestamptz not null default now()
);
create index league_messages_recent on league_messages (fantasy_league_id, created_at desc);

create table leaderboard_entries (
  season_id  int not null references seasons,
  scope      text not null check (scope in ('global','country')),
  scope_key  text not null default '',                   -- '' or country code
  squad_id   bigint not null references squads on delete cascade,
  rank       int not null,
  prev_rank  int,
  points     numeric(8,1) not null,
  primary key (season_id, scope, scope_key, squad_id)
);
create index leaderboard_entries_page on leaderboard_entries (season_id, scope, scope_key, rank);

create table user_reports (
  id               bigint generated always as identity primary key,
  reporter_user_id uuid not null references profiles on delete cascade,
  reported_user_id uuid not null references profiles on delete cascade,
  reason           text not null check (reason in ('username','squad_name','cheating','other')),
  status           text not null default 'open' check (status in ('open','actioned','dismissed')),
  created_at       timestamptz not null default now()
);
```

### Migration 0005: cosmetics, purchases, operations

```sql
create table cosmetics (
  id          int generated always as identity primary key,
  code        text not null unique,
  kind        text not null check (kind in
              ('frame','badge','banner','title','pitch','kit','celebration')),
  rarity      text not null check (rarity in ('common','rare','epic','legendary')),
  source      text not null check (source in ('starter','earned','shop','pass')),
  store_product_id text,                                 -- RevenueCat / store SKU when source = 'shop'
  asset_path  text not null,
  season_id   int references seasons,
  is_active   boolean not null default true,
  check (source <> 'shop' or store_product_id is not null)
);
create unique index cosmetics_sku on cosmetics (store_product_id, code) where store_product_id is not null;

create table user_cosmetics (
  user_id     uuid not null references profiles on delete cascade,
  cosmetic_id int not null references cosmetics,
  acquired_via text not null check (acquired_via in ('starter','reward','purchase','pass')),
  acquired_at timestamptz not null default now(),
  revoked_at  timestamptz,                               -- set on refund
  primary key (user_id, cosmetic_id)
);

create table equipped_cosmetics (
  user_id     uuid not null references profiles on delete cascade,
  kind        text not null,
  cosmetic_id int not null references cosmetics,
  primary key (user_id, kind),
  foreign key (user_id, cosmetic_id) references user_cosmetics (user_id, cosmetic_id) on delete cascade
);

create table purchases (
  id               bigint generated always as identity primary key,
  user_id          uuid references profiles on delete set null, -- kept for tax records after deletion
  store            text not null check (store in ('app_store','play_store')),
  store_product_id text not null,
  store_transaction_id text not null unique,
  price_usd        numeric(8,2),
  status           text not null check (status in ('completed','refunded')),
  event_at         timestamptz not null,
  created_at       timestamptz not null default now()
);

create table league_rewards (
  fantasy_league_id bigint not null references fantasy_leagues on delete cascade,
  rank_from   int not null,
  rank_to     int not null,
  cosmetic_id int not null references cosmetics,
  granted_at  timestamptz,
  primary key (fantasy_league_id, rank_from, cosmetic_id),
  check (rank_to >= rank_from)
);

create table season_passes (
  user_id   uuid not null references profiles on delete cascade,
  season_id int not null references seasons,
  is_paid   boolean not null default false,
  xp        int not null default 0,
  primary key (user_id, season_id)
);

create table device_tokens (
  token      text primary key,
  user_id    uuid not null references profiles on delete cascade,
  platform   text not null check (platform in ('ios','android')),
  updated_at timestamptz not null default now()
);
create index device_tokens_user on device_tokens (user_id);

create table notification_preferences (
  user_id          uuid primary key references profiles on delete cascade,
  lock_reminder    boolean not null default true,
  gameweek_summary boolean not null default true,
  goal_alerts      boolean not null default false,
  price_changes    boolean not null default false,
  quiet_start      time not null default '22:00',
  quiet_end        time not null default '08:00',
  timezone         text not null default 'UTC'
);

create table app_config (                                -- remote config, read by app and worker
  key        text primary key,
  value      jsonb not null,
  is_public  boolean not null default true,
  updated_at timestamptz not null default now()
);

create table job_runs (
  id          bigint generated always as identity primary key,
  job         text not null,
  idempotency_key text not null,
  status      text not null check (status in ('running','succeeded','failed')),
  detail      jsonb not null default '{}',
  started_at  timestamptz not null default now(),
  finished_at timestamptz,
  unique (job, idempotency_key)
);

create table audit_log (
  id         bigint generated always as identity primary key,
  user_id    uuid,
  action     text not null,
  detail     jsonb not null default '{}',
  created_at timestamptz not null default now()
);
create index audit_log_user on audit_log (user_id, created_at desc);
```

## 4.4 Server functions

### Migration 0006: helpers

```sql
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
```

### Migration 0007: user RPCs

```sql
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
```

### Migration 0008: worker functions (service role only)

```sql
-- Best fixture counts in full, second best at 50%, others ignored (D2 2.3).
create or replace function refresh_player_gameweek_points(p_gameweek_id int)
returns void language sql security definer set search_path = public as $$
  with ranked as (
    select fp.player_id, fp.points, s.minutes,
           row_number() over (partition by fp.player_id order by fp.points desc, fp.fixture_id) rn
    from player_fixture_points fp
    join player_fixture_stats s using (player_id, fixture_id)
    join fixtures f on f.id = fp.fixture_id
    where fp.gameweek_id = p_gameweek_id and s.minutes > 0
      and f.status in ('live','finished')),
  totals as (
    select player_id,
           round(sum(points * case rn when 1 then 1 when 2 then 0.5 else 0 end), 1) points,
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

-- Idempotent: recomputes one squad from scratch every time.
create or replace function score_squad_gameweek(p_squad_id bigint, p_gameweek_id int, p_apply_subs boolean)
returns numeric language plpgsql security definer set search_path = public
set client_min_messages = warning as $$
declare
  sg squad_gameweeks; r record; b record; v_total numeric := 0; v_mult int; v_active_captain bigint;
  counted bigint[]; used bigint[] := '{}'; d int; m int; f int; nd int; nm int; nf int;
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
      when r.player_id = v_active_captain then case when sg.chip is not distinct from 'triple_captain' then 3 else 2 end
      when r.player_id is not distinct from sg.spotlight_player_id then 2 else 1 end;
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

create or replace function resolve_h2h(p_gameweek_id int)
returns void language sql security definer set search_path = public as $$
  update h2h_matches h set
    home_points = (select points from squad_gameweeks where squad_id = h.home_squad_id and gameweek_id = h.gameweek_id),
    away_points = coalesce(
      (select points from squad_gameweeks where squad_id = h.away_squad_id and gameweek_id = h.gameweek_id),
      (select round(avg(sg.points), 1) from fantasy_league_members m
         join squad_gameweeks sg on sg.squad_id = m.squad_id and sg.gameweek_id = h.gameweek_id
        where m.fantasy_league_id = h.fantasy_league_id)),
    resolved_at = now()
  where h.gameweek_id = p_gameweek_id
$$;

create or replace view h2h_standings with (security_invoker = true) as
with sides as (
  select fantasy_league_id, home_squad_id squad_id, home_points pf, away_points pa from h2h_matches where resolved_at is not null
  union all
  select fantasy_league_id, away_squad_id, away_points, home_points from h2h_matches
   where resolved_at is not null and away_squad_id is not null)
select m.fantasy_league_id, m.squad_id, count(s.squad_id)::int played,
  count(*) filter (where s.pf > s.pa)::int won, count(*) filter (where s.pf = s.pa)::int drawn,
  count(*) filter (where s.pf < s.pa)::int lost,
  (3 * count(*) filter (where s.pf > s.pa) + count(*) filter (where s.pf = s.pa))::int league_points,
  coalesce(sum(s.pf), 0) points_for, coalesce(sum(s.pa), 0) points_against
from fantasy_league_members m
left join sides s on s.fantasy_league_id = m.fantasy_league_id and s.squad_id = m.squad_id
group by m.fantasy_league_id, m.squad_id;

-- Closes the open gameweek, opens the next, copies lineups, banks free transfers.
-- Call AFTER prices for the next gameweek are written.
create or replace function roll_gameweek(p_from int, p_to int)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if (select status from gameweeks where id = p_to) = 'open' then return 0; end if;   -- already rolled
  update gameweeks set status = 'provisional' where id = p_from and status = 'open';
  update gameweeks set status = 'open' where id = p_to and status = 'upcoming';
  if not found then raise exception 'GAMEWEEK_STATE'; end if;
  insert into squad_gameweeks (squad_id, gameweek_id, captain_id, vice_captain_id)
    select squad_id, p_to, captain_id, vice_captain_id from squad_gameweeks where gameweek_id = p_from
    on conflict do nothing;
  get diagnostics n = row_count;
  insert into lineup_players (squad_id, gameweek_id, player_id, slot)
    select squad_id, p_to, player_id, slot from lineup_players where gameweek_id = p_from
    on conflict (squad_id, gameweek_id, player_id) do nothing;
  update squads s set free_transfers = least(5, s.free_transfers + 2), version = version + 1
    where exists (select 1 from squad_gameweeks where squad_id = s.id and gameweek_id = p_to);
  return n;
end $$;

-- One relief transfer per squad player whose league just went dormant, max 3 held.
create or replace function grant_relief_transfers(p_league_id smallint)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  update squads s set relief_transfers = least(3, s.relief_transfers + x.c), version = version + 1
  from (select sp.squad_id, count(*)::int c from squad_players sp join players p on p.id = sp.player_id
          join clubs c on c.id = p.club_id where c.league_id = p_league_id group by sp.squad_id) x
  where x.squad_id = s.id and s.season_id = (select id from seasons where status = 'active');
  get diagnostics n = row_count; return n;
end $$;

-- Themed leagues count only points from matching players in the squad you already have.
create or replace function refresh_league_points(p_fantasy_league_id bigint)
returns void language sql security definer set search_path = public as $$
  with fl as (select * from fantasy_leagues where id = p_fantasy_league_id and kind in ('global','event')),
  totals as (
    select m.squad_id, coalesce(sum(case when fl.rule = '{}' then sg.points else t.pts end), 0) pts
    from fl join fantasy_league_members m on m.fantasy_league_id = fl.id
    left join gameweeks g on g.season_id = fl.season_id and g.number >= fl.start_gameweek
         and g.number <= coalesce(fl.end_gameweek, 32767)
    left join squad_gameweeks sg on sg.squad_id = m.squad_id and sg.gameweek_id = g.id
    left join lateral (
      select sum(gp.points * l.multiplier) pts
      from lineup_players l
      join player_gameweek_points gp on gp.player_id = l.player_id and gp.gameweek_id = l.gameweek_id
      join players p on p.id = l.player_id join clubs c on c.id = p.club_id
      join leagues lg on lg.id = c.league_id
      where fl.rule <> '{}' and l.squad_id = m.squad_id and l.gameweek_id = g.id and l.multiplier > 0
        and (not fl.rule ? 'tiers' or fl.rule->'tiers' ? lg.tier::text)
        and (not fl.rule ? 'confederations' or fl.rule->'confederations' ? lg.confederation)) t on true
    group by m.squad_id),
  ranked as (select squad_id, pts, rank() over (order by pts desc) rk from totals)
  update fantasy_league_members m set points = r.pts, rank = r.rk
    from ranked r where m.fantasy_league_id = p_fantasy_league_id and m.squad_id = r.squad_id
$$;

create or replace function refresh_leaderboards(p_season_id int)
returns void language sql security definer set search_path = public as $$
  insert into leaderboard_entries (season_id, scope, scope_key, squad_id, rank, points)
    select p_season_id, 'global', '', id, rank() over (order by total_points desc), total_points
      from squads where season_id = p_season_id
    union all
    select p_season_id, 'country', p.country_code, s.id,
           rank() over (partition by p.country_code order by s.total_points desc), s.total_points
      from squads s join profiles p using (user_id)
     where s.season_id = p_season_id and p.country_code is not null
  on conflict (season_id, scope, scope_key, squad_id) do update
    set prev_rank = leaderboard_entries.rank, rank = excluded.rank, points = excluded.points
$$;
```

### Migration 0009: row-level security and grants

```sql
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
```

### Migration 0010: flexible squads

Replaces `is_valid_formation` and `assert_lineup` from 0006 and 0007.

```sql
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
```

### Migration 0011: coins and packs

Replaces `create_squad` and `make_transfers` from 0007, and adds `save_squad`, `open_pack` and two worker functions.

```sql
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
```

### Migration 0012: sign-up rules

```sql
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
```

### Migration 0013: scoring values from the config

Replaces `refresh_player_gameweek_points`, `score_squad_gameweek` and `resolve_h2h` from 0008, and `save_squad` from 0011.

```sql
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
```

## 4.5 API surface

Calls go through `supabase_flutter`: `rpc()` for mutations, `from().select()` for reads allowed by RLS, and HTTPS GET for CDN snapshots, with a file pass in the `Authorization` header (D3 3.1).

### Mutations (RPC)

| RPC | Inputs | Returns | Errors |
|---|---|---|---|
| `create_squad` | name, 15 player IDs in slot order, captain, vice | squad id | `MARKET_CLOSED`, `SQUAD_SIZE`, `SQUAD_COMPOSITION`, `OVER_BUDGET`, `CLUB_LIMIT`, `PLAYER_UNAVAILABLE`, `INVALID_FORMATION`, `CAPTAIN_NOT_STARTING` |
| `make_transfers` | squad, out[], in[], version | `{version, bank, free_transfers, hit_points}` | `PLAYER_LOCKED`, `PLAYER_NOT_OWNED`, `ALREADY_OWNED`, `POSITION_MISMATCH`, `OVER_BUDGET`, `CLUB_LIMIT`, `SPOTLIGHT_PLAYER`, `STALE_VERSION` |
| `save_lineup` | squad, 15 IDs in slot order, captain, vice, version | new version | `PLAYER_LOCKED`, `CAPTAIN_LOCKED`, `INVALID_FORMATION`, `CAPTAIN_NOT_STARTING`, `STALE_VERSION` |
| `save_squad` | squad, 15 IDs in slot order, captain, vice, IDs to sign with a card, version | `{version, bank, free_transfers, hit_points}` | `SQUAD_SIZE`, `SQUAD_COMPOSITION`, `PLAYER_UNAVAILABLE`, `PLAYER_LOCKED`, `CAPTAIN_LOCKED`, `INVALID_FORMATION`, `CAPTAIN_NOT_STARTING`, `SPOTLIGHT_PLAYER`, `OVER_BUDGET`, `CLUB_LIMIT`, `CARD_NOT_OWNED`, `CARD_LIMIT`, `STALE_VERSION` |
| `open_pack` | squad, pack type, version | `{version, coins, was_guaranteed, cards[]}` | `PACK_NOT_AVAILABLE`, `PACK_LIMIT`, `NOT_ENOUGH_COINS`, `STALE_VERSION` |
| `activate_chip` | squad, chip, spotlight player, version | new version | `CHIP_USED`, `CHIP_ALREADY_ACTIVE`, `CHIP_TOO_LATE`, `SPOTLIGHT_INELIGIBLE` |
| `create_private_league` | name, max members | league id, invite code | `LEAGUE_LIMIT`, `SQUAD_NOT_FOUND` |
| `join_league` | invite code or global league id | league id | `LEAGUE_NOT_FOUND`, `LEAGUE_STARTED`, `LEAGUE_FULL` |
| `start_private_league` | league id | matches created | `NOT_ENOUGH_MEMBERS`, `LEAGUE_STARTED` |
| `equip_cosmetic` | cosmetic id | none | `COSMETIC_NOT_OWNED` |
| `suggest_usernames` | username that was taken | up to 3 free usernames | – |

- Any mutation can also return `NOT_AUTHENTICATED`, `SQUAD_NOT_FOUND` or `ACCOUNT_SUSPENDED`. `INVALID_TRANSFER` means malformed input (a client bug). `GAMEWEEK_STATE` is raised only to the worker.
- `STALE_VERSION` means another device changed the squad. The client refetches and asks the user to redo the action. It never retries automatically.
- `make_transfers` swaps like for like. `save_squad` is the Edit squad save: anyone new in the list is bought and anyone missing is sold.
- `open_pack` draws on the server. A card is `{rarity, player_id, discount_pct}`, or `{rarity, coins}` when nobody was left in that rarity.
- `make_transfers` and `save_squad` previews are computed on the client with the same rules. The server result always wins.

### Reads

| Need | Source | Cache |
|---|---|---|
| Player catalogue (15,000 rows) | CDN `catalogue/{hash}.json.gz` | Immutable, new hash after each price run |
| Current pointers (hashes, open gameweek) | CDN `manifest.json` | 60 s |
| Live points and scores | CDN `live/{gameweek_id}.json` | 30 s |
| Player profile | CDN `players/{id}.json` (analytics, last 20 fixtures, price history) | 6 h |
| Discovery feed | CDN `discovery/{gameweek_id}.json` | 1 h |
| Own squad and lineup | `squads`, `squad_players`, `squad_gameweeks`, `lineup_players` | Drift, revalidate on open |
| Coins, cards, pack history | `squads.coins`, `player_cards`, `coin_transactions`, `pack_openings` | Revalidate on open |
| Packs of a gameweek, and who is in them | `gameweek_pack_type_ids`, `pack_types`, `pack_pool_players`, `app_config.packs` | 1 h |
| Rival lineup | `get_rival_lineup` | 60 s during live |
| H2H table and fixtures | `h2h_standings`, `h2h_matches`, names from `public_squads` | 5 min |
| Leaderboards | `leaderboard_entries` joined to `public_squads`, 50 per page by `rank` | 5 min |

### Edge Functions

| Function | Caller | Job |
|---|---|---|
| `revenuecat-webhook` | RevenueCat, shared secret header | Upsert `purchases` by transaction id, grant or revoke `user_cosmetics`, set `season_passes.is_paid` |
| `delete-account` | Signed-in user | Re-authenticate, revoke the Apple token, delete `auth.users` row (game data cascades) |
| `export-my-data` | Signed-in user | JSON export of the user's rows |

### File gate

| Call | Returns | Errors |
|---|---|---|
| `POST /pass` | `{"pass": "...", "expires_at": "..."}` | 429 |
| `GET /{file}` with `Authorization: Bearer <pass>` | The file | 401 no or expired pass, 404, 429 |

The app asks for a new pass once after a 401. It never retries in a loop.

### CDN snapshot contracts

```json
// manifest.json
{"season_id":1,"gameweek_id":12,"gameweek_number":12,"closes_at":"2027-11-01T10:00:00Z",
 "catalogue":"catalogue/9f2c.json.gz","market":"open","min_app_version":"1.0.0"}

// live/12.json   p = player_id: [points, minutes, fixtures_played]
{"v":1841,"at":"2027-10-30T15:22:10Z","p":{"10443":[7.2,63,1]},
 "f":{"88120":["live",63,2,0]}}
```

## 4.6 H2H standings order

1. `league_points` (win 3, draw 1)
2. `points_for`
3. League points in matches between the tied squads
4. Highest single gameweek score
5. Earlier `joined_at`

The view returns criteria 1–2. The client applies 3–5 only to tied rows; private leagues have 20 members at most.

## 4.6b Social features (migrations 0014 to 0018)

The SQL is in `supabase/migrations`. Settings are in `app_config.social` and `app_config.themes`.

| Migration | Adds |
|---|---|
| 0014 awards | `league_awards`; `award_league_titles(gameweek)` |
| 0015 rivalry | `get_rivalry(opponent)`: every final week against one user, newest first |
| 0016 themes | Rule keys `under_age`, `exclude_leagues`, `max_ownership`, `one_per_confederation`, `best_of`; `create_theme_weeks()`, `finish_theme_week(gameweek)`, `get_theme_matches(league)`. `refresh_league_points` now leaves out players who were not eligible |
| 0017 countries | `country_matches`, view `country_standings`, `squad_gameweeks.counts_for`, `squad_changes` (who changed what, which also decides who is active); `change_country`, `open_country_week`, `resolve_country_week`, `award_country_title` |
| 0018 co-managers | `squad_co_managers`, `squad_invites`; `invite_co_manager`, `accept_co_manager_invite`, `remove_co_manager`, `get_squad_managers`, `get_squad_log`. `my_squad_ids` and `assert_owner` include the co-manager |
| 0019 breaks | `international_breaks`; `country_matches` gets a break, a round and a kickoff, and is no longer readable; `get_my_country_matches()` and `country_standings` show results only after kickoff; `open_country_break(gameweek)` replaces `open_country_week` |
| 0020 weekly close | `write_gameweek_prices(from, to, prices)` with the limits of D2 2.10 and ownership; `refresh_league_activity()` with relief transfers |

`close_social_week` and `open_social_week` are called by the weekly job (D3 3.6).

**User RPC errors:** `LEAGUE_NOT_FOUND`, `LEAGUE_STARTED`, `LEAGUE_FULL`, `LEAGUE_LIMIT`, `NOT_ENOUGH_MEMBERS`, `THEME_CLOSED`, `COUNTRY_INVALID`, `COUNTRY_LOCKED`, `INVITE_INVALID`, `ALREADY_HAS_SQUAD`, `ALREADY_CO_MANAGER`, `CO_MANAGER_EXISTS`, `SQUAD_NOT_FOUND`, `ACCOUNT_SUSPENDED`.

**One squad per person:** creating a squad and accepting an invite both lock the profile first, so doing both at once gives one squad.

**Deleting an account:** a trigger on `profiles` hands squads with a co-manager over, with the private leagues that the owner created that season.

## 4.7 Volume estimates (season 1)

| Table | Rows per season | Note |
|---|---|---|
| `player_fixture_stats` | ~310,000 | ~10,000 fixtures × ~31 players used |
| `player_prices` | ~650,000 | 15,000 × 43; write every week so charts need no gap filling |
| `lineup_players` | 645 × squads | 100,000 squads = 64.5M rows |
| `coin_transactions` | ~105 × squads | 10.5M at 100,000 squads |
| `squad_gameweeks` | 43 × squads | 4.3M at 100,000 squads |

Measured on PostgreSQL 16 in a 2-core container: `score_squad_gameweek` takes about 0.8 ms per squad, so 100,000 squads take about 80 s single-threaded. `roll_gameweek` copied 20,000 squads in 3.6 s.

`lineup_players` is the only table that gets large. At 20,000 squads, partition it by `gameweek_id`, and archive finished seasons to object storage. Do not build this for MVP.
