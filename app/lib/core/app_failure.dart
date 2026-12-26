/// An error that the app can explain. [code] is one of [FailureCodes] or an
/// error code of an RPC in docs/04 4.5.
class AppFailure implements Exception {
  const AppFailure(this.code);

  final String code;

  @override
  String toString() => 'AppFailure($code)';
}

/// Codes that do not come from an RPC.
abstract final class FailureCodes {
  static const offline = 'OFFLINE';
  static const rateLimited = 'RATE_LIMITED';
  static const sessionExpired = 'SESSION_EXPIRED';
  static const notConfigured = 'NOT_CONFIGURED';
  static const unknown = 'UNKNOWN';
  static const ageRequired = 'AGE_REQUIRED';
  static const invalidEmail = 'INVALID_EMAIL';
  static const invalidCode = 'INVALID_CODE';
  static const usernameInvalid = 'USERNAME_INVALID';
  static const usernameTaken = 'USERNAME_TAKEN';
}
