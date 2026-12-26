import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

part 'invite_store.g.dart';

/// Remembers a league invite until the user has a squad and can join, even if
/// the app is closed in between.
abstract interface class InviteStore {
  String? get code;

  /// Null forgets the invite.
  Future<void> save(String? code);
}

/// Set in `bootstrap`.
@Riverpod(keepAlive: true)
InviteStore inviteStore(Ref ref) => throw UnimplementedError();

class PreferencesInviteStore implements InviteStore {
  const PreferencesInviteStore(this._preferences);

  static const key = 'pending_invite_code';

  static Future<PreferencesInviteStore> open() async => PreferencesInviteStore(
    await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(allowList: {key}),
    ),
  );

  final SharedPreferencesWithCache _preferences;

  @override
  String? get code => _preferences.getString(key);

  @override
  Future<void> save(String? code) => code == null
      ? _preferences.remove(key)
      : _preferences.setString(key, code);
}
