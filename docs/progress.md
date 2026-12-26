# Progress

| Prompt | Status on 26 December 2026 |
|---|---|
| P01 Scaffold | Done for Android. iOS staging and production schemes need a Mac |
| P02 Database | Done. Migrations 0010 and 0011 add flexible squads, coins and packs |
| P03 Domain models and rules | Done. Compiled and tested in CI |
| P04 CI and coverage check | CI done. Sportmonks allows commercial use. The real coverage result waits for a trial token |
| P05 Design system | Done on `p05-design-system`, in white and blue with a green pitch |
| P06 Router and app shell | Done on `p06-app-shell`. Screens are placeholders; sign-in is simulated |

**Next:** P07 sign-in, which needs a Supabase project and Apple and Google developer accounts. The Edit squad and Packs screens come in P13 and P29. P08 waits for the coverage check.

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

**Changes made while building**
- An invite code travels through sign-up in the address (`?join=ABCD1234`). It is lost if the app is fully closed before sign-up ends. P07 should store it.
- `docs/05` lets people browse before they sign up; P06 sends everyone who is signed out to Welcome. Decide in P07.
- Player, compare, watchlist, leaderboards, shop, settings and invites open on top of the tabs. All other screens keep the tab bar.
- `SquadPlayer.isLeagueDormant` added, because the transfer preview needs it for relief transfers.
- `SwapProblem.spotlight` added, to match the `SPOTLIGHT_PLAYER` error in `save_lineup`.
- `material_ui` replaced `package:flutter/material.dart`, which Flutter has deprecated.
- Material Icons replaced Phosphor, to avoid another package.
- Text on pitch cards stops growing at 150%. The list view (P13) has no limit.
- The `details` format in `worker/src/coverage/schema.ts` is assumed from the xG format in Sportmonks' docs. Check it on the first real run.
