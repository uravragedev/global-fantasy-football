# 3. Technical Architecture

## 3.1 System diagram

```mermaid
flowchart LR
  subgraph Provider
    SM[Sportmonks API v3]
  end
  subgraph Worker["Worker (Node 22, TypeScript, one container)"]
    ING[Ingest jobs] --> ENG[engine package: scoring, pricing, analytics]
    ENG --> PUB[Snapshot publisher]
    PUSH[Push sender]
  end
  subgraph Supabase
    DB[(Postgres)]
    AUTH[Auth]
    EF[Edge Functions]
  end
  subgraph Cloudflare
    R2[(Private R2 storage)] --> GATE[File gate Worker + cache]
  end
  APP[Flutter app]
  RC[RevenueCat]
  FCM[Firebase Cloud Messaging]
  SM -->|poll| ING
  ING --> DB
  ENG --> DB
  DB --> PUB --> R2
  PUSH --> FCM --> APP
  APP -->|sign in| AUTH
  APP -->|RPC, own data| DB
  APP -->|short-lived pass, then catalogue, live, profiles| GATE
  APP -->|purchase| RC -->|webhook| EF --> DB
```

**The rule that keeps costs flat:** data shared by all users (catalogue, live points, player profiles) is served as static files from Cloudflare, called "the CDN" in these documents. Supabase only serves data that belongs to one user. App users never cause a data-provider call.

### Private data files

Sportmonks allows our CDN files, and recommends that they are reachable only through our app (3.3). So the R2 bucket is private and a small Cloudflare Worker, the **file gate**, stands in front of it.

1. The app asks the gate for a pass. The pass is signed, lasts 1 hour and holds no user data. It is not an account, so people can browse before they sign up.
2. Every file request carries the pass. The gate checks the signature and expiry, then answers from the cache or the bucket. No valid pass: 401.
3. Passes and downloads are rate-limited per connection. The limits are settings, to be tuned in beta because many phones can share one address.
4. The signing key is a Cloudflare secret. Two keys can be valid at once, so a key can be replaced without breaking open apps.

