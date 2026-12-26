final RegExp _username = RegExp(r'^[A-Za-z0-9_]{3,20}$');
final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// The same rule as the check on `profiles.username`.
bool isValidUsername(String value) => _username.hasMatch(value);

/// A first look only. The code sent to the address is the real check.
bool isValidEmail(String value) => _email.hasMatch(value);
