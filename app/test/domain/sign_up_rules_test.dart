import 'dart:math';

import 'package:app/domain/country_codes.dart';
import 'package:app/domain/rules/sign_up_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('usernames follow the database check', () {
    for (final good in ['abc', 'A_1', 'a' * 20, '___']) {
      expect(isValidUsername(good), isTrue, reason: good);
    }
    for (final bad in ['', 'ab', 'a' * 21, 'a b', 'a-b', 'josé', 'abc\n']) {
      expect(isValidUsername(bad), isFalse, reason: bad);
    }
  });

  test('emails need a name, a domain and no spaces', () {
    for (final good in ['a@b.co', 'first.last+tag@mail.example.org']) {
      expect(isValidEmail(good), isTrue, reason: good);
    }
    for (final bad in ['', 'a', 'a@b', '@b.co', 'a b@c.co', 'a@@b.co']) {
      expect(isValidEmail(bad), isFalse, reason: bad);
    }
  });

  test('suggestions are three different valid names', () {
    for (var seed = 0; seed < 200; seed++) {
      for (final taken in ['abc', 'a' * 20]) {
        final names = suggestUsernames(taken, Random(seed));
        expect(names.toSet(), hasLength(3));
        expect(names.every(isValidUsername), isTrue);
        expect(names, isNot(contains(taken)));
      }
    }
  });

  test('country codes are unique and have two letters', () {
    expect(countryCodes.toSet(), hasLength(countryCodes.length));
    expect(countryCodes.every(RegExp(r'^[A-Z]{2}$').hasMatch), isTrue);
  });
}
