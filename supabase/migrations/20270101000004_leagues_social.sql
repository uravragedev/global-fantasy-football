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
