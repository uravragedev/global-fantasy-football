-- Development seed (P02). Safe to run only on an empty database.
-- Provider IDs are negative placeholders until the ingestion jobs (P08) supply real ones.

insert into seasons (name, status, starts_at, long_stop_at) values
  ('2027/28', 'active', '2027-08-09 10:00+00', '2028-07-03 10:00+00');

insert into gameweeks (season_id, number, opens_at, closes_at)
select 1, n,
       timestamptz '2027-08-09 10:00+00' + (n - 1) * interval '7 days',
       timestamptz '2027-08-09 10:00+00' + n * interval '7 days'
from generate_series(1, 45) n;

-- FIFA's men's international match calendar: the windows of this season and the matches per team.
insert into international_breaks (season_id, starts_on, ends_on, matches) values
  (1, '2027-09-20', '2027-10-05', 4),
  (1, '2027-11-08', '2027-11-16', 2),
  (1, '2028-03-20', '2028-03-28', 2),
  (1, '2028-05-29', '2028-06-06', 2);

-- Values from docs/02-game-design.md 2.5. Many are estimates: see the notes there.
insert into leagues (id, provider_id, code, name, country_code, confederation, tier, strength,
                     goals_per_match, attack_mult, defence_mult, has_xg) values
  (1, -1, 'ENG1', 'Premier League', 'GB-ENG', 'UEFA', 'A', 92.6, 2.9, 0.96, 1.05, true),
  (2, -2, 'ESP1', 'La Liga', 'ES', 'UEFA', 'A', 87.0, 2.6, 1.02, 0.98, true),
  (3, -3, 'ITA1', 'Serie A', 'IT', 'UEFA', 'A', 87.0, 2.6, 1.02, 0.98, true),
  (4, -4, 'GER1', 'Bundesliga', 'DE', 'UEFA', 'A', 86.3, 3.2, 0.92, 1.13, true),
  (5, -5, 'FRA1', 'Ligue 1', 'FR', 'UEFA', 'A', 85.5, 2.9, 0.96, 1.05, true),
  (6, -6, 'POR1', 'Liga Portugal', 'PT', 'UEFA', 'B', 79.8, 2.6, 1.04, 0.99, true),
  (7, -7, 'ENG2', 'Championship', 'GB-ENG', 'UEFA', 'B', 79.5, 2.5, 1.06, 0.97, true),
  (8, -8, 'BRA1', 'Serie A', 'BR', 'CONMEBOL', 'B', 79.4, 2.5, 1.06, 0.97, true),
  (9, -9, 'BEL1', 'Pro League', 'BE', 'UEFA', 'B', 79.0, 2.7, 1.02, 1.02, true),
  (10, -10, 'NED1', 'Eredivisie', 'NL', 'UEFA', 'B', 78.8, 3.1, 0.95, 1.13, true),
  (11, -11, 'ARG1', 'Liga Profesional', 'AR', 'CONMEBOL', 'B', 78.6, 2.0, 1.19, 0.86, true),
  (12, -12, 'USA1', 'MLS', 'US', 'CONCACAF', 'B', 78.5, 3.0, 0.97, 1.10, true),
  (13, -13, 'MEX1', 'Liga MX', 'MX', 'CONCACAF', 'B', 78.5, 2.7, 1.02, 1.02, true),
  (14, -14, 'DEN1', 'Superliga', 'DK', 'UEFA', 'C', 77.0, 2.9, 1.00, 1.09, true),
  (15, -15, 'JPN1', 'J1 League', 'JP', 'AFC', 'C', 77.0, 2.5, 1.08, 0.99, true),
  (16, -16, 'GER2', '2. Bundesliga', 'DE', 'UEFA', 'C', 76.5, 3.0, 0.99, 1.12, true),
  (17, -17, 'TUR1', 'Super Lig', 'TR', 'UEFA', 'C', 76.0, 2.8, 1.02, 1.07, true),
  (18, -18, 'POL1', 'Ekstraklasa', 'PL', 'UEFA', 'C', 76.0, 2.7, 1.04, 1.04, true),
  (19, -19, 'SUI1', 'Super League', 'CH', 'UEFA', 'C', 75.5, 3.1, 0.97, 1.15, true),
  (20, -20, 'AUT1', 'Bundesliga', 'AT', 'UEFA', 'C', 75.0, 2.9, 1.00, 1.09, true),
  (21, -21, 'SWE1', 'Allsvenskan', 'SE', 'UEFA', 'C', 75.0, 2.8, 1.02, 1.07, true),
  (22, -22, 'NOR1', 'Eliteserien', 'NO', 'UEFA', 'C', 75.0, 3.1, 0.97, 1.15, true),
  (23, -23, 'GRE1', 'Super League', 'GR', 'UEFA', 'C', 74.5, 2.5, 1.08, 0.99, true),
  (24, -24, 'SCO1', 'Premiership', 'GB-SCT', 'UEFA', 'C', 74.0, 2.7, 1.04, 1.04, true),
  (25, -25, 'KOR1', 'K League 1', 'KR', 'AFC', 'D', 73.5, 2.5, 1.10, 1.01, false),
  (26, -26, 'KSA1', 'Saudi Pro League', 'SA', 'AFC', 'D', 73.0, 2.9, 1.02, 1.11, true),
  (27, -27, 'COL1', 'Primera A', 'CO', 'CONMEBOL', 'D', 72.5, 2.2, 1.17, 0.94, false),
  (28, -28, 'AUS1', 'A-League Men', 'AU', 'AFC', 'D', 70.0, 3.1, 0.99, 1.17, true),
  (29, -29, 'EGY1', 'Egyptian Premier League', 'EG', 'CAF', 'E', 69.0, 2.1, 1.22, 0.93, false),
  (30, -30, 'RSA1', 'Premiership', 'ZA', 'CAF', 'E', 66.0, 2.0, 1.25, 0.91, false);

