# 8. Vibe-Coding Playbook

## 8.0 How to use this

1. Commit the nine documents to `docs/` and the rules in 8.1 to `CLAUDE.md`.
2. Run prompts **in order**, one per session. Start each session clean.
3. Ask for a plan first. Read it. Then let the assistant write code.
4. Check the acceptance criteria yourself. "All tests pass" from the assistant is a claim, not evidence.
5. Commit after each prompt. If a session goes wrong twice, reset to the last commit and split the prompt.

**Read these parts yourself, line by line:** RPCs, the scoring engine, price job, purchase webhook, account deletion. Skim the rest.

## 8.1 AI coding rules (save as `CLAUDE.md`)

```text
PROJECT: [AppName], a global fantasy football app. Flutter app, TypeScript worker and engine, Supabase Postgres.

SOURCES OF TRUTH
- Rules and formulas: docs/02-game-design.md. Tables and RPCs: docs/04-database-and-api.md.
- Screens and tokens: docs/05-ui-ux.md. Structure: docs/06-flutter-structure.md.
- If the code and a document disagree, stop and tell me. Do not pick one silently.

WORKFLOW
- Start with a short plan: files to change, tests to add, open questions. Wait for my OK.
- Make the smallest change that meets the acceptance criteria. No unrelated refactors.
- Finish by running format, analyze and tests. Show me the real output.
- If you could not run something, say so. Never claim a result you did not see.

NO INVENTED THINGS
- Use only packages already in pubspec.yaml or package.json. To add one: name it, say why,
  link its registry page, and wait for approval.
- Do not guess provider fields. Use the recorded payloads in worker/test/fixtures.
- Do not invent table, column or RPC names. If one is missing, propose a migration.
- If you are unsure of an API, check its documentation or the installed source first.

NAMING
- Database: snake_case, plural tables. Dart: UpperCamelCase types, lowerCamelCase members,
  snake_case files. TypeScript: camelCase, PascalCase types.
- Use domain words from the docs: gameweek, squad, lineup, fixture, club, league (real),
  fantasy league (user). Never "team" for a club.

FLUTTER
- Feature-first folders. A feature does not import another feature's data or application layer.
- lib/domain has no Flutter imports. Business rules live there with unit tests.
- Riverpod with code generation. No setState except for purely visual state inside one widget.
- Colours, text styles and spacing come from design_system. No raw hex or magic numbers.
- All user text goes in ARB files. Every screen has loading, empty, error and offline states.
- Time comes from clockProvider. Money is integer tenths of a million.

BACKEND
- Clients never write game tables. Every mutation is an RPC that checks auth.uid().
- Every job is idempotent and records job_runs. Points are recomputed, never incremented.
- The engine is pure: no I/O, no clock, no randomness, config passed in.
- Migrations are additive and never edited after merge.
- Times are UTC. A gameweek runs Monday 10:00 UTC to Monday 10:00 UTC.

TESTING
- New logic needs tests, including failure cases. Never weaken or delete a test to make it pass.
- Bug fix: write the failing test first.

SAFETY
- No secrets in code, logs or the app bundle.
- No club badges, league logos, player photos, real kits or gambling words anywhere.
- No paid item may affect gameplay.
```

## 8.2 Prompts

Every prompt assumes `CLAUDE.md` is loaded.

### Foundation

**P01: Repository scaffold**
```text
CONTEXT: Empty repository with docs/. Read docs/06-flutter-structure.md 6.1-6.3.
TASK: Create the monorepo: Flutter app in app/ (org com.example.appname, iOS and Android only), TypeScript
workspaces packages/engine and worker (Node 22, strict, vitest), and supabase/. Add staging and production
flavours with separate bundle IDs, very_good_analysis lints, and a README with setup commands.
ACCEPTANCE:
- `flutter run --flavor staging -t lib/main_staging.dart` shows a blank themed screen.
- `flutter analyze` and `npm test` pass with one sample test each.
- Env values come from --dart-define-from-file; an example file is committed, real ones are ignored.
TEST: Run both suites. Build a debug APK. Show the output.
```

