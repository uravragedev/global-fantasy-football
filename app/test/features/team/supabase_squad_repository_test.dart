import 'dart:convert';
import 'dart:io';

import 'package:app/core/app_failure.dart';
import 'package:app/domain/models/enums.dart';
import 'package:app/domain/models/team.dart';
import 'package:app/features/team/data/supabase_squad_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/squad_builder.dart';

/// Runs the real Supabase client against a small local server.
void main() {
  late HttpServer server;
  late SupabaseClient client;
  late SupabaseSquadRepository squads;
  late Map<String, ({int status, Object? body})> answers;
  late List<({String path, Map<String, String> query, Object? body})> requests;

  void answer(String path, Object? body, {int status = 200}) =>
      answers['/rest/v1/$path'] = (status: status, body: body);

  Map<String, Object?> player(int id, String position, {int? club}) => {
    'id': id,
    'name': 'Ada Player$id',
    'position': position,
    'availability': id == 2 ? 'injured' : 'available',
    'current_price': 6.1,
    'is_selectable': true,
    'clubs': club == null
        ? null
        : {
            'id': club,
            'short_name': 'C$club',
            'primary_colour': '#FF0000',
            'secondary_colour': '#00FF00',
            'leagues': {'activity': club == 3 ? 'break' : 'active'},
          },
  };

  setUp(() async {
    HttpOverrides.global = null; // the test binding blocks real requests
    answers = {};
    requests = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    // ignore: cascade_invocations, the callback is long
    server.listen((request) async {
      final body = await utf8.decodeStream(request);
      requests.add((
        path: request.uri.path,
        query: request.uri.queryParameters,
        body: body.isEmpty ? null : jsonDecode(body),
      ));
      final next =
          answers[request.uri.path] ??
          (status: 404, body: {'message': 'no answer'});
      request.response
        ..statusCode = next.status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(next.body));
      await request.response.close();
    });
    client = SupabaseClient(
      'http://${server.address.host}:${server.port}',
      'sb_publishable_test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
    );
    squads = SupabaseSquadRepository(client);
  });

  tearDown(() async {
    await client.dispose();
    await server.close(force: true);
  });

  void answerSquad() {
    answer('squads', [
      {
        'id': 7,
        'name': 'Ada FC',
        'version': 4,
        'bank': 1.5,
        'free_transfers': 3,
        'relief_transfers': 1,
        'joined_gameweek_id': 5,
        'seasons': {'status': 'active'},
      },
    ]);
    answer('squad_gameweeks', {
      'gameweek_id': 12,
      'captain_id': 1,
      'vice_captain_id': 2,
      'chip': 'triple_captain',
      'spotlight_player_id': null,
      'hit_points': 4,
      'gameweeks': {
        'number': 12,
        'status': 'open',
        'closes_at': '2027-08-16T10:00:00+00:00',
      },
      'lineup_players': [
        {'slot': 2, 'is_eligible': true, 'players': player(2, 'DEF', club: 3)},
        {'slot': 1, 'is_eligible': false, 'players': player(1, 'GK', club: 1)},
        {'slot': 3, 'is_eligible': true, 'players': player(9, 'MID')},
      ],
    });
    answer('squad_players', [
      {'player_id': 1, 'purchase_price': 5, 'card_market_price': 5.5},
      {'player_id': 2, 'purchase_price': 6.3, 'card_market_price': null},
      {'player_id': 9, 'purchase_price': 4, 'card_market_price': null},
    ]);
    answer('fixtures', [
      {
        'home_club_id': 1,
        'away_club_id': 8,
        'kickoff_at': '2027-08-14T14:00:00+00:00',
        'home': {'short_name': 'C1'},
        'away': {'short_name': 'C8'},
      },
      {
        'home_club_id': 9,
        'away_club_id': 1,
        'kickoff_at': '2027-08-15T14:00:00+00:00',
        'home': {'short_name': 'C9'},
        'away': {'short_name': 'C1'},
      },
    ]);
  }

  test('reads the squad of the newest gameweek', () async {
    answerSquad();
    final team = (await squads.fetchCurrent())!;
    final squad = team.squad;
    expect((squad.id, squad.version, squad.bankTenths), (7, 4, 15));
    expect((squad.freeTransfers, squad.reliefTransfers), (3, 1));
    expect((squad.captainId, squad.viceCaptainId), (1, 2));
    expect((squad.chip, squad.hitPoints), (Chip.tripleCaptain, 4));
    expect(squad.isEntryGameweek, isFalse);
    expect(squad.idsInSlotOrder, [1, 2, 9]);
    expect(team.gameweekNumber, 12);
    expect(team.closesAt, DateTime.utc(2027, 8, 16, 10));

    final keeper = squad.player(1);
    expect(keeper.position, Position.gk);
    expect((keeper.purchasePriceTenths, keeper.currentPriceTenths), (50, 61));
    expect((keeper.cardMarketPriceTenths, keeper.isEligible), (55, false));
    // The first of two matches decides.
    expect(keeper.locksAt, DateTime.utc(2027, 8, 14, 14));
    expect(team.info[1]!.opponent, 'C8');
    expect(team.info[1]!.isHome, isTrue);
    expect(team.info[1]!.primaryColour, 0xFFFF0000);

    expect(squad.player(2).isLeagueDormant, isTrue);
    expect(squad.player(2).locksAt, isNull);
    expect(team.info[2]!.isUnavailable, isTrue);
    expect(squad.player(9).isLeagueDormant, isTrue); // no club any more
    final fixtures = requests.last;
    expect(fixtures.query['gameweek_id'], 'eq.12');
    expect(fixtures.query['status'], 'not.in.(postponed,cancelled)');
  });

  test('knows when there is no squad and when the market is closed', () async {
    answer('squads', <Object>[]);
    expect(await squads.fetchCurrent(), isNull);
    answerSquad();
    final week = answers['/rest/v1/squad_gameweeks']!.body! as Map;
    (week['gameweeks'] as Map)['status'] = 'provisional';
    expect((await squads.fetchCurrent())!.closesAt, isNull);
  });

  test('saves the lineup in slot order', () async {
    answer('rpc/save_lineup', 5);
    final squad = buildSquad().copyWith(version: 4);
    expect(await squads.saveLineup(squad), 5);
    expect(requests.single.body, {
      'p_squad_id': 1,
      'p_player_ids': List.generate(15, (i) => i + 1),
      'p_captain_id': 10,
      'p_vice_captain_id': 6,
      'p_version': 4,
    });
  });

  test('saves an edited squad without cards', () async {
    answer('rpc/save_squad', {'version': 2});
    await squads.saveSquad(
      buildSquad(),
      playerIds: [3, 2, 1],
      captainId: 3,
      viceCaptainId: 2,
    );
    expect(requests.single.body, {
      'p_squad_id': 1,
      'p_player_ids': [3, 2, 1],
      'p_captain_id': 3,
      'p_vice_captain_id': 2,
      'p_card_player_ids': <int>[],
      'p_version': 1,
    });
  });

  test('passes the reason of a refusal on', () async {
    for (final code in ['STALE_VERSION', 'PLAYER_LOCKED']) {
      answer('rpc/save_lineup', {
        'code': 'P0001',
        'message': code,
      }, status: 400);
      await expectLater(
        squads.saveLineup(buildSquad()),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', code)),
      );
    }
  });

  test('a failure while loading is reported as itself', () async {
    answerSquad();
    answer('squad_players', {'message': 'down'}, status: 503);
    await expectLater(squads.fetchCurrent(), throwsA(isA<AppFailure>()));
  });

  test('searches by name and position', () async {
    answerSquad();
    answer('players', [player(5, 'FWD', club: 1), player(6, 'FWD')]);
    final List<MarketPlayer> found = await squads.searchPlayers(
      gameweekId: 12,
      position: Position.fwd,
      query: ' Ada%_ ',
    );
    expect(found.single.player.playerId, 5); // nobody without a club
    expect(found.single.player.priceTenths, 61);
    expect(found.single.player.locksAt, DateTime.utc(2027, 8, 14, 14));
    final query = requests.first.query;
    expect(query['search_name'], 'ilike.%ada%');
    expect(query['position'], 'eq.FWD');
    expect(query['is_selectable'], 'eq.true');
  });

  test('creates a legal test squad from cheap players', () async {
    answer('players', [
      for (var i = 0; i < 60; i++)
        {
          'id': i,
          'position': ['GK', 'DEF', 'MID', 'FWD'][i % 4],
          'club_id': i ~/ 10,
        },
    ]);
    answer('rpc/create_squad', 1);
    await squads.createTestSquad();
    final body = requests.last.body! as Map<String, dynamic>;
    final ids = (body['p_player_ids'] as List).cast<int>();
    expect(ids.toSet(), hasLength(15));
    expect(ids.map((id) => id % 4), [
      0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 0, 1, 2, 3, //
    ]);
    for (final club in {for (final id in ids) id ~/ 10}) {
      expect(ids.where((id) => id ~/ 10 == club).length, lessThanOrEqualTo(3));
    }
  });
}
