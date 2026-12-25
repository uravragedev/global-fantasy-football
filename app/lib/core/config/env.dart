/// Values passed in with `--dart-define-from-file=env/<name>.json`.
///
/// Only public values belong here. Anything in this class ships inside the app.
abstract final class Env {
  static const name = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'staging',
  );
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );
  static const cdnBaseUrl = String.fromEnvironment('CDN_BASE_URL');
}
