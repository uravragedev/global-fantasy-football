# 9. Risk Register and Open Questions

Scale: likelihood and impact from 1 (low) to 5 (high). This is planning input, not legal advice.

## 9.1 Risk register

| ID | Risk | L | I | Score | Mitigation | Trigger to act |
|---|---|---|---|---|---|---|
| R1 | **Provider withdraws or limits commercial use.** Permission was given by email in December 2026, but the public terms still say non-commercial | 1 | 5 | 5 | Keep the email as a PDF. Keep the subscription active while the app shows its data. Keep all provider code behind one interface. Fallback order in D3 3.3: API-Football, then a licensed Transfermarkt feed for squads only. Never scrape | Any change to the terms, or a notice from Sportmonks |
| R22 | **CDN files count as redistributing raw data.** Anyone who finds the address could download them | 2 | 4 | 8 | Ask Sportmonks (Q12). Publish only the fields a screen needs, with our own IDs and points, never raw provider responses | Sportmonks objects, or bulk downloads appear in the CDN logs |
| R2 | **Claims over player names, club names or fixtures** by leagues, unions or players | 2 | 5 | 10 | Text names and factual statistics only. No photos, badges, kits, logos or suggestion of endorsement. Lawyer review of the UK, EU, US and Brazil before launch | Any legal letter |
| R3 | **Solo developer overload or illness** | 4 | 4 | **16** | Gates and cut list in D7, buffers, runbook, weekly close resumes automatically. Name one person who can press "retry" | Two sprints late |
| R4 | Data quality varies in small leagues | 4 | 4 | **16** | Coverage gate, per-league disabled metrics, reserve leagues, 24 h correction window | A league under 95% complete for 2 weeks |
| R5 | Scoring feels unfair | 3 | 4 | 12 | Published formulas, breakdown on every score, hard clamps, simulation and replay, changes only for future weeks | > 5% of weekly users report points |
| R6 | Small-league stacking dominates | 3 | 3 | 9 | Fixture factor, club limit, small boost, price response. Monitor tier share of the top 1,000 squads | Tiers D–E above 35% of starters there |
| R7 | Price inflation or manipulation | 2 | 4 | 8 | Limits, eligibility, demand off at first, automatic stop (D2 2.10) | Typical squad above 112M |
| R8 | API cost or limit overrun | 2 | 3 | 6 | Users never trigger provider calls; budget at 47% of the limit; alert at 60% | Alert fires twice in a week |
| R9 | Hosting cost spike | 2 | 3 | 6 | CDN for shared data, analytics sampling, spend cap, weekly cost check | Forecast 25% above D3 3.8 |
| R10 | **Empty leagues at launch** | 4 | 4 | **16** | Global leagues start with every user inside; odd squads play the average; invites come before launch; country boards open at 100 squads | < 30% of users in a private league by GW3 |
| R11 | Store rejection for gambling or metadata | 3 | 4 | 12 | No odds, predictions or betting links; clear review notes; submit 8 weeks before GW1 | First rejection |
| R12 | Loot-box rules or age rating | 2 | 4 | 8 | Packs open only with coins earned by playing. Coins, packs and cards are never sold, and cosmetics are sold directly. Chances are shown first. Lawyer checks earned packs in Brazil, Belgium and the Netherlands, and how each store form counts them, before launch | Any proposal to sell coins, or a store question about packs |
| R21 | Coins widen the gap between strong and new managers | 3 | 3 | 9 | Everyone earns at least 50 a gameweek; 3-pack and 3-card limits; small discounts; `coin_rate` can change without a release | Top 10% of earners gain over 2% more points than the median |
| R13 | Users do not care about unknown leagues | 3 | 5 | **15** | Test before building: 20 interviews with the prototype in `research/`, judged against the random baseline in `research/interview-guide.md`. Auto-fill, Spotlight, Discover. Track discovery rate | Discovery rate < 25% in beta |
| R14 | League breaks confuse casual users | 4 | 3 | 12 | Badges, 4-week notice, relief transfers, ticker | Break questions above 20% of support |
| R15 | Wrong points after a provider correction | 3 | 3 | 9 | Versioned stats, idempotent rescoring, fixed finalisation time, audit log | Any manual rescore |
| R16 | Match manipulation in small leagues | 2 | 3 | 6 | No betting links or prizes of value; hold points when an official investigation is announced | Official notice |
| R17 | Harassment or offensive names | 3 | 2 | 6 | Preset reactions only, username filter, report and ban tools | > 10 reports a week |
| R18 | Privacy breach or deletion failure | 2 | 5 | 10 | Minimal data, RLS tests, EU hosting, deletion test in CI | Any failed deletion |
| R19 | AI-generated code contains hidden errors | 4 | 3 | 12 | Golden vectors, database tests, replay, personal review of the five critical areas (D8 8.0) | Same bug appears twice |
| R20 | Calendar disruption, such as a suspended league | 3 | 2 | 6 | Bound seasons, long stop on 3 July 2028, `ended` state | League silent for 21 days |

