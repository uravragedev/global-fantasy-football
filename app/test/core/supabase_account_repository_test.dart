import 'dart:convert';
import 'dart:io';

import 'package:app/core/app_failure.dart';
import 'package:app/core/session/session_status.dart';
import 'package:app/core/session/supabase_account_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef _Answer = ({int status, Object? body});

/// Runs the real Supabase client against a small local server.
void main() {
  late HttpServer server;
  late SupabaseClient client;
  late SupabaseAccountRepository accounts;
  late Map<String, List<_Answer>> answers;
  late List<({String path, Map<String, String> query, String body})> requests;

  /// Queues the next answer for a path. The last one repeats.
  void answer(String path, int status, Object? body) =>
      (answers[path] ??= []).add((status: status, body: body));

  Future<void> expectFailure(String code, Future<void> Function() call) =>
      expectLater(
        call(),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', code)),
      );

  String token() {
    String part(Map<String, Object> json) =>
        base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
    return '${part({'alg': 'HS256', 'typ': 'JWT'})}.'
        '${part({'sub': 'user-1', 'exp': 4102444800})}.c2ln';
  }

  Map<String, Object> session() => {
    'access_token': token(),
    'token_type': 'bearer',
    'expires_in': 3600,
    'refresh_token': 'refresh-1',
    'user': {
      'id': 'user-1',
      'aud': 'authenticated',
      'created_at': '2027-01-01T00:00:00Z',
      'app_metadata': <String, Object>{},
      'user_metadata': <String, Object>{},
    },
  };

  Future<void> signIn() async {
    answer('/auth/v1/verify', 200, session());
    await accounts.verifyCode('ada@example.com', '123456');
  }

  setUp(() async {
    HttpOverrides.global = null; // the test binding blocks real requests
    answers = {};
    requests = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    // ignore: cascade_invocations, the callback is long
    server.listen((request) async {
      requests.add((
        path: request.uri.path,
        query: request.uri.queryParameters,
        body: await utf8.decodeStream(request),
      ));
      final queue = answers[request.uri.path];
      final next = queue == null
          ? (status: 404, body: {'message': 'no answer queued'})
          : (queue.length > 1 ? queue.removeAt(0) : queue.first);
      request.response
        ..statusCode = next.status
        ..headers.contentType = ContentType.json
        ..headers.set('x-supabase-api-version', '2024-01-01');
      if (next.body != null) request.response.write(jsonEncode(next.body));
      await request.response.close();
    });
    client = SupabaseClient(
      'http://${server.address.host}:${server.port}',
      'sb_publishable_test',
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
      postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
    );
    accounts = SupabaseAccountRepository(client);
  });

  tearDown(() async {
    await client.dispose();
    await server.close(force: true);
  });

  test('asks for a code and signs in with it', () async {
    answer('/auth/v1/otp', 200, <String, Object>{});
    await accounts.sendCode('ada@example.com');
    expect(accounts.isSignedIn, isFalse);
    await signIn();
    expect(accounts.isSignedIn, isTrue);
    final sent = jsonDecode(requests.last.body) as Map<String, dynamic>;
    expect(sent, containsPair('token', '123456'));
    expect(sent, containsPair('type', 'email'));
  });

  test('explains each sign-in error', () async {
    for (final (status, code, expected) in [
      (403, 'otp_expired', FailureCodes.invalidCode),
      (429, 'over_email_send_rate_limit', FailureCodes.rateLimited),
      (429, 'over_request_rate_limit', FailureCodes.rateLimited),
      (400, 'email_address_invalid', FailureCodes.invalidEmail),
      (500, 'unexpected_failure', FailureCodes.offline),
      (422, 'something_new', FailureCodes.unknown),
    ]) {
      answers.clear();
      answer('/auth/v1/verify', status, {'code': code, 'message': code});
      await expectFailure(
        expected,
        () => accounts.verifyCode('ada@example.com', '1'),
      );
    }
    expect(accounts.isSignedIn, isFalse);
  });

  test('reports an unreachable server', () async {
    await server.close(force: true);
    await expectFailure(
      FailureCodes.offline,
      () => accounts.sendCode('ada@example.com'),
    );
  });

  test('needs a session for account data', () async {
    await expectFailure(FailureCodes.sessionExpired, accounts.loadStatus);
    await expectFailure(
      FailureCodes.sessionExpired,
      () => accounts.createProfile(username: 'ada'),
    );
    expect(requests, isEmpty);
  });

  test('finds what the user still has to do', () async {
    await signIn();
    const profile = {'user_id': 'user-1'};
    answer('/rest/v1/profiles', 200, <Object>[]);
    expect(await accounts.loadStatus(), SessionStatus.needsProfile);

    answers['/rest/v1/profiles'] = [
      (status: 200, body: [profile]),
    ];
    answer('/rest/v1/squads', 200, <Object>[]);
    expect(await accounts.loadStatus(), SessionStatus.needsSquad);
    expect(
      requests.last.query,
      containsPair('seasons.status', 'neq.completed'),
    );
    // A co-manager owns no squad. Row-level security shows only own and
    // shared squads (supabase/tests/social.test.ts).
    expect(requests.last.query.keys, isNot(contains('user_id')));

    answers['/rest/v1/squads'] = [
      (
        status: 200,
        body: [
          {
            'id': 1,
            'seasons': {'status': 'active'},
          },
        ],
      ),
    ];
    expect(await accounts.loadStatus(), SessionStatus.ready);
  });

  test('saves the profile with the age confirmation', () async {
    await signIn();
    answer('/rest/v1/profiles', 201, null);
    await accounts.createProfile(username: 'ada', countryCode: 'GH');
    expect(jsonDecode(requests.last.body), {
      'user_id': 'user-1',
      'username': 'ada',
      'country_code': 'GH',
      'is_16_plus': true,
    });
  });

  group('when the username exists already', () {
    const conflict = {'code': '23505', 'message': 'duplicate key'};

    test('it is taken by somebody else', () async {
      await signIn();
      answer('/rest/v1/profiles', 409, conflict);
      answer('/rest/v1/profiles', 200, <Object>[]);
      await expectFailure(
        FailureCodes.usernameTaken,
        () => accounts.createProfile(username: 'ada'),
      );
    });

    test('it is our own from a try whose answer was lost', () async {
      await signIn();
      answer('/rest/v1/profiles', 409, conflict);
      answer('/rest/v1/profiles', 200, [
        {'user_id': 'user-1'},
      ]);
      await accounts.createProfile(username: 'ada');
    });
  });

  test('asks the server for free usernames', () async {
    await signIn();
    answer('/rest/v1/rpc/suggest_usernames', 200, ['ada101', 'ada202']);
    expect(await accounts.suggestUsernames('ada'), ['ada101', 'ada202']);
    expect(jsonDecode(requests.last.body), {'p_username': 'ada'});
  });

  test('signs out on the phone even when the server is away', () async {
    await signIn();
    var ended = 0;
    final subscription = accounts.sessionEnded.listen((_) => ended++);
    await server.close(force: true);
    await accounts.signOut();
    await pumpEventQueue();
    expect(accounts.isSignedIn, isFalse);
    expect(ended, 0, reason: 'the user did this, not the server');
    await subscription.cancel();
  });

  test('tells when the server ends the session', () async {
    await signIn();
    var ended = 0;
    final subscription = accounts.sessionEnded.listen((_) => ended++);
    answer('/auth/v1/token', 400, {
      'code': 'refresh_token_not_found',
      'message': 'Invalid Refresh Token',
    });
    await expectLater(
      client.auth.refreshSession(),
      throwsA(isA<AuthException>()),
    );
    await pumpEventQueue();
    expect(ended, 1);
    expect(accounts.isSignedIn, isFalse);
    await subscription.cancel();
  });
}
