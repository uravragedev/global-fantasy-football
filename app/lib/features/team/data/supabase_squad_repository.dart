import 'dart:async';

import 'package:app/core/supabase_failure.dart';
import 'package:app/domain/models/enums.dart';
import 'package:app/domain/models/squad.dart';
import 'package:app/domain/models/team.dart';
import 'package:app/domain/rules/transfer_rules.dart';
import 'package:app/features/team/data/squad_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef _Json = Map<String, dynamic>;

const _playerColumns =
    'id, name, position, availability, current_price, is_selectable, '
    'clubs(id, short_name, primary_colour, secondary_colour, '
    'leagues(activity))';

class SupabaseSquadRepository implements SquadRepository {
  const SupabaseSquadRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Team?> fetchCurrent() async {
    final squad = await guardRequest(
      () => _client
          .from('squads')
          .select(
            'id, name, version, bank, free_transfers, relief_transfers, '
            'joined_gameweek_id, seasons!inner(status)',
          )
          .neq('seasons.status', 'completed')
          .limit(1)
          .maybeSingle(),
    );
    if (squad == null) return null;
    final squadId = squad['id'] as int;
    final (week, purchases) = await (
      guardRequest(
        () => _client
            .from('squad_gameweeks')
            .select(
              'gameweek_id, captain_id, vice_captain_id, chip, '
              'spotlight_player_id, hit_points, '
              'gameweeks!inner(number, status, closes_at), '
              'lineup_players(slot, is_eligible, players($_playerColumns))',
            )
            .eq('squad_id', squadId)
            .order('gameweek_id', ascending: false)
            .limit(1)
            .single(),
      ),
      guardRequest(
        () => _client
            .from('squad_players')
            .select('player_id, purchase_price, card_market_price')
            .eq('squad_id', squadId),
      ),
    ).wait.unwrapped;

    final gameweekId = week['gameweek_id'] as int;
    final gameweek = week['gameweeks'] as _Json;
    final lineup = (week['lineup_players'] as List).cast<_Json>();
    final fixtures = await _fixtures(gameweekId, {
      for (final row in lineup) ?_clubId(row['players'] as _Json),
    });
    final bought = {for (final row in purchases) row['player_id'] as int: row};

    return Team(
      gameweekNumber: gameweek['number'] as int,
      closesAt: gameweek['status'] == 'open'
          ? DateTime.parse(gameweek['closes_at'] as String)
          : null,
      info: {
        for (final row in lineup)
          (row['players'] as _Json)['id'] as int: _info(
            row['players'] as _Json,
            fixtures,
          ),
      },
      squad: Squad(
        id: squadId,
        name: squad['name'] as String,
        gameweekId: gameweekId,
        version: squad['version'] as int,
        bankTenths: _tenths(squad['bank']),
        freeTransfers: squad['free_transfers'] as int,
        reliefTransfers: squad['relief_transfers'] as int,
        isEntryGameweek: squad['joined_gameweek_id'] == gameweekId,
        captainId: week['captain_id'] as int,
        viceCaptainId: week['vice_captain_id'] as int,
        chip: _chip(week['chip'] as String?),
        spotlightPlayerId: week['spotlight_player_id'] as int?,
        hitPoints: week['hit_points'] as int,
        players: [
          for (final row in lineup)
            _squadPlayer(
              row,
              bought[(row['players'] as _Json)['id']]!,
              fixtures,
            ),
        ],
      ),
    );
  }

  @override
  Future<int> saveLineup(Squad squad) => guardRequest(
    () => _client.rpc<int>(
      'save_lineup',
      params: {
        'p_squad_id': squad.id,
        'p_player_ids': squad.idsInSlotOrder,
        'p_captain_id': squad.captainId,
        'p_vice_captain_id': squad.viceCaptainId,
        'p_version': squad.version,
      },
    ),
  );

  @override
  Future<void> saveSquad(
    Squad original, {
    required List<int> playerIds,
    required int captainId,
    required int viceCaptainId,
  }) => guardRequest(
    () => _client.rpc<dynamic>(
      'save_squad',
      params: {
        'p_squad_id': original.id,
        'p_player_ids': playerIds,
        'p_captain_id': captainId,
        'p_vice_captain_id': viceCaptainId,
        'p_card_player_ids': const <int>[],
        'p_version': original.version,
      },
    ),
  );

  @override
  Future<List<MarketPlayer>> searchPlayers({
    required int gameweekId,
    required Position position,
    String query = '',
  }) async {
    // `%` and `_` have a meaning in `ilike`, so they are not searched for.
    final text = query.toLowerCase().replaceAll(RegExp(r'[%_\\]'), '').trim();
    final rows = await guardRequest(() {
      final filter = _client
          .from('players')
          .select(_playerColumns)
          .eq('is_selectable', true)
          .eq('position', position.name.toUpperCase());
      return (text.isEmpty ? filter : filter.ilike('search_name', '%$text%'))
          .order('current_price', ascending: false)
          .limit(50);
    });
    final fixtures = await _fixtures(gameweekId, {
      for (final row in rows) ?_clubId(row),
    });
    return [
      for (final row in rows)
        if (_clubId(row) case final clubId?)
          (
            player: IncomingPlayer(
              playerId: row['id'] as int,
              position: position,
              clubId: clubId,
              priceTenths: _tenths(row['current_price']),
              isSelectable: row['is_selectable'] as bool,
              locksAt: fixtures[clubId]?.kickoffAt,
            ),
            info: _info(row, fixtures),
          ),
    ];
  }

