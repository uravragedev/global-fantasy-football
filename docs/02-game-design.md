# 2. Game Design Specification

This document is the single source of truth for rules. The engine (`packages/engine`, D6), the schema (D4) and the UI copy (D5) must match it.

## 2.1 Squad rules

| Rule | Value |
|---|---|
| Squad | 15 players: 2 GK and any 13 outfield players |
| Budget | 100.0M, fixed for everyone |
| Club limit | Max 3 players per real-world club |
| League limit | None. A limit would force diversity instead of rewarding it |
| Formations | Goalkeeper plus 10 outfield starters. Each line (DEF, MID, FWD) has 1 to 5 |
| Bench | Slot 12 = GK; slots 13–15 = outfield, in substitution order |
| Squads per user | One per season, used in every league |

**Why the mix is free:** it gives more room for tactics and stays balanced. In a simulation the best free-mix squad scored 0.07% more than the best 2-5-5-3 squad, and nine shapes came within about 5% of the best (invented player data; repeat with real data in sprint 5).

**Edit squad:** the Team screen has an Edit squad mode with five places in every line. The user can change several players and positions, then saves once. Each new player costs one transfer. The rules are checked when saving, not at each step.

**Auto-substitution** (runs once, when the gameweek is finalised)
1. Take starters with 0 minutes, in slot order.
2. A goalkeeper can only be replaced by the bench goalkeeper.
3. For an outfield player, take the first unused bench player by slot who played ≥ 1 minute and leaves a valid formation.
4. If nobody fits, the slot scores 0.

**Captaincy**
- Captain scores ×2. If he plays 0 minutes, the vice-captain gets ×2. If both blank, nobody does.

## 2.2 Transfers, locks and chips

### Rolling lock

Global football has no quiet hour, so one weekly deadline would always fall during somebody's match. Each player locks separately.

- A player **locks at the kickoff of his club's first fixture in the gameweek**, and unlocks when the next gameweek opens.
- A locked player cannot be transferred in or out, moved between pitch and bench, or made captain. A locked captain cannot be changed.
- Chips other than the wildcard must be played before any starter locks.
- Rivals see only locked picks. Unlocked picks appear as "Not locked yet".
- **Side benefit:** prices change only between gameweeks, and a player who has already scored is locked, so nobody can buy after seeing the goals.

### Transfers

| Rule | Value |
|---|---|
| Free transfers | +2 per gameweek, bank up to 5 |
| Extra transfers | −4 points each |
| Selling price | Purchase price + 50% of profit, rounded down to 0.1M. Losses are taken in full. Card players: see 2.12 |
| First gameweek | Unlimited changes to unlocked players |
| Joining mid-week | Any player can be picked. Players already locked score from the next gameweek |
| Relief transfers | When a league goes dormant (2.3), one per affected player, max 3 held; usable only on dormant-league players |

Two free transfers, not one, because a 30-league squad meets more breaks and postponements than a one-league squad.

### Chips (one per gameweek)

| Chip | Effect | Uses per season |
|---|---|---|
| Wildcard | Unlimited free transfers this gameweek; refunds hits already taken in it | 2: one in GW1–21, one from GW22 |
| Triple Captain | Captain ×3 | 1 |
| Bench Boost | All 15 players score; no auto-subs | 1 |
| Spotlight | One starter from a tier C, D or E league scores ×2. He cannot be captain | 1 |

Spotlight exists to serve the discovery goal: it gives every user one reason to research a smaller league.

## 2.3 Gameweeks and season lifecycle

### Gameweek window

- **Monday 10:00 UTC to the next Monday 10:00 UTC.** The 10:00 boundary keeps late Sunday matches in the Americas (up to about 05:00 UTC Monday) in the correct week.
- A fixture belongs to the window containing its **current scheduled kickoff**.
- Only domestic league matches count. No cups or continental matches in season 1.

| Time (UTC) | Event |
|---|---|
| Mon 10:00 | Window closes; market closes |
| Mon 10:00–10:20 | Analytics, new prices, rollover, snapshots. Hard limit 60 minutes |
| ~Mon 10:20 | Next gameweek opens with new prices |
| Tue 10:00 | Previous gameweek **finalised**: auto-subs, H2H results, rankings |
| After Tue 10:00 | Stat corrections no longer change points, except proven scoring bugs |

### Fixture count per player

| Fixtures in window | Rule |
|---|---|
| 0 | Scores 0, counts as 0 minutes, can be auto-subbed. Badge: "No match" |
| 1 | Scores in full |
| 2 | Best score 100%, second-best 50% |
| 3+ | As above; the rest are ignored |

The 50% rule stops congested calendars from beating every other strategy, but a double week is still worth having.

### Disrupted matches

| Case | Handling |
|---|---|
| Postponed before kickoff | Leaves the gameweek. Its players unlock unless they have another started fixture |
| Rescheduled | Counts in the window of the new date |
| Abandoned, replayed later | Points from the abandoned match are removed; the replay counts in its own window |
| Abandoned, result stands | Stats stand |
| Awarded win (3–0 by decision) | No player points |

