# 6. Flutter Project Structure

The Dart code here is a reference for the AI assistant. It has not been compiled, because no Flutter SDK was available when this was written. Prompt P03 (D8) compiles and tests it first.

## 6.1 Repository layout

```text
repo/
├─ CLAUDE.md                     # AI coding rules (D8 8.1); copy or link as AGENTS.md
├─ docs/                         # these nine documents
├─ app/                          # Flutter
│  ├─ lib/
│  │  ├─ main_staging.dart
│  │  ├─ main_production.dart
│  │  ├─ app/
│  │  │  ├─ app.dart             # MaterialApp.router
│  │  │  ├─ router.dart          # all routes
│  │  │  ├─ redirects.dart       # who may open what, as a pure function
│  │  │  ├─ app_shell.dart       # the five tabs
│  │  │  └─ bootstrap.dart       # Supabase, Sentry, RevenueCat init
│  │  ├─ core/
│  │  │  ├─ config/              # Env, remote config
│  │  │  ├─ session/             # account repository, session status, saved invite
│  │  │  ├─ errors/              # AppFailure, RPC code mapping
│  │  │  ├─ network/             # CdnClient, connectivity
│  │  │  ├─ storage/             # Drift database, secure storage
│  │  │  ├─ time/                # Clock provider (never DateTime.now() in features)
│  │  │  └─ analytics/
│  │  ├─ design_system/          # tokens, theme, components from D5 5.2
│  │  ├─ domain/                 # pure Dart: models + rules, no Flutter imports
│  │  │  ├─ models/
│  │  │  └─ rules/               # lineup_rules, transfer_rules, live_total
│  │  ├─ features/
│  │  │  ├─ auth/  onboarding/  squad_builder/  team/  market/  player/
│  │  │  ├─ discover/  packs/  leagues/  leaderboards/  shop/  profile/  settings/
│  │  │  └─ <feature>/
│  │  │     ├─ data/             # repository
│  │  │     ├─ application/      # notifiers
│  │  │     └─ presentation/     # screens, widgets
│  │  └─ l10n/                   # app_en.arb
│  ├─ test/                      # mirrors lib/
│  └─ patrol_test/
├─ packages/engine/              # TypeScript: scoring, pricing, analytics (pure)
├─ worker/                       # TypeScript: provider client, jobs, publisher
├─ supabase/
│  ├─ migrations/                # 0001–0011 from D4
│  ├─ functions/                 # Edge Functions
│  └─ tests/
└─ .github/workflows/
```

**Boundaries**
- `features` may import `domain`, `core` and `design_system`. A feature never imports another feature's `data` or `application`. Shared state moves to `domain` or `core`.
- `domain` imports only Dart packages, so rules run in fast unit tests.

## 6.2 Architecture choices

| Decision | Choice | Reason |
|---|---|---|
| State | Riverpod 3 with code generation | Compile-time safety, simple async states, easy overrides in tests |
| Navigation | go_router with `StatefulShellRoute` | Keeps each tab's state, supports deep links for invites |
| Models | freezed + json_serializable | Immutable state, exhaustive unions, less boilerplate |
| Local data | Drift (SQLite) | 15,000 players need indexed search and filters |
| Charts | fl_chart for lines and bars; `CustomPainter` for radar and position map | The radar needs dashed lines, markers and exact labels |
| Drag and drop | Flutter's `LongPressDraggable` and `DragTarget` | Built in; no package needed |

## 6.3 Packages

Versions were read in December 2026 from pub.dev pages or each project's source repository. A repository can be ahead of the published release, so add packages with `flutter pub add <name>` and commit the lockfile rather than typing versions by hand.

| Package | Version seen | Purpose |
|---|---|---|
| material_ui | 1.14.x | Material widgets. Replaces `package:flutter/material.dart`, which Flutter has deprecated |
| flutter_riverpod | 3.5.0 | State |
| riverpod_annotation / riverpod_generator | 4.0.x | Provider code generation |
| go_router | 18.2.1 | Routing |
| supabase_flutter | Latest stable 2.x (3.0 was in pre-release) | Auth, RPC, queries |
| freezed / freezed_annotation | 4.0.x | Immutable models |
| json_serializable / json_annotation | Latest stable | JSON |
| drift / drift_flutter | 2.36.x | Local database |
| http | Latest stable | CDN downloads |
| fl_chart | 1.3.x | Line and bar charts |
| flutter_svg | 2.x | Cosmetics and shirts |
| purchases_flutter | 12.6.x | RevenueCat |
| firebase_core / firebase_messaging | Matching pair chosen by pub | Push |
| google_sign_in | 7.2.x | Google sign-in |
| sign_in_with_apple | 8.2.x | Apple sign-in |
| app_links | 7.2.x | Invite links |
| sentry_flutter | 10.x | Crash reports |
| posthog_flutter | Latest stable | Product analytics |
| shared_preferences | 2.5.x | Saved invite code. `supabase_flutter` also keeps the session in it |
| flutter_secure_storage | Latest stable | Session storage. Decide before launch (see progress.md) |
| intl, share_plus, connectivity_plus, haptic feedback (SDK) | Latest stable | Utilities |
| Dev: build_runner, mocktail (1.0.x), patrol, very_good_analysis | Latest stable | Generation, tests, lints |