**First actions:** R1, R3, R4, R10 and R13. R1 and R13 can end the project cheaply in the first four weeks, so test both before building features.

## 9.2 Safe alternatives for protected assets

| Avoid | Use instead |
|---|---|
| Player photos, even those in the API | Generated silhouettes from `avatar_seed` |
| Club badges and league logos | Two-colour bars and the club's name as text |
| Real kits, sponsor marks, kit-maker stripes | 8 generic shirt patterns |
| Official competition names in marketing | "30 leagues on six continents" |
| Real players in store screenshots | Invented names |
| Card designs like FIFA/EA FC Ultimate Team | Own card shape and layout (D5 5.2) |
| Football Manager wording or attribute names | Own six axes (D2 2.9) |

Provider image links do not include a licence to use the images. Do not use them "for now" in beta builds.

## 9.3 Open questions

| # | Question | Owner | Needed by | Default if unanswered |
|---|---|---|---|---|
| Q1 | Will Sportmonks confirm commercial use and caching in writing? | You | **Answered: yes, December 2026** | – |
| Q2 | Which name is free as a trademark, domain and in both stores? | You | 31 Jan | Keep [AppName]; nothing depends on it |
| Q3 | Is the developer really full time? | You | Now | Plan for 11–12 months or apply cuts |
| Q4 | Do the Colombia, Korea, Egypt and South Africa feeds include defensive stats and ratings? Sportmonks says to check each league | You run the coverage script | 17 Jan | Disable those bonuses for that league, or use a reserve league |
| Q5 | Personal or company developer accounts? | You | 31 Jan | Company: better liability position, and different Google testing rules |
| Q6 | Which countries need age checks at launch? | Lawyer | May | Launch without those countries |
| Q7 | Do final multiplier values survive the replay with real data? | Developer | 14 Mar | Boost 1.00 for all tiers; the simulation shows this is fair |
| Q8 | Do Egypt and other late-finishing leagues end before 3 July 2028? | Developer | July 2027 | The long stop applies |
| Q9 | Are global rewards subject to prize-promotion rules? | Lawyer | May | Cosmetics have no cash value and cannot be transferred; publish short rules |
| Q11 | Are free, earned random packs acceptable in every launch country? | Lawyer | May | Switch packs off in that country |
| Q12 | May our own app load processed statistics from files on our CDN? | You ask Sportmonks | Before the first public files | Keep files on staging only |
| Q13 | Does one subscription cover the app and its website? | You ask Sportmonks | Before the website shows data | The website shows no Sportmonks data |
| Q10 | Who answers support during the first four gameweeks? | You | July | Developer, 1 hour a day, with canned replies |

## 9.4 Requirement check

| Requirement | Where |
|---|---|
| 15 players, 2 GK and a free outfield mix, edited in one mode | D2 2.1; enforced in `create_squad`, `save_squad` |
| Coins for relative performance; rotating regional packs | D2 2.12; D4 migration 0011; D5 screen 13 |
| 100M budget, max 3 per club | D2 2.1; same functions |
| Dynamic prices from form, ownership and advanced stats | D2 2.10; `player_prices.components` |
| 30 leagues, about 15,000 players | D2 2.5: 536 clubs × about 27 = 14,500 |
| League-difficulty multiplier with worked proof | D2 2.5, 2.7 |
| Season ends when all global leagues end | D2 2.3, with a 3 July long stop as the one exception |
| Private head-to-head leagues | D2 2.11; D4 `start_private_league` |
| Global leagues with cosmetic rewards | D2 2.11; `league_rewards` |
| Profile and pitch cosmetics | D2 2.11; D5 screen 9 |
| Ratings, goals and assists per player | `player_fixture_stats`; D5 screen 5 |
| Pitch-view lineup with drag and drop | D5 screen 3; P13 |
| Football Manager-style analytics | D2 2.9; D5 screen 5 |
| Modern, uncluttered UI in white and blue with a green pitch | D5 5.1–5.2 |
| Flutter, solo developer and designer, 6 months | D6, D7 |

**Requirements met with a change**

| Asked for | Delivered | Why |
|---|---|---|
| Progressive carries | Progression axis from dribbles, long balls and through balls | Not in the provider's player data |
| Heat map | Position map by formation slot | Not in the provider's player data |
| xA from the API | Own estimate, labelled "est." | Not in the provider's player data |
| Consumable IAP | Designed, but after MVP | Cuts support work before demand is proven |
| League chat or reactions | Preset reactions | Free text needs moderation and can raise the age rating |
