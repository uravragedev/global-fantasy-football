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