insert into scoring_configs (version, config, is_active) values (1, $json$
{
  "version": 1,
  "appearance": {"any": 1, "full": 2, "full_minutes": 60},
  "goal": {"GK": 10, "DEF": 6, "MID": 5, "FWD": 4},
  "assist": 3,
  "clean_sheet": {"GK": 4, "DEF": 4, "MID": 1, "FWD": 0},
  "saves_per_point": 3,
  "penalty_saved": 5,
  "defensive_actions": {"points": 2, "threshold": {"DEF": 10, "MID": 8, "FWD": 8}},
  "rating_bonus": [[8.5, 3], [8.0, 2], [7.5, 1]],
  "conceded_per_minus": 2,
  "yellow": -1, "red": -3, "own_goal": -2, "penalty_missed": -2,
  "fixture_factor": {"k": 0.10, "elo_scale": 200, "min": 0.90, "max": 1.10},
  "total_multiplier": {"min": 0.80, "max": 1.35},
  "second_fixture_weight": 0.5,
  "captain": 2, "triple_captain": 3, "spotlight": 2, "hit": 4,
  "disabled_metrics": {}
}
$json$, true);

-- Invented clubs and players: 20 clubs in 10 leagues, 15 players each (2 GK, 5 DEF, 5 MID, 3 FWD).
insert into clubs (provider_id, league_id, name, short_name)
select -n, ((n - 1) / 2) * 3 + 1, 'Demo Club ' || n, 'D' || lpad(n::text, 2, '0')
from generate_series(1, 20) n;

insert into players (provider_id, club_id, name, search_name, position, initial_price, current_price, avatar_seed)
select -(c.id * 100 + s), c.id, 'Player ' || c.id || '-' || s, 'player ' || c.id || '-' || s,
       case when s <= 2 then 'GK' when s <= 7 then 'DEF' when s <= 12 then 'MID' else 'FWD' end,
       p.price, p.price, c.id * 100 + s
from clubs c
cross join generate_series(1, 15) s
cross join lateral (select 4.0 + ((c.id * 7 + s * 3) % 50) / 10.0 as price) p;

-- Nine regional packs that cover all 30 leagues.
insert into pack_types (id, code, name, sort_order) values
  (1, 'south_america', 'South America', 1), (2, 'nordic', 'Nordic', 2),
  (3, 'africa_gulf', 'Africa and Gulf', 3), (4, 'asia_pacific', 'Asia Pacific', 4),
  (5, 'north_america', 'North America', 5), (6, 'europe_big_five', 'Europe big five', 6),
  (7, 'central_europe', 'Central Europe', 7), (8, 'atlantic_europe', 'Atlantic Europe', 8),
  (9, 'aegean', 'Aegean', 9);
insert into pack_type_leagues (pack_type_id, league_id)
select x.pack, l.id from (values
  (1, '{BRA1,ARG1,COL1}'::text[]), (2, '{SWE1,NOR1,DEN1}'), (3, '{EGY1,RSA1,KSA1}'),
  (4, '{JPN1,KOR1,AUS1}'), (5, '{USA1,MEX1}'), (6, '{ENG1,ESP1,ITA1,GER1,FRA1}'),
  (7, '{GER2,POL1,AUT1,SUI1}'), (8, '{POR1,NED1,BEL1,SCO1,ENG2}'), (9, '{TUR1,GRE1}')
) x(pack, codes) join leagues l on l.code = any(x.codes);
