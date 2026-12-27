import 'dart:async';

import 'package:app/core/app_failure.dart';
import 'package:app/core/time/clock_provider.dart';
import 'package:app/domain/models/enums.dart';
import 'package:app/domain/models/squad.dart';
import 'package:app/domain/models/team.dart';
import 'package:app/domain/rules/transfer_rules.dart';
import 'package:app/features/team/data/squad_repository.dart';

import '../../domain/squad_builder.dart';

final DateTime _saturday = now;

/// Stands still at noon on a Saturday, until a test moves it.
class FakeClock implements Clock {
  DateTime time = _saturday;

  @override
  DateTime now() => time;
}

const _names = [
  'Seidel', 'Wouters', 'Falk', 'Galvan', 'Osei', 'Berrueta', 'Moberg', //
  'Changwon', 'Colton', 'Franken', 'Kuipers', 'Rashad', 'Redfern', //
  'Tarek', 'Marchal',
];
const _colours = [0xFFD32F2F, 0xFF1565C0, 0xFFF9A825, 0xFF2E7D32, 0xFF6A1B9A];

PlayerInfo infoFor(int id, {Availability? availability, String? name}) =>
    PlayerInfo(
      name: name ?? 'Ivo ${_names[(id - 1) % _names.length]}',
      clubId: id,
      clubShortName: 'C$id',
      primaryColour: _colours[id % _colours.length],
      secondaryColour: 0xFFFFFFFF,
      availability: availability ?? Availability.available,
      opponent: 'OPP',
      isHome: id.isEven,
    );

/// The squad of [buildSquad]. Every match starts in two hours.
Team buildTeam({
  Map<int, SquadPlayer Function(SquadPlayer)> edit = const {},
  int freeTransfers = 2,
  int bankTenths = 10,
  bool isEntryGameweek = false,
}) => Team(
  gameweekNumber: 12,
  closesAt: now.add(const Duration(days: 2)),
  info: {for (var id = 1; id <= 15; id++) id: infoFor(id)},
  squad: buildSquad(
    freeTransfers: freeTransfers,
    bankTenths: bankTenths,
    isEntryGameweek: isEntryGameweek,
    edit: {
      for (var slot = 1; slot <= 15; slot++)
        slot: (p) => (edit[slot] ?? (q) => q)(
          p.copyWith(locksAt: now.add(const Duration(hours: 2))),
        ),
    },
  ),
);

MarketPlayer marketPlayer(
  int id,
  Position position, {
  int price = 50,
  DateTime? locksAt,
}) => (
  player: IncomingPlayer(
    playerId: id,
    position: position,
    clubId: id,
    priceTenths: price,
    locksAt: locksAt ?? now.add(const Duration(hours: 2)),
  ),
  info: infoFor(id, name: 'New Player$id'),
);

/// A server in memory that checks versions like the real one.
class FakeSquads implements SquadRepository {
  FakeSquads({this.team});

  Team? team;
  List<MarketPlayer> market = [
    for (final (index, position) in Position.values.indexed)
      for (var i = 1; i <= 3; i++)
        marketPlayer(100 * (index + 1) + i, position),
  ];
  final List<String> calls = [];

  /// Thrown once by the next call.
  String? failNext;

  /// Holds the next save until it is completed.
  Completer<void>? hold;
  void Function()? onCreated;

  @override
  Future<Team?> fetchCurrent() async {
    _call('fetch');
    return team;
  }

  @override
  Future<int> saveLineup(Squad squad) async {
    await _wait();
    _call('saveLineup v${squad.version} ${squad.idsInSlotOrder.join(',')}');
    return _store(squad);
  }

  @override
  Future<void> saveSquad(
    Squad original, {
    required List<int> playerIds,
    required int captainId,
    required int viceCaptainId,
  }) async {
    await _wait();
    _call(
      'saveSquad v${original.version} ${playerIds.join(',')} '
      'C$captainId V$viceCaptainId',
    );
    final signed = {for (final m in market) m.player.playerId: m};
    team = team!.copyWith(
      info: {
        ...team!.info,
        for (final id in playerIds)
          if (signed[id] case final m?) id: m.info,
      },
    );
    _store(
      original.copyWith(
        captainId: captainId,
        viceCaptainId: viceCaptainId,
        players: [
          for (final (index, id) in playerIds.indexed)
            original.players
                    .where((p) => p.playerId == id)
                    .firstOrNull
                    ?.copyWith(slot: index + 1) ??
                SquadPlayer(
                  playerId: id,
                  position: signed[id]!.player.position,
                  clubId: id,
                  purchasePriceTenths: 50,
                  currentPriceTenths: 50,
                  slot: index + 1,
                  isEligible: true,
                  locksAt: signed[id]!.player.locksAt,
                ),
        ],
      ),
    );
  }

  @override
  Future<List<MarketPlayer>> searchPlayers({
    required int gameweekId,
    required Position position,
    String query = '',
  }) async {
    _call('search ${position.name} "$query"');
    return [
      for (final m in market)
        if (m.player.position == position && m.info.name.contains(query)) m,
    ];
  }

  @override
  Future<void> createTestSquad() async {
    _call('create');
    team = buildTeam();
    onCreated?.call();
  }

  int _store(Squad squad) {
    if (squad.version != team!.squad.version) {
      throw const AppFailure('STALE_VERSION');
    }
    team = team!.copyWith(squad: squad.copyWith(version: squad.version + 1));
    return squad.version + 1;
  }

  Future<void> _wait() async {
    final hold = this.hold;
    this.hold = null;
    await hold?.future;
  }

  void _call(String name) {
    calls.add(name);
    final code = failNext;
    failNext = null;
    if (code != null) throw AppFailure(code);
  }
}
