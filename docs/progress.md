# Progress

| Prompt | Status on 25 December 2026 |
|---|---|
| P01 Scaffold | Written. TypeScript side tested. Flutter side **not compiled yet** |
| P02 Database | Done: migrations, seed and 21 tests pass on PostgreSQL 16. Not yet run on Supabase itself |
| P03 Domain models and rules | Written with tests. **Not compiled yet** |
| P04 CI and coverage check | Script tested against a fake provider. Needs a Sportmonks token for the real result |

**Next:** run `npm run app:setup`, fix whatever it reports, commit, then P05.

**Changes made while building**
- `SquadPlayer.isLeagueDormant` added, because the transfer preview needs it for relief transfers.
- `SwapProblem.spotlight` added, to match the `SPOTLIGHT_PLAYER` error in `save_lineup`.
- The `details` format in `worker/src/coverage/schema.ts` is assumed from the xG format in Sportmonks' docs. Check it on the first real run.
