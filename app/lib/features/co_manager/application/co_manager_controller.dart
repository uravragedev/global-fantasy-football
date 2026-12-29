import 'package:app/core/action_state.dart';
import 'package:app/core/no_retry.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:app/features/co_manager/data/co_manager_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'co_manager_controller.g.dart';

@Riverpod(retry: noRetry)
Future<SquadManagers> squadManagers(Ref ref) =>
    ref.watch(coManagerRepositoryProvider).fetch();

typedef CoManagerState = ({ActionState action, CoManagerInvite? invite});

@riverpod
class CoManagerController extends _$CoManagerController {
  @override
  CoManagerState build() => (action: idleAction, invite: null);

  Future<void> invite(int squadId) async {
    final invite = await _run((repository) => repository.invite(squadId));
    if (invite != null && ref.mounted) {
      state = (action: state.action, invite: invite);
    }
  }

  /// The new co-manager has a squad now, so the session opens the app.
  Future<void> accept(String code) => _run((repository) async {
    await repository.accept(code.trim());
    await _refreshSession();
  });

  Future<void> remove(int squadId) => _run((repository) async {
    await repository.remove(squadId);
    await _refreshSession(); // someone who left has no squad any more
    if (ref.mounted) ref.invalidate(squadManagersProvider);
  });

  Future<void> _refreshSession() =>
      ref.read(sessionControllerProvider.notifier).refresh();

  Future<T?> _run<T>(
    Future<T> Function(CoManagerRepository repository) action,
  ) {
    final repository = ref.read(coManagerRepositoryProvider);
    return runAction(
      () => action(repository),
      current: state.action,
      onChange: (next) {
        if (ref.mounted) state = (action: next, invite: state.invite);
      },
    );
  }
}