- Flutter: use the current stable release. go_router 18 needs Flutter 3.44 or later.
- **New packages need a reason.** Check publisher, last release and platform support before adding one.

## 6.4 Domain models

```dart
// domain/models/enums.dart
enum Position { gk, def, mid, fwd }

enum Tier { a, b, c, d, e }

enum Availability { available, doubtful, injured, suspended, left }

enum LeagueActivity { active, onBreak, ended }

enum Chip { wildcard, tripleCaptain, benchBoost, spotlight }
```

```dart
// domain/models/player.dart
import 'package:freezed_annotation/freezed_annotation.dart';

import 'enums.dart';

part 'player.freezed.dart';

/// Money is stored in tenths of a million (6.1M -> 61) to avoid double errors.
@freezed
abstract class Player with _$Player {
  const factory Player({
    required int id,
    required String name,
    required String searchName,
    required Position position,
    required int clubId,
    required int leagueId,
    required int priceTenths,
    required int priceDeltaTenths,
    required double ownershipPct,
    required double form,
    required double expectedPoints,
    required Availability availability,
    required bool isSelectable,
    required int avatarSeed,
    int? age,
    String? nationality,
    double? xgPer90, // estimate when League.hasXg is false
    double? xaPer90, // always an estimate
  }) = _Player;
}
```

```dart
// domain/models/squad.dart
import 'package:freezed_annotation/freezed_annotation.dart';

import 'enums.dart';

part 'squad.freezed.dart';

@freezed
abstract class SquadPlayer with _$SquadPlayer {
  const factory SquadPlayer({
    required int playerId,
    required Position position,
    required int clubId,
    required int purchasePriceTenths,
    required int currentPriceTenths,
    required int slot, // 1-11 starters, 12 bench GK, 13-15 bench
    required bool isEligible,
    @Default(false) bool isLeagueDormant, // league in break or ended
    int? cardMarketPriceTenths, // market price when signed with a card
    DateTime? locksAt, // null = no fixture this gameweek
  }) = _SquadPlayer;

  const SquadPlayer._();

  bool get isStarter => slot <= 11;

  bool isLockedAt(DateTime now) =>
      isEligible && locksAt != null && !now.isBefore(locksAt!);

  bool get isCardPlayer => cardMarketPriceTenths != null;

  int get sellPriceTenths {
    final change =
        currentPriceTenths - (cardMarketPriceTenths ?? purchasePriceTenths);
    final value = purchasePriceTenths + (change > 0 ? change ~/ 2 : change);
    return value < 0 ? 0 : value;
  }
}

@freezed
abstract class Squad with _$Squad {
  const factory Squad({
    required int id,
    required String name,
    required int gameweekId,
    required int version,
    required int bankTenths,
    required int freeTransfers,
    required int reliefTransfers,
    required List<SquadPlayer> players,
    required int captainId,
    required int viceCaptainId,
    Chip? chip,
    int? spotlightPlayerId,
    @Default(0) int hitPoints,
    @Default(false) bool isEntryGameweek,
  }) = _Squad;
}
```

```dart
// domain/models/points.dart
import 'package:freezed_annotation/freezed_annotation.dart';

part 'points.freezed.dart';
part 'points.g.dart';

@freezed
abstract class PointsLine with _$PointsLine {
  const factory PointsLine({
    required String key, // 'goal', 'assist', 'clean_sheet' ...
    required int count,
    required double base,
    required double mult,
    required double points,
  }) = _PointsLine;

  factory PointsLine.fromJson(Map<String, dynamic> json) =>
      _$PointsLineFromJson(json);
}

/// One row of live/{gameweek_id}.json: [points, minutes, fixtures_played].
@freezed
abstract class LivePlayerScore with _$LivePlayerScore {
  const factory LivePlayerScore({
    required double points,
    required int minutes,
    required int fixturesPlayed,
  }) = _LivePlayerScore;

  factory LivePlayerScore.fromRow(List<dynamic> row) => LivePlayerScore(
        points: (row[0] as num).toDouble(),
        minutes: (row[1] as num).toInt(),
        fixturesPlayed: (row[2] as num).toInt(),
      );
}
```

```dart
// domain/models/analytics.dart
import 'package:freezed_annotation/freezed_annotation.dart';

part 'analytics.freezed.dart';
part 'analytics.g.dart';

@freezed
abstract class PlayerAnalytics with _$PlayerAnalytics {
  const factory PlayerAnalytics({
    required int playerId,
    required String role,
    required int minutesSample,
    required Map<String, double> per90,
    required Map<String, double> pctLeague,
    required Map<String, double> pctGlobal,
    required Map<String, double> attributes, // six radar axes
    required double form,
    required double valueScore,
  }) = _PlayerAnalytics;

  const PlayerAnalytics._();

  bool get hasPercentiles => minutesSample >= 450;

  factory PlayerAnalytics.fromJson(Map<String, dynamic> json) =>
      _$PlayerAnalyticsFromJson(json);
}
```