**P02: Database migrations**
```text
CONTEXT: docs/04-database-and-api.md contains migrations 0001-0009 as SQL blocks.
TASK: Copy each block, unchanged and in order, into supabase/migrations. Add seed.sql: 1 season, 45 gameweeks
from 2027-08-09 10:00 UTC, the 30 leagues from docs/02 2.5 (use temporary negative provider IDs), scoring config
version 1 from docs/02 2.6, and a small fake set of 20 clubs with 15 players each.
ACCEPTANCE:
- `supabase db reset` succeeds from zero.
- Every public table has row-level security enabled.
- No SQL differs from the document. If something fails, stop and tell me.
TEST: Write supabase/tests that query pg_tables for RLS, and check that authenticated cannot update squads.
```

**P03: Domain models and lineup rules**
```text
CONTEXT: docs/06 6.4 and 6.5 give reference Dart that has never been compiled.
TASK: Add the models and rules to lib/domain. Fix any compile problems without changing behaviour. Add
transfer_rules.dart (a preview returning cost, bank after, and problems) that mirrors make_transfers in docs/04,
and applySwap().
ACCEPTANCE:
- lib/domain imports nothing from Flutter.
- Sell price: bought 6.0, now 7.3 -> 6.6. Bought 6.0, now 5.5 -> 5.5.
- Every split of 10 with 1 to 5 in each line is accepted; 3-6-1 and 5-5-0 are rejected.
TEST: Table-driven tests for every SwapProblem and every transfer error code, including relief transfers.
```

**P04: CI and provider coverage check**
```text
CONTEXT: docs/03 3.3 and 3.12. I have a Sportmonks trial token in worker/.env.
TASK: (1) GitHub Actions for pull requests: Flutter and TypeScript format, lint and tests, database reset and tests.
(2) worker/scripts/coverage.ts: for each of the 30 leagues fetch the last 10 finished matches and report the
percentage with complete lineups, minutes, ratings, tackles, clearances and player xG. Save raw payloads for 6 varied
matches to worker/test/fixtures.
ACCEPTANCE:
- CI finishes in under 10 minutes and fails on a lint error.
- The report is a Markdown table with pass or fail per league, using the thresholds in docs/03 3.3.
- Look up league IDs through the API. Do not write them from memory.
TEST: Run the script. Show me the table and any endpoint that returned an error.
```

**P05: Design system**
```text
CONTEXT: docs/05 5.2.
TASK: Build lib/design_system: tokens, light ThemeData (white, blue and green), bundled Barlow fonts, and the components AppButton,
PlayerPitchCard (all 10 states), PlayerRow, PriceTag, StatusBadge, FixtureTicker, PercentileBar, BudgetBar,
EmptyState, SkeletonBlock. Add a gallery screen available in staging only.
ACCEPTANCE:
- No raw colours outside the tokens file.
- Shirts are drawn from two colours and a pattern number. No image assets of real clubs.
- Components work at 360 dp width and at 200% text size.
TEST: Golden tests for every PlayerPitchCard state at 1.0x and 2.0x. A test that checks the contrast ratios in 5.2.
```

**P06: Router and app shell**
```text
CONTEXT: docs/05 5.3 route table.
TASK: Add go_router with a StatefulShellRoute for the five tabs, placeholder screens for all routes, and redirects:
signed out -> /welcome; signed in without a squad -> /squad/new; /join/:code is remembered through sign-up.
ACCEPTANCE:
- Each tab keeps its scroll position and stack.
- A cold start from /join/ABCD1234 while signed out ends in the join flow after onboarding.
- Android back leaves the app only from the first tab.
TEST: Router tests for every redirect combination.
```