- **What this does not do:** a determined person can imitate the app and still get a pass. App Attest (iOS) and Play Integrity (Android) can be added at the gate later if the logs show copying.
- **Always:** files hold only the fields a screen needs, with our own IDs. Raw provider responses stay in a separate private bucket and are never served.
- **Cost:** 40,000 daily users × 20 live polls × 30 days is 24 million requests. At [Cloudflare's prices](https://developers.cloudflare.com/workers/platform/pricing/) of $5 for the first 10 million and $0.30 per extra million, that is about $9 a month.

Built in P14.

## 3.2 Stack

| Layer | Choice | Why | Rejected |
|---|---|---|---|
| App | Flutter, Riverpod, go_router | One codebase; see D6 | – |
| Database and auth | Supabase Pro | Rules are relational (budgets, club limits, standings); Postgres transactions make transfers safe; auth covers email, Apple and Google | Firebase: Firestore makes joins, ranks and multi-row constraints hard |
| Jobs | One TypeScript worker on Fly.io or Railway | Long-running polling, easy local debugging, shares types with the engine | Edge Functions alone: short CPU limits suit webhooks, not a 15,000-player price run |
| Engine | Pure TypeScript package | Same code in worker, tests and simulations | SQL-only scoring: hard to unit test |
| Squad scoring | SQL function (D4) | Works on data already in Postgres | – |
| Scheduling | `croner` in the worker, `job_runs` for idempotency | One place to look | pg_cron plus worker |
| Shared reads | Private Cloudflare R2 behind a gate Worker with cache | No egress fee, so traffic spikes cost little; files are not public | Supabase Realtime: per-message and connection fees |
| Push | Firebase Cloud Messaging | Free, both platforms | OneSignal: another data processor |
| Purchases | RevenueCat | Receipt checks and refunds on both stores | Own receipt server |
| Crashes / analytics | Sentry / PostHog (EU region) | Good Flutter SDKs, EU hosting | Firebase Analytics: weaker data-location story |
| Email | Resend via custom SMTP | Supabase's built-in email is for testing only | – |

## 3.3 Data provider comparison

Facts read in December 2026. Confirm during the trial.

| | API-Football | Sportmonks |
|---|---|---|
| League coverage | All competitions on every plan ([pricing](https://www.api-football.com/pricing)) | 2,200+; you choose 5, 30 or 120 by plan ([pricing](https://www.sportmonks.com/football-api/plans-pricing)) |
| Our 30 leagues | Expected to be covered; stat depth varies by league | Fits the 30-league Growth plan exactly |
| Player match stats | Minutes, rating, shots, passes, tackles, duels, dribbles, cards, penalties | Same, plus clearances, shots blocked, aerials won, big chances created, through balls ([types](https://docs.sportmonks.com/v3/definitions/types/statistics/player-statistics)) |
| Player xG | Not confirmed in the documentation I could read. Assume no | Yes, as an add-on, in 26 of our 30 leagues ([coverage](https://docs.sportmonks.com/v3/tutorials-and-guides/tutorials/expected/coverage)) |
| xA, progressive carries, heat maps | No evidence of support | Not in the published player stat types |
| Rate limits | 7,500 / 75,000 / 150,000 requests a day | 2,000 / 2,500 / 3,000 calls per entity per hour |
| Price | $19 / $29 / $39 a month ([RapidAPI listing](https://rapidapi.com/api-sports/api/api-football/pricing)) | €29 / €99 / €249, plus xG Basic €19 / €69 / €99 |
| Commercial rights | Terms grant no commercial rights over competitions; clearance is on you ([terms](https://www.api-football.com/terms)) | **Confirmed in writing** in December 2026 for our app, with storage. The [public terms](https://www.sportmonks.com/terms-of-service/) still say non-commercial, so keep the email |

**Recommendation: Sportmonks Growth + xG Basic, €168 a month.**

- Player-level xG is a stated requirement, and Sportmonks documents it for 26 launch leagues.
- Clearances and blocks are needed for the defensive bonus.
- xG Basic delivers after full time, which is enough: xG feeds weekly prices, not live points.

**What Sportmonks confirmed by email (December 2026):**

- Growth with xG Basic may be used for the commercial app, including cosmetics revenue.
- We may show scores, player statistics and our own fantasy points. We may not resell or redistribute the raw API data.
- We may store the data, including past seasons. Showing the underlying data in public needs an active subscription.
- No extra licence and no credit line are needed. Photos and logos are not covered and stay out of the app.

- **Our own CDN files (Art. 6.2):** allowed, if they only power our app and are not offered as an API, dataset or feed. Sportmonks recommends that the files are not open to unrestricted downloading. See 3.1.
- **One domain (Art. 5.6):** one Growth subscription covers the iOS app, the Android app and the website, as one product. A separate app or website later may need its own licence.

**Two conditions before you pay:**

1. **Written commercial permission: done.** Keep a PDF of the email outside the repository.
2. **Coverage check: open.** Sportmonks' leagues endpoint returns [only the leagues in your subscription](https://docs.sportmonks.com/v3/endpoints-and-entities/endpoints/leagues/get-all-leagues), so start the trial on Growth with xG and select the 30 launch leagues first. Then pull the last 10 matches of all 30 leagues. Require ≥ 95% complete minutes and lineups and ≥ 90% ratings. Swap any league that fails (reserve list: Croatia, Czechia, Serbia, Chile, Ecuador, India).

**Fallback, if Sportmonks ever withdraws or fails the coverage check**, in this order:

1. **API-Football Ultra** with estimated xG for all leagues. Its terms also leave commercial clearance to you, so ask the same questions.
2. **Transfermarkt, only under a written licence.** Its terms [forbid bots, scraping and other automated copying](https://hproxy.com/blog/proxies-for-transfermarkt) (section 11.1, quoted there; read the current terms before writing to them). Unofficial "Transfermarkt APIs" copy the same data, so they do not solve this. Do not add a scraper.

   Even with a licence it could supply only squads, positions, ages, transfers and market values. It is not a source for the tackles, ratings, shots or live events that scoring needs, so it would sit beside a match-data provider, not replace one.

Provider code sits behind one `ProviderClient` interface, so a switch touches one folder.

## 3.4 Ingestion pipeline

| Job | Schedule (UTC) | Action |
|---|---|---|
| `sync_reference` | Daily 03:00 | Leagues, seasons, clubs, squads, transfers, injuries |
| `sync_fixtures` | Every 6 h; hourly on match days | Next 60 days; reassign `gameweek_id` when a kickoff moves |
| `sync_lineups` | Every 5 min from 75 min before kickoff | Confirmed lineups |
| `poll_live` | Every 60 s while any match is live | One in-play call with events and lineup stats, all leagues |
| `sync_final` | Full time +10 min, +2 h, +12 h, +24 h | Full stats, xG, ratings; the later passes catch corrections |
| `close_gameweek` | Mon 10:00 | See 3.6 |
| `finalise_gameweek` | Tue 10:00 | Auto-subs, H2H, themed leagues, leaderboards, then `award_gameweek_coins` |
| `refresh_standings` | Daily 04:00 | Provisional totals without auto-subs |
| `compute_analytics` | Daily 05:00 | Percentiles, form, roles, player files |
| `grant_rewards` | Daily 06:00 | Leagues that finished |
| `compute_league_factors` | Manual, before the season | Climate, strength, tiers |

**Call budget (Growth plan: 2,500 per entity per hour)**

| Traffic | Peak calls per hour | Share |
|---|---|---|
| Live polling: 60 × up to 5 pages | 300 | 12% |
| Final stats: 90 matches ending in an hour × 1 | 90 | 4% |
| Lineups: 60 matches × 12 checks | 720 | 29% |
| Fixture sync | 60 | 2% |
| **Peak total** | **1,170** | **47%** |

Fetch lineups by date in batches if this passes 60%. The client enforces a token bucket at 2,000 calls an hour and backs off on 429.

**Rules for every ingest job**

- Validate each payload with `zod`. A failed record is logged and skipped; it never stops the batch.
- Hash the relevant fields. If `source_hash` is unchanged, write nothing.
- If it changed, upsert the row and add 1 to `fixtures.stats_version`.
- Store raw final payloads in a private R2 bucket for 90 days so points can be rebuilt without the provider.
- Unknown player in a lineup: create a stub with `is_selectable = false` and raise an alert.

## 3.5 Scoring engine

```mermaid
sequenceDiagram
  participant P as Provider
  participant W as Worker
  participant D as Postgres
  participant C as CDN
  W->>P: In-play fixtures (every 60 s)
  W->>W: Validate, hash, diff
  W->>D: Upsert changed player_fixture_stats, stats_version + 1
  W->>W: scoreFixture(stats, league, elo, config)
  W->>D: Upsert player_fixture_points
  W->>D: refresh_player_gameweek_points(gw)
  W->>C: Publish live/{gw}.json
```

- **Idempotent:** points are always recomputed from stats, never incremented. Same input and config version gives the same rows.
- **One fixture, one transaction:** `scoreFixtures(ids)` writes a `score_fixture` run for each fixture, then one `refresh_player_gameweek_points` run for each gameweek that changed. A broken fixture is recorded as failed and the rest go on.
- **Which rules:** the newest config that had started by the gameweek of the fixture, up to the active version. Higher versions are drafts.
- **Elo:** the values frozen on the fixture at kickoff. If they are missing, the current club values are used.
- **Correction before finalisation:** the changed fixture rescores automatically and users see an "Updated" tag.
- **Correction after finalisation:** stored, but points stay. A manual `rescore --gameweek N --reason "..."` command exists for scoring bugs and writes to `audit_log`.
- **Live totals** are calculated on the device from the live file. The server does not rescore 100,000 squads a minute.

## 3.6 Weekly close, step by step

Built in `worker/src/weekly`. `npm run weekly -- --watch` checks every minute what is due; without `--watch` it does that once. After a downtime it catches up, oldest first.

Each step is a `job_runs` row: job `close_gameweek` or `finalise_gameweek`, key `{gameweek_id}:{step}`. The work of a step and its `succeeded` row are one transaction, so a step runs exactly once, and a crashed run continues where it stopped.

**`close_gameweek`, Monday 10:00 UTC.** The RPCs reject writes by themselves, because `current_gameweek_id()` is null after `closes_at`.

1. `prices`: prices and ownership for the next gameweek. If the prices break a limit of D2 2.10 or cannot be calculated, everyone keeps the old price and an alert is logged. P12 supplies prices; until then they do not move.
2. `activity`: league `activity`, and relief transfers for leagues that just went quiet. A league without any stored match is left alone.
3. `packs`: `refresh_pack_pools`.
4. `roll`: `roll_gameweek`. The market is open again.
5. `social`: announces the next theme week.

Still to come: late stats (P09), analytics (P11), and publishing the catalogue (P14).

**`finalise_gameweek`, Tuesday 10:00 UTC**

1. `players`, then `squads:{last id}` in batches of 500 with auto-subs, then `h2h`.
2. `final`: from here on corrections change nothing.
3. `leagues`, `leaderboards`, `coins`, `social` (awards, theme badges, countries), and `season` after the last gameweek.

A match still running at the close keeps scoring for its own gameweek, and finalising waits for it, at most until Wednesday 10:00. Then the feed is stuck, not the match.

**`refresh_standings`**, daily from 04:00: totals without auto-subs.

## 3.7 Live updates and push

- The app polls `manifest.json` every 60 s in the foreground, and `live/{gw}.json` every 60 s on live screens only. It stops in the background.
- Delay from the event to the phone: provider delay + up to 60 s poll + 30 s cache + 60 s app poll. Typical 90 s, worst about 3 minutes. The UI says "Live, about 2 min behind".

| Push | Trigger | Default |
|---|---|---|
| Lock reminder | 2 h before the user's first starter locks, only if a starter is injured, suspended or without a match | On |
| Gameweek summary | After finalisation | On |
| League break or end | 4 gameweeks before | On |
| Goal alert | Goal by a starter, max 5 a day | Off |
| Watchlist price change | After weekly close | Off |

Send in batches of 500, respect quiet hours, delete invalid tokens.

## 3.8 Cost estimates (USD per month)

| Item | 1,000 monthly users | 10,000 | 100,000 |
|---|---|---|---|
| Supabase Pro, compute, disk, egress | 25 | 75 | 250 |
| Supabase staging project | 10 | 10 | 10 |
| Sportmonks Growth + xG Basic (€168) | 197 | 197 | 197 |
| Worker | 7 | 10 | 40 |
| Cloudflare R2 and file gate | 5 | 10 | 35 |
| Sentry | 0 | 29 | 80 |
| PostHog | 0 | 15 | 200 |
| Email | 0 | 20 | 90 |
| RevenueCat | 0 | 0 | 118 |
| Apple, Google, domain | 10 | 10 | 10 |
| **Total** | **$254** | **$376** | **$1,030** |
| Per monthly user | $0.25 | $0.037 | $0.010 |

- Checked prices: Supabase Pro is [$25 with 100,000 monthly users and 250 GB egress included](https://supabase.com/pricing), and Sportmonks as in 3.3.
- **Assumption:** all other lines are planning estimates from typical plan levels, with €1 = $1.17. Recheck each before subscribing.
- 100,000 users assumes a Large database, point-in-time recovery, 5M analytics events after sampling, and $11,800 monthly sales for the RevenueCat fee.
- One-off costs: Apple Developer $99 a year (spread above), Google Play $25, trademark search and legal review $1,500–4,000.

**Why live traffic stays cheap:** a live file holds about 3,000 active players, roughly 25 KB compressed. At 40,000 daily users × 20 polls, that is 20 GB a day. From Supabase it would exceed the monthly allowance in 13 days; from R2 it has no egress fee.

## 3.9 Security

| Threat | Control |
|---|---|
| Client edits its own points or bank | No write grants on game tables; RPCs only (D4 migration 0009) |
| Late transfers by changing the phone clock | Server time only; lock check is inside the transaction |
| Double submission or two devices | `squads.version` check and `for update` row lock |
| Multi-accounting to move prices | Eligibility rules (D2 2.10); a report flags devices with 3+ accounts |
| Invite-code guessing | 8 hex characters, 10 join attempts an hour per user |
| Leaked keys | Provider and service-role keys exist only in the worker and Edge Function secrets. The app ships only the publishable key |
| Forged purchase events | Webhook secret and unique `store_transaction_id` |
| Scraping the catalogue | Accept it. It holds no personal data |

Add per-user rate limiting in the RPCs with a small counter table: 30 mutations a minute. Turn on App Attest and Play Integrity checks after launch, only if abuse appears.

## 3.10 Privacy and age

- **Stored personal data:** email, username, country, 16+ flag, device token, purchase records, usage events. No birth date, contacts, precise location or advertising ID.
- **Legal basis:** contract for the game; consent for analytics in the EU and UK (off until accepted); legitimate interest for security logs.
- **Rights:** `export-my-data` and `delete-account` in Settings. Purchase records are kept without the user link for tax law.
- **Retention:** raw logs 30 days, audit log 12 months, inactive accounts deleted after 24 months with a warning email.
- **Hosting:** Supabase and PostHog in the EU. Sign data processing agreements with every vendor.
- **Players are data subjects too.** Names and match statistics of professionals are public facts, but birth dates and injuries need care: show age in years and "Injured", never medical detail.
- **Age gate:** 16+ declaration at sign-up. Read the platform age signal (Declared Age Range on iOS, Play Age Signals on Android) where local law requires it. Check the current list of regions before submission.

## 3.11 Observability

| Signal | Alert |
|---|---|
| No successful `poll_live` for 5 min while matches are live | Page |
| `close_gameweek` not finished by 10:45 UTC Monday | Page |
| Unknown players > 20 a day | Message |
| Provider usage > 60% of the hourly limit | Message |
| Crash-free sessions < 99% | Message |
| Database CPU > 70% for 15 min | Message |

Use a free uptime monitor with heartbeat URLs. "Page" means a phone push to the developer.

## 3.12 CI/CD

| Trigger | Pipeline |
|---|---|
| Pull request | `dart format`, `flutter analyze`, Flutter tests, `vitest`, `supabase db reset` + database tests |
| Merge to `main` | Deploy migrations and worker to staging; build to TestFlight internal and Play internal testing |
| Tag `v*` | Production migrations, then worker, then store builds. Manual approval between steps |

- GitHub Actions for tests, Codemagic for signed builds. This avoids maintaining a Mac runner.
- **Two environments:** staging and production, separate Supabase projects and keys.
- **Migrations are additive.** Old app versions stay installed for weeks, so removing a column takes two releases.
- `min_app_version` in the manifest can force an upgrade.

## 3.13 Testing strategy

| Level | Tool | Must cover |
|---|---|---|
| Engine | vitest | All golden vectors, order of rounding, config changes, property tests for limits |
| Database | pgTAP or a script on local Supabase | Every RPC error code, locks, auto-subs, captaincy, RLS denial, idempotency |
| Ingestion | vitest with recorded payloads | Postponed, abandoned, own goal, second yellow, missing ratings |
| Flutter logic | flutter_test, mocktail | Lineup rules, transfer preview, live totals |
| Flutter UI | Widget and golden tests | Pitch, player card, radar; at 1.0× and 2.0× text |
| End to end | Patrol, 4 journeys | Sign up → squad; transfer; join league by link; buy (sandbox) |
| Season replay | Script | Replays 10 past gameweeks and checks the invariants in D2 2.13 |
| Load | k6 | Manifest and RPCs at 200 requests a second |

The season replay catches more real bugs than any other test here. Build it early (D7, sprint 5).

## 3.14 Store submission checklist

**Both stores**
- [ ] Privacy policy and terms at public URLs
- [ ] In-app account deletion works end to end, with a web request page
- [ ] Block, report and username filter live
- [ ] Reviewer account with a full squad, a league and a purchase to test
- [ ] No club badges, league logos, player photos or league names in icon, title or screenshots
- [ ] Description states: free to play, no real-money gambling, no prizes with cash value
- [ ] Restore purchases button works
- [ ] All shop items show exact contents and local price

**Apple**
- [ ] Sign in with Apple offered beside Google
- [ ] Age-rating questionnaire: Gambling **No**, Simulated Gambling **No**, Loot Boxes: read the form's own definition and answer for **earned** random packs (nothing random is sold), messaging answered accurately
- [ ] Privacy labels match the SDKs actually included
- [ ] Small Business Program enrolment complete
- [ ] Review note explains scoring, free entry, cosmetic-only purchases, and that coins and packs cannot be bought

**Google**
- [ ] Data Safety form, IARC rating, target audience 16+
- [ ] New personal developer accounts must run a closed test before production. Check the current tester count and duration, and start early
- [ ] Current target API level

**Review risk to plan for:** a developer of a football pool app [reported a rejection](https://developer.apple.com/forums/thread/836211) in which Apple asked for "Gambling" to be marked Yes because the app carried predictions. Keep odds, predictions, betting links and the words "bet", "stake" and "win money" out of the app and its listing.
