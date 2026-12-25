/// Tokens never go in SharedPreferences, URLs, logs, or git.
abstract class TokenStore {
  Future<void> save({required String access, required String refresh});
  Future<String?> readAccess();
  Future<String?> readRefresh();
  Future<void> clear();
}

/// G12 (K on G10): how many sign-outs ([TokenStore.clear]) this store has
/// seen in this app run. A token refresh reads it before it sends and saves
/// its answer only if no sign-out came in between: a refresh that began
/// before a sign-out never signs the rider in again.
abstract interface class SignOutCount {
  int get signOuts;
}

/// [store]'s sign-out count, or null when it keeps none.
int? signOutsOf(TokenStore? store) => switch (store) {
  SignOutCount(:final signOuts) => signOuts,
  _ => null,
};

class MemoryTokenStore implements TokenStore, SignOutCount {
  String? _access;
  String? _refresh;

  @override
  int signOuts = 0;

  @override
  Future<void> save({required String access, required String refresh}) async {
    _access = access;
    _refresh = refresh;
  }

  @override
  Future<String?> readAccess() async => _access;

  @override
  Future<String?> readRefresh() async => _refresh;

  @override
  Future<void> clear() async {
    signOuts++;
    _access = null;
    _refresh = null;
  }
}

/// RIDER-KEYCHAIN (2026-12-12): a store that can tell "no session" from "the
/// session cannot be read right now" (the iOS Keychain before the first
/// unlock after a restart). An unreadable store is never a sign-out: no
/// tokens are cleared, no Sign in is shown for it, nothing is dropped.
abstract interface class TokenReadability {
  /// True after a read that could not reach the store, until one that can.
  bool get unreadable;
}

/// L-RIDER-SESSION-GUARD-OPEN: a store that answers "no token" also when the
/// read broke says so here.
abstract interface class TokenReadFailure {
  /// True after a read that broke, for whatever reason, until one that works.
  bool get readFailed;
}

/// Whether [tokens]' last read broke (see [TokenReadFailure]).
bool tokenReadFailed(TokenStore? tokens) {
  final store = tokens;
  return store is TokenReadFailure && (store as TokenReadFailure).readFailed;
}

/// Whether [tokens] last failed to read (see [TokenReadability]).
bool tokensUnreadable(TokenStore? tokens) {
  final store = tokens;
  return store is TokenReadability && (store as TokenReadability).unreadable;
}
