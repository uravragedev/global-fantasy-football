import 'dart:async';

import 'package:app/core/app_failure.dart';
import 'package:app/core/session/account_repository.dart';
import 'package:app/core/session/invite_store.dart';
import 'package:app/core/session/session_status.dart';

/// An account server in memory. The right code is always 123456.
class FakeAccounts implements AccountRepository {
  FakeAccounts({SessionStatus status = SessionStatus.signedOut})
    : isSignedIn = status.isSignedIn,
      serverStatus = status.isSignedIn ? status : SessionStatus.needsProfile;

  @override
  bool isSignedIn;
  SessionStatus serverStatus;

  /// Thrown once by the next call.
  String? failNext;
  final Set<String> takenNames = {};
  bool canSuggest = true;
  final List<String> calls = [];
  final StreamController<void> _ended = StreamController.broadcast();

  void endSession() {
    isSignedIn = false;
    _ended.add(null);
  }

  @override
  Stream<void> get sessionEnded => _ended.stream;

  @override
  Future<void> sendCode(String email) async => _call('sendCode $email');

  @override
  Future<void> verifyCode(String email, String code) async {
    _call('verifyCode $email $code');
    if (code != '123456') throw const AppFailure(FailureCodes.invalidCode);
    isSignedIn = true;
  }

  @override
  Future<void> createProfile({
    required String username,
    String? countryCode,
  }) async {
    _call('createProfile $username $countryCode');
    if (takenNames.contains(username)) {
      throw const AppFailure(FailureCodes.usernameTaken);
    }
    serverStatus = SessionStatus.needsSquad;
  }

  @override
  Future<List<String>> suggestUsernames(String taken) async {
    _call('suggestUsernames $taken');
    if (!canSuggest) throw const AppFailure(FailureCodes.offline);
    return ['${taken}101', '${taken}202', '${taken}303'];
  }

  @override
  Future<SessionStatus> loadStatus() async {
    _call('loadStatus');
    return serverStatus;
  }

  @override
  Future<void> signOut() async {
    _call('signOut');
    isSignedIn = false;
  }

  void _call(String name) {
    calls.add(name);
    final code = failNext;
    failNext = null;
    if (code != null) throw AppFailure(code);
  }
}

class FakeInvites implements InviteStore {
  FakeInvites([this.code]);

  @override
  String? code;

  @override
  Future<void> save(String? code) async => this.code = code;
}
