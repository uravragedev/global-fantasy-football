import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'session_controller.g.dart';

enum SessionStatus {
  signedOut,

  /// Signed in, but without a squad for this season.
  needsSquad,
  ready,
}

/// Decides which part of the app is open. The changes are simulated and only
/// in memory until P07 connects sign-in and P15 connects the squad builder.
@Riverpod(keepAlive: true)
class SessionController extends _$SessionController {
  @override
  SessionStatus build() => SessionStatus.signedOut;

  void signIn() => state = SessionStatus.needsSquad;

  void completeSquad() => state = SessionStatus.ready;

  void signOut() => state = SessionStatus.signedOut;
}
