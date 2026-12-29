import 'package:app/app/redirects.dart';
import 'package:app/core/session/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const cases = {
    SessionStatus.loading: {'/team': null, '/welcome': null},
    SessionStatus.unavailable: {'/team': null, '/welcome': null},
    SessionStatus.signedOut: {
      '/welcome': null,
      '/sign-in': null,
      '/market': null,
      '/discover': null,
      '/player/1': null,
      '/compare/1/2': null,
      '/welcome/profile': '/welcome',
      '/squad/new': '/welcome',
      '/team': '/welcome',
      '/market/packs': '/welcome',
      '/market/review': '/welcome',
      '/watchlist': '/welcome',
      '/leagues/7/rival/9': '/welcome',
      '/settings': '/welcome',
      '/join/ABCD1234': '/welcome?join=ABCD1234',
      '/welcome?join=ABCD1234': null,
      '/sign-in?join=ABCD1234': null,
      '/squad/new?join=ABCD1234': '/welcome?join=ABCD1234',
    },
    SessionStatus.expired: {
      '/welcome': null,
      '/sign-in': null,
      '/market': null,
      '/team': '/sign-in',
      '/join/ABCD1234': '/sign-in?join=ABCD1234',
    },
    SessionStatus.needsProfile: {
      '/welcome': '/welcome/profile',
      '/sign-in': '/welcome/profile',
      '/welcome/profile': null,
      '/squad/new': '/welcome/profile',
      '/market': '/welcome/profile',
      '/team': '/welcome/profile',
      '/sign-in?join=ABCD1234': '/welcome/profile?join=ABCD1234',
    },
    SessionStatus.needsSquad: {
      '/welcome': '/squad/new',
      '/sign-in': '/squad/new',
      '/welcome/profile': '/squad/new',
      '/squad/new/co-manager': null,
      '/squad/new': null,
      '/market': null,
      '/player/1': null,
      '/settings': null,
      '/team': '/squad/new',
      '/market/packs': '/squad/new',
      '/leagues/7/rival/9': '/squad/new',
      '/join/ABCD1234': '/squad/new?join=ABCD1234',
      '/sign-in?join=ABCD1234': '/squad/new?join=ABCD1234',
      '/squad/new?join=ABCD1234': null,
    },
    SessionStatus.ready: {
      '/welcome': '/team',
      '/sign-in': '/team',
      '/welcome/profile': '/team',
      '/squad/new': '/team',
      '/team': null,
      '/market/packs': null,
      '/leagues/7/rival/9': null,
      '/player/1': null,
      '/join/ABCD1234': null,
      '/squad/new/co-manager': '/team',
      '/sign-in?join=ABCD1234': '/join/ABCD1234',
      '/squad/new?join=ABCD1234': '/join/ABCD1234',
    },
  };
  for (final MapEntry(key: status, value: targets) in cases.entries) {
    for (final MapEntry(key: from, value: to) in targets.entries) {
      test('${status.name}: $from -> ${to ?? 'stay'}', () {
        expect(redirectFor(status, Uri.parse(from)), to);
      });
    }
  }

  test('no redirect leads to another redirect', () {
    for (final MapEntry(key: status, value: targets) in cases.entries) {
      for (final target in targets.values.nonNulls) {
        expect(redirectFor(status, Uri.parse(target)), isNull);
      }
    }
  });

  test('a saved invite is used when the address has none', () {
    String? target(SessionStatus status, String from) =>
        redirectFor(status, Uri.parse(from), savedInvite: 'SAVED123');
    expect(target(SessionStatus.signedOut, '/team'), '/welcome?join=SAVED123');
    expect(target(SessionStatus.ready, '/squad/new'), '/join/SAVED123');
    expect(target(SessionStatus.ready, '/team'), isNull);
    expect(
      target(SessionStatus.ready, '/squad/new?join=ABCD1234'),
      '/join/ABCD1234',
    );
  });

  group('invite codes', () {
    test('are read from a full web link', () {
      expect(
        inviteCodeIn(Uri.parse('https://example.com/join/abcd1234')),
        'abcd1234',
      );
    });

    for (final bad in [
      '/join/ABC',
      '/join/ABCD12345',
      '/join/ABCD-234',
      '/join/%2Fteam12',
      '/welcome?join=//evil.co',
      '/join',
    ]) {
      test('$bad is ignored', () {
        expect(inviteCodeIn(Uri.parse(bad)), isNull);
        expect(
          redirectFor(SessionStatus.signedOut, Uri.parse(bad)),
          anyOf(isNull, '/welcome'),
        );
      });
    }
  });
}
