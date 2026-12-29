import 'package:app/core/session/session_controller.dart';

abstract final class AppPaths {
  static const welcome = '/welcome';
  static const signIn = '/sign-in';
  static const newProfile = '/welcome/profile';
  static const newSquad = '/squad/new';
  static const becomeCoManager = '/squad/new/co-manager';
  static const join = '/join';
  static const settings = '/settings';

  static const team = '/team';
  static const editSquad = '/team/edit';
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

/// Screens that show no personal data, so they need no account.
bool _isOpenToAll(String path) =>
    path == AppPaths.market ||
    path == AppPaths.discover ||
    path.startsWith('/player/') ||
    path.startsWith('/compare/');

const Set<String> _signedOutPaths = {AppPaths.welcome, AppPaths.signIn};

/// Where to go instead of [uri], or null to stay. [savedInvite] is an invite
/// from an earlier visit.
String? redirectFor(SessionStatus status, Uri uri, {String? savedInvite}) {
  final path = uri.path;
  final code = inviteCodeIn(uri) ?? savedInvite;
  String withInvite(String to) => code == null
      ? to
      : Uri(path: to, queryParameters: {'join': code}).toString();

  switch (status) {
    // The app shows a start screen instead of the router.
    case SessionStatus.loading:
    case SessionStatus.unavailable:
      return null;
    case SessionStatus.signedOut:
    case SessionStatus.expired:
      if (_signedOutPaths.contains(path) || _isOpenToAll(path)) return null;
      return withInvite(
        status == SessionStatus.expired ? AppPaths.signIn : AppPaths.welcome,
      );
    case SessionStatus.needsProfile:
      return path == AppPaths.newProfile
          ? null
          : withInvite(AppPaths.newProfile);
    case SessionStatus.needsSquad:
      final isAllowed =
          path == AppPaths.newSquad ||
          path == AppPaths.becomeCoManager ||
          path == AppPaths.settings ||
          _isOpenToAll(path);
      return isAllowed ? null : withInvite(AppPaths.newSquad);
    case SessionStatus.ready:
      final isOnboarding =
          _signedOutPaths.contains(path) ||
          path == AppPaths.newProfile ||
          path == AppPaths.newSquad ||
          path == AppPaths.becomeCoManager;
      if (!isOnboarding) return null;
      return code == null ? AppPaths.team : '${AppPaths.join}/$code';
  }
}
