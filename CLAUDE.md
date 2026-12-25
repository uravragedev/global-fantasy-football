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
