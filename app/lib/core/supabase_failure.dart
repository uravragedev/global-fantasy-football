import 'dart:async';
import 'dart:io';

import 'package:app/core/app_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Turns any error of the Supabase client into an [AppFailure].
AppFailure failureFrom(Exception error) => switch (error) {
  AppFailure() => error,
  // Also covers server errors (5xx), which are worth another try.
  AuthRetryableFetchException() ||
  TimeoutException() ||
  IOException() => const AppFailure(FailureCodes.offline),
  AuthSessionMissingException() ||
  AuthException(
    code: 'session_expired' ||
        'session_not_found' ||
        'refresh_token_not_found' ||
        'refresh_token_already_used' ||
        'bad_jwt',
  ) => const AppFailure(FailureCodes.sessionExpired),
  // Supabase uses one code for a wrong and for an old code.
  AuthException(code: 'otp_expired') => const AppFailure(
    FailureCodes.invalidCode,
  ),
  AuthException(code: 'email_address_invalid') => const AppFailure(
    FailureCodes.invalidEmail,
  ),
  AuthException(statusCode: '429') => const AppFailure(
    FailureCodes.rateLimited,
  ),
  PostgrestException(code: '23505') => const AppFailure(
    FailureCodes.usernameTaken,
  ),
  PostgrestException(code: '23514') => const AppFailure(
    FailureCodes.usernameInvalid,
  ),
  PostgrestException(code: 'PGRST301' || 'PGRST303') => const AppFailure(
    FailureCodes.sessionExpired,
  ),
  _ => const AppFailure(FailureCodes.unknown),
};
