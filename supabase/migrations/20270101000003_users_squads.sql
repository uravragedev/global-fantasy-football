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
