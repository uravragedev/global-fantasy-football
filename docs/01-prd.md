# 1. Product Requirements Document

## 1.1 Vision

[AppName] is a free fantasy football app covering 30 leagues on six continents. Users build a 15-player squad for 100M. A breakout striker in Cairo or Medellín can be worth as much to them as a Premier League star, and costs less until others notice.

**Product principle:** discovery is the game. Every main screen should make it easier to find a player the user had not heard of.

## 1.2 Goals and non-goals

| Goals (first 12 months) | Non-goals |
|---|---|
| Prove casual fans will pick players outside the top 5 leagues | Real-money entry, prizes with cash value, betting content |
| Ship iOS and Android within 6 months with one developer | Web app, tablet-specific layouts |
| Keep fixed running costs under $400/month up to 10,000 monthly users | Women's leagues, cups and continental competitions in season 1 |
| Earn from cosmetics only | Any paid gameplay advantage, paid random packs, coins for sale, tradeable items |
| Run one complete global season without a scoring dispute that forces a rollback | Free-text chat, user-uploaded images |

## 1.3 Market position

| | FPL | Sorare | [AppName] |
|---|---|---|---|
| Coverage | One league | Many licensed leagues | 30 leagues, six continents |
| Player access | Budget | Card ownership | Budget |
| Cost to compete | Free | Cards can cost money | Free |
| Cross-league balance | Not needed | Scarcity and competition tiers | Published league multipliers |
| Analytics | Tables | Score history | Radar, percentiles, price drivers |
| Main hook | Office mini-leagues | Collecting | Finding players first |

Assumption: the FPL and Sorare rows reflect general product knowledge, not a fresh audit. Check them before using the table in marketing.

## 1.4 Personas

**Maya, 21, casual (São Paulo).** Watches highlights, follows one Brazilian and one English club, plays on the bus.
- *When* my club is not playing, *I want* a reason to watch another match, *so that* weekends stay fun.
- *When* I pick a squad, *I want* good suggestions, *so that* I can finish in under 5 minutes.
- *When* a player I found scores, *I want* friends to see that I found him.

**Jonas, 28, scout (Gothenburg).** Plays Football Manager, reads data blogs, argues about xG.
- *When* I compare players from different leagues, *I want* percentiles with sample sizes, *so that* I can trust the comparison.
- *When* a price moves, *I want* to see why.
- *When* I track a prospect, *I want* a watchlist with alerts.

**Amara, 25, league organiser (Lagos).** Runs the group chat and the season-long bragging rights.
- *When* a season starts, *I want* one link that gets 11 friends in, *so that* I am not doing support.
- *When* someone joins late, *I want* the rules to be obvious, *so that* nobody complains.
- *When* a week ends, *I want* a result card to post in the chat.

## 1.5 User stories (MVP)

| ID | Story | Acceptance |
|---|---|---|
| US-01 | As a new user I can sign up with email, Apple or Google | Under 60 s; 16+ declaration required |
| US-02 | I can auto-fill a legal squad and edit it | Always ≤ 100M, 2 goalkeepers and 13 outfield players, max 3 per club |
| US-03 | I can filter 15,000 players | Results in < 200 ms on a mid-range Android phone |
| US-04 | I can drag players between pitch and bench | Illegal moves are blocked with a reason |
| US-05 | I can transfer players and see the cost first | Free, relief and −4 transfers shown before confirming |
| US-06 | I can set captain, vice-captain and one chip | Lock rules from D2 enforced by the server |
| US-07 | I can follow live points | Updates within 90 s of the data provider |
| US-08 | I can see why a player got his points | Line-by-line breakdown with multiplier |
| US-09 | I can view a player's analytics | Radar, percentiles, form, price and points history |
| US-10 | I can create a head-to-head league and share a link | Link opens the app or store, then joins |
| US-11 | I can join global leagues and earn cosmetics | Rewards granted within 24 h of the league ending |
| US-12 | I can buy and equip cosmetics | Restores on a new device; refund removes the item |
| US-13 | I can browse Rising Stars, Best Value and Hidden Gems | Refreshed weekly |
| US-14 | I can keep a watchlist | Up to 50 players |
| US-15 | I can delete my account in the app | Completed immediately |
| US-16 | I can change my mix of positions in Edit squad | Five places per line; several changes in one save; cost shown first |
| US-17 | I can earn coins and open regional packs | Coins only from playing; chances and players shown before opening |
| US-19 | I can share my gameweek result as an image | Works from the gameweek summary; no real photos, badges or logos |
| US-20 | I can show players I signed before they were popular | Profile shows ownership when signed and now |
| US-18 | I can find players from leagues I don't follow | One suggestion per league in Discover, and a market filter |

