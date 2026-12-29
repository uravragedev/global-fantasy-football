import 'dart:async';

import 'package:app/core/app_failure.dart';
import 'package:app/core/session/account_repository.dart';
import 'package:app/core/session/session_status.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

export 'package:app/core/session/session_status.dart';

part 'session_controller.g.dart';

/// Decides which part of the app is open.
@Riverpod(keepAlive: true)
class SessionController extends _$SessionController {
  @override
  SessionStatus build() {
    final accounts = ref.watch(accountRepositoryProvider);
    final subscription = accounts.sessionEnded.listen(
      (_) => state = SessionStatus.expired,
    );
    ref.onDispose(subscription.cancel);
    if (!accounts.isSignedIn) return SessionStatus.signedOut;
    unawaited(Future.microtask(_loadSaved));
    return SessionStatus.loading;
  }

  /// Checks the saved sign-in again after it could not be reached.
  Future<void> retry() {
    state = SessionStatus.loading;
    return _loadSaved();
  }

  /// Reads the new status after a step of sign-up. Throws an [AppFailure].
  Future<void> refresh() async {
    final status = await ref.read(accountRepositoryProvider).loadStatus();
    if (ref.mounted) state = status;
  }

  /// Simulated until P15 connects the squad builder.
  void completeSquad() => state = SessionStatus.ready;

  Future<void> signOut() async {
    await ref.read(accountRepositoryProvider).signOut();
    if (ref.mounted) state = SessionStatus.signedOut;
  }

  Future<void> _loadSaved() async {
    try {
      await refresh();
    } on AppFailure catch (failure) {
      if (!ref.mounted || state != SessionStatus.loading) return;
      state = failure.code == FailureCodes.sessionExpired
          ? SessionStatus.expired
          : SessionStatus.unavailable;
    }
  }
}
