import 'package:app/core/app_failure.dart';
import 'package:app/features/co_manager/data/co_manager_repository.dart';

import '../../domain/squad_builder.dart';

class FakeCoManagers implements CoManagerRepository {
  final List<String> calls = [];

  /// Thrown once by the next call.
  String? failNext;
  bool isOwner = true;
  String? coManager;
  void Function()? onAccepted;
  void Function()? onLeft;
  List<SquadLogEntry> log = [
    (changedAt: now, username: 'tunde', changes: {SquadChange.transfer}),
    (
      changedAt: now.subtract(const Duration(hours: 3)),
      username: 'ada_1',
      changes: {SquadChange.captain, SquadChange.lineup},
    ),
    (
      changedAt: now.subtract(const Duration(days: 2)),
      username: null,
      changes: {SquadChange.chip},
    ),
  ];

  @override
  Future<SquadManagers> fetch() async {
    _call('fetch');
    return (
      squadId: 1,
      owner: 'ada_1',
      coManager: coManager,
      isOwner: isOwner,
      log: log,
    );
  }

  @override
  Future<CoManagerInvite> invite(int squadId) async {
    _call('invite $squadId');
    return (
      code: 'A1B2C3D4E5F6',
      expiresAt: now.add(const Duration(days: 7)),
    );
  }

  @override
  Future<void> accept(String code) async {
    _call('accept $code');
    onAccepted?.call();
  }

  @override
  Future<void> remove(int squadId) async {
    _call('remove $squadId');
    coManager = null;
    if (!isOwner) onLeft?.call();
  }

  void _call(String name) {
    calls.add(name);
    final code = failNext;
    failNext = null;
    if (code != null) throw AppFailure(code);
  }
}