**P07: Authentication and profile**
```text
CONTEXT: docs/05 screen 1, docs/03 3.10, profiles table in docs/04.
TASK: Email (one-time code), Apple and Google sign-in with Supabase. Onboarding with 16+ confirmation, username and
country. Insert the profiles row. Sign out. Handle expired sessions.
ACCEPTANCE:
- Without the 16+ box, no account is created and nothing is stored.
- Username rules match the database check; a taken name offers 3 free suggestions.
- Losing network during sign-up gives a retry, not a half-created account.
TEST: Repository tests with mocks for each failure. Give me a manual checklist for both real devices.
```

### Data and engine

**P08: Provider client and reference sync**
```text
CONTEXT: docs/03 3.4. Recorded payloads are in worker/test/fixtures.
TASK: Define a ProviderClient interface and a Sportmonks implementation: token bucket at 2,000 calls an hour per
entity, retry with backoff on 429 and 5xx, zod validation. Build sync_reference and sync_fixtures, including
gameweek assignment, and the job_runs wrapper.
ACCEPTANCE:
- Running a job twice makes no changes the second time.
- A fixture moved to another week gets the new gameweek_id. A postponed fixture has none.
- One malformed record is skipped and logged; the rest are saved.
- No Sportmonks type leaves the provider folder.
TEST: Boundary tests for kickoffs at Monday 09:59 and 10:00 UTC, plus postponed and rescheduled fixtures.
```

**P09: Final match stats**
```text
CONTEXT: player_fixture_stats in docs/04, estimates in docs/02 2.8.
TASK: Build sync_final and the mapper from payload to player_fixture_stats. Calculate goals_conceded_on_pitch from
events and substitution minutes. Hash rows and raise fixtures.stats_version on change. Store raw payloads in R2.
ACCEPTANCE:
- A second yellow becomes red_cards = 1 and yellow_cards = 0.
- A missing rating is null, never 0. xg is null when absent; xg_est and xa_est are always set.
- An unchanged payload writes nothing. A changed assist raises stats_version by exactly 1.
TEST: One test per recorded payload, checked against values I will confirm from the official match report. Include
an own goal, a player substituted before a goal, and stoppage-time events.
```

**P10: Scoring engine**
```text
CONTEXT: docs/02 2.4-2.7. This is the most important code in the product.
TASK: In packages/engine write scoreFixture(stats, league, elo, config) -> {base, points, breakdown}. Pure function.
Follow the calculation and rounding order in 2.4 exactly. Then add the worker job that writes
player_fixture_points and calls refresh_player_gameweek_points.
ACCEPTANCE:
- All 7 golden vectors in docs/02 2.7 match exactly.
- Every number comes from config.
- Breakdown lines plus a rounding line add up to the total.
- Rounding is half-up and safe against floating-point error.
TEST: Golden vectors; property tests (multipliers stay in range, zero minutes score zero, more goals never score less);
a config change changes only the expected line.
```

**P11: Analytics job**
```text
CONTEXT: docs/02 2.8-2.9.
TASK: compute_analytics: club Elo, per-90 values, roles from formation_slot, league and global percentiles, six radar
axes, form, value score, fixture difficulty. Publish players/{id}.json. Add a script that fits the xG weights on
leagues with provider xG and prints the error.
ACCEPTANCE:
- No percentiles under 450 minutes.
- Global percentiles do not include tier_boost.
- Goalkeepers are compared only with goalkeepers.
- The full run for 15,000 players takes under 3 minutes locally.
TEST: A hand-checked set of 10 players with ties, zero minutes and missing xG.
```

**P12: Pricing engine and season replay**
```text
CONTEXT: docs/02 2.10 and 2.13, docs/03 3.6 step 4.
TASK: Pure functions initialPrices() and weeklyPrices() in packages/engine. A job with a --dry-run flag that prints a
report. A replay script that runs 10 past gameweeks through ingest, scoring and pricing, and checks all invariants.
ACCEPTANCE:
- The four worked price examples give 5.5, 13.7, 4.6 and 9.2.
- Dormant leagues do not move and leave the percentile pool.
- Publishing stops if more than 30% of prices move or any limit is broken.
- demand is 0 when beta is 0.
TEST: Properties: range 4.0-15.0, step at most 0.3, same input gives same output. Show me the replay report and the 20
most expensive players.
```

