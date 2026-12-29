import 'package:app/core/app_failure.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'co_manager_repository.g.dart';

enum SquadChange { lineup, captain, transfer, chip, pack }

/// [username] is null when that account was deleted.
typedef SquadLogEntry = ({
  DateTime changedAt,
  String? username,
  Set<SquadChange> changes,
});

/// Who runs the squad. [coManager] is null when the owner is alone.
typedef SquadManagers = ({
  int squadId,
  String owner,
  String? coManager,
  bool isOwner,
  List<SquadLogEntry> log,
});

typedef CoManagerInvite = ({String code, DateTime expiresAt});

/// Every method can throw an [AppFailure] with a code from docs/04 4.5.
abstract interface class CoManagerRepository {
  Future<SquadManagers> fetch();

  /// A new invite replaces the old one.
  Future<CoManagerInvite> invite(int squadId);
  Future<void> accept(String code);

  /// The owner removes the co-manager, or the co-manager leaves.
  Future<void> remove(int squadId);
}

/// Set in `bootstrap`.
@Riverpod(keepAlive: true)
CoManagerRepository coManagerRepository(Ref ref) => throw UnimplementedError();

/// Used when a build has no Supabase key.
class UnconfiguredCoManagerRepository implements CoManagerRepository {
  const UnconfiguredCoManagerRepository();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw const AppFailure(FailureCodes.notConfigured);
}
