import 'dart:math';

const usernameMaxLength = 20;

final RegExp _username = RegExp(r'^[A-Za-z0-9_]{3,20}$');
final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// The same rule as the check on `profiles.username`.
bool isValidUsername(String value) => _username.hasMatch(value);

/// A first look only. The code sent to the address is the real check.
bool isValidEmail(String value) => _email.hasMatch(value);

/// Names close to [taken]. They are very likely free, but not checked.
List<String> suggestUsernames(String taken, Random random, {int count = 3}) {
  const digits = 3;
  final base = taken.length > usernameMaxLength - digits
      ? taken.substring(0, usernameMaxLength - digits)
      : taken;
  final suggestions = <String>{};
  while (suggestions.length < count) {
    suggestions.add('$base${100 + random.nextInt(900)}');
  }
  return suggestions.toList();
}