### Core gameplay

**P13: Squad repository and lineup screen with drag and drop**
```text
CONTEXT: docs/05 screen 3, docs/06 6.5-6.6, save_lineup and save_squad in docs/04.
TASK: SquadRepository and SquadController with optimistic saves, then the pitch lineup in Lineup mode: long-press drag,
tap-tap swapping, bench order, captain sheet, list view, and Edit squad mode with five places per line and one save.
ACCEPTANCE:
- Legal targets stay bright during a drag. An illegal drop returns and gives the reason.
- Two edits within one save do not cause STALE_VERSION.
- Edit squad shows what is missing, the cost and the bank before saving. Cancel changes nothing.
- Dragging the captain to the bench moves the armband to the entering player.
- Everything can be done without dragging, and with a screen reader.
TEST: Controller tests for debounce, edit during save, stale version and network failure. Widget tests for drag, tap
swap and locked cards.
```

**P14: Catalogue snapshot and local database**
```text
CONTEXT: docs/03 3.1, CDN contracts in docs/04 4.5.
TASK: Worker publisher for manifest.json and catalogue/{hash}.json.gz to a private R2 bucket with correct cache
headers. The file gate (docs/03 3.1, docs/04 4.5): signed 1-hour passes, two active keys, rate limits. In the app:
ManifestController (60 s, foreground only), download, import to Drift in an isolate, and indexed queries.
ACCEPTANCE:
- A file cannot be read without a pass, with an expired pass or with a changed pass, also when it is cached.
- The pass contains no user data. It works before sign-up.
- An unchanged hash downloads nothing.
- A corrupt or partial file keeps the old catalogue.
- Importing 15,000 players does not drop frames.
- Search ignores accents: "muller" finds "Müller".
TEST: Import tests with 15,000 generated rows; timing printed; failure tests for truncated gzip.
```

**P15: Squad builder**
```text
CONTEXT: docs/05 screen 2, create_squad in docs/04.
TASK: The builder, position-filtered picker sheet, auto-fill, captain step, and submit.
ACCEPTANCE:
- Auto-fill keeps chosen players, always returns a legal squad, and includes at least 4 players from tiers C-E.
- If it cannot complete a squad, it says which choice blocks it.
- Mid-week, locked players show "Scores from next gameweek".
- Every server error code has a clear message.
TEST: Run auto-fill 1,000 times with random starting picks and check every result. Widget test for the full flow.
```

**P16: Weekly close and finalisation**
```text
CONTEXT: docs/03 3.6, worker functions in docs/04 0008.
TASK: close_gameweek with resumable steps including refresh_pack_pools, finalise_gameweek (score all squads with subs, resolve_h2h, themed leagues,
leaderboards, award_gameweek_coins), refresh_standings, and league activity changes with relief transfers.
ACCEPTANCE:
- Killing the process after any step and restarting gives the same final state as one clean run.
- If the price check fails, old prices stay and the gameweek still opens.
- Free transfers and coins are added exactly once.
- Squads are scored in batches of 500 with progress logged.
TEST: An integration test that stops after each step in turn. A test with one match still live at 10:00.
```

**P17: Market and transfers**
```text
CONTEXT: docs/05 screen 4, transfer_rules.dart, make_transfers.
TASK: Market list, filters, sort, search, out-then-in flow, review sheet, multi-transfer.
ACCEPTANCE:
- Filter results in under 200 ms with 15,000 players on a real mid-range Android phone.
- The preview always equals the server result; a mismatch is logged as an error.
- The confirm button names the cost: "Confirm for -4 points".
- During maintenance, browsing works and buying is disabled with a reason.
TEST: Generate 200 random transfers and compare the Dart preview with the RPC on local Supabase.
```

**P18: Chips and lock states**
```text
CONTEXT: docs/02 2.2, activate_chip in docs/04.
TASK: Chips sheet with status and rules, activation with confirmation, Spotlight player picker, lock countdown on the
team screen, league break badges.
ACCEPTANCE:
- A chip shows as available, active, used or too late, with the reason.
- Spotlight lists only eligible starters.
- Countdowns use server time offset, not the device clock.
TEST: Unit tests for chip state, including the wildcard halves at GW21 and GW22. Widget test with the device clock
3 hours wrong.
```

