import 'package:app/core/app_failure.dart';
import 'package:app/l10n/generated/app_localizations.dart';

extension FailureText on AppLocalizations {
  /// What went wrong and what to do next.
  String failureText(String code) => switch (code) {
    FailureCodes.offline => failureOffline,
    FailureCodes.rateLimited => failureRateLimited,
    FailureCodes.sessionExpired => failureSessionExpired,
    FailureCodes.notConfigured => failureNotConfigured,
    FailureCodes.ageRequired => failureAgeRequired,
    FailureCodes.invalidEmail => failureInvalidEmail,
    FailureCodes.invalidCode => failureInvalidCode,
    FailureCodes.usernameInvalid => failureUsernameInvalid,
    FailureCodes.usernameTaken => failureUsernameTaken,
    _ => failureUnknown,
  };
}
