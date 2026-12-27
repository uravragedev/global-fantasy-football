import 'dart:async';
import 'dart:io';

import 'package:app/core/app_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Runs a request with a time limit. Throws only [AppFailure].
Future<T> guardRequest<T>(Future<T> Function() request) async {
  try {
    return await request().timeout(const Duration(seconds: 15));
  } on Exception catch (error) {
    throw failureFrom(error);
  }
}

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
  // `raise exception` in our own functions. The message is the code.
  PostgrestException(code: 'P0001', :final message) => AppFailure(message),
  _ => const AppFailure(FailureCodes.unknown),
};
