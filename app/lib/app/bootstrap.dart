import 'package:app/app/app.dart';
import 'package:app/core/config/env.dart';
import 'package:app/core/session/account_repository.dart';
import 'package:app/core/session/invite_store.dart';
import 'package:app/core/session/supabase_account_repository.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Shared start-up. Later prompts add Sentry and RevenueCat.
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  final invites = await PreferencesInviteStore.open();
  final accounts = await _connectAccounts();
  runApp(
    ProviderScope(
      overrides: [
        inviteStoreProvider.overrideWithValue(invites),
        accountRepositoryProvider.overrideWithValue(accounts),
      ],
      child: const App(),
    ),
  );
}

Future<AccountRepository> _connectAccounts() async {
  const key = Env.supabasePublishableKey;
  if (key.isEmpty) return const UnconfiguredAccountRepository();
  if (key.startsWith('sb_secret_')) {
    throw StateError('Never put a secret Supabase key in the app.');
  }
  final supabase = await Supabase.initialize(
    url: Env.supabaseUrl,
    publishableKey: key,
    // Sign-in uses a typed code, so links belong to the router alone.
    authOptions: const FlutterAuthClientOptions(detectSessionInUri: false),
    postgrestOptions: const PostgrestClientOptions(
      retryCount: 1,
      requestTimeout: Duration(seconds: 6),
    ),
  );
  return SupabaseAccountRepository(supabase.client);
}
