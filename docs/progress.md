# Progress

| Prompt | Status on 25 December 2026 |
|---|---|
| P01 Scaffold | Done for Android. iOS staging and production schemes need a Mac |
| P02 Database | Done. Tests pass on Supabase's local database in CI |
| P03 Domain models and rules | Done. Compiled and tested in CI |
| P04 CI and coverage check | CI done. Coverage script needs a Sportmonks token for the real result |
| P05 Design system | Done on `p05-design-system`, in blue and white |

**Next:** P06 router and app shell, then P07 sign-in. P08 waits for Sportmonks.

**Changes made while building**
- `SquadPlayer.isLeagueDormant` added, because the transfer preview needs it for relief transfers.
- `SwapProblem.spotlight` added, to match the `SPOTLIGHT_PLAYER` error in `save_lineup`.
- `material_ui` replaced `package:flutter/material.dart`, which Flutter has deprecated.
- Material Icons replaced Phosphor, to avoid another package.
- Text on pitch cards stops growing at 150%. The list view (P13) has no limit.
- The `details` format in `worker/src/coverage/schema.ts` is assumed from the xG format in Sportmonks' docs. Check it on the first real run.
