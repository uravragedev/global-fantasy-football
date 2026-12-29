# 7. Six-Month Roadmap

- **Start:** Monday 4 January 2027. **Store release:** week of 28 June 2027. **GW1:** Monday 9 August 2027.
- 13 sprints of 2 weeks. Assumption: developer full time (about 40 h a week); designer 2 days a week.
- Sprints 7 and 12 are part buffer: they hold a few planned items and absorb overruns first.
- The five weeks between release and GW1 are a public pre-season and a second safety margin.

## 7.1 Milestones

| Gate | Date | Pass condition | If it fails |
|---|---|---|---|
| **M0 Data rights and coverage** | 17 Jan | Written commercial permission (**done**); 30 leagues pass the coverage check (**open**) | Switch provider or swap leagues before building further |
| **M1 Engine proven** | 28 Mar | Replay of 10 past gameweeks with 0 invariant failures | Cut the pricing demand term |
| **M2 Closed alpha** | 25 Apr | 15 friends play a full gameweek without manual database fixes | Use buffer sprint 7 fully; cut Should items |
| **M3 Beta** | 23 May | 100+ testers, crash-free ≥ 99%, weekly close under 30 min | Cut shop to 12 items |
| **M4 Submission** | 13 Jun | Checklist in D3 3.14 complete | Use sprint 13 |
| **M5 Release** | 28 Jun | Approved on both stores | GW1 is still 6 weeks away |

## 7.2 Sprint plan

| Sprint | Dates 2027 | Developer | Designer | Depends on | Prompts |
|---|---|---|---|---|---|
| **1** | 4–17 Jan | Repo, CI, environments, migrations 0001–0009; provider trial and coverage script; permission email | Tokens, type, 3 pitch and card concepts | – | P01–P04 |
| **2** | 18–31 Jan | Auth, router, design system package, app shell | Component library, onboarding | S1 | P05–P07 |
| **3** | 1–14 Feb | Provider client, reference and fixture sync, final stats | Squad builder, lineup states | M0 | P08–P09 |
| **4** | 15–28 Feb | Scoring engine, points jobs, gameweek points | Market, filters, review | S3 | P10 |
| **5** | 1–14 Mar | Estimated metrics, analytics, initial prices, weekly prices; season replay | Player profile, charts | S4 | P11–P12 |
| **6** | 15–28 Mar | Catalogue snapshot, Drift, squad builder, lineup with drag and drop | Live, breakdown, illustrations | S2, S5 | P13–P15 |
| **7** | 29 Mar–11 Apr | **Buffer.** Finish overruns; weekly close and finalise jobs | Usability test with 5 people; fixes | S6 | P16 |
| **8** | 12–25 Apr | Market, transfers, chips; closed alpha starts 19 Apr | Leagues, leaderboards | S7 | P17–P18 |
| **9** | 26 Apr–9 May | Live polling, live view, breakdown; private H2H leagues | Shop, inventory, 20 cosmetics | S8 | P19–P20 |
| **10** | 10–23 May | Player profile, compare, discovery, watchlist; global leagues, leaderboards, shareable result card. **Open beta** | 20 more cosmetics, store art | S9 | P21–P23, P31 |
| **11** | 24 May–6 Jun | Cosmetics, RevenueCat, coins and packs, push, settings, export and delete | Store screenshots, website, pack and card art | S10 | P24–P26, P29 |
| **12** | 7–20 Jun | **Buffer.** Accessibility, performance, security pass; submit by 13 Jun | Accessibility review, fixes | S11 | P27–P28 |
| **13** | 21 Jun–4 Jul | Review responses, **release**, monitoring, runbook | Launch assets | S12 | – |

**Google Play note:** start the closed test with the sprint 8 alpha. New personal accounts must complete a testing period before production access.

## 7.3 Beta on live football

The beta needs real matches in May–July, when European leagues are finishing or closed.

