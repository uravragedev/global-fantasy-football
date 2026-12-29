# Global Fantasy Football

Fantasy football across 30 leagues. Working name only. Start with [docs/00-README.md](docs/00-README.md).

## Set up a computer

1. Install:
   - [Git](https://git-scm.com/downloads) and [Node 22](https://nodejs.org) (22.12 or later)
   - [Flutter](https://docs.flutter.dev/get-started/install) 3.50.4 or later, and [Android Studio](https://developer.android.com/studio)
   - [Docker Desktop](https://docs.docker.com/get-started/get-docker/), for the local database
   - Xcode, on a Mac only, for iOS builds
2. Run `flutter doctor` and fix anything marked with a cross under Flutter and Android.
3. In this folder:

```sh
npm install
npm run app:setup      # creates android/ and ios/, installs packages, generates code, runs checks
npm run db:start       # local database with all migrations and demo data
npm test
npm run test:db
```

The platform folders and lockfile are already in the repository, so `app:setup` only fills in what your computer needs.

## Everyday commands

| Command | Does |
|---|---|
| `cd app && flutter run --flavor staging -t lib/main_staging.dart --dart-define-from-file=env/staging.json` | Runs the app |
| `cd app && dart run build_runner watch` | Regenerates models while you edit |
| `npm run db:reset` | Rebuilds the local database |
| `psql postgresql://postgres:postgres@127.0.0.1:54322/postgres -f supabase/dev_open_gameweek.sql` | Opens gameweek 1 now, for local play |
| `npm run coverage:report` | Checks the data provider (needs `worker/.env`) |
| `npm run format && npm run lint && npm run typecheck` | Checks TypeScript |

## Screenshot tests

`app/test/design_system/goldens` holds images that CI compares on every pull request. When a visual change is intended, put `[update goldens]` in a commit message on a branch. GitHub redraws the images and commits them. Pull, look at them, and push again.

## Not done yet

- **iOS flavours.** Android has staging and production. iOS needs matching Xcode schemes, which must be made on a Mac. Until then, run iOS without `--flavor`.
- **Bundle ID.** `com.example.appname` is a placeholder. Change it before the first store upload; it cannot change afterwards.
- **Real provider payloads.** Worker tests use invented matches until the coverage check has run with a token.

## Layout

`app/` Flutter · `packages/engine/` scoring and pricing · `worker/` data jobs · `supabase/` database · `research/` user tests · `docs/` specification
