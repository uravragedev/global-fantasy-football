import 'package:app/core/app_failure.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:app/features/team/data/squad_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'test_squad_controller.g.dart';

typedef TestSquadState = ({bool isBusy, String? failureCode});

/// Fills in for the squad builder until P15.
@riverpod
class TestSquadController extends _$TestSquadController {
  @override
  TestSquadState build() => (isBusy: false, failureCode: null);

  Future<void> create() async {
    if (state.isBusy) return;
    final session = ref.read(sessionControllerProvider.notifier);
    state = (isBusy: true, failureCode: null);
    try {
      await ref.read(squadRepositoryProvider).createTestSquad();
      await session.refresh();
      if (ref.mounted) state = (isBusy: false, failureCode: null);
    } on AppFailure catch (failure) {
      if (ref.mounted) state = (isBusy: false, failureCode: failure.code);
    }
  }
}
