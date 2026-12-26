import 'package:app/core/app_failure.dart';
import 'package:app/core/session/session_status.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'account_repository.g.dart';

/// Sign-in and the user's own account. Every method can throw an [AppFailure].
abstract interface class AccountRepository {
  bool get isSignedIn;

  /// Emits when the server ends the session. Not when the user signs out.
  Stream<void> get sessionEnded;

  /// Emails a one-time code. Creates the account if the email is new.
  Future<void> sendCode(String email);

  Future<void> verifyCode(String email, String code);

  /// Safe to repeat after a lost connection.
  Future<void> createProfile({required String username, String? countryCode});

  /// Up to three free names close to [taken].
  Future<List<String>> suggestUsernames(String taken);

  /// What the signed-in user still has to do.
  Future<SessionStatus> loadStatus();

  Future<void> signOut();
}

/// Set in `bootstrap`.
@Riverpod(keepAlive: true)
AccountRepository accountRepository(Ref ref) => throw UnimplementedError();

/// Used when a build has no Supabase key. Browsing still works.
class UnconfiguredAccountRepository implements AccountRepository {
  const UnconfiguredAccountRepository();

  static const _failure = AppFailure(FailureCodes.notConfigured);

  @override
  bool get isSignedIn => false;

  @override
  Stream<void> get sessionEnded => const Stream.empty();

  @override
  Future<void> sendCode(String email) async => throw _failure;

  @override
  Future<void> verifyCode(String email, String code) async => throw _failure;

  @override
  Future<void> createProfile({
    required String username,
    String? countryCode,
  }) async => throw _failure;

  @override
  Future<List<String>> suggestUsernames(String taken) async => throw _failure;

  @override
  Future<SessionStatus> loadStatus() async => throw _failure;

  @override
  Future<void> signOut() async {}
}
