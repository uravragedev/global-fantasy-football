import 'package:app/core/app_failure.dart';
import 'package:app/core/supabase_failure.dart';
import 'package:app/features/co_manager/data/co_manager_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef _Json = Map<String, dynamic>;

class SupabaseCoManagerRepository implements CoManagerRepository {
  const SupabaseCoManagerRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<SquadManagers> fetch() async {
    final squad = await guardRequest(
      () => _client
          .from('squads')
          .select('id, user_id, seasons!inner(status)')
          .neq('seasons.status', 'completed')
          .limit(1)
          .maybeSingle(),
    );
    if (squad == null) throw const AppFailure('SQUAD_NOT_FOUND');
    final id = squad['id'] as int;
    final [managers, log] = await Future.wait([
      _list('get_squad_managers', id),
      _list('get_squad_log', id),
    ]);
    String? name({required bool isOwner}) => managers
        .where((m) => m['is_owner'] == isOwner)
        .map((m) => m['username'] as String)
        .firstOrNull;
    return (
      squadId: id,
      owner: name(isOwner: true)!,
      coManager: name(isOwner: false),
      isOwner: squad['user_id'] == _client.auth.currentUser?.id,
      log: [
        for (final entry in log)
          (
            changedAt: DateTime.parse(entry['changed_at'] as String),
            username: entry['username'] as String?,
            changes: {
              for (final kind in entry['kinds'] as List)
                SquadChange.values.byName(kind as String),
            },
          ),
      ],
    );
  }

  @override
  Future<CoManagerInvite> invite(int squadId) async {
    final row = (await _list('invite_co_manager', squadId)).single;
    return (
      code: row['code'] as String,
      expiresAt: DateTime.parse(row['expires_at'] as String),
    );
  }

  @override
  Future<void> accept(String code) => guardRequest(
    () => _client.rpc<dynamic>(
      'accept_co_manager_invite',
      params: {'p_code': code},
    ),
  );

  @override
  Future<void> remove(int squadId) => guardRequest(
    () => _client.rpc<dynamic>(
      'remove_co_manager',
      params: {'p_squad_id': squadId},
    ),
  );

  Future<List<_Json>> _list(String function, int squadId) async =>
      (await guardRequest(
        () => _client.rpc<List<dynamic>>(
          function,
          params: {'p_squad_id': squadId},
        ),
      )).cast<_Json>();
}
