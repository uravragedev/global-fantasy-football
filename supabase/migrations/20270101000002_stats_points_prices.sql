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