### Season definition

- **Season 1:** GW1 opens **Monday 9 August 2027, 10:00 UTC**. GW43 would close Monday 5 June 2028.
- Each league has one **bound season**: the competition season that is running or about to start at GW1.
- **The global season ends at the close of the gameweek in which the last bound season finishes.**
- **Long stop: 3 July 2028.** A league still unfinished then is treated as finished. Reason: one suspended competition must not hold every user's season open.

| League type | Examples | Bound season | Ends about |
|---|---|---|---|
| Autumn–spring | Europe, MLS, Liga MX, J1, Saudi Arabia, Egypt, South Africa, Australia | 2027/28 | April–June 2028 |
| Calendar year | Brazil, Argentina, Colombia, Sweden, Norway, South Korea | 2027 | November–December 2027 |

- MLS fits the first group because it [moves to a summer-to-spring calendar in July 2027](https://www.mlssoccer.com/2027sprintseason/faq).
- Assumption: other dates follow recent calendars. The ingestion job reads the real dates; never hard-code them.

### Leagues that finish early

**Continuation rule:** every match in a covered league scores while the global season is open, even if it belongs to that league's *next* season. When Brazil's 2027 season ends in December, its players pause, then score again when the 2028 season starts. Only bound seasons decide when the global season ends.

| League state | Trigger | Effects |
|---|---|---|
| `active` | Next match within 21 days | Normal |
| `break` | No match for more than 21 days, resume date known | Badge with return date; price frozen; relief transfers granted |
| `ended` | No further match before the expected season end | Badge "Season over"; price frozen; relief transfers granted |

- Users are told 4 gameweeks before any break or end.
- **Fairness:** price freezes protect squad value, relief transfers avoid forced −4 hits, and every manager sees the same calendar from GW1.
- **Strategy:** planning around breaks is a real skill. The fixture ticker shows 6 gameweeks so casual users can see them coming.

### Rollover to a new season

1. Season closes, final standings freeze, rewards are granted within 24 hours.
2. Squads, points and private leagues are archived as read-only. Cosmetics, watchlists and profiles carry over.
3. Prices reset with the initial-price model (2.10). Everyone returns to 100M.
4. Private leagues get a one-tap "Run it back" that re-invites the same members.
5. Off-season minimum is 3 weeks: promotion and relegation, multiplier refresh, new price run.

## 2.4 Scoring table

| Action | GK | DEF | MID | FWD | Multiplier |
|---|---|---|---|---|---|
| 1–59 minutes | 1 | 1 | 1 | 1 | none |
| 60+ minutes | 2 | 2 | 2 | 2 | none |
| Goal | 10 | 6 | 5 | 4 | attack |
| Assist | 3 | 3 | 3 | 3 | attack |
| Clean sheet (60+ min, none conceded while on the pitch) | 4 | 4 | 1 | 0 | defence |
| Every 3 saves | 1 | – | – | – | defence |
| Penalty saved | 5 | – | – | – | defence |
| Defensive actions* | – | 2 at 10+ | 2 at 8+ | 2 at 8+ | defence |
| Rating 7.5–7.9 / 8.0–8.4 / 8.5+ | 1 / 2 / 3 | 1 / 2 / 3 | 1 / 2 / 3 | 1 / 2 / 3 | none |
| Every 2 goals conceded while on the pitch | −1 | −1 | 0 | 0 | none |
| Yellow card | −1 | −1 | −1 | −1 | none |
| Red card (including second yellow) | −3 | −3 | −3 | −3 | none |
| Own goal | −2 | −2 | −2 | −2 | none |
| Penalty missed | −2 | −2 | −2 | −2 | none |

*Defensive actions = tackles + interceptions + clearances + shots blocked.

- **Why minutes, ratings and negatives have no multiplier:** they are already comparable between leagues. Multiplying them would pay users for playing time.
- **Missing rating:** 0 bonus, shown as "No rating". Never estimate it.
- **Missing defensive data:** if a league's feed lacks tackles or interceptions, disable that bonus for the whole league in config. Do not score a partial count.

**Order of calculation (rounding matters)**

```text
fixture_factor = round2(clamp(1 + 0.10 * (opponent_elo - own_elo) / 200, 0.90, 1.10))
A = clamp(round2(attack_mult  * fixture_factor), 0.80, 1.35)
D = clamp(round2(defence_mult * fixture_factor), 0.80, 1.35)
points = round1(appearance + rating_bonus + negatives + attack_base * A + defence_base * D)
```

`round1` and `round2` round half up. Points keep one decimal so a small multiplier is never lost to rounding.

## 2.5 League multiplier

### What it corrects

Goals are shared out inside each league, so a top scorer in South Africa already earns similar raw points to one in England. A large "small league bonus" would therefore be unfair in the other direction. Smaller leagues lose out for two specific reasons:

1. **Scoring climate.** Some leagues average 2.0 goals a match, others 3.2. Attackers in low-scoring leagues and defenders in high-scoring ones are disadvantaged.
2. **Attention.** Users pick names they know.

The multiplier corrects the first with data and nudges the second with a small, published boost.

### Formula

```text
climate_attack  = sqrt(2.70 / goals_per_match)
climate_defence = sqrt(exp(-2.70/2) / exp(-goals_per_match/2))
attack_mult     = clamp(round2(climate_attack  * tier_boost), 0.85, 1.30)
defence_mult    = clamp(round2(climate_defence * tier_boost), 0.85, 1.30)
```

- The square root corrects half of the climate difference, so one unusual season does not swing scores.
- Clean-sheet rate is approximated as `exp(-goals_per_match / 2)`. Use the league's observed three-season rate once it is ingested.

| Tier | Strength | Boost |
|---|---|---|
| A | 85+ | 1.00 |
| B | 78–84.9 | 1.02 |
| C | 74–77.9 | 1.04 |
| D | 70–73.9 | 1.06 |
| E | below 70 | 1.08 |

### Launch leagues (seed values)

| Code | League | Strength | Tier | Goals/match | Clean sheets | Boost | Attack | Defence | Provider xG |
|---|---|---|---|---|---|---|---|---|---|
| ENG1 | Premier League | 92.6 | A | 2.9 | 23% | 1.00 | 0.96 | 1.05 | yes |
| ESP1 | La Liga | 87.0 | A | 2.6 | 27% | 1.00 | 1.02 | 0.98 | yes |
| ITA1 | Serie A (Italy) | 87.0 | A | 2.6 | 27% | 1.00 | 1.02 | 0.98 | yes |
| GER1 | Bundesliga | 86.3 | A | 3.2 | 20% | 1.00 | 0.92 | 1.13 | yes |
| FRA1 | Ligue 1 | 85.5 | A | 2.9 | 23% | 1.00 | 0.96 | 1.05 | yes |
| POR1 | Liga Portugal | 79.8 | B | 2.6 | 27% | 1.02 | 1.04 | 0.99 | yes |
| ENG2 | Championship | 79.5 | B | 2.5 | 29% | 1.02 | 1.06 | 0.97 | yes |
| BRA1 | Serie A (Brazil) | 79.4 | B | 2.5 | 29% | 1.02 | 1.06 | 0.97 | yes |
| BEL1 | Pro League (Belgium) | 79.0 | B | 2.7 | 26% | 1.02 | 1.02 | 1.02 | yes |
| NED1 | Eredivisie | 78.8 | B | 3.1 | 21% | 1.02 | 0.95 | 1.13 | yes |
| ARG1 | Liga Profesional | 78.6 | B | 2.0 | 37% | 1.02 | 1.19 | 0.86 | yes |
| USA1 | MLS | 78.5 | B | 3.0 | 22% | 1.02 | 0.97 | 1.10 | yes |
| MEX1 | Liga MX | 78.5 | B | 2.7 | 26% | 1.02 | 1.02 | 1.02 | yes |
| DEN1 | Superliga | 77.0 | C | 2.9 | 23% | 1.04 | 1.00 | 1.09 | yes |
| JPN1 | J1 League | 77.0 | C | 2.5 | 29% | 1.04 | 1.08 | 0.99 | yes |
| GER2 | 2. Bundesliga | 76.5 | C | 3.0 | 22% | 1.04 | 0.99 | 1.12 | yes |
| TUR1 | Super Lig | 76.0 | C | 2.8 | 25% | 1.04 | 1.02 | 1.07 | yes |
| POL1 | Ekstraklasa | 76.0 | C | 2.7 | 26% | 1.04 | 1.04 | 1.04 | yes |
| SUI1 | Super League (Switzerland) | 75.5 | C | 3.1 | 21% | 1.04 | 0.97 | 1.15 | yes |
| AUT1 | Bundesliga (Austria) | 75.0 | C | 2.9 | 23% | 1.04 | 1.00 | 1.09 | yes |
| SWE1 | Allsvenskan | 75.0 | C | 2.8 | 25% | 1.04 | 1.02 | 1.07 | yes |
| NOR1 | Eliteserien | 75.0 | C | 3.1 | 21% | 1.04 | 0.97 | 1.15 | yes |
| GRE1 | Super League (Greece) | 74.5 | C | 2.5 | 29% | 1.04 | 1.08 | 0.99 | yes |
| SCO1 | Premiership (Scotland) | 74.0 | C | 2.7 | 26% | 1.04 | 1.04 | 1.04 | yes |
| KOR1 | K League 1 | 73.5 | D | 2.5 | 29% | 1.06 | 1.10 | 1.01 | no |
| KSA1 | Saudi Pro League | 73.0 | D | 2.9 | 23% | 1.06 | 1.02 | 1.11 | yes |
| COL1 | Primera A | 72.5 | D | 2.2 | 33% | 1.06 | 1.17 | 0.94 | no |
| AUS1 | A-League Men | 70.0 | D | 3.1 | 21% | 1.06 | 0.99 | 1.17 | yes |
| EGY1 | Egyptian Premier League | 69.0 | E | 2.1 | 35% | 1.08 | 1.22 | 0.93 | no |
| RSA1 | Premiership (South Africa) | 66.0 | E | 2.0 | 37% | 1.08 | 1.25 | 0.91 | no |
- **Sourced strength values:** ENG1, ESP1, ITA1, GER1, FRA1, POR1, BRA1, NED1, ARG1, USA1 and MEX1 use [Opta's June 2025 league averages](https://theanalyst.com/articles/strongest-leagues-in-the-world-opta-power-rankings-june-2025).
- **Assumption:** every other strength value, and every goals-per-match value, is an estimate for tuning. The `compute_league_factors` job must replace goals per match with real three-season averages before launch.
- **Do not ship Opta's numbers.** They are proprietary. Before launch, replace strength with your own club Elo averages, calculated from results you already ingest.
- xG coverage is from [Sportmonks' coverage list](https://docs.sportmonks.com/v3/tutorials-and-guides/tutorials/expected/coverage), read December 2026. Four launch leagues are not on it.

### Balance test

A simulation of 14,470 players used the same talent spread in every league. It found the best possible 100M squad across 20 random player pools.

| Boost A→E | Players from A / B / C / D / E in the best squad | Verdict |
|---|---|---|
| None (1.00 for all) | 3.0 / 5.0 / 4.6 / 1.8 / 0.6 | Fair already |
| **1.00 → 1.08 (chosen)** | **2.4 / 4.6 / 5.0 / 2.3 / 0.6** | Small nudge, all tiers viable |
| 1.00 → 1.12 | 2.3 / 4.8 / 4.8 / 2.1 / 1.0 | Usable upper limit |
| 1.00 → 1.40 | 1.5 / 3.3 / 5.7 / 2.5 / 1.9 | Top leagues lose half their places |

- For scale, tiers A–E hold 18% / 33% / 31% / 12% / 6% of players.
- Limit of this test: real talent spread differs by league. Re-run it on one full season of ingested data before locking values (D7, sprint 5).

### Exploit risks and safeguards

| Risk | Safeguard |
|---|---|
| Stacking the dominant club in a weak league | `fixture_factor` cuts returns by up to 10% for heavy favourites; max 3 per club; price follows expected points |
| Multiplier set too high | Hard clamps 0.85–1.30 per league, 0.80–1.35 after fixture factor. The database also rejects league values outside 0.80–1.35 |
| Fringe leagues with unreliable data | A league needs ≥ 95% complete lineups and minutes over 4 weeks to stay enabled |
| Suspicious matches in small leagues | Points for a match under official investigation are held until the gameweek is finalised |
| Mid-season tuning feels unfair | Changes apply only from a **future** gameweek, are announced 7 days ahead, max ±0.03 per change, max 2 changes per season |

**Tuning without an app release:** values live in `leagues` and `scoring_configs`. The app reads them from the CDN catalogue, and each points row stores its `config_version`, so past weeks never change.

## 2.6 Scoring config

Stored in `scoring_configs.config`. The engine takes this object as input and contains no hard-coded values.

- `disabled_metrics` maps a league code to the lines its data cannot support, for example `{"COL1": ["defensive_actions"]}`.
- `second_fixture_weight`, `captain`, `triple_captain`, `spotlight` and `hit` are applied in SQL, which reads them from the same config (`scoring_rules` in D4).

```json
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
```

## 2.7 Worked examples

All results below were computed with the formula in 2.4.

| # | Player and match | Attack base × A | Defence base × D | Other | **Points** |
|---|---|---|---|---|---|
| 1 | **FWD, Premier League.** 90 min, 1 goal, 1 assist, rating 8.3. Elo 1950 v 1800 (factor 0.93) | 7 × 0.89 = 6.23 | 0 | 2 + 2 | **10.2** |
| 2 | **MID, Egypt.** 88 min, 1 goal, 1 assist, clean sheet, rating 8.4. Elo 1450 v 1500 (1.03) | 8 × 1.26 = 10.08 | 1 × 0.96 = 0.96 | 2 + 2 | **15.0** |
| 3 | **DEF, Colombia.** 90 min, assist, clean sheet, 12 defensive actions, rating 7.8, yellow. Elo 1500 v 1520 (1.01) | 3 × 1.18 = 3.54 | 6 × 0.95 = 5.70 | 2 + 1 − 1 | **11.2** |
| 4 | **GK, Norway.** 90 min, 1 conceded, 7 saves, penalty saved, rating 8.0. Elo 1520 v 1600 (1.04) | 0 | 7 × 1.20 = 8.40 | 2 + 2 | **12.4** |
| 5 | **FWD, South Africa, dominant club.** 75 min, 2 goals, penalty missed, rating 8.6. Elo 1650 v 1430 (0.90) | 8 × 1.13 = 9.04 | 0 | 2 + 3 − 2 | **12.0** |
| 6 | **DEF, Premier League.** 90 min, 3 conceded, 9 defensive actions, rating 6.2, yellow. Elo 1800 v 1950 (1.08) | 0 | 0 | 2 − 1 − 1 | **0.0** |

**Same performance, different leagues** (FWD, 90 min, 1 goal, 1 assist, rating 8.3, equal opponents)

| Germany | England | Norway | Japan | Argentina | Egypt | South Africa |
|---|---|---|---|---|---|---|
| 10.4 | 10.7 | 10.8 | 11.6 | 12.3 | 12.5 | 12.8 |

The gap from England to Egypt is 1.8 points. That can decide a close pick, but does not outweigh one extra goal (+4.9 in Egypt). In example 5, the dominant-club factor removes 0.96 points.

**Double gameweek:** 8.0 and 5.0 score 8.0 + 2.5 = **10.5**. As captain: **21.0**.

### Golden test vectors

The engine test suite must reproduce these exactly.

```json
[
 {"id":"g1","in":{"position":"FWD","league":"ENG1","own_elo":1950,"opp_elo":1800,"minutes":90,"goals":1,"assists":1,"rating":8.3},"points":10.2},
 {"id":"g2","in":{"position":"MID","league":"EGY1","own_elo":1450,"opp_elo":1500,"minutes":88,"goals":1,"assists":1,"conceded":0,"rating":8.4},"points":15.0},
 {"id":"g3","in":{"position":"DEF","league":"COL1","own_elo":1500,"opp_elo":1520,"minutes":90,"assists":1,"conceded":0,"defensive_actions":12,"rating":7.8,"yellow":1},"points":11.2},
 {"id":"g4","in":{"position":"GK","league":"NOR1","own_elo":1520,"opp_elo":1600,"minutes":90,"conceded":1,"saves":7,"penalties_saved":1,"rating":8.0},"points":12.4},
 {"id":"g5","in":{"position":"FWD","league":"RSA1","own_elo":1650,"opp_elo":1430,"minutes":75,"goals":2,"penalties_missed":1,"rating":8.6},"points":12.0},
 {"id":"g6","in":{"position":"DEF","league":"ENG1","own_elo":1800,"opp_elo":1950,"minutes":90,"conceded":3,"defensive_actions":9,"rating":6.2,"yellow":1},"points":0.0},
 {"id":"g7","in":{"position":"MID","league":"KOR1","own_elo":1500,"opp_elo":1500,"minutes":25,"conceded":0,"rating":null},"points":1.0}
]
```

## 2.8 Estimated metrics (xG and xA)

The provider has no xA for any league, and no xG for Colombia, South Korea, Egypt and South Africa. Pricing and percentiles need one consistent series, so two estimates are always stored next to the provider value.

```text
xg_est = provider xG when present, otherwise
         0.27 * shots_on_target + 0.05 * (shots - shots_on_target)
xa_est = 0.09 * key_passes + 0.25 * big_chances_created
```

- Assumption: these weights are starting values. In sprint 5, fit them by regression on the 26 leagues with real xG, then check that league totals match actual goals within 5%.
- The UI labels them **"est."** everywhere. Never show an estimate as provider data.
- Estimates feed prices and percentiles. They **never** feed fantasy points.

## 2.9 Player analytics

### Radar axes

Each axis is the mean percentile of its metrics, per 90 minutes, against players of the same position.

| Axis | Outfield metrics | Goalkeeper version |
|---|---|---|
| Finishing | goals, `xg_est`, shots on target | Shot stopping: saves, save % |
| Creation | assists, `xa_est`, key passes | Penalty record: penalties saved |
| Progression | dribbles won, long balls won, through balls won | Distribution: accurate passes, long balls won |
| Defending | tackles, interceptions, clearances, shots blocked | Goals conceded per 90 (inverted) |
| Duels | duel win %, aerials won | Aerials won |
| Reliability | minutes share, mean rating, rating spread (inverted) | Same |

### Roles

Derived from the player's most common `formation_slot`: `GK`, `CB`, `FB`, `DM`, `CM`, `AM`, `W`, `ST`. Percentiles compare within the role when it has ≥ 30 qualified players in scope, otherwise within the position.

### API data versus calculated data

| Shown to the user | From the API | Calculated by us |
|---|---|---|
| Goals, assists, minutes, cards, rating | ✓ | |
| Shots, key passes, dribbles, tackles, interceptions, clearances, duels | ✓ | |
| xG | ✓ in 26 leagues | `xg_est` in 4 leagues |
| xA | Not offered | `xa_est` |
| Progressive carries | **Not offered** | Replaced by the Progression axis |
| Heat map | **Not offered** | Replaced by a position map: share of starts per formation slot |
| Percentiles, radar, form, value score | | ✓ |
| Fixture difficulty (1–5) | | ✓ from club Elo |
| Price history, ownership trend | | ✓ |

This is based on [Sportmonks' player statistic types](https://docs.sportmonks.com/v3/definitions/types/statistics/player-statistics). Do not add a progressive-carries or heat-map widget until a provider supplies real data.

### Rules

- **Minimum sample:** 450 minutes for percentiles. Below that, show raw numbers and "Not enough minutes yet".
- **Global percentiles** scale attack metrics by `climate_attack` and clean-sheet metrics by `climate_defence`. They exclude `tier_boost`, because a game bonus is not evidence of quality.
- **Fixture difficulty:** expected result `e = 1 / (1 + 10^((opp_elo - own_elo - home_adv)/400))` with `home_adv` = +60 at home, −60 away. Difficulty 1 when e ≥ 0.70; 2 ≥ 0.57; 3 ≥ 0.43; 4 ≥ 0.30; otherwise 5.
- **Elo update:** K = 20, seeded by league strength, updated after each finished match.

### How analytics feed prices

`player_analytics.per90` supplies the underlying component in 2.10 (`xg_est`, `xa_est`, shots, defensive actions, minutes share). Radar and percentiles are display only, so redesigning a chart can never move a price.

## 2.10 Dynamic pricing

### Expected points

Prices are built from expected points per gameweek (`xfp`), calculated with the same table and multipliers as real scoring. That is what makes prices comparable across leagues.

```text
function xfp(player, per90, minutes_share):
  # Shrink small samples toward the position mean in the same league
  w = minutes_sample / (minutes_sample + 900)
  r = w * per90 + (1 - w) * league_position_mean

  attack  = (r.xg_est * goal_pts[pos] + r.xa_est * 3) * attack_mult
  defence = (P(clean_sheet) * cs_pts[pos] + P(def_actions_bonus) * 2 + r.saves / 3) * defence_mult
  other   = 2 + r.rating_bonus - r.cards - (GK/DEF: expected goals conceded / 2)
  return minutes_share * (attack + defence + other)
```

### Initial price (15,000 players)

```text
for each position pos:
  pool  = players in pos, all leagues
  p     = percentile_rank(xfp, pool)          # 0..1
  price = 4.0 + 1.5 * p + K[pos] * p^14
  K     = { GK: 1.5, DEF: 4.5, MID: 8.5, FWD: 9.0 }
  price = round(clamp(price, 4.0, 15.0), 1)
```

- Top prices: GK 7.0, DEF 10.0, MID 14.0, FWD 14.5.
- Ranking within the **global** position pool, not per league, is what makes prices fair. The fifth-best striker in Colombia costs the same as any striker with equal expected points.
- `xfp` uses the last 12 months, weighted 70% to the last 6.
- **New signings and teenagers with little data** start at the shrunken value, usually 4.0–4.8M. This is intended: finding them early is the reward.
- Simulated distribution: median 4.8M, 90th percentile 6.6M, 99th percentile 12.2M; 367 players at 10M or more.

### Weekly update

```text
CONFIG = { alpha: 0.12, beta: 0.10, max_step: 0.3, floor: 4.0, ceiling: 15.0,
           demand_scale: 0.25, min_owner_base: 0.005 }

for each player in an 'active' league:
  blended = 0.50 * xfp(last 8 fixtures)           # underlying: xG, xA, shots, defending
          + 0.30 * mean_actual_points(last 5)     # form
          + 0.20 * xfp_at_season_start            # prior
  fair    = price_curve(percentile_rank(blended, position pool))

  net     = ownership_now - ownership_last_week   # share of eligible squads, 0..1
  demand  = tanh( net / max(ownership_last_week, min_owner_base) / demand_scale )

  delta   = clamp( alpha * (fair - price) + beta * demand, -max_step, +max_step )
  price   = clamp( round(price + round(delta, 1), 1), floor, ceiling )

players in 'break' or 'ended' leagues: delta = 0, and they leave the percentile pool
```

| Example | Price | Fair | Ownership | Value part | Demand part | Result |
|---|---|---|---|---|---|---|
| Wonderkid breaking out | 5.2 | 7.9 | 2.1% → 3.4% | +0.324 | +0.099 | capped +0.3 → **5.5** |
| Star cooling off | 13.8 | 13.1 | 38% → 35% | −0.084 | −0.031 | −0.1 → **13.7** |
| Unnoticed, steady | 4.6 | 4.9 | 0.3% → 0.3% | +0.036 | 0 | 0.0 → **4.6** |
| Poor run, being sold | 9.4 | 8.2 | 12% → 9% | −0.144 | −0.076 | −0.2 → **9.2** |

A breakout from 4.5M to 9.0M takes at least 15 gameweeks. Early finders are rewarded for months.

### Keeping 100M meaningful

| Check | Simulated result (43 gameweeks, 5 runs) | Alarm |
|---|---|---|
| Average market value of a typical 100M squad | 107M at season end | > 112M |
| Best 15 players by position | 170M at start, 177M at end | < 150M |
| Share of that dream team's points a 100M squad can reach | 65% | > 80% |
| Players whose price moves each week | 13% | > 30% |
| Mean price of all players | 5.2M, unchanged | ± 5% |

Percentile-based fair values are the main anti-inflation tool: if everyone improves, ranks do not change, so prices do not rise together. The 50% sell rule cuts spendable gains further. If an alarm fires, lower `beta` first.

### Anti-manipulation

- Only **eligible squads** count toward ownership: account older than 7 days, verified email or Apple/Google sign-in, active in the last 4 gameweeks, not flagged.
- Demand can move a price by at most 0.10M a week, a third of the cap.
- `min_owner_base` stops a handful of buyers from moving an unknown player.
- `beta` = 0 until there are 1,000 eligible squads, then rises to 0.10 over 4 gameweeks.
- One run per week at an unpublished evaluation minute within the maintenance window.
- Job output is checked before publishing: if more than 30% of prices move, or any moves by more than 0.3M, the job stops and keeps last week's prices.

## 2.11 Leagues and rewards

### Private head-to-head

- 2–20 members, joined by link or 8-character code. The owner presses Start; the league is then closed.
- Round-robin, repeated until the season ends, home and away swapped each cycle.
- With an odd number, the spare squad plays the **league average** that week. Nobody gets a free win or an idle week.
- Win 3, draw 1. Tiebreakers in D4 4.6.
- Social: 12 preset reactions ("Great pick", "Robbed", "Who is he?"). No free text in MVP.

### Global leagues at launch

| League | Counts points from | Length | Rewards |
|---|---|---|---|
| World League | Whole squad | Season | Top 1 Legendary; top 1% Epic; top 25% Rare |
| Underdog League | Your tier C–E players | Season | Same |
| Americas Cup | Your CONMEBOL and CONCACAF players | Season | Same |
| Asia–Africa Cup | Your AFC and CAF players | Season | Same |
| Europe Cup | Your UEFA players | Season | Same |
| Monthly Sprint | Whole squad | 4 gameweeks | Top 5% Epic badge, dated |

- Themed leagues score a **filtered view of the squad users already have**, so nobody manages a second team.
- Ties at a reward boundary all receive the reward.

### Cosmetics

| Type | MVP count | Notes |
|---|---|---|
| Frames | 10 | Around avatar and squad card |
| Badges | 8 | Shown on profile |
| Banners | 6 | Profile header |
| Titles | 6 | Text under username |
| Pitches | 4 | Lineup background |
| Kits | 4 | Generic shirt pattern on all your player cards |
| Celebrations | 2 | Plays when your player scores |

- **Split:** 6 starter, 16 earned, 18 shop.
- Cosmetics are never random. No trading, no resale, no expiry on owned items.

## 2.12 Coins and packs

Coins are **earned by playing and are never sold**. Packs and cards are not sold either, so no payment can affect gameplay.

### Earning coins

```text
gameweek_coins = round((50 + 100 * share_of_managers_beaten) * coin_rate)
```

| Source | Coins |
|---|---|
| New squad | 100, enough for one pack |
| Gameweek finalised | 50 to 150, by the formula above |
| Head-to-head win | 20, once a gameweek however many leagues the user is in |

- `coin_rate` is 1.0. It is the one number to change if coins feel too slow or too fast.
- An average manager earns about 105 coins a gameweek, or about one pack.
- Coins are paid once, after the gameweek is final. Later corrections do not take them back.

### Packs

- **100 coins for 3 player cards.** At most 3 packs a gameweek.
- Nine regional packs cover all 30 leagues. Three are open each gameweek, in a fixed order, so each returns every third gameweek.

| Pack | Leagues |
|---|---|
| South America | BRA1, ARG1, COL1 |
| Nordic | SWE1, NOR1, DEN1 |
| Africa and Gulf | EGY1, RSA1, KSA1 |
| Asia Pacific | JPN1, KOR1, AUS1 |
| North America | USA1, MEX1 |
| Europe big five | ENG1, ESP1, ITA1, GER1, FRA1 |
| Central Europe | GER2, POL1, AUT1, SUI1 |
| Atlantic Europe | POR1, NED1, BEL1, SCO1, ENG2 |
| Aegean | TUR1, GRE1 |

- **Who is inside:** the 60% most expensive players of the region who can be picked. Leagues in a break are left out. Price follows expected points, so this is the most wanted group.

| Rarity | Chance per card | Place in the pool | Discount |
|---|---|---|---|
| Common | 60% | The rest | 5% |
| Rare | 27% | Next 30% | 8% |
| Epic | 10% | Next 17% | 11% |
| Legendary | 3% | Top 8% | 15% |

- **Guarantee:** after five packs without an Epic or better, the sixth contains one.
- **No duplicates:** a card is never for a player the user owns or already holds. If nobody is left in a rarity, the user gets 15, 30, 80 or 200 coins instead.
- The app shows the chances and every player in a pack before it is opened. They are the same for everyone.

### Cards

- A card lets the user sign that player below his market price. He still needs to fit the budget and costs a normal transfer.
- At most 3 card players in a squad at once.
- **No profit from the discount:** a card player sells for what he cost, plus half of any rise and minus any fall in his market price since that day.
- Coins and unused cards last for the season and reset with the squads.

All numbers live in `app_config.packs`, so they can change without an app release.

## 2.13 Invariants (assert in tests)

1. No squad ever has more than 3 players from one club **at the moment of a transfer**. Real-world moves may break it later; the squad stays legal until the next transfer.
2. `bank >= 0` always.
3. Re-running any scoring job on unchanged input changes nothing.
4. A squad's `total_points` equals the sum of its `squad_gameweeks.points`.
5. No price leaves 4.0–15.0 or moves more than 0.3 in a week.
6. A finalised gameweek changes only through an audited manual job.
7. A squad's `coins` equal the sum of its `coin_transactions`, and never go below 0.
8. No squad has more than 3 card players after a save.

## 2.14 Social features

None of these changes points, prices or transfers. Numbers marked **(setting)** live in `app_config`, so they can change without an app release.

### Rivalry page

- Counts finalised head-to-head matches between the two users, in every private league and season. Matches against the league average do not count.
- If two friends meet in several leagues in one gameweek, it counts **once**, because the score is the same.
- Shows wins, draws and losses, biggest win, current streak and the last five results.
- Only the two users can see it, and only if they have played each other. If one deletes the account, the record goes too.

### League awards

Given in every private league when the gameweek is final.

| Award | Goes to |
|---|---|
| Best captain | Most points from the captain, after doubling. The vice-captain counts when he took over |
| Worst bench | Most points left on the bench after auto-subs. Bench Boost users are left out |
| Best find | The starter with the most points among players under 5% owned **(setting)** at the start of the gameweek |

- Ties share the award. An award is skipped when the winning value is 0 or less.
- Titles are only for fun: no coins and no cosmetics.
- A corrected gameweek calculates its awards again.

### Theme weeks

- One gameweek in four **(setting)** has an optional challenge. If it falls into an international break, it moves to the first gameweek after. Users join with one tap before their first player locks.
- The score is a filtered view of the squad they already have, like the themed global leagues. **The best five matching starters count**, without captain doubling. So nobody has to rebuild a squad, and one with six matching players has no edge over one with five.
- First themes: under-21s on the first day of the gameweek; no top-5 leagues (ENG1, ESP1, ITA1, GER1, FRA1); under 5% owned; one player per continent.
- Players without a known birth date do not match an age theme.
- The theme is announced 2 gameweeks ahead, so users can plan transfers.
- Reward: the top 5% get a dated badge. No coins.

### Country week

- Countries play during the real men's international breaks, when most clubs rest. The windows come from [FIFA's calendar](https://en.wikipedia.org/wiki/FIFA_International_Match_Calendar) and are entered once a season:

| Break in 2027/28 | Matches | Decided by gameweeks |
|---|---|---|
| 20 September – 5 October 2027 | 4 | 3–6 |
| 8–16 November 2027 | 2 | 12–13 |
| 20–28 March 2028 | 2 | 31–32 |
| 29 May – 6 June 2028 | 2 | 41–42 |

- A country plays as many matches as a real national team does, 10 in this season.
- Hardly any player scores in a break, so **each match is decided by one gameweek before it**. A country's score is the **average** of its squads, so size gives no advantage.
- The matches are set on the Tuesday when the last gameweek before the break is final. Results stay secret and appear one by one: the first on Thursday 18:00 UTC, the last on the final day.
- A squad counts if its owner chose a country and joined or changed the squad in the last 4 gameweeks **(setting)**. Banned users are left out.
- A country needs 20 such squads **(setting)**. The others play together as "Rest of the world", if they are 20 as well.
- Each round a country meets one of similar rank, without repeating an opponent within 4 rounds. That always works from 10 countries on; with fewer, a repeat is sometimes unavoidable. Win 3, draw 1. An odd country plays the average of all countries.
- A user can change country once a season. It counts from the next break on.
- Countries appear by name, without flags. Reward: the season's winning country gets a badge for everyone who counted in at least 5 matches **(setting)**.

### Co-managers

- A squad has one owner and at most one co-manager. Both can change lineup, transfers, chips and packs.
- Only the owner can rename the squad, invite, remove the co-manager and join or leave leagues.
- **One squad per person per season still holds.** Someone who has a squad this season cannot become a co-manager, and a co-manager cannot create one. This stops people from running two squads.
- The owner sends a link for one person, valid 7 days **(setting)**. A removed or leaving co-manager can create his own squad.
- A log shows who made each change. If both edit at once, the second sees "Your team changed on another device", as today.
- The squad is one entry in every league, and counts for the owner's country. Both receive cosmetics it wins.
- If the owner deletes the account, the co-manager becomes the owner. The squad is deleted only when nobody is left.
