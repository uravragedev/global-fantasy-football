import 'package:app/core/app_failure.dart';
import 'package:app/core/session/account_repository.dart';
import 'package:app/core/session/session_status.dart';
import 'package:app/core/supabase_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseAccountRepository implements AccountRepository {
  const SupabaseAccountRepository(this._client);

  static const _timeout = Duration(seconds: 15);

  final SupabaseClient _client;

  @override
  bool get isSignedIn => _client.auth.currentSession != null;

  @override
  Stream<void> get sessionEnded => _client.auth.onAuthStateChange
      // Failed refreshes arrive as errors. The next request reports them.
      .handleError((Object _) {})
      .where(
        (state) =>
            state.event == AuthChangeEvent.signedOut &&
            state.signOutReason != SignOutReason.userInitiated,
      );

  @override
  Future<void> sendCode(String email) =>
      _guard(() => _client.auth.signInWithOtp(email: email));

  @override
  Future<void> verifyCode(String email, String code) => _guard(
    () =>
        _client.auth.verifyOTP(email: email, token: code, type: OtpType.email),
  );

  @override
  Future<void> createProfile({
    required String username,
    String? countryCode,
  }) async {
    final userId = _userId;
    try {
      await _guard(
        () => _client.from('profiles').insert({
          'user_id': userId,
          'username': username,
          'country_code': countryCode,
          // Confirmed before the account was created.
          'is_16_plus': true,
        }),
      );
    } on AppFailure catch (failure) {
      // The first try may have been saved although its answer was lost.
      final isRepeat =
          failure.code == FailureCodes.usernameTaken && await _hasProfile();
      if (!isRepeat) rethrow;
    }
  }

  @override
  Future<List<String>> suggestUsernames(String taken) async {
    final names = await _guard(
      () => _client.rpc<List<dynamic>>(
        'suggest_usernames',
        params: {'p_username': taken},
      ),
    );
    return names.cast<String>();
  }

  @override
  Future<SessionStatus> loadStatus() async {
    if (!await _hasProfile()) return SessionStatus.needsProfile;
    final squads = await _guard(
      () => _client
          .from('squads')
          .select('id, seasons!inner(status)')
          .eq('user_id', _userId)
          .neq('seasons.status', 'completed')
          .limit(1),
    );
    return squads.isEmpty ? SessionStatus.needsSquad : SessionStatus.ready;
  }

  @override
  Future<void> signOut() async {
    try {
      await _guard(_client.auth.signOut);
    } on AppFailure {
      // The session on this phone is already gone. Only the server missed it.
    }
  }

  String get _userId =>
      _client.auth.currentUser?.id ??
      (throw const AppFailure(FailureCodes.sessionExpired));

  Future<bool> _hasProfile() async {
    final row = await _guard(
      () => _client
          .from('profiles')
          .select('user_id')
          .eq('user_id', _userId)
          .maybeSingle(),
    );
    return row != null;
  }

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call().timeout(_timeout);
    } on Exception catch (error) {
      throw failureFrom(error);
    }
  }
}