### Live, leagues, discovery

**P19: Live scoring**
```text
CONTEXT: docs/03 3.5 and 3.7, docs/05 screens 3 and 6.
TASK: Worker poll_live and live/{gw}.json publisher. In the app: Points mode, live totals calculated on the device,
matches list, points breakdown sheet.
ACCEPTANCE:
- The device total equals score_squad_gameweek with p_apply_subs = false for the same data.
- Polling stops when the app is in the background or the screen is hidden.
- A goal removed by VAR lowers the score without an error.
- The breakdown shows why the multiplier has its value.
TEST: Replay a recorded match minute by minute. Compare 100 random squads between Dart and SQL.
```

**P20: Private head-to-head leagues**
```text
CONTEXT: docs/02 2.11, league RPCs in docs/04, docs/05 screen 7.
TASK: Create, share, join by code or link, start, table, fixtures, rival lineup, 12 preset reactions. Set up Universal
Links and App Links. Limit joins to 10 attempts an hour per user and reactions to 20 a minute.
ACCEPTANCE:
- With 5 members, each squad plays once a week and one plays the league average.
- Hidden rival picks never appear in the network response.
- An invite works when the app is not installed: store, then join after sign-up. If this needs a paid service, use a
  "paste code" fallback and tell me.
- Tiebreakers follow docs/04 4.6.
TEST: Fixture generation for 2 to 20 members. Tiebreaker tests. An RLS test that outsiders see nothing.
```

**P21: Player profile and compare**
```text
CONTEXT: docs/05 screen 5, docs/02 2.9.
TASK: Player profile with Overview, Stats and History; custom-painted radar and position map; price and ownership
charts; compare screen.
ACCEPTANCE:
- "est." appears on every estimated value. No heat map or progressive carries anywhere.
- Under 450 minutes, raw numbers only.
- Compare uses solid and dashed lines, not only colour. Every chart has a table view.
TEST: Golden tests for radar with 0, 50 and 100 values and for two players. Semantics tests for charts.
```

**P22: Discovery and watchlist**
```text
CONTEXT: docs/05 screen 12, docs/02 2.9.
TASK: Weekly job that creates the three lists and the daily pick with template sentences. Discover screen. Watchlist
with a 50-player limit.
ACCEPTANCE:
- Hidden Gems has at most one player per league and none above 2% ownership.
- Sentences contain only facts from our data, with correct plurals.
- Dormant and injured players are excluded.
TEST: Rule tests with edge cases at age 21, 2.0% ownership and 270 minutes.
```

**P23: Global leagues and leaderboards**
```text
CONTEXT: docs/02 2.11, refresh_league_points and refresh_leaderboards in docs/04.
TASK: Seed the six global leagues, monthly creation job, join flow, rank pages around the user, rewards job, three
leaderboard segments.
ACCEPTANCE:
- Rewards are granted once, even if the job runs twice. Ties at a boundary all receive the reward.
- The leaderboard opens at the user's row in under 500 ms with 100,000 generated squads.
- Banned users do not appear.
TEST: Reward boundaries with 1, 3, 100 and 1,000 members. Query plans show index use.
```

**P29: Coins and packs** (run after P23)
```text
CONTEXT: docs/02 2.12, open_pack and save_squad in docs/04, docs/05 screen 13.
TASK: Packs tab in Market, coin balance, chances sheet, card reveal, card list, signing with a card, and the coins
line in the gameweek summary.
ACCEPTANCE:
- There is no purchase code or price in real money anywhere in this feature.
- Chances and all players in a pack are visible before opening, and come from the server.
- A lost connection while opening never loses a pack: the result is read back from pack_openings.
- With Reduce Motion on, nothing turns or flashes.
TEST: Widget tests for every state in screen 13. Compare 200 random card transfers between Dart and save_squad.
```

