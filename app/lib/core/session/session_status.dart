enum SessionStatus {
  /// A saved sign-in was found and is being checked.
  loading,

  /// A saved sign-in was found, but the server could not be reached.
  unavailable,
  signedOut,

  /// Signed out by the server, not by the user.
  expired,

  /// Signed in, but without a username.
  needsProfile,

  /// Signed in, but without a squad for this season.
  needsSquad,
  ready;

  bool get isSignedIn => switch (this) {
    needsProfile || needsSquad || ready => true,
    loading || unavailable || signedOut || expired => false,
  };
}
