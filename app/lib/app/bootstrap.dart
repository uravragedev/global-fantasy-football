import 'package:app/app/app.dart';
import 'package:app/core/config/env.dart';
import 'package:app/core/session/account_repository.dart';
import 'package:app/core/session/invite_store.dart';
import 'package:app/core/session/supabase_account_repository.dart';
import 'package:app/features/co_manager/data/co_manager_repository.dart';
import 'package:app/features/co_manager/data/supabase_co_manager_repository.dart';
import 'package:app/features/leagues/data/leagues_repository.dart';
import 'package:app/features/leagues/data/supabase_leagues_repository.dart';
import 'package:app/features/team/data/squad_repository.dart';
import 'package:app/features/team/data/supabase_squad_repository.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Shared start-up. Later prompts add Sentry and RevenueCat.
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  final invites = await PreferencesInviteStore.open();
  final client = await _connect();
  runApp(
    ProviderScope(
      overrides: [
        inviteStoreProvider.overrideWithValue(invites),
        accountRepositoryProvider.overrideWithValue(
          client == null
              ? const UnconfiguredAccountRepository()
              : SupabaseAccountRepository(client),
        ),
        squadRepositoryProvider.overrideWithValue(
          client == null
              ? const UnconfiguredSquadRepository()
              : SupabaseSquadRepository(client),
        ),
        leaguesRepositoryProvider.overrideWithValue(
          client == null
              ? const UnconfiguredLeaguesRepository()
              : SupabaseLeaguesRepository(client),
        ),
        coManagerRepositoryProvider.overrideWithValue(
          client == null
              ? const UnconfiguredCoManagerRepository()
              : SupabaseCoManagerRepository(client),
        ),
      ],
      child: const App(),
    ),
  );
}

/// Null when the build has no key.
Future<SupabaseClient?> _connect() async {
  const key = Env.supabasePublishableKey;
  if (key.isEmpty) return null;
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
  return supabase.client;
}