- **April–May alpha and beta:** all 30 leagues, final European rounds. Tests heavy weekends.
- **June–July pre-season "Summer Series":** 5 gameweeks with calendar-year leagues (Brazil, Argentina, Colombia, Sweden, Norway, South Korea). Tests breaks, freezes and relief transfers.
- Beta squads are wiped before GW1. Beta players keep an exclusive badge.

## 7.4 Pre-season (5 July–8 August)

| Week | Work |
|---|---|
| 1–2 | Fix release issues; load test; final league factors from full-season data; scout record (P30, 3 days), released as an app update |
| 3 | Promotion and relegation, new squads, initial prices published 20 July |
| 4 | Squad building opens 26 July; private league invites push |
| 5 | Freeze. No deployments from 6 August until GW1 is finalised, except emergencies |

Late transfers continue after GW1: the daily sync adds new players at the initial-price model, and club moves update without a price reset.

## 7.5 Cut list, in order

Cut from the top when a gate slips. Do not cut quality of the engine, locks or account deletion.

| Order | Cut | Saves | Effect |
|---|---|---|---|
| 1 | Spanish and Portuguese at launch | 4 days | Add in season |
| 2 | Compare two players | 3 days | Low |
| 3 | Goal alerts, watchlist price alerts | 3 days | Low |
| 4 | Country leaderboard | 1 day | Low |
| 5 | Spotlight chip | 2 days | Loses a discovery hook |
| 6 | Shop purchases (keep earned cosmetics) | 6 days | Delays revenue, not learning |
| 7 | Coins and packs | 5 days | Loses a weekly reward; no money lost |
| 8 | Reduce to 20 leagues | Little code, much checking | Last resort; weakens the idea |

**Already cut from MVP:** season pass (free and paid), gems, free-text chat, heat maps, progressive carries, cups and continental matches, draft mode, knockout leagues, dark theme, tablet layouts, web app, player photos and club badges, user images, scout subscription, women's leagues.

## 7.6 Capacity check

| Area | Days |
|---|---|
| Foundation, CI, auth, design system | 19 |
| Ingestion and jobs | 18 |
| Engine: scoring, analytics, pricing, replay | 17 |
| Squad, Edit squad, lineup, market, transfers, chips | 24 |
| Live, leagues, leaderboards | 16 |
| Profile, analytics, discovery, result card | 11 |
| Shop, push, settings, privacy | 11 |
| Coins and packs | 5 |
| Hardening and release | 8 |
| **Planned** | **129** |
| Available: 13 sprints × 10 days | 130 |
| Unallocated | **1 (1%)** |

- Edit squad, packs and the result card used 9 of the 10 spare days. The last one sits in sprint 12. The scout record is outside this count, in pre-season. The cut list (7.5) can release about 24 more, and pre-season adds five weeks before the date that really matters, GW1.
- This is **tight but realistic only with full-time work**. At 20 hours a week, plan 11–12 months or launch with cuts 1–7 and 20 leagues.
- AI tools speed up screens and boilerplate most. They help least with data quirks, store review and balance, so the time is weighted toward those.

## 7.7 After launch

| When | Item | Condition |
|---|---|---|
| GW5 | Turn on ownership demand (`beta`) | ≥ 1,000 eligible squads |
| September, by GW8 | League awards (3 days) and rivalry page (2 days): P32, P33 | Weekly close under 30 min |
| September | Spanish, Brazilian Portuguese | Top non-English countries by installs |
| October, by GW12 | Theme weeks (4 days): P34 | – |
| October | Paid season pass | Conversion ≥ 1.5% |
| November, by GW16 | Country vs country (4 days): P35 | ≥ 6 countries with 20 active squads |
| December | Break-period event for paused leagues, built as a theme week | – |
| January 2028 | Co-managers (10 days): P36 | No open problem with accounts or saving |
| February 2028 | Knockout cups; 5 more leagues | Costs within plan |
| Off-season 2028 | Moderated chat, draft mode | Retention targets met |

The five social features (P32–P36) need about 23 developer days. They come after launch because the plan before it has one spare day. Awards and rivalry can be calculated back to GW1, so starting later loses nothing.
