import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef FakeRequest = ({String path, Map<String, String> query, Object? body});

/// A small local server for the real Supabase client.
class FakeSupabase {
  FakeSupabase._(this.client);

  final SupabaseClient client;
  final Map<String, ({int status, Object? body})> _answers = {};
  final List<FakeRequest> requests = [];

  static Future<FakeSupabase> start() async {
    HttpOverrides.global = null; // the test binding blocks real requests
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final fake = FakeSupabase._(
      SupabaseClient(
        'http://${server.address.host}:${server.port}',
        'sb_publishable_test',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
      ),
    );
    server.listen(fake._reply);
    addTearDown(() async {
      await fake.client.dispose();
      await server.close(force: true);
    });
    return fake;
  }

  /// What a table, or an RPC as `rpc/name`, returns.
  void answer(String path, Object? body, {int status = 200}) =>
      _answers['/rest/v1/$path'] = (status: status, body: body);

  FakeRequest request(String path) =>
      requests.lastWhere((r) => r.path == '/rest/v1/$path');

  Future<void> _reply(HttpRequest request) async {
    final body = await utf8.decodeStream(request);
    requests.add((
      path: request.uri.path,
      query: request.uri.queryParameters,
      body: body.isEmpty ? null : jsonDecode(body),
    ));
    final next =
        _answers[request.uri.path] ??
        (status: 404, body: {'message': 'no answer'});
    request.response
      ..statusCode = next.status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(next.body));
    await request.response.close();
  }
}