**P31: Shareable result card** (run after P23)
```text
CONTEXT: docs/05 5.1-5.2 and screen 3.
TASK: A share button on the gameweek summary that draws an image of the user's result: points, rank, best player and
fantasy league result. Drawn from our own widgets. Propose the share package first and wait.
ACCEPTANCE:
- Text stays readable at chat preview size. A long username or a large score fits.
- It shows only the user's own data. Rivals appear only as "beat 84% of managers".
- No club badges, league logos, photos, real kits or gambling words.
- Sharing offline works, because the image is made on the phone.
TEST: Golden images for a normal, a very high and a negative score.
```

**P30: Scout record** (pre-season)
```text
CONTEXT: transfers, squad_players and player_prices in docs/04, docs/05 profile screen.
TASK: Propose a read-only function for the players a user signed early: name, ownership when signed, ownership now,
points since. Then a "Scout record" section on the profile.
ACCEPTANCE:
- Ownership when signed is the published value of that gameweek, never a recalculation.
- A player counts only if he was under 5% owned when signed and has at least three times that now. Both limits are
  settings.
- Selling and buying a player again does not count him twice. Players from the first squad count too.
- Empty state: "Sign a player before he is popular and he appears here."
TEST: Each acceptance line, and a user with no squad.
```

### Social features (built in December 2026, kept for repairs)

**P32: League awards** (needs P16, P20)
```text
CONTEXT: docs/02 2.14, docs/04 4.6b, docs/05 screen 7.
TASK: Propose the migration first. Then award_league_titles in the finalise job, the three cards and the Awards tab.
Calculate past gameweeks once.
ACCEPTANCE:
- Running the job twice, or after a correction, leaves one correct set of awards.
- Ties share an award. A value of 0 or less gives none. Bench Boost users never get Worst bench.
- Best find uses the ownership published for that gameweek.
- Outsiders cannot read a league's awards.
TEST: Each acceptance line, and a league of 2 with equal scores.
```

**P33: Rivalry page** (needs P20)
```text
CONTEXT: docs/02 2.14, docs/04 4.6b, docs/05 screen 7.
TASK: Propose get_rivalry first. Then the page, opened from a friend's name.
ACCEPTANCE:
- Two shared leagues in one gameweek count once. Matches against the league average never count.
- Home and away do not change the result. Seasons add up.
- Someone who never played the user gets nothing back.
TEST: Streaks that end in a draw, a tie for biggest win, two seasons, a deleted account.
```

**P34: Theme weeks** (needs P23)
```text
CONTEXT: docs/02 2.14, refresh_league_points in docs/04, docs/05 screen 7.
TASK: Propose the new rule keys first. Then the points function, a job that creates the next theme, the card and the
marker on matching players.
ACCEPTANCE:
- The best five matching starters count, without captain doubling. Fewer than five simply count.
- Existing global leagues keep exactly the same points.
- Unknown birth dates never match an age theme.
- Joining closes when the user's first player locks. The server checks it.
TEST: Every theme with 0, 5 and 6 matching players. A player who turns 21 during the gameweek.
```

**P35: Country vs country** (needs P16, P23)
```text
CONTEXT: docs/02 2.14, docs/04 4.6b, docs/05 screen 7.
TASK: Propose the migration first. Then copying the country when a gameweek opens, averages, pairing, table and screen.
ACCEPTANCE:
- A country with 19 counting squads joins "Rest of the world". One with 20 plays alone.
- Changing country never changes a past or running gameweek.
- No response shows who is behind a country's score.
- Running the job twice changes nothing.
TEST: Odd and even numbers of countries, no repeat within 4 gameweeks when possible, a tie, a second change of country.
```

