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
    'SQUAD_NOT_FOUND' => failureNoSquad,
    'LEAGUE_NAME_INVALID' => failureLeagueName,
    'LEAGUE_NOT_FOUND' => failureLeagueNotFound,
    'LEAGUE_STARTED' => failureLeagueStarted,
    'LEAGUE_FULL' => failureLeagueFull,
    'LEAGUE_LIMIT' => failureLeagueLimit,
    'NOT_ENOUGH_MEMBERS' => failureNotEnoughMembers,
    'THEME_CLOSED' => failureThemeClosed,
    'COUNTRY_LOCKED' => failureCountryLocked,
    'INVITE_INVALID' => failureInviteInvalid,
    'ALREADY_HAS_SQUAD' => failureAlreadyHasSquad,
    'CO_MANAGER_EXISTS' => failureCoManagerExists,
    'ACCOUNT_SUSPENDED' => failureAccountSuspended,
    _ => failureUnknown,
  };
}
