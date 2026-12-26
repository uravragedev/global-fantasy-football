import 'package:app/core/session/session_controller.dart';

abstract final class AppPaths {
  static const welcome = '/welcome';
  static const signIn = '/sign-in';
  static const newSquad = '/squad/new';
  static const join = '/join';

  static const team = '/team';
  static const market = '/market';
  static const discover = '/discover';
  static const leagues = '/leagues';
  static const profile = '/profile';

  /// In the order of the tab bar.
  static const List<String> tabs = [team, market, discover, leagues, profile];
}

final RegExp _inviteCode = RegExp(r'^[A-Za-z0-9]{8}$');

/// The invite code in `/join/ABCD1234`, or the one carried through sign-up as
/// `?join=ABCD1234`. Null when there is none or it is malformed.
String? inviteCodeIn(Uri uri) {
  final code = switch (uri.pathSegments) {
    ['join', final code] => code,
    _ => uri.queryParameters['join'],
  };
  return code != null && _inviteCode.hasMatch(code) ? code : null;
}

/// Adds the invite code of [from] to [path], so that it survives sign-up.
String keepInvite(String path, {required Uri from}) {
  final code = inviteCodeIn(from);
  if (code == null) return path;
  return Uri(path: path, queryParameters: {'join': code}).toString();
}

/// Where to go instead of [uri], or null to stay.
String? redirectFor(SessionStatus status, Uri uri) {
  const signedOutPaths = {AppPaths.welcome, AppPaths.signIn};
  switch (status) {
    case SessionStatus.signedOut:
      return signedOutPaths.contains(uri.path)
          ? null
          : keepInvite(AppPaths.welcome, from: uri);
    case SessionStatus.needsSquad:
      return uri.path == AppPaths.newSquad
          ? null
          : keepInvite(AppPaths.newSquad, from: uri);
    case SessionStatus.ready:
      final isOnboarding =
          signedOutPaths.contains(uri.path) || uri.path == AppPaths.newSquad;
      if (!isOnboarding) return null;
      final code = inviteCodeIn(uri);
      return code == null ? AppPaths.team : '${AppPaths.join}/$code';
  }
}
