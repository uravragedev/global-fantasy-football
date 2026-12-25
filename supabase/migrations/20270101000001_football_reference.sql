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
