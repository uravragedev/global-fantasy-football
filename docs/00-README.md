# [AppName]: Build Pack

Global fantasy football app. Prepared 25 December 2026.

| # | Document | Read it when |
|---|---|---|
| 1 | [Product requirements](01-prd.md) | Deciding whether something belongs in the product |
| 2 | [Game design](02-game-design.md) | Any question about rules, points or prices |
| 3 | [Architecture](03-architecture.md) | Building or running the backend |
| 4 | [Database and API](04-database-and-api.md) | Writing SQL, RPC calls or repositories |
| 5 | [UI/UX](05-ui-ux.md) | Designing or building a screen |
| 6 | [Flutter structure](06-flutter-structure.md) | Starting any app code |
| 7 | [Roadmap](07-roadmap.md) | Planning each sprint |
| 8 | [Vibe-coding playbook](08-vibe-coding-playbook.md) | Starting each AI session |
| 9 | [Risks and open questions](09-risks-and-open-questions.md) | Weekly review |

## Name options

| Name | Why |
|---|---|
| **Breakout XI** | Says the promise directly: find the player before he breaks out |
| **Farpost** | A football term that also suggests distant places; short and easy to say |
| **Scoutline** | Puts scouting first; suits the analytics audience |
| **Thirty Leagues** | Plain claim no rival can copy easily; needs changing on expansion |
| **Next Eleven** | Forward-looking, and works for lineups and young players |

None has been checked for trademarks, domains or store conflicts. Do that before design work on a logo. The documents use [AppName].

## Five decisions to know first

1. **Players lock one by one at kickoff**, not at a weekly deadline (D2 2.2).
2. **Small leagues get a small boost, 1.00 to 1.08.** Simulation shows a large one would push top-league players out (D2 2.5).
3. **Shared data goes through a CDN**, so cost barely grows with users (D3 3.1).
4. **No photos or badges, and no paid random packs, ever.** Packs open only with coins earned by playing; coins can't be bought (D2 2.12, D9 9.2).
5. **Week 1 is a data-rights check, not coding** (D7 M0).

## What was tested, and what was not

| Item | Status |
|---|---|
| SQL migrations and RPCs | Tests pass on Supabase's local database in CI. Not run on hosted Supabase |
| Scoring examples and multipliers | Calculated in code |
| Price examples and economy limits | Calculated; season simulated with synthetic players |
| League strength and goals per match | Partly sourced, mostly estimates. Must be replaced with real data |
| Dart code | Compiled and tested in CI on every pull request. Not tried on a real phone |
| Costs | Supabase base plan and Sportmonks checked; other lines estimated |
| Data rights | Sportmonks confirmed commercial use, our data files, and app plus website by email |
| Legal position | Not reviewed by a lawyer |