**P36: Co-managers** (needs P17, P20, P29)
```text
CONTEXT: docs/02 2.14, docs/04 4.6b, assert_owner and my_squad_ids in docs/04, account deletion in docs/03.
TASK: List every function and policy that reads squads.user_id and propose the migration first. Then invite, accept,
remove, change log and screens.
ACCEPTANCE:
- One person never manages two squads in a season, also when two invites are accepted at the same moment.
- A co-manager can do what docs/02 2.14 allows and nothing more. The server decides.
- Deleting the owner's account hands the squad over. Deleting both removes it.
- An invite works once, and not after 7 days.
- Squads without a co-manager behave exactly as before.
TEST: Every mutation as owner, co-manager, removed co-manager and stranger. Two edits at the same time.
```

### Business and release

**P24: Cosmetics, shop and purchases**
```text
CONTEXT: docs/02 2.11, docs/01 1.8, docs/05 screen 9.
TASK: Shop, preview on own pitch, inventory, equip, RevenueCat purchase and restore, revenuecat-webhook Edge Function.
ACCEPTANCE:
- Only the webhook grants purchases. The app shows "Waiting for the store" until the row exists.
- The same event twice grants once. A refund sets revoked_at and unequips the item.
- Prices come from the store. "Cosmetics never affect points" is always visible.
TEST: Webhook tests: bad secret, duplicate, refund before purchase, unknown product. A sandbox checklist for both
stores.
```

**P25: Push notifications**
```text
CONTEXT: docs/03 3.7.
TASK: FCM setup, token storage, preferences screen, sender with quiet hours, the three default-on types, goal alerts.
ACCEPTANCE:
- Permission is requested after the first squad is saved, with a reason, never at launch.
- The lock reminder is sent only when a starter has a problem.
- Tapping opens the right screen from a closed app. Invalid tokens are deleted.
TEST: Quiet hours across midnight and time zones, including daylight saving changes.
```

**P26: Settings, privacy and account deletion**
```text
CONTEXT: docs/03 3.10, docs/05 screen 11.
TASK: All settings, analytics consent, data export, account deletion with Apple token revocation, reporting, and a
username filter.
ACCEPTANCE:
- No analytics event is sent before consent in the EU, EEA and UK.
- After deletion, no row with the user's ID remains, except purchases with user_id null.
- Private leagues still work when a member or the owner leaves mid-season.
TEST: A database test that deletes a user with data in every table and lists any leftovers.
```

**P27: Accessibility, localisation and performance pass**
```text
CONTEXT: docs/05 5.5-5.6, docs/06 6.7.
TASK: Review every screen against both sections. List problems first, ranked by impact. Fix after I approve the list.
ACCEPTANCE:
- No overflow at 200% text on a 360 dp screen, in English, pseudo-long text and one right-to-left locale.
- The whole squad and transfer flow works with TalkBack and VoiceOver.
- Budgets in 6.7 are measured in profile mode on a real device.
TEST: Automated overflow tests for all screens. A manual script for me to follow.
```

**P28: Security review and release**
```text
CONTEXT: docs/03 3.9, 3.12, 3.14.
TASK: Act as an attacker with a valid user token. List every table, RPC and Edge Function you can call and what you
could change or read. Then add release pipelines, heartbeat alerts, and docs/runbook.md for: provider outage, failed
weekly close, wrong points, wrong prices, rollback.
ACCEPTANCE:
- Findings have steps to reproduce. No table is writable outside the documented grants.
- A search of the built app finds no secret keys.
- The runbook has been followed once on staging for a failed close.
TEST: A script that tries every write as anonymous, user A and user B, and prints a pass or fail matrix.
```

## 8.3 Repair prompts

**When something breaks**
```text
The result is wrong: <what I saw>. Expected: <what the doc says, with section>.
Do not edit code yet. Give the three most likely causes, and how to check each. Run the checks. Then write a failing
test, fix it, and show the test output before and after.
```

**Before each merge**
```text
Review this diff as a sceptical senior engineer. Look for: rules that differ from docs/02 or docs/04, missing error
states, unapproved packages, weakened tests, non-idempotent jobs, secrets. Give file and line. Do not praise.
```

**When a session gets long**
```text
Write docs/progress.md: what is done, decisions made and why, what is untested, next step, known problems.
I will start a new session from it.
```