  @override
  Future<void> createTestSquad() async {
    final rows = await guardRequest(
      () => _client
          .from('players')
          .select('id, position, club_id')
          .eq('is_selectable', true)
          .not('club_id', 'is', null)
          .order('current_price')
          .limit(1000),
    );
    const shape = [
      Position.gk, Position.def, Position.def, Position.def, Position.def, //
      Position.mid, Position.mid, Position.mid, Position.mid, //
      Position.fwd, Position.fwd, //
      Position.gk, Position.def, Position.mid, Position.fwd,
    ];
    final ids = <int>[];
    final perClub = <int, int>{};
    for (final position in shape) {
      final row = rows.firstWhere(
        (row) =>
            _position(row) == position &&
            !ids.contains(row['id']) &&
            (perClub[row['club_id']] ?? 0) < maxPlayersPerClub,
      );
      ids.add(row['id'] as int);
      perClub.update(row['club_id'] as int, (n) => n + 1, ifAbsent: () => 1);
    }
    await guardRequest(
      () => _client.rpc<dynamic>(
        'create_squad',
        params: {
          'p_name': 'Test squad',
          'p_player_ids': ids,
          'p_captain_id': ids[9],
          'p_vice_captain_id': ids[5],
        },
      ),
    );
  }

  /// The first match of each club. It decides when its players lock.
  Future<Map<int, _Match>> _fixtures(int gameweekId, Set<int> clubIds) async {
    if (clubIds.isEmpty) return const {};
    final clubs = '(${clubIds.join(',')})';
    final rows = await guardRequest(
      () => _client
          .from('fixtures')
          .select(
            'home_club_id, away_club_id, kickoff_at, '
            'home:clubs!fixtures_home_club_id_fkey(short_name), '
            'away:clubs!fixtures_away_club_id_fkey(short_name)',
          )
          .eq('gameweek_id', gameweekId)
          .not('status', 'in', '(postponed,cancelled)')
          .or('home_club_id.in.$clubs,away_club_id.in.$clubs')
          .order('kickoff_at'),
    );
    final matches = <int, _Match>{};
    for (final row in rows) {
      final kickoffAt = DateTime.parse(row['kickoff_at'] as String);
      _Match match({required bool isHome}) => (
        kickoffAt: kickoffAt,
        isHome: isHome,
        opponent:
            (row[isHome ? 'away' : 'home'] as _Json)['short_name'] as String,
      );
      matches
        ..putIfAbsent(row['home_club_id'] as int, () => match(isHome: true))
        ..putIfAbsent(row['away_club_id'] as int, () => match(isHome: false));
    }
    return matches;
  }
}

typedef _Match = ({DateTime kickoffAt, bool isHome, String opponent});

int _tenths(Object? millions) => ((millions! as num) * 10).round();

int? _clubId(_Json player) => (player['clubs'] as _Json?)?['id'] as int?;

Position _position(_Json player) =>
    Position.values.byName((player['position'] as String).toLowerCase());

Chip? _chip(String? value) => switch (value) {
  'wildcard' => Chip.wildcard,
  'triple_captain' => Chip.tripleCaptain,
  'bench_boost' => Chip.benchBoost,
  'spotlight' => Chip.spotlight,
  _ => null,
};

int _colour(String hex) => 0xFF000000 | int.parse(hex.substring(1), radix: 16);

SquadPlayer _squadPlayer(
  _Json row,
  _Json purchase,
  Map<int, _Match> fixtures,
) {
  final player = row['players'] as _Json;
  final club = player['clubs'] as _Json?;
  final card = purchase['card_market_price'];
  return SquadPlayer(
    playerId: player['id'] as int,
    position: _position(player),
    clubId: _clubId(player) ?? 0,
    purchasePriceTenths: _tenths(purchase['purchase_price']),
    currentPriceTenths: _tenths(player['current_price']),
    cardMarketPriceTenths: card == null ? null : _tenths(card),
    slot: row['slot'] as int,
    isEligible: row['is_eligible'] as bool,
    isLeagueDormant: (club?['leagues'] as _Json?)?['activity'] != 'active',
    locksAt: fixtures[_clubId(player)]?.kickoffAt,
  );
}

PlayerInfo _info(_Json player, Map<int, _Match> fixtures) {
  final club = player['clubs'] as _Json?;
  final match = fixtures[_clubId(player)];
  return PlayerInfo(
    name: player['name'] as String,
    clubId: _clubId(player) ?? 0,
    clubShortName: club?['short_name'] as String? ?? '',
    primaryColour: _colour(club?['primary_colour'] as String? ?? '#64748B'),
    secondaryColour: _colour(club?['secondary_colour'] as String? ?? '#E2E8F0'),
    availability: Availability.values.byName(player['availability'] as String),
    opponent: match?.opponent,
    isHome: match?.isHome ?? false,
  );
}

extension<A, B> on Future<(A, B)> {
  /// Reports the first failure itself, not the wrapper around both requests.
  Future<(A, B)> get unwrapped async {
    try {
      return await this;
    } on ParallelWaitError<dynamic, (AsyncError?, AsyncError?)> catch (error) {
      final (first, second) = error.errors;
      Error.throwWithStackTrace(
        (first ?? second)!.error,
        (first ?? second)!.stackTrace,
      );
    }
  }
}