Set `field_rename: snake` for json_serializable in `build.yaml`, so Dart `pctLeague` maps to `pct_league`.

## 6.5 Domain rules

```dart
// domain/rules/lineup_rules.dart
import '../models/enums.dart';
import '../models/squad.dart';

enum SwapProblem { sameZone, locked, goalkeeperOnly, formation, spotlight }

bool isValidFormation(int def, int mid, int fwd) =>
    [def, mid, fwd].every((count) => count >= 1 && count <= 5) &&
    def + mid + fwd == 10;

/// Returns null when the swap is legal. Mirrors save_lineup in D4.
SwapProblem? checkSwap(Squad squad, int aId, int bId, DateTime now) {
  final a = squad.players.firstWhere((p) => p.playerId == aId);
  final b = squad.players.firstWhere((p) => p.playerId == bId);

  // Two starters trading places changes nothing in the rules.
  if (a.isStarter && b.isStarter) return SwapProblem.sameZone;
  if (a.isLockedAt(now) || b.isLockedAt(now)) return SwapProblem.locked;
  if ((a.position == Position.gk) != (b.position == Position.gk)) {
    return SwapProblem.goalkeeperOnly;
  }
  if (a.isStarter == b.isStarter) return null; // bench order

  final leaving = a.isStarter ? a : b;
  final entering = a.isStarter ? b : a;
  if (leaving.playerId == squad.spotlightPlayerId) return SwapProblem.spotlight;

  int count(Position pos) =>
      squad.players.where((p) => p.isStarter && p.position == pos).length -
      (leaving.position == pos ? 1 : 0) +
      (entering.position == pos ? 1 : 0);

  return isValidFormation(
    count(Position.def),
    count(Position.mid),
    count(Position.fwd),
  )
      ? null
      : SwapProblem.formation;
}
```

If the leaving starter is captain or vice-captain, the entering player takes the armband in the draft. `save_lineup` rejects a captain on the bench.

## 6.6 State-management patterns

**Provider types**

| Data | Provider | Lifetime |
|---|---|---|
| Catalogue (Drift) | Stream provider | Kept alive |
| Manifest | Notifier polling every 60 s in the foreground | Kept alive |
| Squad | `AsyncNotifier`, optimistic writes | Kept alive |
| Live scores | Notifier polling only while watched | Auto-dispose |
| Player profile | Family by ID | Auto-dispose, cached 5 min |
| Filters | Notifier | Auto-dispose with the market tab |

**Optimistic update with rollback**

```dart
// features/team/application/squad_controller.dart
@Riverpod(keepAlive: true)
class SquadController extends _$SquadController {
  Timer? _debounce;
  Squad? _lastSaved;

  @override
  Future<Squad> build() async {
    ref.onDispose(() => _debounce?.cancel());
    final squad = await ref.watch(squadRepositoryProvider).fetchCurrent();
    _lastSaved = squad;
    return squad;
  }

  /// Returns a problem to show, or null when the swap was applied.
  SwapProblem? swap(int aId, int bId) {
    final current = state.requireValue;
    final problem = checkSwap(current, aId, bId, ref.read(clockProvider).now());
    if (problem != null) return problem;
    state = AsyncData(applySwap(current, aId, bId));
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 800), _save);
    return null;
  }

  Future<void> _save() async {
    final draft = state.requireValue;
    try {
      final version = await ref.read(squadRepositoryProvider).saveLineup(draft);
      // Keep edits made while the request was in flight.
      final latest = state.requireValue.copyWith(version: version);
      _lastSaved = draft.copyWith(version: version);
      state = AsyncData(latest);
    } on AppFailure catch (failure) {
      if (failure.code == 'STALE_VERSION') {
        ref.invalidateSelf();
      } else {
        state = AsyncData(_lastSaved!);
      }
      ref.read(messagesProvider.notifier).show(failure);
    }
  }
}
```

If the user edits again while a save is running, wait for that save before starting the next one. Otherwise the second request carries an old version. Cover this case in the tests for P13.

**Error mapping**

- Repositories turn `PostgrestException.message` codes from D4 4.5 into `AppFailure(code)`. Widgets never see raw exceptions.
- `AppFailure.code` maps to an ARB key, so every message is translatable.

**Screen pattern**

```dart
switch (ref.watch(squadControllerProvider)) {
  AsyncData(:final value) => TeamView(squad: value),
  AsyncError(:final error) => ErrorState.from(error, onRetry: retry),
  _ => const TeamSkeleton(),
}
```

## 6.7 Performance budget

| Item | Budget | How |
|---|---|---|
| Cold start to usable | < 2.5 s on a mid-range Android phone | Render cached squad first |
| Market filter | < 200 ms | Drift indexes, background isolate, 50 rows per page |
| Catalogue import | < 1.5 s, off the UI thread | One batch insert in a transaction |
| Drag | No dropped frames at 60 Hz | `RepaintBoundary` per card; no opacity layers |
| Download size | < 40 MB | SVG shirts, no photos |
