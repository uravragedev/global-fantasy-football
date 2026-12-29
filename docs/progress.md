# Progress

| Prompt | Status on 26 December 2026 |
|---|---|
| P01 Scaffold | Done for Android. iOS staging and production schemes need a Mac |
| P02 Database | Done. Migrations 0010 and 0011 add flexible squads, coins and packs. 0012 adds free username suggestions and enforces 16+ |
| P03 Domain models and rules | Done. Compiled and tested in CI |
| P04 CI and coverage check | CI done. Sportmonks allows commercial use. The real coverage result waits for a trial token |
| P05 Design system | Done, in white and blue with a green pitch |
| P06 Router and app shell | Done. Screens are placeholders; sign-in is simulated |
| P07 Sign-in | Email code, onboarding and browsing done. Not tried with a real Supabase project. Apple and Google wait for developer accounts |
| P10 Scoring engine | Done. All golden vectors match. Uses test matches until P09 brings real ones |
| P13 Team screen | Lineup mode and Edit squad done. Not tried with a real Supabase project or on a phone. Uses a generated test squad until P15 |
| P16 Weekly job | Done: close, finalise and daily standings, checked with a simulated season of 45 gameweeks. Prices wait for P12. Needs a computer that is always on, and `DATABASE_URL` |
| P32–P36 Social features | Done: awards, rivalry, theme weeks, country weeks, co-managers, and the basic part of P20 (create, join, start, table). Checked with a simulated season of 231 managers. Not tried on a phone |

**Next:** try P07 and P13 with the staging project (docs/manual-tests.md). P08 waits for the coverage check.

**Decisions on 25 December 2026**
- Free outfield mix instead of 2-5-5-3, with an Edit squad mode.
- White backgrounds, blue accents, green pitch.
- Packs open only with earned coins. Nothing in that system is sold.
- Following a league needs a new table. Propose it in P22; it is not in the database yet.

**Sportmonks, December 2026**
- Commercial use, storage, our own data files, and app plus website confirmed by email (docs/03 3.3).
- The data files become private, behind a file gate (docs/03 3.1). Built in P14.
- Open: data for Colombia, South Korea, Egypt and South Africa (Q4).
- The trial is 14 days, needs a card and is for new users only. Start it when the coverage script can be run the same day.

**Decisions on 26 December 2026**
- Shareable result card moves into the MVP (P31). Scout record comes as a pre-season update (P30), when there is spare time.
- The free season-pass track is cut. Its 5 days were never in the capacity table, so this frees no time.

**Decisions on 29 December 2026**
- Five social features: league awards, rivalry page, theme weeks, country weeks and co-managers (docs/02 2.14, prompts P32–P36). Built right away instead of after launch.
- Someone who already has a squad cannot become a co-manager.
- Country week is played in the real international breaks, on the scores of the gameweeks before them.
- The weekly job uses a simple loop instead of `croner`, so no package was added.
- PRs #1 to #5 merged into `main`. The Android app builds.

**Changes made while building**
- P13: the player picker in Edit squad is a simple list of 50. The market (P17) replaces it. Card players cannot be picked there until P29.
- P13: if the captain leaves the squad in Edit squad, the armband goes to the vice-captain, then to the most expensive starter who has not started.
- P13: the cost shown in Edit squad uses 4 points per extra transfer from the app. The server uses the gameweek's configuration, and its answer counts.
- P13: Points mode of the Team screen comes with live scores (P19).
- An invite code travels through sign-up in the address (`?join=ABCD1234`) and is saved on the phone until the user can join.
- The sign-in session is kept by `supabase_flutter` in shared_preferences, its default. `docs/06` names flutter_secure_storage for this. That package is not approved yet; decide before launch.
- The onboarding notice shows the invite code, not the league name. Reading the name before joining needs a new function. Propose it in P20.
- Player, compare, watchlist, leaderboards, shop, settings and invites open on top of the tabs. All other screens keep the tab bar.
- `SquadPlayer.isLeagueDormant` added, because the transfer preview needs it for relief transfers.
- `SwapProblem.spotlight` added, to match the `SPOTLIGHT_PLAYER` error in `save_lineup`.
- `material_ui` replaced `package:flutter/material.dart`, which Flutter has deprecated.
- Material Icons replaced Phosphor, to avoid another package.
- Text on pitch cards stops growing at 150%. The list view (P13) has no limit.
- The `details` format in `worker/src/coverage/schema.ts` is assumed from the xG format in Sportmonks' docs. Check it on the first real run.