**After launch** (rules in D2 2.14, dates in D7 7.7)

| ID | Story | Acceptance |
|---|---|---|
| US-21 | I can see my all-time record against a friend | Wins, draws, losses, biggest win and current streak, across leagues and seasons |
| US-22 | My league gets titles every week | Best captain, worst bench and best find, once the gameweek is final |
| US-23 | I can play for my country | Weekly match against another country, and a table |
| US-24 | I can take on a theme week | Optional; uses the squad I already have |
| US-25 | I can run a squad with a friend | Both can change it; a log shows who did what |

## 1.6 Scope (MoSCoW)

| Must (MVP) | Should (MVP if on schedule) | Could (post-MVP) | Won't (season 1) |
|---|---|---|---|
| Auth, onboarding, squad builder | | Season pass, free and paid | Real-money play |
| Pitch lineup with drag and drop | Lock-screen score widgets | Gems and consumable IAP | Paid random packs, selling coins, trading |
| Transfers, captain, 4 chips | Rival comparison view | Free-text chat with moderation | Player photos, club badges |
| Rolling locks, auto-subs | Goal push alerts | Heat maps, if a provider supplies them | Women's leagues, cups |
| Scoring engine, multipliers, weekly prices | | Knockout cups, draft mode | Web app |
| Analytics profile | Spanish and Portuguese (Brazil) | More leagues (Croatia, Czechia, Nigeria, India) | User-generated images |
| Private H2H leagues, preset reactions | | Goal-celebration animations beyond 4 | |
| 6 global leagues, leaderboards | | Rivalry page, league awards, theme weeks, country vs country, co-managers (planned, D7 7.7) |  |
| | | Scout subscription with deeper data views (not gameplay) | |
| 40 cosmetics, shop, inventory | | | |
| Earned coins and regional packs | | | |
| Shareable result card | | | |
| Scout record on the profile (pre-season update) | | | |
| Discovery feed, watchlist, push reminders | | | |

"Should" items are the first cuts. D7 lists the cut order.

## 1.7 Success metrics

Definitions are fixed before launch so nobody can move them later.

| Metric | Definition | Target at 90 days |
|---|---|---|
| Activation | New user completes a squad within 24 h of install | 55% |
| D1 / D7 / D30 retention | Opens the app on that day | 40% / 22% / 12% |
| Weekly manager rate | Monthly users who make ≥ 1 transfer or lineup change per gameweek | 50% |
| Squads completed | Total legal squads | 10,000 |
| Private leagues created | Leagues with ≥ 4 members | 600 |
| **Discovery rate (north star)** | Share of started players from tiers B–E | ≥ 45% |
| Analytics depth | Weekly users opening ≥ 3 player profiles | 35% |
| Payer conversion | Payers / monthly users | 2.0% |
| ARPPU | Net revenue / payers, monthly | $5.00 |
| Crash-free sessions | From crash reporting | ≥ 99.5% |

Assumption: targets are planning values based on typical free-to-play and fantasy patterns. Replace them with your own baselines after 4 gameweeks.

## 1.8 Monetisation

- **Shop:** non-consumable cosmetics at fixed prices. Buyers see the exact item before paying.
- **Season pass (post-MVP):** $7.99 per global season, cosmetics only, sold as one product per season with no auto-renewal.
- **Coins are never sold.** They come only from playing (D2 2.12).
- **Gems (post-MVP):** cosmetics-only consumable currency, separate from coins, at $1.99 / $4.99 / $9.99. Left out of MVP because balances, refunds and expiry rules add support work without helping to prove demand.

| Rarity | Shop price | Also earnable | Example |
|---|---|---|---|
| Common | $0.99 | Yes, onboarding and streaks | Plain frame, striped pitch |
| Rare | $1.99 | Yes, top 25% in a global league | Animated frame, retro kit |
| Epic | $3.99 | Yes, top 5% | Night-match pitch, smoke celebration |
| Legendary | $5.99 for shop designs | Winners-only designs are never sold | "Season One Champion" title |

- Store fees: plan for 15% on both stores under the small-developer programmes. Enrol in Apple's Small Business Program before the first sale. See [Google's 2026 fee change](https://android-developers.googleblog.com/2026/03/a-new-era-for-choice-and-openness.html) and [a December 2026 comparison](https://futigo.io/insights/google-play-vs-app-store-fees-2026).
- Break-even at 10,000 monthly users: 2.0% payers × $5.00 = $1,000/month, against about $370 of running cost (D3 3.8).

**Fair-play rule, shown in the shop:** "Nothing here affects points, prices, transfers or league results."
